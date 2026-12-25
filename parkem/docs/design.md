# Detour — design

"Don't allow the monsters to reach their goals." Creatures drive themselves around a pipe maze
toward their own goals. The player never steers anything — they shut **doors** at the junctions to
turn creatures aside, and wins by keeping every creature from ever arriving.

## The name

The game was called **Parkem** and its creatures were said to be looking for *goals*. Both
were dropped: parking was the one piece of pure metaphor in the game, and it described the thing the
player is trying to **prevent** rather than the thing the player **does**. "Detour" is the action,
it stays neutral about what the creatures want, and it pairs with `deliverem`, its inverse, where
you route something *to* its dock.

**Three things the rename did NOT touch**, and must never touch:

| Stays `parkem` | Why |
|---|---|
| the folder `parkem/` | the same way Glimpse lives in `pop/` and Lineup in `ooo/` |
| `file_names_prefix` in `globals.gd` | it names every file under `user://`; changing it orphans every saved score and setting |
| `BE.upsert_game_state("Parkem", …)` / `BE.send_event(…, "Parkem", …)` | the backend's identifier for the game — Lineup still reports `"OOO"` and Glimpse still reports `"Pop"` |
| `ParkemG`, `ParkemLevelConfig` | autoload and class names, registered in `project.godot` and tied to the folder — Glimpse's is still `PopG`, Lineup's still `OooG` |

The display name lives in exactly two places: the first argument to `GenericGameUtil.new()` and the
app's game list in `scripts/config.gd`. `docs/src/build_games_doc.py` builds its
`{display name: folder}` map from that list, so the games document's `@game` line has to be renamed
in the same commit or the build cannot find the thumbnail.

It is the inverse of `deliverem`, which shares the same skeleton: there you route a truck *to* its
docks, here you keep creatures *away* from their spots.

## Movement, the trail and the skeleton

The head drives itself tile to tile; the followers (packets/cars) and the tail trail behind it, and
`Skeleton` is a `Line2D` drawn through all of them. Three things here are deliberate, and undoing
any of them brings back a visible stutter.

**The trail stores raw positions.** `time_back_positions` used to store `position.round()`. Whole
pixel samples make the segment lengths alternate, so a follower reading a distance off the trail
wobbles about half a pixel every frame. At low speed that quantization was the whole of the jitter.

**`pos_back_along_trail(dist)` interpolates.** It returns the point exactly `dist` back along the
trail, interpolating inside the segment it lands in, and `null` while the trail is shorter than
`dist`. It replaced `find_closest_dist()`, which returned the *index* of the first sample at least
`dist` back; the caller parked the follower on that sample, so between index steps the sample stood
still while the head drove on and then jumped a whole sample forward -- a sawtooth as large as the
distance covered in a frame (5.5 px at speed).

**`SkeletonBK`** is a second, thicker, black `Line2D` behind `Skeleton` giving the train an outline.
It carries `res://scripts/line_backing.gd` and mirrors `Skeleton`'s points and `z_index` every
frame, so **no game code touches it**. It is the earlier sibling, which is what puts it behind at
equal `z_index`. Do not add, move or remove its points by hand: that duplicates every skeleton call
and drifts out of sync the moment one is missed.

**Moves every frame, steps chained (2026-12-06).** the level's `tick()` runs from `main._process` every frame (`main.process_priority = 100`, so after the actors' own updates), not from the 50 ms `GameTick`, which now keeps only the clock and the saves; and a step that follows on from the last one is CHAINED -- `set_target_pos` starts it at the last one's end point and END TIME (and the next is due a step after that), and the last frame of a step lands exactly on the cell. Before, a step began when the level got round to it, a frame or more late: a held frame at every cell. Held frames (BOT_HELD, idle level 1): 3.2% -> 0.1%.

## Files

