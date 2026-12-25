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
- **Night**: the lawn tinted `NIGHT_LAWN`, the asphalt darker and cooler with dimmer markings
  (asphalt.gdshader `weather` 1), the curbs dim (pipe.gd), and STREETLIGHTS (`StreetLamp`) on lawn cells
  beside the roads, 4.5 cells apart, each a smooth additive pool of warm light (one radial gradient --
  stacked circles show as rings -- and no shadow: it is the light).
- **Rain**: the lawn overcast (`RAIN_LAWN`), the asphalt wet (`weather` 2: darker, a sheen in long soft
  streaks, puddles catching the sky at their rims), and `RainFX`: slanted streaks falling over whatever
  part of the board is on screen, and ripple rings spreading now and then on a road.
The same code is in Valet, Dispatch and Headlights, each its own copy.

**Phone contrast** (2026-11-12, measured at phone size: the median brightness of road cells against
the cells round them, as a WCAG ratio): Day 1.2-1.3 (the look as it was), Night 1.6, Rain 1.6-1.7. Night
and rain first measured 1.4-1.5 -- dark roads: a phone's glare eats the darkest steps -- so the night is
put in the LAWN (`NIGHT_LAWN` 0.22/0.28/0.38) while the roads stay nearly as bright as by day, cool
(`weather` 1: x 0.84/0.88/1.02), and wet roads are barely darker (x 0.96). Reaching 2 would take lighter
asphalt in every theme, Day included (not done: asked). The light curb lines, which this measure does not
see, carry the road edges.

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

`art/game_screen_200.png` (200 x 200) is **drawn** (`devtools/make_thumbs.py`, `dispatch()`), not grabbed. The old tile was a screen grab of a whole yard, every dock and door a few pixels.

It is now the order and the directing together. Three orange docks round the roads, marked with one,
two and three white dots (drawn: digits are text, and tiles carry none). The docks are stretched
wider than the sprite's own proportions (`_dock(..., wide=1.45)`) so the dots can be big enough to
count at chooser size, and each set lies along its dock's wide side, clear of the tile's edge -- the
right-hand dock's three dots run down it, since across it they were pushed off the tile. The one-dot dock is lit --
it is next -- and a dotted route runs from the red truck's nose through the door bar and up into it;
the two- and three-dot docks wait behind and ahead. The truck is the game's, carrying its packets as
cargo segments. The first version (one junction, a tap ring on the door, an arrow into one dock) was
too like Valet's tile, which has the same shape.

The three route games share one drawing kit in `make_thumbs.py` (`_road`, `_door`, `_pad`, `_vehicle`): the vehicle as the game draws it (`_engine`, `_wagon`, `_van` -- copies of `scripts/cargo_train_art.gd`) in a vehicle color, joined by a drawbar in that color over a dark backing, the pale green door bar, and the docks as beacon pads (`_pad`, a copy of `scripts/dock_art.gd`), on `GrassField`'s lawn. No numbers: digits are text, and tiles carry none.

## Sounds

The ambient, still `motor` in code, is a DAY-STREET groove -- electric piano, a round bass, light drums -- with a car going by and a horn far off now and then (it was the van idling: one held tone) (`deliverem_ambient.ogg`, `devtools/make_ambient_sounds.py`, -6 dB, mastered by its audible band). It replaced the stock `engine-pulling-something.mp3` (deleted on 2026-10-30). The delayed start after a dispatch no longer restarts a loop that is already playing (`play_sound("motor", false)`).

Made for this game by `devtools/make_action_sounds.py` (synthesized, seeded; names in code kept): `dispatch` a new delivery (a soft two-tone bell), `delivery` one delivered (a thud and a ding), `door` a junction turned (a short clack). The engine recording stays. They replaced a heavy bell, an arcade coin and a door creak.

## The road (the 2026-10-25 look pass)

