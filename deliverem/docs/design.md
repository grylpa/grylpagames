# Dispatch (folder `deliverem`) — design

"Remember the delivery order." A delivery truck drives itself around a pipe maze; the player never
steers it. What the player controls is the **doors** — tapping one rotates it, and a truck passing
through a rotated door is deflected ninety degrees. The whole yard is visible the whole time.

`delemfp` (Headlights) is the same idea played through a zoomed camera locked on the truck; this
is the full-board version.

Display name **Dispatch** since 2026-09-28; it was "Deliverem", which the folder, the autoloads
(`DeliveremG`, `DeliveremLevelConfig`), the save files and the backend keys (`"Deliverem"` in `BE`
calls) still carry -- renaming those would orphan players' saved scores. The two games share a skeleton but not a single file — each has its own copy.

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

**The board's dispatch runs from `_process`, not the `GameTick` timer.** `tick()` gates itself on
`major_tick_time_ms * time_scale`, so calling it every frame changes no cadence. On the 0.05 s
timer it did change one: a fire landing just short of the deadline (599.6 ms into a 600 ms leg)
failed the gate, and the next chance was a whole 50 ms later, so the agent finished its tile and
stood still for three frames at 60 fps before being handed the next one. That was the intermittent
jump on a straight run. Measured in delemfp: 12-13 frozen frames per 228 in bursts of 3, down to 5
in bursts of 1.

**Steps are chained (2026-12-06).** The level's clock counts the next step from when the last was DUE (`last_major_tick_ms += step`), not from the frame that noticed it, and a truck's `set_target_pos` starts a step that follows on from the last at that one's end point and end time; a step's last frame lands exactly on the tile. `main.process_priority = 100` runs the level after the trucks' own updates. Held frames (BOT_HELD, idle level 1): 2.6% -> 0%.

**`SkeletonBK`** is a second, thicker, black `Line2D` behind `Skeleton` giving the train an outline.
It carries `res://scripts/line_backing.gd` and mirrors `Skeleton`'s points and `z_index` every
frame, so **no game code touches it**. It is the earlier sibling, which is what puts it behind at
equal `z_index`. Do not add, move or remove its points by hand: that duplicates every skeleton call
and drifts out of sync the moment one is missed.

**The truck starts coiled inside its depot** (`seed_in_dock`, 2026-11-12, after Detour): at spawn the
trail is laid straight back through the depot, so every cart and the van has its place and heading from the
first move and slides out in turn; a part still behind the depot's center waits there, hidden
(`_hide_in_dock`). Before, a part only appeared once the head had driven far enough to lay a trail for
it -- a gap, then the part popping in with its link. The trimming of the trail keeps the seeded stretch
while any part still needs it. The waiting stops for good once the whole truck has come out
(`_out_of_dock`): "behind" is measured across the depot's whole edge line, and in Detour a creature
going into a dock on that same edge was counted as back inside, its link stretched across the board.

**Every part turns, none flips** (2026-11-12): when the truck turns back, each cart turns round at
`ART_TURN_RATE` like the head. `set_rots` set every cart straight to its angle and then called `_pose_art`, whose turn at `ART_TURN_RATE` then had nothing left to turn -- so only the engine and the van (separate drawings) turned and every cart between flipped round in one frame. Measured on a turn-back: no cart turns more than about 12 degrees in a frame.

## Themes: day, night, rain (2026-11-12)