```
parkem/
├── scripts/
│   ├── globals.gd       ParkemG autoload: num_packets, starting_level
│   ├── level_config.gd  ParkemLevelConfig: 5 levels (rounds only; difficulty is computed)
│   ├── main.gd          orchestrator, HUD wiring, scoring
│   ├── level.gd         board generation, dispatch, pathfinding, doors, hazards
│   ├── agent.gd         a creature: drives its own path, has a life timer
│   ├── door.gd          one junction door: rotation + a self-resetting timer
│   ├── target.gd        a numbered parking spot
│   └── pipe.gd / empty_space.gd   board tiles
└── scenes/  main, level, agent, player, pipe, empty_space, target, door
```

## Doors — the only control

`create_board()` places a door on every junction (a tile with more than two pipe neighbours); most
start **open**, a few start closed. `on_clicked_door()` cycles a door's rotation and — importantly
— **never back to open**: `if newdir == 0: newdir = 1`. Instead `set_rot(newdir, 4000)` arms a
timer, and `door.gd::_process` reopens it after four seconds, fading it out over the last second as
a warning.

So a door is a four-second obstacle, not a permanent wall. `on_door_type_changed()` recomputes
every creature's path when one reopens, and `on_clicked_door` does not — the creature discovers
the new door by walking into it.

**A door turns whenever it is tapped** (2026-11-12, as in Valet). It used to refuse while anything was
in or entering its cell (`scripts/door_guard.gd`), and a steady stream could keep the one door that
mattered locked, leaving a round unsolvable. Now a creature COMMITS to the door as it enters the cell -- its
`door_at` / `door_type` metas, set in `tick()` -- and leaves by that same setting, so a door turned under
it no longer re-routes it mid-cell; only those that enter afterwards take the new way. Only the head
reads a door (the body follows its trail).

**Every part turns, none flips** (2026-11-12): when the creature turns back, each body part turns round at
the head's `TURN_SPEED` like the head. They were set straight to their angles in `set_rots`, so only the head turned and every part behind flipped round in one frame. Measured on a turn-back: no body part turns more than about 12 degrees in a frame.

## Creatures