The road is asphalt (`asphalt.gdshader`, one material on every road sprite, set in `pipe.gd`'s
`_dress_road`): aggregate grain, faint wear, a rare stain, in world coordinates, with the tile art's
yellow markings kept. Each side with no road beyond it gets a thin curb with a faint lit edge and a
shadow on the road. **Kept thin** (a 1.5 px strip in a stone close to the surface's own tone, a 3 px shadow, the lit edge faint): at 4 px with a bright stone and a lit line the walls were thick and distracting (user, 2026-10-25). **Corners join** (`_draw_curb` / `_draw_kerb` / `_draw_walls` in `pipe.gd`): on a bend the two strips are mitered on the 45-degree diagonal, and at an inside corner (two open sides, but no road across the corner) the tile draws the small corner piece joining its neighbors' strips, lit edge and shadow carried round; `set_rot` records the diagonal neighbors (`_diag`). Plain full-length strips, the first version, overlapped on bends and left a square hole at every inside corner. It was flat gray straight onto the lawn.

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
- **Docks** are beacon pads (`scripts/dock_art.gd`, sculpted since 2026-12-24); the numbered dock shows its number dark on the
  pad. The **depot's cell** carries meta `under_dock`: its road is hidden (`pipe.hide_surface()`) and
  `RoadCorners` treats it as a dock, so the road runs square up under the depot like any dock.
- **Roads**: rounded inside and outside corners (`scripts/road_corners.gd`), curbs above the road
  surface (`_curb.z_index = 1`), straights and bends with a slight crown and two tire tracks, no
  center dashes inside a junction (asphalt.gdshader `open_sides`).
- **Lawn**: short dense blades plus a few small things lying about (`scripts/lawn_scatter.gd`; its trees, bushes and stones sculpted leaf by leaf, `scripts/nature.gd`).
- **Board size**: `init_sizes_odd()` and `buttons_height = 0` (see CLAUDE.md, the drawn art layer).

## The main menu's poster

**Options on show (2026-11-19):** the menu shows this game's extra options beside the level row, with no settings cog (`main_menu.show_all_options(true)` in `main.gd`); the scene MOVES up to clear them -- the road the trucks run on was under the level row on a desktop.

`scripts/menu_world.gd` (`main.gd` `menu_backdrop()`), REAL 3-D on the shared `scripts/menu_poster3d.gd`: A DEPOT
YARD IN THE LATE AFTERNOON -- a low sun casting long shadows, a hazy dusk sky, a brick warehouse with three numbered
loading bays (a steel frame in each bay's color, a canopy, a number board, painted guide lines across the concrete
apron), a road along the front, pallets, drums, trees. Along the road comes the game's delivery truck: an engine
pulling three flatbed carts, each with a parcel in its bay's color. As it passes the bays the REAR cart peels off,
curves across the apron into its bay (its ROLL-UP door rolls up for it -- drawn shorter from its top edge, as a
roll-up door does), the bay's number lights, the door rolls down behind it: bay 1, then 2, then 3, in order; the
engine drives on and out (the cycle is taken from the camera, see below). The warehouse's main block stands BEHIND the bays, so an open door shows its
dark bay (in front, it showed brick). The yard is baked, one picture per platform (`menu_yard.webp`,
`menu_yard_d.webp`); the truck, doors and numbers are live; a cart is gone only behind its closed door. Made up, never
the board.

**2026-11-18:** the truck is at the lane's edge from the first frame (no wait). Detail pass: a corrugated roof, high windows, gooseneck lamps over the bays, downspouts, expansion joints and oil stains on the apron, trees of several clumps; the cab's grille, chrome bumper, mirrors, door line and handle, exhaust stack; carts with planks and slatted side rails, parcels with labels.

**2026-11-18, the user's second round** ("numbers unreadable when their backgrounds are colored ... door frames are
flat ... the shadow cast by the roofs does not affect the numbers ... the bottom"): the lit plates' figures turn to DARK
INK as the plate lights (white on a lit plate could not be read), outlined; shadow-only copies of the canopies in the
live view throw their shadows on the signs; each bay's FRAME a painted steel channel (a bevelled flange bolted to the
wall, its return lining the opening, worn paint, a black rubber seal, guide tracks, a drum housing) with rubber dock
bumpers on steel plates; the verge mown grass (`_grass`).