"Theme" in the main menu (a list): **Day** (the roads as they were), **Night**, **Rain**, and **Random**,
the default, which picks one for every board. `DeliveremLevelConfig.THEMES` is the list; `DeliveremG.theme` the choice
(saved as the fourth settings value -- an older save has none and gets Random), `DeliveremG.look` the
current board's, settled at the start of `create_board()` (`DeliveremG.settle_look`).
- **Night** and **Rain** are looks of the painted ground (`scripts/road_ground.gd`, `docs/pictures.md`): a dark, cool ground with STREETLIGHTS on
  cells beside the roads (`_place_streetlights` picks the places, at least 4.5 cells apart; the ground's shader lights the road round each),
  or an overcast one with a wet road and puddles. `RainFX` (level.gd) is the live part of the rain: slanted streaks over whatever part of the
  board is on screen, and ripple rings on the roads.
The same code is in Valet, Dispatch and Headlights, each its own copy.

**Phone contrast**: the roads must stay easy to tell from the ground round them in a phone's glare. The night is therefore put in the GROUND, while the
roads stay nearly as bright as by day. Measured on 2026-11-12, on the look before this one, as 1.2-1.3 by day and 1.6-1.7 at night and in the
rain (a WCAG ratio); the painted ground has not been measured.

## Files

```
deliverem/
├── scripts/
│   ├── globals.gd        DeliveremG autoload: speed, num_packets, num_agents, starting_level
│   ├── level_config.gd   DeliveremLevelConfig: 9 levels (rounds only; difficulty is computed)
│   ├── main.gd           orchestrator, HUD wiring, scoring
│   ├── level.gd          board generation, dispatch, driving, doors, delivery
│   ├── agent.gd          the truck: head, body segments (one per packet), tail
│   ├── door.gd           one junction door: 3 rotations, emits door_pressed on click
│   ├── pipe.gd           one road tile (picks its sprite rotation from its neighbors)
│   ├── empty_space.gd    one non-road tile (draws walls against adjacent roads)
│   └── target.gd         a numbered loading dock
└── scenes/  main, level, agent, player, pipe, empty_space, target, door, game_over
```

## The board

`create_board()` builds a fresh maze each level:

- `ntargets` (7) numbered docks are placed **on the board edges**, never in a corner and never
  adjacent to another dock.
- Each dock gets a **lobby**: the road tile just inside it. Docks are not enterable — `can_go_to()`
  rejects `istarget` — so the truck delivers by passing *alongside* one.
- A loop-erased random walk from the depot to each lobby carves the road tiles, constrained to
  `q.x % 2 == 0 or q.y % 2 == 0`, which is what makes it read as a street grid.
- **Doors** are placed at junctions and are the player's only control.

## Doors — the whole game

A door has three rotations (`DoorTypes`): `open`, `backslash`, `slash`. `on_clicked_door()` cycles
it 0 → 1 → 2 → 0 and plays a sound. In `tick()`, a truck entering a tile with a rotated door has
its heading turned ninety degrees — which way depends on the rotation and on the heading it
arrived with. With no door (or an open one) the truck carries straight on, turning only at a dead
end, and reversing if it is boxed in.

So the player never issues a direction. They pre-set the maze so the truck's own momentum carries
it where they want, and they may keep changing doors while it drives.

**A door turns whenever it is tapped** (2026-11-12, as in Valet). It used to refuse while anything was
in or entering its cell (`scripts/door_guard.gd`), and a steady stream could keep the one door that
mattered locked, leaving a round unsolvable. Now a truck COMMITS to the door as it enters the cell -- its
`door_at` / `door_type` metas, set in `tick()` -- and leaves by that same setting, so a door turned under
it no longer re-routes it mid-cell; only those that enter afterwards take the new way. Only the head
reads a door (the body follows its trail).

## A round

1. `_on_agent_dispatch_timer_timeout()` dispatches a truck at the depot once `start_dispatch` is set.
2. `add_agent_at()` gives it `num_packets + num_more_packets` body segments, each labelled with a
   dock number, and announces them: **"Deliver to 3,1,5"**.
3. `tick()` moves each truck one tile per major tick, applying any door it meets.
4. Passing a dock delivers a packet **only if that dock is first in the list** —
   `remove_body_if_first()`. Wrong-order passes do nothing at all, silently.
   **The delivered cart goes INTO the dock** (2026-11-12). The moment the delivery counts -- the ENGINE
   alongside the dock -- the cart is LIFTED off the train -- drawn over everything (`CART_Z`), growing to `CART_LIFT` -- and
curves in over `CART_FLY_S` (0.7 s), set down in the dock as a ring in the truck's color pulses out
(`_DeliveryRing`); it was drawn under the engine and the docks and hardly showed. Its path: on along the
   road toward the lobby, over the engine now, and round into the dock's center,
   fading and shrinking, while the truck drives on or stands. The cart leaves the TRAIN the moment it is lifted (`_detach_body`): the links join up at once and the
carts behind and the van close up into its place along the track over `GAP_CLOSE_S` (`_gap_left`, by the
wall clock, posed every frame until closed), whether the truck drives on or stands. (It used to stay in
the train until it landed, leaving an empty place with the link drawn across it, and the gap closed only
while the truck moved.) Before:
   it puffed up and shrank on the road and the carts behind jumped a whole place in one frame; sent
   straight at the dock it cut diagonally across from a cell short; held aboard until it was itself level
   with the dock it waited on the truck -- one turning back, or a steered one that stopped at the receiver
   -- and then seemed to jump in long after, or never.
5. When every truck is empty, `all_agents_done()` ends the level.

## Order is the lesson

The list is a queue, not a set. A player who routes to the nearest number on the list and sees
nothing happen has met the game's only real rule the hard way.

## Clue

`display_reminder()` shows what each truck still carries, in order, color-coded per truck. It
costs 2 points and 10 seconds via `_on_level_show_reminder`.

## Scoring

`game.delivered_one()` per delivered packet. Score row is
`[didwin, wasaborted, level, mean_time_to_answer_ms]`.

## Difficulty

Every per-level number lives in `deliverem/scripts/level_config.gd`
(`DeliveremLevelConfig.LEVELS`), read by `increase_difficulty()` through `get_level()`:
`board_size`, `num_more_packets`, `num_more_agents` and `rounds`. Later levels run several trucks at
once, each with its own list.

**Never more than 7 stops to remember in all** (2026-12-11, the user: "8 is already above STM capabilities"). Every truck
of a round is on the road at once, so the player holds all their orders in mind together: levels 8 and 9 asked for
3 x 3 = 9 and 4 x 4 = 16. `MAX_LOAD` (7) caps it -- `add_agent_at` gives each truck at most `MAX_LOAD / trucks` stops --
and the table now stays under it: 1-5 stops on one truck at levels 1-5, then 2 trucks x 1 and 2 x 2 (6, 7), 2 x 3 (8),
3 x 2 on a 19 board (9).

It used to be an `if level == n:` ladder in `level.gd`, and the ladder carried a bug that only an
explicit table makes obvious: it set `num_more_agents` at levels 1, 6, 7, 8 and 9 and left it alone
at 2-5, so the value CARRIED whatever it happened to be — which depended on what the player had
played before, not on the level. Every level now states its own.

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`board_size` +1 a step (to 25); longer orders would pass `MAX_LOAD` (it grew `num_more_packets` until 2026-12-11). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
there says "This is the top level: the next one is a step harder." Level 5 is now one packet more than level 4 (the two were identical until 2026-12-05).

## Rounds and levels

**A round is one board. A level is `rounds_per_level` of them** (`rounds` in `DeliveremLevelConfig`, 5 for every
level so far). Winning a board steps `round_in_level`; only when it reaches `rounds_per_level` does
`increase_difficulty()` bump the level and the level card appear. In between, the smaller
"Round N of Level M completed" panel shows and the next board is dealt at the SAME level.

Before this, **every won board advanced the level.** The `rounds` column in the config was dead text
— nothing read it — and the board changed under the player every single time they finished one, so
no level was ever played twice and none of them could settle into a rhythm.

Losing is unchanged: it ends the session (`game_over.emit(false)`), so every completed round is a
won one and there is nothing here for an accuracy gate to measure.

`_on_game_popup_closed()` is what continues after the between-rounds panel. It is bound to the
GLOBAL `MainGlobals.sig_game_popup_closed` — the instructions card reaches it too — so it acts only
when `game.level_is_done`, i.e. when a round is actually waiting on it.

**The tutorial is exempt**: its session is one lesson, not round 1 of 5. When it has nothing left to deliver it just stops
(2026-12-24): no level card and no "Round 1 of Level 1" panel lands on its closing caption.

## Pause

The truck's motion is a manual interpolation in `agent._process` between board tiles, against the
**wall clock**, not a Tween — so it does not stop just because the game is paused. `_process`
therefore shifts `time_set_target_pos` forward by the paused duration: the truck holds still
mid-tile while a caption, the help screen or a popup is up, and resumes without jumping.

## Tutorial

`deliverem/scripts/tutorial.gd` (11 steps), entry `deliverem/scripts/main.gd::start_tutorial()`.
See `docs/tutorials.md` for the step schema.

The lesson is entirely about the doors, so the tutorial spends its middle on one door and one turn:
a first-timer's instinct is to steer, and nothing on screen says the doors are the controls. A
player who never taps one watches the truck loop the yard until the clock runs out.

Specific to this game:

- **The truck has to be dispatched by hand.** `_on_agent_dispatch_timer_timeout()` refuses to fire
  while `game.paused()`, and a coached tutorial is paused for every caption — so left to the timer
  the truck would not appear until the first step that hands control back. `new_game()` calls
  `tutorial_dispatch_now()` instead.
- `_tutorial_setup()` cuts the yard to four docks (`ntargets = 4`), and `start_tutorial()` stashes
  and drops `DeliveremG.num_packets` to 2 — one delivery taught, one to finish.
- **`tutorial_next_dock_id()` skips `_pending_remove_ids`.** `body_ids` does not shrink until
  `final_remove_body` runs from a tween callback ~0.5s after a delivery, so reading it raw in that
  window names the dock the player has just served.
- **The trucks are held for the door lesson** (`tutorial_hold_trucks`, checked at the top of
  `tick()`). That step is an ACTION step, so the game is unpaused and the truck drives on while
  the player hunts for the door being pointed at — and since the target door is derived from the
  truck's heading, every tile it moved re-picked a door and the frame hopped around the yard. One
  cause, both symptoms. `tutorial_lock_next_door()` additionally pins the target; with the hold in
  place that is redundant (removing it still passes), and it is kept only as insurance for a
  future step that points at a door while the truck is moving.
- **`on_clicked_door()` ignores clicks while the game is paused.** A door is an `Area2D` and its
  input is not pause-gated, so a click otherwise lands during a caption, the help screen or a
  popup — and during a tutorial it would satisfy the very step still explaining what doors are.
  This helps the real game too.
- **One dock is framed, not all of them.** `tutorial_all_docks_rect()` spans practically the whole
  yard, which tells the player nothing and leaves the caption nowhere to sit clear of it;
  `tutorial_a_dock_id()` picks a single concrete example.
- `all_agents_done()` cannot end the level in tutorial_mode, and `BE.upsert_game_state` is skipped.
- The dispatch line normally auto-hides after a few seconds; in tutorial_mode main passes
  `autohide = false` so it stays while the coach reads it out.
- **The order line is registered in `runner.never_dim`.** The HUD is a CanvasLayer at 1 and the
  tutorial overlay dims from 120, so the dispatcher's line spent the whole tutorial unreadable
  except on the single step whose spotlight happened to fall on it — and part of learning the game
  is learning WHERE the order appears.
- **The order line carries the truck's own color.** `add_agent_at()` announces it AFTER
  `add_child(agent)`, because `agent.color` is assigned in the agent's `_ready()`; announcing any
  earlier sends a null color and the line falls back to the theme's fixed yellow. With several
  trucks out at once a fixed color does not say which truck an order belongs to — the clue list
  has always been color-coded this way.
- Events reported to the coach: `agent_dispatched`, `door_turned`, `packet_delivered`,
  `reminder_shown` — all `game.tutorial_notify`, no-ops outside tutorial mode.
- Points for the coach, all in screen coordinates: `tutorial_agent_pos`, `tutorial_next_door_pos`,
  `tutorial_next_dock_pos`, `tutorial_dock_pos`, `tutorial_dispatch_label`.

## The lawn

The ground is ONE continuous field of drawn grass over the whole board — `scripts/grass_field.gd`,
shared by the eleven grass games — not a tile. `level.gd`'s `_fit_ground_to_board()` is the whole
installation:

```gdscript
GrassField.fit(self, get_node_or_null("TextureRect") as CanvasItem, game, 12)
```

It hides the tiled `TextureRect` it replaces, attaches a `GrassField` control to the Level layer itself, as its first child so it
draws behind everything, sizes it to the board plus a four-tile margin (merged with the full canvas,
so a board smaller than the screen still has grass to the edges), and sows it. The seed is this
game's own — 12 — so no two games show the same field.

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

Response times are handed to the shared session record as a whole distribution, not just a mean: `game.record_times()` in `main.gd::get_game_score()` stores spread, median, within-session slope and lapse count beside the mean. The spread is the point — it moves before the mean does.

**Answer times are per level** (2026-12-03): `times_to_answer` was a rolling window of the last 20 that was
never cleared, so a level's saved times were partly earlier levels' and even earlier plays'. `main.gd`
clears it when each level's record is saved and when a new play starts, and the cap is gone.

**Order errors (2026-12-03).** A truck beside a stop it carries a packet for, but not the one due next, is an order error: nothing comes off (the game's one rule) and `_note_stop_visit` counts `order_errors` once per truck and stop, with a trial `{kind, due, at, place}` (`place`: how far down the truck's list that stop was). `deliveries` counts packets delivered and `door_actions` door turns; the record derives `order_errors_per_delivery` (the Progress tab's own reading) and `doors_per_delivery`.

## The chooser tile

`art/game_screen_200.png` (200 x 200) is a ray-marched picture (`devtools/scenes/tiles/deliverem_c.glsl`, `devtools/make_tiles.py`; the user chose it 2026-12-26): a red delivery SCOOTER with three parcels
piled high behind its seat. Turned down: the drawn yard with dotted docks, a truck, a junction, a shop, a winged parcel, a clipboard, a front door.

## Sounds

The ambient, still `motor` in code, is a DAY-STREET groove -- electric piano, a round bass, light drums -- with a car going by and a horn far off now and then (it was the van idling: one held tone) (`deliverem_ambient.ogg`, `devtools/make_ambient_sounds.py`, -6 dB, mastered by its audible band). It replaced the stock `engine-pulling-something.mp3` (deleted on 2026-10-30). The delayed start after a dispatch no longer restarts a loop that is already playing (`play_sound("motor", false)`).

Made for this game by `devtools/make_action_sounds.py` (synthesized, seeded; names in code kept): `dispatch` a new delivery (a soft two-tone bell), `delivery` one delivered (a thud and a ding), `door` a junction turned (a short clack). The engine recording stays. They replaced a heavy bell, an arcade coin and a door creak.

## Look (2026-10)

- **The vehicle is sculpted** (`scripts/cargo_train_art.gd`, 2026-12-24, `devtools/make_trucks.py` -> `art/actors/trucks.png`; it was
  shapes): an engine at the head (body in the vehicle's color, a cab, windshield, lamps), a flatbed cart per packet with a parcel,
  crate, drums or sack on it, and a van at the tail, one lit picture a part. NO white or cream anywhere, so a small train still
  reads as its color. A deep, dark color is lifted a little (`paint`: only where its strongest channel is under 0.5, in effect the deep
  green, which all but sank into the dark road; a red or a purple is dark in number only). The
  drawbar is the train's color (`link_color`) over a dark backing. The head and tail sprites still
  exist (they move and turn) and are hidden by the art that follows them.
- **Smooth turns** (agent.gd `_pose_art`): every part is posed on a short average of the trail and
  points along its chord, so a corner is taken on an arc; a reversal swings at most `ART_TURN_RATE`.
  Drawing only -- `position`, the Tail node and `body_ids` are untouched.
- **The ground is one picture** (2026-12-25, `scripts/road_ground.gd`, `docs/pictures.md`): a town (TOWN): asphalt with granite curbs, paved sidewalks, garden lawns. A road cell draws nothing of its
  own now (`pipe.gd`).
- **Docks** (`scripts/dock_art.gd`): little SHOPS, each with its giant goods on the roof and its number on a big sign, and a post office for the depot. Three arrows of lit glass before a live one run the way things flow; an idle one's stand
  still and dim.
- **Doors** (`scripts/door_art.gd`): a red and white road barrier with a lamp at each end; open, only what it hangs on is left.
- **Board size**: `init_sizes_odd()` and `buttons_height = 0` (see CLAUDE.md, the drawn art layer).

## The main menu's poster

**Options on show (2026-11-19):** the menu shows this game's extra options beside the level row, with no settings cog (`main_menu.show_all_options(true)` in `main.gd`); the scene MOVES up to clear them -- the road the trucks run on was under the level row on a desktop.

`scripts/menu_world.gd`, on the shared `scripts/scene_poster.gd` (`docs/pictures.md`: how such a poster works).

A VALLEY TOWN AT DUSK (2026-12-25; a brick warehouse front by day before, plain beside Mind Palace's palace: "surely you can do similar
improvements for other posters ... dispatch comes to mind", the user). A road winds up the valley to the pass, lamps along it, windows
lit; by it three depots, 1, 2 and 3, each in its color. The game's delivery truck drives up it, three carts behind, a parcel in a depot's
color on each: at depot 1 the last cart peels off, up the driveway and in, and the depot's lamps come up bright; then 2, then 3; the truck
goes on over the pass into the sunset and the next one comes. THE WORLD IS A RAY-MARCHED PICTURE with its lamps apart
(devtools/scenes/deliverem.glsl; scripts/scene_poster.gd); the trucks and carts are real 3-D bodies (scripts/scene_body.gd), gone behind
trees and houses as they pass. TWO TRAINS, half a round apart: with one, the road lay empty from the pass until it came up from below
again ("there's a pause after the car goes to the top", the user). Made up, never the board.

## Audio (2026-11-19)

its menu was SILENT -- the loop is registered as "motor", which `globals.gd` now names in `menu_ambient_names`; the MENU has its own loop (`art/sounds/deliverem_menu_ambient.ogg`, `devtools/make_ambient_sounds.py` `deliverem_menu`): the game's music with the poster's world in front -- a forklift reversing, a roller door, pallets, a truck; the GAME loop carries its world too, gentler (`GAME_WORLDS`): a forklift far off, pallets far off (no doors).

## Animations bound to their node (2026-12-06)

Every animation this game starts through `MainGlobals.make_tween()` is bound to the node it animates
(`.bind_node(self)`; a cart flying into its dock to its truck). The tweens run on the scene root, and their closing code touches the animal -- in
Wolves an animal freed in the middle of one crashed the whole app (signal 11). Bound, a tween stops with its node.
Nothing visible changed; the game was played after the change by the level bots with no errors.

## The still ground is one picture (2026-12-06)

The user: "all games need to be fast on phones, too, and certainly on intels". The lawn and what lies on it (`_bake_ground`, at the end of `create_board`) never changes while a board is played but was drawn every frame (8.3 of ~18 ms of GPU time on a laptop's Intel graphics). `scripts/still_ground.gd` draws it once per board and shows the picture; everything else stays live above it. Slow frames (over 25 ms) on that GPU: 29% -> 0.5%.

**One record for every level (2026-12-24).** The level's record is saved the moment it ends (`game.emit_sig_level_is_done`
right after the verdict), won or lost. A play that ends because its allowance or its clock ran out is marked NOT PASSED like any other
(`on_game_is_done` -> `note_level_result`); it used to say neither. Leaving to the menu after the end no longer saves
that level a second time (`_did_per_level_save` is set in `on_game_is_done` too).

**The time of a truck (2026-12-24)** runs from its setting off, in game time (a pause does not count), and every one is kept. Times
over 60 s used to be thrown away, so the slower a player was the more of their times were missing, and the FASTER they looked
(Dispatch: a weak bot player 39 s, a sharp one 52 s). Each truck carries its own start (`out_ms`): with several out, all were timed from the last to leave.

**A play lost to the clock (2026-12-24)** is saved the moment it ends, once, as not passed. It was not saved until the player went back to
the menu, and then as a level they had left.

## The still ground (2026-12-06)

The painted ground goes into the board's one still picture (`level._bake_ground`, `scripts/still_ground.gd`); doors, docks and everything that moves
stay live over it.

## A truck whose round is done (2026-12-26)

It stands where it gave its last cart and, once that cart is in its dock, fades off the road (`agent.leave()`) while the other trucks go on; `tick()` no longer moves it.
Until then the board went on walking it, and the empty truck -- told to stand (`can_move`) -- hopped after it a cell at a time to the end of the round, on
levels 6-9 (the only ones with more than one truck). Found with `devtools/probe_watch.gd`.
A new truck is posed inside its depot at once (`seed_in_dock`) and comes in 0.18 s; for its first frame the whole of it lay in a heap there, facing the wrong way.