**Arriving drives INTO the dock** (`agent.drive_into_dock`, 2026-11-12, as in Valet): the creature whose head
reaches the cell before its dock goes on at `DOCK_SPEED_K` (2x) to that cell's center and straight
into the dock; every part follows the trail and fades and shrinks only as it crosses the dock's mouth
(`_fade_into_dock`; the joining line is cut at the dock's center), and it is removed once its last segment is in.
It used to stop dead and shrink and fade where it stood. An arrived creature is never in a crash. Its give-up timer does not run while it goes in.

`add_agent_at()` dispatches a creature with a `transaction_id` matching one parking spot.
`find_agent_path()` gives it a route (`calc_cost_to_move_to` is the cost function), and `tick()`
walks it one tile at a time. `agent.gd` carries `life_time_ms = 10000`.

Three ways a creature leaves the board, and only the first is bad for the player:

| what happens | `remove_agent(id, arrived)` | effect |
|---|---|---|
| reaches its spot (`drive_into_dock`) | `true` | nothing — the player lost that one |
| crashes: onto a hazard cell, or into another creature (`mark_hit`) | `false` | counts for the player |
| gives up after 10s (`mark_timeout`) | `false` | counts for the player |

`on_agent_remove_agent()` turns a `false` into `game.dec_packet()`, and the level is won when
`packets_left` reaches 0.

**The quiet win is the thing to know about this game.** Keeping a creature away produces no event
at all until its ten seconds are up; a player waiting for feedback sees nothing happening and
assumes they are doing it wrong.

## Look and sound (the 2026-10-24 pass)

- **The floor is worn flagstone** (`flagstone.gdshader`, one material shared by every floor sprite,
  set in `pipe.gd`'s `_ready`): irregular slabs (nearest of a jittered grid, about 46 px), each its own
  shade, thin faint joints with a little moss, in world coordinates. **Low contrast on purpose**: a
  closed door is a thin diagonal line and must stay the clearest line on the floor -- a first version's
  dark, wide joints ran at every angle and competed with the doors.
- **A thin stone kerb** (`pipe.gd` `_draw_kerb`, 1.5 px, 3 px shadow) on each side of a floor tile with
  no floor beyond it, with its shadow on the floor. The floor was flat gray squares straight onto the
  grass. (At 4 px it was thick and distracting.)
- **The doors are drawn** (`door.gd` `_draw`; the two sprites are hidden). Shut, a door is a RAISED
  BAR across the junction's diagonal -- a soft shadow, a dark base, a pale-green lit top, a post at
  each end -- the solid thing a creature turns away from; open, it is the bar's pivot alone, a small
  stud. The light stays at the screen's top left however the door is turned. It was a 2 px pale line
  and a hollow ring, which on the flagstones did not look like anything a creature could bump into:
  "where are the walls? it's very strange to see the monsters turn with no reason" (user,
  2026-10-25). The floor never had inner walls -- bricks and doors are the only obstacles, and a
  creature also turns where its shortest route turns.
- **Sounds** (`devtools/make_parkem_sounds.py`; names in code kept): `motor` = MUSIC since 2026-11-09
  (`parkem_ambient.ogg`, `make_ambient_sounds.py` `detour`: a playful monster march -- pizzicato bass, celesta with a chromatic sting, a bassoon-like tune, a frame drum; -6 dB; the evening garden before it, a breeze and crickets, was heard as noise), `dispatch` = a creature appearing, `swoosh` = a creature setting off (a patter of
  little feet), `door` = a door turned (a short soft clack, -3 dB -- it is the player's every move),
  `parked` = a creature reaching its goal (a smug "nom"), `delivery` = a creature kept away until it
  gave up (a light chime), `explosion` = a creature hitting a hazard or another (a cartoon bonk with a quick downward boing and a twinkle of stars; it was an 80 ms pop so soft that a collision seemed to make no sound). It plays from the start on every collision: a guard against replaying while it rang silenced a collision soon after another. The old
  set was still the parking game's: a car engine, a car crash, a door creak, an arcade coin.

## Difficulty

Every per-level number lives in `parkem/scripts/level_config.gd` (`ParkemLevelConfig.LEVELS`), read
by `increase_difficulty()` through `get_level()`. It used to be a `match level:` ladder inside
`level.gd`, with a `LEVELS` array next to it that stated `rounds: 1` five times and was read by
nothing but the menu slider's range.

| key | meaning |
|-----|---------|
| `time_between_dispatches_ms` | gap between creatures being sent in |
| `num_more_packets` | extra tube segments on each creature — how LONG it is |
| `max_speed_scale` | fastest a creature may move |
| `num_bombs_to_use` | hazards placed on the board |
| `allowed_arrivals` | creatures that may reach a parking spot before the game is over |
| `level_time` | seconds the level lasts |

Levels 1-5 allow 6, 5, 4, 5, 5 arrivals. **Levels 4 and 5 were eased on 2026-12-25**: a player tapping three doors a second
(`devtools/bot_players/parkem.gd`) passed level 4 once in three and 5 never. Their creatures are slower (top speed 3.2 and 3.4, were 3.5
and 4.0), 5's come every 2.4 s (was 2), one more may arrive, and the levels last 125 and 130 s (were 135 and 150). It now passes 3, 4 and 5
four times in six each.

The board is a fixed 23x23 (less on mobile), which is not per level.

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`time_between_dispatches_ms` x0.94 a step (to 1300), `num_bombs_to_use` +1 a step (to 12). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
there says "This is the top level: the next one is a step harder."

## Winning a level is surviving it

There is no quota to finish. The level runs for `level_time` seconds, and **reaching the end of the
clock IS passing it** — `on_time_over()` calls `level_is_done(true)`.

That is why `main.gd` sets `game.game_over_on_time_out = false`: with it on, the shared HUD ends
the whole SESSION at zero (`generic_game_hud.gd::check_time_run_out`), which is the opposite of
what the clock means here.

Two guards sit on `on_time_over()` and both are load-bearing:

- **`game.level_is_done`** — with `game_over_on_time_out` off, the HUD does not stop its timer; it
  re-emits `sig_time_over` on every tick while the clock sits at zero. Without the guard the level
  would end again, and again, stacking level cards.
- **`game.tutorial_mode or _tutorial_board`** — a tutorial easily outlasts a 90 s level, and a
  level-done card landing on the coach's caption is the failure mmm taught us to guard against.

## The counter at the top is an allowance

`game.packets_left` — drawn by the shared HUD's `PacketsContainer` — is how many creatures may
still reach their parking spot. It starts at the level's `allowed_arrivals` and ticks DOWN with
each one that parks; at zero, `sig_no_more_packets` reaches `main.gd::on_game_no_more_packets()`,
which stops play and calls `game.game_is_done(false, false)`. The session is over — the allowance
cannot be earned back.

Three things were wrong before, and they compounded:

1. The counter ran the other way. It counted creatures the player still had to STOP, `dec_packet()`
   on each stop, and the level was won at zero — while a creature that *parked* called
   `inc_packet()` and put the number UP. So the one event the player is trying to prevent made the
   counter look better.
2. It wore `res://art/head2-4x.png`, the shared HUD's old default icon — the same picture the LIVES
   counter uses. A number counting creatures read as a number counting lives.
3. Nothing enforced the failure at all: a creature parking cost 5 points and 10 seconds, and that
   was the whole of it.

It now wears the creature's own head, taken from frame 0 of the `Enemy` animation in
`res://scenes/head_anim.tscn` (`main.gd::_creature_head_icon()`) so the icon and the sprite cannot
drift apart. Stopping a creature still pays (`delivered_one` → +10 score) but no longer
touches the counter.

**Points only, never seconds** (2026-12-08, the user: where only the clock ends a level, adding time with the score
makes good play stretch the level without end). A stopped creature paid +10 score AND +10 s, and one that parked cost
5 points AND 10 s; now +10 and -5 points, and the clock is the level's length (`main.gd` `score_for_deliver_one`
`[10, 0]`, `level.gd`). Air Tubes, the other game whose level only the clock ends, got the same change.

**A creature that parks during the TUTORIAL spends nothing.** The allowance is the real game's, and
spending it under the coach would end the session mid-caption.

`_creatures_stopped` counts what the player turned back in this level. It is not a quota — nothing
ends on it — but it is the first row on the level card, next to how much of the allowance the
creatures took.

## Tutorial

`parkem/scripts/tutorial.gd` (9 steps), entry `parkem/scripts/main.gd::start_tutorial()`.
See `docs/tutorials.md` for the step schema.

Three things a first-timer gets wrong, in order:

- **They play it as a delivery game.** Every sibling game is about getting something somewhere;
  here the goal is inverted and nothing on screen says so. The first caption says it outright.
- **They do not know the doors are the controls**, nor that a door is a four-second obstacle that
  reopens on its own.
- **They wait for something to happen.** Turning a creature aside is the win, and it is silent
  until the give-up timer fires.

Specific to this game:

- **Every clock in `agent.gd::_process` is the wall clock** — the 10-second give-up timer, the
  auto-start delay and the tile-to-tile interpolation. None of them stopped when the game paused,
  so a creature kept ticking through a caption and gave up and vanished while the player was still
  reading about it. That also took the parking-spot and hatch frames off the screen, because both
  are looked up FROM the creature: one bug, three symptoms. `_process` now pushes all three
  baselines forward by the paused duration. This helps the real game too — the help screen and
  popups had the same problem.
- **`tutorial_spot_pos()` requires `is_receiver`.** `add_agent_at()` stamps the creature's
  `transaction_id` on TWO targets: its parking spot, and — via `find_closest_target()` — the
  target nearest the spawn, which it marks the SENDER. Matching on the id alone returned whichever
  sat earlier in `targets`, so "that is the spot it is heading for" often pointed at where it had
  come FROM.
- **The framed hatch is one AHEAD of the creature.** Taking the first door on its path returned the
  cell the creature is standing on, so the creature covered the very thing being pointed at.
- **Almost every hatch starts open** (measured: 149 doors, ~140 open), and an open one is flat tube
  furniture rather than anything door-shaped. The captions therefore name what is inside the frame
  instead of assuming the player can see a "door".
- `_tutorial_setup()` cuts the level to **2 packets** — level 1 asks for ten creatures turned away,
  which is a long lesson.
- **`tutorial_hold_new_creatures()`** holds the dispatcher while the coach talks about the creature
  already on screen, and releases it for the final step.
- **`_tutorial_board` guards level completion, not `tutorial_mode`.** A creature is removed from a
  tween callback, so the win lands after the coach has finished and `tutorial_mode` has already
  gone false — checking that flag there is too late and the level-done popup gets through.
- **The last caption is reactive** (a `text` Callable, re-read each frame): the quiet win needs
  acknowledging the moment it happens, or the player does not learn what they just did.
- `BE.upsert_game_state` and `BE.send_event` are skipped in tutorial_mode.
- Events reported to the coach: `agent_dispatched`, `door_turned`, `creature_stopped`,
  `creature_parked` — all `game.tutorial_notify`, no-ops outside tutorial mode.
- Points for the coach, all in screen coordinates: `tutorial_creature_pos`, `tutorial_spot_pos`,
  `tutorial_next_door_pos`.

## The lawn

The ground is ONE continuous field of drawn grass over the whole board — `scripts/grass_field.gd`,
shared by the eleven grass games — not a tile. `level.gd`'s `_fit_ground_to_board()` is the whole
installation:

```gdscript
GrassField.fit(self, get_node_or_null("TextureRect") as CanvasItem, game, 16)
```

It hides the tiled `TextureRect` it replaces, attaches a `GrassField` control to the Level layer itself, as its first child so it
draws behind everything, sizes it to the board plus a four-tile margin (merged with the full canvas,
so a board smaller than the screen still has grass to the edges), and sows it. The seed is this
game's own — 16 — so no two games show the same field.

It is called twice: at the end of `_ready()`, so the lawn is already there before the first board is
built, and at the START of `create_board()`, for a level that changes the board's size. `fit()`
re-sows only when the rect actually changed, because the field is a `MultiMeshInstance2D` of tens to
hundreds of thousands of blades and building it is not something to redo between rounds.

Every empty cell used to carry its own 40x40 `grass.png`; `empty_space.gd`'s `_ready()` now hides it.
That per-cell sprite was the real reason the board looked tiled — the background alone was never
it — and the per-cell random rotation some of these games applied made it worse, because the tile
wraps seamlessly and turning a cell breaks the wrap.

`probe_lawn.gd` checks all eleven: the field exists, is the first child of its layer, is sown before
any board is built, covers the board and the canvas, retires the tiled ground only once it has
something in it, and that no cell shows its own grass again.

## What this game measures

Session records are the v6 named-dictionary format (see `scripts/generic_game_util.gd`
and `scripts/session_stats.gd`). Metrics reset centrally in `reset(from_scratch)`.

Creatures stopped against creatures parked, plus door actions.

**Its counts are now metrics.** `creatures_stopped` is registered in `StatsOverview.METRICS`, higher being better. Before that this game recorded its counts and had no Summary rows.

A raw count is only comparable against the same task, which is exactly what a baseline is built from — the same reasoning that already let Crack the Safe's `cycles_opened` work.


## The chooser tile

`art/game_screen_200.png` is **drawn** (`devtools/make_thumbs.py`), not grabbed: the creature, the
receiver it wants, and the door shut between them, with a faint ghost of the route it meant to take
and a solid one showing where it has to go instead.

**Laid on the diagonal**, which buys about 1.4× the length a horizontal layout gets, and both ends
are *rotated* onto it rather than merely placed along it. The creature runs top-left to
bottom-right — +45° on a screen whose y grows downward — so the door lies at **−45°**, perpendicular
to the route, because a door parallel to it would block nothing.

**The door sits well down the diagonal, close to the receiver.** Centred, it cut the tile in half
and the turn had to be drawn underneath it — and a yellow line under a green bar is a yellow line
nobody sees at 200 px. Pushed towards the receiver, the whole upper-left is free for the turn.

**The turn is one swept curve, not line segments.** Segments meet at visible corners however many
are used; a disc swept along a bezier has no joints at all. The arrowhead is the single polygon
left, aimed along the curve's own tangent so it continues the stroke rather than sitting across
it.

**Everything in it is the game's own.** The creature is the monster head the board draws (`_monster_head`, a copy of `scripts/monster_art.gd`); the receiver is the game's beacon pad (`_pad`); the door is the
pale green of `parkem/art/door_diag.png` (`114,179,120`); the floor is the dungeon slabs, one per cell. The ghost route is drawn *under* the door,
so the block reads as an interruption rather than being implied.

Four tiles were made for this game and the first three are worth knowing about:

1. A **screenshot of the whole lot** — a dark grid with a dozen specks on it, unreadable at the size
   it is actually shown.
2. A monster and a **no-parking sign** on opposite corners. Legible, but two unrelated objects
   sharing a tile rather than one event, and a road sign is not something this world contains. It
   also died with the name.
3. The junction drawn properly: roads, kerbs, a door, a route and a creature. At 200 px it came out
   as a grey T with a thin yellow line, because four things sharing a frame leave each a quarter of
   it.
4. The same three objects with a **red-and-white road barrier** for the door and a **blob monster
   invented in `make_thumbs.py`** for the creature. Neither exists in this game: the barrier is a
   sign borrowed from outside it, and the board's creature is the `Enemy` head from
   `art/enemy_head_sway.png` that `agent.gd` plays and tints.

`devtools/install_thumbs.py` copies it in; the published thumbnail under `docs/src/thumbs/` is
derived from it by the games-doc build and must not be written by hand.

**Corners join** (`_draw_curb` / `_draw_kerb` / `_draw_walls` in `pipe.gd`): on a bend the two strips are mitered on the 45-degree diagonal, and at an inside corner (two open sides, but no floor across the corner) the tile draws the small corner piece joining its neighbors' strips, lit edge and shadow carried round; `set_rot` records the diagonal neighbors (`_diag`). Plain full-length strips, the first version, overlapped on bends and left a square hole at every inside corner.

## Look (2026-10)

- **The creatures are drawn** (`scripts/monster_art.gd`): a menacing bug head (crown, swept horns,
  glowing amber slit eyes, fangs that snap, three pairs of legs stepping with the distance traveled)
  and armored body segments (side spines, bands, four jointed legs). Paths are rounded through
  corners (`scripts/path_smoother.gd`) and turns eased (`scripts/head_anim.gd`).
- **A creature emerges whole** (agent.gd `_seed_trail`): at spawn the trail is laid straight back into
  the dispatcher, so every part has its place and heading from the first frame; a part still inside
  waits hidden at the dispatcher's center and shows as it comes out.
- **The sender waits and fades**: it stays until the creature's LAST part is clear of it
  (`agent.is_clear_of_dock()`, level `_reset_sender_when_clear`), then fades out over 0.9 s
  (`target.flash_and_reset`, staying transparent two frames after the reset so the drawn dock never
  flashes); a new sender fades in over 0.4 s.
- **A part behind the dispatcher waits at its center -- only until the whole creature has come out**
  (`_out_of_dock`, `_place_bodies`, 2026-11-12). "Behind" is measured across the dispatcher's whole
  edge line, so a creature going INTO a receiver on the same edge (arrivals drive in now) had every
  part counted as back in the dispatcher: snapped to its center, the joining line stretched from the
  tail across the board to where it started. `is_clear_of_dock()` stays true once it has been.
- **Turning at a blocked junction** (level `tick`): an open junction (door_type 0) with the way ahead
  blocked turns into a free side like a plain road does; and a creature never enters its own SENDER
  (`can_go_to` and `calc_cost_to_move_to` accept a dock only as its own receiver) -- it used to go back
  and forth between the sender and a brick in front of it.
- **Themes** (2026-11-12): "Theme" in the main menu (a list) -- **Dungeon**, **Courtyard**, and
  **Random**, the default, a pick for every board (`ParkemLevelConfig.THEMES`; `ParkemG.theme` the choice,
  saved as the third settings value; `ParkemG.look` the current board's, settled in `create_board`). The
  look is the floor's style below, and what it lies in: the courtyard in the lawn with its garden things
  and the litter; the dungeon in DARKNESS (`dungeon_wall.gdshader`: near-black rough rock, only a
  faint low-contrast grain, no joints or pattern) over the lawn's area, the lawn and the litter hidden
  (level `_fit_ground_to_board`). A first version, dressed stone in courses, was a second set of tiles of
  another shape in nearly the floor's color: a mismatch and a distraction. Phone contrast (path cells
  against the cells round them, median, WCAG): dungeon 2.2, courtyard 3.3.
- **Floor**: `flagstone.gdshader` `floor_style` (pipe.gd, from `ParkemG.look`; it was a constant) -- 2 is a
  DUNGEON: ONE dark blue-gray slab per board cell (so the grid the creatures turn on is visible),
  slightly irregular edges, deep joints, hairline cracks, warm torchlight pools. 0 is the old mossy
  courtyard; a forest floor (1) was rejected and removed. A few leaves, weed tufts and edge shrubs/ferns
  (`parkem/scripts/litter.gd`) and the lawn scatter round the board.
- **Shut door** is the shared drawn gate (`scripts/door_art.gd`, set up in door.gd); open stays the
  stud. **Bricks** are `BlockArt` (since 2026-12-24 a brick PIER seen from above: a ring of bricks on edge round a raised capstone, its south face below, its shadow on the floor; it was a wall's face lying flat), the type picked per cell. **Board** 17x17 on desktop
  (`buttons_height = 0`, `init_sizes_odd()`). The HUD counter wears `art/monster_head_icon.png`
  (`make_thumbs.py monster_icon`).

## The main menu's poster

**Options on show (2026-11-19):** the menu shows this game's extra options beside the level row, with no settings cog (`main_menu.show_all_options(false)` in `main.gd`); the scene STAYS where it was -- only the tunnel's floor lies under the rows.

`scripts/menu_world.gd` (`main.gd` `menu_backdrop()`, extending the shared `scripts/menu_poster.gd`;
the shared `main_menu.gd` keeps only a slim panel at the foot): A DUNGEON CORRIDOR in 3-D at a walker's eye height (`_proj`): flagstones and block walls on MORTAR BEDS with grit (open gaps once showed what lay behind them), a barrel vault of stones, torches in 3-D holders (a riveted plate, an arm, an iron cup, the wooden torch; flames of wavering tongues), all lit per corner by the torches and the gold. Near us on the right a shallow ALCOVE with an open chest and a heap of gold, seen only THROUGH ITS DOORWAY (clipped to it: a deep room behind a wall could not be seen into from the corridor); its door hangs at the doorway's far side on iron hinges and lies back along the wall beyond while a creature is far off. Each creature (MonsterArt's armored bug, a 3-D model with stepping legs) comes down the corridor toward the gold; the door swings FORWARD through the corridor and shuts the alcove before the creature is within its sweep; the creature stops, turns (by angle) to face it, turns away and crosses into the arched SIDE PASSAGE on the left -- whose inside (floor, wall courses, a torch) is seen through the arch and into which it fades before the wall beyond would hide it -- and only then does the door fold back. Creatures and torches beyond the door's plane are drawn under it (`_door_plane`). Only the FAR jambs are drawn: the near ones face away. (A diorama from above was tried and was "a poor man's replacement".)
Made up, never the board: the menu also opens mid-game.

The corridor is a still layer, baked (`menu_still_0_<m|d>.webp`, 2026-11-17): first frame 74 -> 13 ms.

## Audio (2026-11-19)

its menu was SILENT -- the loop is registered as "motor", which `globals.gd` now names in `menu_ambient_names`; the MENU has its own loop (`art/sounds/parkem_menu_ambient.ogg`, `devtools/make_ambient_sounds.py` `parkem_menu`): the game's music with the poster's world in front -- growls far off, drips, a chain; the GAME loop carries its world too, gentler (`GAME_WORLDS`): drips, a chain far off.

## Menu poster frame rate (2026-11-19)

To hold 60 fps on a mid-range phone (see CLAUDE.md, "Menu frame rate"): `_proj` reads the camera from plain fields (`_set_cam`); the gold glow out of the doorway is one ColorRect under the live layer whose shader (`GOLD_GLOW`) computes the 16 discs' stack, 1 - (1 - a)^n, with `a` following the door.
The chest and the heap of gold are drawn once (`_gold_heap`, over the doorway's glow, under the live layer): the torchlight is steady, so they never change.
Each torch's glow is ONE ready picture (`_flame_glow()`: a 128 px ImageTexture of the old 14-disc stack, made once) drawn at the flame's flicker alpha; it was 14 translucent discs per torch per frame. The faint outer rings come out a little smoother, nothing else changes.
The live layer's remaining work was mostly LIGHT (2026-11-20): `_light` runs for every corner of every live shape, so the torches' places are worked out once (`_tps`) and each falloff is taken from the squared distance (the same sums). The live layer `_life` is now a STACK OF SMALL LAYERS put in depth order each frame by `_arrange_life` (`move_child`), by the same rules the one layer drew by: the creatures beyond the door's plane, the torches beyond it, the door, then creatures and torches far to near, and last `_rest_node` (the far torch in the side passage, the dust, the dark edges). Each torch HOLDER is its own layer drawn once per camera (`_fix_nodes`, its shapes from `_build_fixture`) -- the engine keeps its shapes, so no script runs for it per frame -- under its live FLAME (`_flame_nodes`); each creature has a layer (`_cr_nodes`, four, its state in the `st` meta); the DOOR's layer is redrawn only when its swing or the camera changes (`_door_node`, still most of the time). The creatures' body parts use the analytic outline (as Ants'). Frozen frames match; the script's drawing per frame went from 1.94 to 0.78 ms on a desktop.

## Animations bound to their node (2026-12-06)

Every animation this game starts through `MainGlobals.make_tween()` is bound to the node it animates
(`.bind_node(self)`; the parts' fade and burst to the creature they belong to). The tweens run on the scene root, and their closing code touches the animal -- in
Wolves an animal freed in the middle of one crashed the whole app (signal 11). Bound, a tween stops with its node.
Nothing visible changed; the game was played after the change by the level bots with no errors.

## The still ground is one picture (2026-12-06)

The user: "all games need to be fast on phones, too, and certainly on intels". The lawn (or the dungeon's walls) and every floor tile with its kerb (`_bake_ground`; `pipe.gd` `still_parts()`) never changes while a board is played but was drawn every frame (~2,000 draws a frame of GPU time on a laptop's Intel graphics). `scripts/still_ground.gd` draws it once per board and shows the picture; everything else stays live above it. Slow frames (over 25 ms) on that GPU: 7.6% -> 0.2%. The flagstone shader places its pattern by `MODEL_MATRIX`, which this renderer's batching changes: a few edge tiles show different (equally good) cracks in the picture than live -- and the picture keeps them steady.

**One record for every level (2026-12-24).** The level's record is saved the moment it ends (`game.emit_sig_level_is_done`
right after the verdict), won or lost. A play that ends because its allowance or its clock ran out is marked NOT PASSED like any other
(`on_game_is_done` -> `note_level_result`); it used to say neither. Leaving to the menu after the end no longer saves
that level a second time (`_did_per_level_save` is set in `on_game_is_done` too).

## Sculpted (2026-12-24)

The creatures (head and segments), the player's docks, the doors and the brick piers are lit pictures now, shared by all the route
games (`devtools/make_actors.py`, `make_docks.py`, `make_doors.py`, `make_bricks.py`, drawn by `scripts/relief.gd`), in the shapes and
places described above.