**2026-11-18, a full quality pass** (the user: "cars still have no proper lighting and textures, the target numbers are
3d wrong"): a stronger, warmer low sun and less flat fill; each BAY lit warm inside with racking and stock; canopies
raised high on brackets, clear of the NUMBER SIGNS -- enamel plates flat on the brick (a white border, the figure, four
screws), lit live (a live sign drew over the baked canopy in front of it); the TRUCK rebuilt -- a rounded clear-coated
cab, a raked windscreen and side windows, a pinstripe, door seams and handles, steps, arched fenders over treaded tires
on chrome rims with wheel nuts, chrome grille and bumper, headlamps in bezels, marker lamps, mirrors, a fuel tank, an
exhaust stack; the CARTS steel-framed with plank decks and stake sides; the PARCELS cardboard with a band in their bay's
color and the bay's NUMBER on a label; the ROAD textured asphalt with repair patches, worn wheel tracks, and a footpath.

**2026-11-18, the third round** ("the shadow cast by the canopies over the numbers does not seem to affect the numbers";
"after all carts entered and the puller has left, immediately enter a new one. no pause"): the NUMBER SIGNS are BAKED --
white plate, the bay's color darkened, the figure, screws -- so the canopies' baked shadows fall on them; the live view
only lays a lit plate and dark ink over a sign once its parcel is in -- a PAINTED plate in the bay's bright color lit by
the sun (only a faint glow), with shadow-only copies of each canopy and its brackets in the live view, so the shade
lies on it as on the brick (glowing, it looked unshaded; an unlit sign's inset is grayed so the change reads). THE CYCLE IS TAKEN FROM THE CAMERA
(`_cyc`, `_enter_x`, on the first frame): the engine comes in with its nose just off the left edge and the next truck
comes in the moment the last one's engine leaves the right edge (never before the last door is down); the doors open
and close quicker, and last round's signs fade as the new truck comes in.

**2026-11-18, round 4 -- REAL MATERIALS** (the user: "this poster does not follow the rule. you were lazy here and did
not bother with proper 3d, texture, effects etc. its all still just a cartoon"; and "STILL the shadows do not affect the
big numbers below them correctly when colored"):
- **The numbers**: the sign's inset and figure are LIVE AND OPAQUE -- the inset a painted plate whose color changes in
  place (`_unlit_col`, muted, to the bay's bright color) when its parcel is in, the figure a raised `TextMesh` (white to
  dark ink). They were faded in with alpha over a baked sign, and a `Label3D` figure -- see-through things that did not
  take the live view's shadow as the brick round them takes the baked one. Opaque and lit by the sun, with the
  shadow-only canopy copies, the shade now lies across them exactly (one half-lit, two in shade, as the brick shows).
  The baked sign is only the white plate and its screws.
- **Every surface a texture with a NORMAL MAP** (`_normal_map` from a height field, `_tmat`): old red BRICK in stretcher
  bond (`_brick`: each brick its own fired tone, over-fired headers, pits, chipped arrises, raked mortar), laid as quads
  at a fixed brick size (`_brick_face`, `BRICK_TILE`: a box spread its texture over six faces, every stretch at its own
  scale) with GRIME over them (`_grime`: splash at the foot, streaks from the coping); CONCRETE (`_concrete`: a mottle,
  aggregate, hairline cracks) for the apron, plinth, coping, curbstones and footpath slabs; ASPHALT (`_asphalt`: grayed
  tar, aggregate, sealed cracks); corrugated galvanized ROOFING (`_corrugated`); mown GRASS; BARK and clumps of LEAVES
  (`_bark`, `_leaves`) for the trees.
- **The building and yard**: a concrete plinth with a chamfered top, steel lintels over the openings, a precast coping
  with its drip line, downspouts on brackets with hopper heads and shoes, yellow BOLLARDS with black bands beside each
  bay, TIRE MARKS curving in from the road into each bay (traced from `_cart_pose`), pallets of boards with wrapped loads,
  ribbed oil drums, curbstones each their own gray, footpath slabs.
- **The ROLL-UP DOORS**: ribbed steel in a weathered tone of the bay's color (`_door_tex`: ribs painted in, grime and
  rust toward the foot, scuffs -- a normal map there cost the first frame a shader compile), a bottom rail with its
  seal and handle; the door ROLLS UP as a curtain does -- its visible height shrinking from the bottom while its texture
  slides (`uv1_scale` / `uv1_offset`), so the ribs keep their spacing and the bottom rail rides up with it (it used to
  be squashed).
- **The sky and distance**: a late-afternoon sky with cumulus lit warm on their sunward sides and the sun's glow
  (`_sky`; its texture does not repeat -- repeating, the bottom rows' mipmaps bled into the top, a line across the sky),
  a hazy band of trees and roofs beyond (`_distance`), and DEPTH FOG in the picture only (in the live view it made every
  live material compile again on the first frame).

THE DOORS (2026-11-20): a door rolls down while its cart goes 150 on inside (`DOOR_SHUT_START` / `DOOR_SHUT_END`, about a
second; it was 70, half a second), and the truck's cycle lasts until EVERY door is down -- bay 3's is the last to close (its
cart is the first behind the engine); the cycle was taken from bay 1's, so bay 3's door was still open when the next truck
came and snapped shut ("shutter 3 closes abruptly", the user).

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

## The roads are drawn once (2026-12-24)

Tile by tile, with their curbs and rounded corners, the roads were thousands of draws a frame. What never changes on a tile (`pipe.gd`
`still_parts`) is part of the board's one still picture now (`level._bake_ground`, `scripts/still_ground.gd`); doors, docks, lamps and
everything that moves stay live over it.

**The poster's** live solids are joined into one mesh per kind of material (`scripts/mesh_gather.gd`): 649 -> 397 draws a frame.
