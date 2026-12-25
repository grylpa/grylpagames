# Headlights (folder `delemfp`) — design

"Deliver packets in order while zoomed in." A delivery truck drives itself around a pipe maze; the
player only chooses which way it turns, and after the first few seconds they are looking through a
zoomed-in camera that follows the truck, so the route has to come from memory.

The zoomed camera is the whole point of the game: you see only what is just ahead of the truck, as
if by its headlights. `deliverem` (Dispatch) is the same idea played on the full board.

Display name **Headlights** since 2026-09-28; it was "Delem FP" (FP = first person), which the
folder, the autoloads (`DelemfpG`, `DelemfpLevelConfig`), the save files and the backend keys
(`"Delemfp"` in `BE` calls) still carry -- renaming those would orphan players' saved scores.

## Files

```
delemfp/
├── scripts/
│   ├── globals.gd        DelemfpG autoload: speed, num_packets, starting_level, freeze
│   ├── level_config.gd   DelemfpLevelConfig: 9 levels (rounds only; difficulty is computed)
│   ├── main.gd           orchestrator, HUD wiring, scoring
│   ├── level.gd          board generation, dispatch, driving, delivery, camera
│   ├── agent.gd          the truck: head, body segments (one per packet), tail
│   ├── player.gd         the depot the truck is dispatched from
│   ├── pipe.gd           one road tile (picks its own sprite rotation from its neighbours)
│   ├── empty_space.gd    one non-road tile (draws walls against adjacent roads)
│   ├── door.gd / target.gd  numbered loading docks
└── scenes/  main, level, agent, player, pipe, empty_space, target, door, game_over
```

## The board

`create_board()` builds a fresh maze each level:

- `ntargets` (7) numbered docks are placed **on the board edges**, walking round the four walls,
  never in a corner and never adjacent to another dock.
- Each dock gets a **lobby**: the road tile just inside it. Docks are not enterable — `can_go_to()`
  rejects `istarget` — so the truck delivers by pulling up *next to* one.
- A random walk (loop-erased, `stack`) from the depot to each lobby carves the road tiles. Cells
  are constrained to `q.x % 2 == 0 or q.y % 2 == 0`, which is what makes it read as a street grid
  rather than a blob.
- Every non-road cell becomes an `empty_space`, and a border of empties is padded around the board
  so the zoomed camera never shows the void past the edge.

Board size is `7 + level*2` square, so level 1 is 9×9 and level 9 is 25×25.

## A round

1. `_on_agent_dispatch_timer_timeout()` dispatches a truck at the depot once `start_dispatch` is set.
2. `add_agent_at()` gives it `num_packets + num_more_packets` body segments, each labelled with a
   dock number (a shuffled subset of 1..ntargets), and announces them: **"Deliver to 3,1,5"**.
3. A 5-second countdown runs (`global_start_countdown(5)`) — the board is fully visible and the
   truck is frozen. **This is the memorization window.**
4. `create_camera()` attaches a 2× smoothed `Camera2D` to the truck and clears `DelemfpG.freeze`.
   From here the player sees only the truck's surroundings, and can steer.
5. `tick()` (driven by main's game-tick timer) moves the truck one tile per major tick. The player's
   `move_dir()` sets `next_agent_dir`, which is used **if the road allows it**; otherwise the truck
   keeps its heading, and at a dead end it turns to whichever side is open.
6. Passing a dock delivers a packet **only if that dock is first in the list** —
   `remove_body_if_first()`. Wrong-order passes do nothing at all, silently.
7. When every packet is delivered, `all_agents_done()` ends the level.

## Order is the lesson

The list is a queue, not a set. A player who drives to the nearest dock number on their list and
sees nothing happen has met the game's only real rule the hard way. Everything else — the maze, the
zoom, the memory load — is pressure on top of it.

## The two costed helpers

Both charge **-2 score and -10 seconds**, which is what makes them a decision rather than a habit:

- **Clue / reminder** (`display_reminder()`): shows the packets still aboard, in order.
- **Zoom out** (`zoom_unzoom()`): drops back to the whole board for 4 seconds. The truck is frozen
  while it is out (`DelemfpG.freeze = true`), so it is a look, not a free move.

The help screen names them "Reminder" and "Zoom out" with a line each saying what they show (`main.gd`
`set_texts`); the zoom was listed as "Unzoom", which read as undoing a zoom the player never made.

`halt_or_resume()` ("stop") pauses the truck outright, uncosted — a keyboard convenience.

## Scoring

`game.delivered_one()` on each delivered packet. Score row is
`[didwin, wasaborted, level, mean_time_to_answer_ms]`; the mean is over rounds where the truck was
emptied, capped to the last 20.

## Difficulty

Every per-level number lives in `delemfp/scripts/level_config.gd` (`DelemfpLevelConfig.LEVELS`),
read by `increase_difficulty()` through `get_level()`: `board_size`, `num_more_packets` and
`rounds`. Level 1 carries the settings-chosen `num_packets` (3 by default) and the levels add 0, 1, 1, 2, 2, 3, 3, 4, 4,
on a board that grows from 9 to 25 tiles. **An order is never longer than `MAX_ORDER` (7)** (2026-12-09; the user:
"dont use lists of numbers too long for a person to remember. i think 8 is already above STM capabilities"): it was
3 + 8 = 11 at level 9 and 14 at the endless top. Digit span is about 7 and less while steering; past level 8 the board
and its docks grow, not the order.

**Docks are in the table** (`docks`, 2026-12-05). They were a fixed 7 (`ntargets`), and a truck takes at most one
packet per dock, so the packets stopped growing at level 5 (3 + 4). Now: 7 docks up to level 5, then 8, 9, 10, 11 on
levels 6-9, each with one packet per dock. The tutorial keeps its own 4 (`increase_difficulty` leaves `ntargets` alone in
`tutorial_mode`). `board_size` only CAPS the board: the board is the screen in 40-unit tiles (17 across), so past 17 only a
tall phone's height grows, and an even size is trimmed back to odd (`init_sizes_odd`). The truck's pace is no knob: the
player sets it with F / L.

**Where the order is written** (2026-12-09; the user: on a small board the line at the screen's top was too far from
the board to be noticed): `level.dispatch_line_y()` puts it just above the board's top edge while the whole board is
shown at a dispatch (`hud.dispatch(..., at_y)`); a board that fills the screen leaves it in the top strip, where the
shared HUD keeps it in the gap between the clock and the counters (`_strip_gap`: it ran over the clock), stepping its type
down to 22 or, failing that, putting it just under the strip. An order too wide for one row at full size goes on two
rows, broken at a comma (`_two_rows`).

Those were two formulas in `level.gd` (`7 + level * 2` and `max(0, min(7, level - 1))`). A formula
is fine until one level needs to be different, and then it cannot be — the table can.

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`docks` +1 a step (to 14), `board_size` +2 (to 29; odd sizes only) -- not the order, which stays at `MAX_ORDER`. A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
there says "This is the top level: the next one is a step harder."

## Rounds and levels

**A round is one board. A level is `rounds_per_level` of them** (`rounds` in `DelemfpLevelConfig`, 5 for every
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

The truck's motion is a manual interpolation in `agent._process` between board tiles, not a Tween,
so it does not stop just because the rest of the game is paused. `_process` therefore shifts
`time_set_target_pos` forward by the paused duration: the truck holds still mid-tile while a
caption, the help screen or a popup is up, and resumes without jumping when play continues.

## Tutorial

`delemfp/scripts/tutorial.gd` (13 steps), entry `delemfp/scripts/main.gd::start_tutorial()`. See
`docs/tutorials.md` for the step schema.

The shape of it: **the coach walks the real dispatch sequence, one beat at a time.** Whole map and
delivery order visible → five-second countdown → zoom onto the truck → steer. Nothing about that
order is invented; it is what `add_agent_at()` does, slowed down so each beat can be explained.

Two earlier designs were wrong and are recorded here so they are not tried again:

- **Do not teach steering before the zoom.** Zoomed out, `DelemfpG.freeze` is true and the truck
  cannot be steered at all — that is the game's rule, and its printed instructions say so ("You
  cannot move while zoomed out"). A tutorial that drove on the open board would demonstrate a state
  the game does not have and contradict its own instructions.
- **Do not skip the countdown.** Holding it back leaves an unexplained freeze between the map and
  the zoom, which a first-timer reads as the game not responding. The countdown is now *shown* and
  named, and the caption says outright that you cannot move until it reaches zero.

Specific to this game:

- **The countdown is frozen while it is explained.** The HUD's `_on_countdown_timer_timeout()`
  skips a tick whenever `game.paused()`, and a talking step pauses the game — so the step whose
  `setup` calls `tutorial_start_countdown()` leaves a 5 sitting on screen, pointed at, until the
  player taps. It then runs on the following (non-blocking) step.
- **The camera follows the VISIBLE countdown, not `MainGlobals.sig_global_countdown_finished`.**
  Two HUDs listen to the global countdown: this game's, and the spare `GenericGameHUD` in the app
  root (`scenes/main.tscn`). The root's has no `game` reference, so its
  `if game and game.paused(): return` guard never fires and it keeps counting in real time under a
  caption — reaching zero, and emitting the finished signal, while the visible countdown is still
  frozen at 5. That zoomed the camera in mid-caption and left the truck driving with the countdown
  still ticking on screen. `_tutorial_watch_countdown()` polls the visible label instead, which the
  HUD hides exactly at zero. `time_to_start_camera` is no use either: it is a wall-clock comparison
  in `_process` and is equally unaware of the pause.
- **The two bottom-bar steps demonstrate themselves after 20s.** Zoom and Clue are the only steps
  that depend on a control OUTSIDE the game's own scene (the app's `BottomOptionButtons`), which is
  the one thing a game's tutorial cannot fully account for — a player reported being unable to get
  past "Lost?", and it could not be reproduced here (the button advances the step both immediately
  and after the hint appears, with the overlay correctly set to MOUSE_FILTER_IGNORE). A tutorial
  step must never be a dead end regardless of cause, so each carries a `tick` that performs the
  action itself once `tutorial_step_elapsed_sec()` passes 20 — the player still sees what the
  button does, and the run continues. Their `setup` calls `tutorial_mark_step()` to start that
  clock.
- **The truck is parked (`tutorial_hold_truck(true)`) from the zoom until the delivery step.** The
  Zoom and Clue steps wait on a button press, so the game is UNPAUSED and the truck would drive off
  on its own — and if it rolled past the right dock it would deliver a packet no step was waiting
  for. The runner holds one pending event, so a delivery spent there is one the last step waits for
  forever: the tutorial simply stops. `halt` is the game's own mechanism for this.
- **The truck has to be dispatched by hand.** `_on_agent_dispatch_timer_timeout()` refuses to fire
  while `game.paused()`, and a coached tutorial is paused for every caption — so left to the timer
  the truck would not appear until the first step that hands control back, four captions after the
  coach starts pointing at it. `new_game()` calls `tutorial_dispatch_now()` instead.
- **`tutorial_next_dock_id()` and `tutorial_packets_left()` both skip `_pending_remove_ids`.** `body_ids` does not shrink when a
  packet is delivered: `remove_body()` starts a shrink tween and the id is only dropped in
  `final_remove_body`, ~0.5s later. In that window the raw list still holds the packet just handed
  over — which made the coach say "one down, 2 to go" on a two-packet run, and send the player back
  to the dock they had just served.
- `_tutorial_setup()` cuts the yard to four docks (`ntargets = 4`) so the maze can be read in one
  look, and `start_tutorial()` stashes and drops `DelemfpG.num_packets` to 2 — one delivery taught
  with help offered, one to finish.
- `all_agents_done()` cannot end the level in tutorial_mode: a "Level 1 completed" popup landing
  over the coach is the failure mmm taught us to guard against.
- `BE.upsert_game_state` and `BE.send_event` are skipped in tutorial_mode. A lesson is not a round.
- The dispatch line ("Deliver to 3,1") normally auto-hides after a few seconds; in tutorial_mode
  main passes `autohide = false` so it stays while the coach reads it out, and the following step's
  setup takes it down (`tutorial_hide_dispatch()`) — the HUD refuses to show a reminder while it
  is up.
- **The steering instruction lives on the step that RELEASES the truck**, not on the one that
  parks it. It was on "Now you drive", the talking step whose setup calls
  `tutorial_hold_truck(true)` — so the player read "swipe, or use the arrow keys", swiped, got
  nothing, and stayed stuck through the next two steps until something else released the truck.
  That step is now "The view closes in" and says the truck is parked for a moment.
- **A zoom-out must be ended before asking for steering.** `zoom_unzoom()` holds
  `DelemfpG.freeze` true for a 4-second look, and movement is refused while zoomed out by design.
  The delivery step can arrive inside that window, so its setup calls `tutorial_end_zoom_out()`
  rather than racing the coroutine.
- **No step before the zoom may read as an instruction to move.** The truck is frozen until the
  countdown ends, so "go to dock 4" asks for something the player cannot do. That step now says to
  trace the route in their head and states outright that the truck is locked.
- **The "dock first" caption is deliberately one short line.** The truck always sits at the depot
  (340, 260) and the dock is random; when the dock lands directly below it there is only a ~170px
  gap, and a taller caption cannot avoid burying one or the other.
- Events reported to the coach: `agent_dispatched`, `steered`, `zoomed_in`, `packet_delivered`,
  `passed_dock`, `reminder_shown`, `unzoomed` — all `game.tutorial_notify`, no-ops outside
  tutorial mode.
- Points for the coach, all in screen coordinates: `tutorial_agent_pos`, `tutorial_next_dock_pos`,
  `tutorial_all_docks_rect`, `tutorial_dispatch_label`, `tutorial_countdown_label`,
  `tutorial_bottom_button`.

## The truck and its packets

The truck is a head, one body sprite per packet still on board, and a tail. The head drives; the
packets and the tail follow it along a recorded trail, `time_back_positions`, which gets one sample
per frame while the truck is moving.

`pos_back_along_trail(dist)` returns the point exactly `dist` back along that trail, interpolating
inside whichever segment it lands in, and returns `null` while the trail is still shorter than
`dist`.

**Two things about it are deliberate, and getting either wrong brings back a visible jitter.**

- It interpolates rather than returning the nearest recorded sample. The old version returned the
  index of the first sample at least `dist` back and the caller parked the packet on that sample.
  Between index steps the sample is fixed while the truck drives on, so the packet slid backwards
  and then jumped a whole sample forward when the index stepped — a sawtooth as large as the
  distance covered per frame (5.5 px at speed).
- The trail stores raw positions, not `position.round()`. Rounding the samples to whole pixels
  makes the segment lengths alternate, so a packet reading a distance off the trail wobbles about
  half a pixel every frame no matter how well the lookup interpolates. At low speeds that
  quantization *was* the whole of the jitter, which is why it showed up most on the first packets.

Measured on a straight run: snapping to samples gave 0.8 px of wobble at 1.4 px/frame and 5.5 px at
5.5 px/frame; interpolating alone cut the fast case to 1.0 px but left the slow case untouched;
interpolating on an unrounded trail gives zero on both.

**The board's dispatch runs from `_process`, not the `GameTick` timer.** `tick()` gates itself on
`major_tick_time_ms * time_scale`, so calling it every frame changes no cadence. On the 0.05 s
timer it did change one: a fire landing just short of the deadline (599.6 ms into a 600 ms leg)
failed the gate, and the next chance was a whole 50 ms later, so the agent finished its tile and
stood still for three frames at 60 fps before being handed the next one. That was the intermittent
jump on a straight run. Measured in delemfp: 12-13 frozen frames per 228 in bursts of 3, down to 5
in bursts of 1.

**`set_target_pos()` also backdates the clock** by however late the dispatch was, capped at
`MAX_LEG_CATCHUP_MS` (17 ms, one frame). Without it `dt` starts at 0 and the first frame of every
tile advances nothing. That took delemfp from 5 frozen frames per 220 to 2.

The cap is the whole point. An earlier attempt used 50 ms, which is harmless when the dispatch is
merely a frame late but wrong when the agent legitimately finished early and was *waiting* for the
next tick: it then injected the full 50 ms of travel into a single frame, about 7 px, and every
tile visibly jumped. Only delemfp carries the backdating -- it measured no benefit in deliverem,
and guidem/parkem/pneumo could not be measured because agents teleporting on spawn swamp the
signal.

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

**A delivered cart goes INTO its dock** (2026-11-12, as Dispatch's). The moment the delivery counts --
the ENGINE alongside the dock -- the cart is LIFTED off the train -- drawn over everything (`CART_Z`), growing to `CART_LIFT` -- and
curves in over `CART_FLY_S` (0.7 s), set down in the dock as a ring in the truck's color pulses out
(`_DeliveryRing`); it was drawn under the engine and the docks and hardly showed. Its path: on along the
road toward the lobby, over the engine now, and round into the dock's center, fading and shrinking, while
the truck drives on or stands. The cart leaves the TRAIN the moment it is lifted (`_detach_body`): the links join up at once and the
carts behind and the van close up into its place along the track over `GAP_CLOSE_S` (`_gap_left`, by the
wall clock, posed every frame until closed), whether the truck drives on or stands. (It used to stay in
the train until it landed, leaving an empty place with the link drawn across it, and the gap closed only
while the truck moved.) Before: it puffed up and shrank on the road and the carts behind jumped
a whole place in one frame; held aboard until it was itself level with the dock (a first version), a
truck stopped at the receiver delivered nothing until it was driven back past it.

## Themes: day, night, rain (2026-11-12)

"Theme" in the main menu (a list): **Day** (the roads as they were), **Night**, **Rain**, and **Random**,
the default, which picks one for every board. `DelemfpLevelConfig.THEMES` is the list; `DelemfpG.theme` the choice
(saved as the third settings value -- an older save has none and gets Random), `DelemfpG.look` the
current board's, settled at the start of `create_board()` (`DelemfpG.settle_look`).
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

## The skeleton and its backing line

`Skeleton` is a `Line2D` whose points are the head, each packet and the tail. `SkeletonBK` is a
second, thicker, black `Line2D` sitting behind it to give the whole train an outline.

`SkeletonBK` carries `res://scripts/line_backing.gd` and simply mirrors `Skeleton.points` each
frame, so **no game code touches it**. It is an earlier sibling of `Skeleton`, which is what puts
it behind at the same `z_index`, and it copies at a raised `process_priority` so it is never a
frame stale. Do not add, move or remove its points by hand — that duplicates every skeleton call
and drifts out of sync the moment one is missed.

## Turning

The truck's head is drawn from `_head_angle`, which chases the logical heading rather than
matching it. `angles[0]` stays the heading everything else derives from — the body segments trail
off it — and is re-derived every frame from the direction of travel; at a corner that flips between
one frame and the next, and a head drawn straight off it snapped round in a single frame (measured:
188 rad/s, the whole turn in one frame).

`_ease_head_angle()` moves the drawn angle at a **constant** `TURN_SPEED` of PI/2 per 0.12 s — the
same swing taxi gets from its 0.12 s tween, so the two games look alike. Constant rate rather than
a proportional ease, because a proportional one takes a share of the remaining angle per frame and
so takes the whole turn at once when a frame runs long; this one cannot exceed its rate whatever
the frame time. Always the short way round (`wrapf(diff, -PI, PI)`), so a right turn from "up" does
not unwind three quarters of a circle.

Two details that were wrong first time:

- **Ease every frame, not only while the body is sliding.** Called from inside the movement branch,
  a heading change while the truck was at rest still snapped.
- **The first heading of a truck's life is not a turn, and it is not `angles[0]` either.**
  `angles[0]` stays 0 (east) until the truck has actually moved, so seeding the drawn angle from it
  left a truck that is dispatched facing DOWN pointing right for its first moment and then swinging
  round. `set_pos()` seeds it from the dispatch `direction` instead — the level always dispatches
  with direction 1.
- **The old note, kept because the mistake is easy to repeat:** `_head_angle_set` seeds the drawn angle
  outright the first time it is known (from the first eased frame, since the truck's heading only exists once it moves) — otherwise it swings into place in full view as it
  appears.

## The ground and the camera

The Level is a `CanvasLayer` with `follow_viewport_enabled`, so everything in it moves WITH the
camera. This game's camera is parented to a moving node and PANS, so a screen-anchored ground in
that layer covers the screen once, at the start, and is then walked off the edge of — bare screen
at the sides.

The ground therefore sits in a nested `BgLayer` (`CanvasLayer`, `layer = -1`, NOT following the
viewport), which is the arrangement gorilla already used. Games whose camera is pinned to the board
centre (lightsout, taxi, wolves) do not need it and do not have it.

`probe_look.gd` fails if this game's ground goes back into the following layer.

## The lawn

The ground is ONE continuous field of drawn grass over the whole board — `scripts/grass_field.gd`,
shared by the eleven grass games — not a tile. `level.gd`'s `_fit_ground_to_board()` is the whole
installation:

```gdscript
GrassField.fit(get_node_or_null("BgLayer"), get_node_or_null("BgLayer/TextureRect") as CanvasItem, game, 11)
```

It hides the tiled `TextureRect` it replaces, attaches a `GrassField` control to `BgLayer` (a nested `CanvasLayer`, `layer = -1`, `follow_viewport_enabled`) so it
draws behind everything, sizes it to the board plus a four-tile margin (merged with the full canvas,
so a board smaller than the screen still has grass to the edges), and sows it. The seed is this
game's own — 11 — so no two games show the same field.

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

**Order errors (2026-12-03).** As in Dispatch: a truck beside a stop it carries a packet for, but not the one due next, counts `order_errors` once per truck and stop (`_note_stop_visit`, a trial `{kind, due, at, place}`); `deliveries` counts packets delivered; the record derives `order_errors_per_delivery`, the Progress tab's own reading.

## The chooser tile

`art/game_screen_200.png` (200 x 200) is **drawn** (`devtools/make_thumbs.py`, `headlights()`), not grabbed. The old tile was a screen grab of the zoomed-in view.

It is now night, after the name: the truck's lights reach up the road ahead to the orange dock at
its end and no further, and the other streets are moonlit outlines -- the map you have to remember.
The beam is a cone from the headlamps, blurred, fading with distance, with a small pool of light
round the truck; the headlamps themselves glow. (2026-10-30: the first night version was near-black
with a dim beam and read as a muddy dark square at chooser size; the night is now a moonlit navy,
the streets beyond the beam faintly visible in cool blue, the beam brighter and warmer.)

The three route games share one drawing kit in `make_thumbs.py` (`_road`, `_door`, `_pad`, `_vehicle`): the vehicle as the game draws it (`_engine`, `_wagon`, `_van` -- copies of `scripts/cargo_train_art.gd`) in a vehicle color, joined by a drawbar in that color over a dark backing, the pale green door bar, and the docks as beacon pads (`_pad`, a copy of `scripts/dock_art.gd`), on `GrassField`'s lawn. No numbers: digits are text, and tiles carry none.

## Sounds

The ambient, still `motor` in code, is a NIGHT DRIVE -- a pulsing bass, soft electric-piano chords over a soft bed, a guitar arpeggio, a vibraphone tune, crickets, a car sweeping past (it was a quiet road with long stretches of nearly nothing) (`delemfp_ambient.ogg`, `devtools/make_ambient_sounds.py`, -6 dB, mastered by its audible band). It replaced the stock `engine-pulling-something.mp3` (deleted on 2026-10-30). The delayed start after a dispatch no longer restarts a loop that is already playing (`play_sound("motor", false)`).

Made for this game by `devtools/make_action_sounds.py` (synthesized, seeded; names in code kept): `dispatch` a new delivery (a soft two-tone bell), `delivery` one delivered (a thud and a ding). The engine recording stays. They replaced a heavy bell and an arcade coin.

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

**Options on show (2026-11-19):** the menu shows this game's extra options beside the level row, with no settings cog (`main_menu.show_all_options(false)` in `main.gd`); the scene STAYS where it was -- only the empty road lies under the rows.

`scripts/menu_world.gd` (`main.gd` `menu_backdrop()`), REAL 3-D on the shared `scripts/menu_poster3d.gd`, RENDERED LIVE
(no picture, `_baked_path` empty): A WAREHOUSE LANE AT NIGHT at street level. A lane of wet cobbles (a ribbon along a
Catmull-Rom path, in lengths -- a mesh takes at most 8 lights -- stone curbs, faint puddle films that catch the lights'
shine) curving away between brick warehouses (string courses, cornices, windows -- a few lit -- drainpipes, wall lamps
on goosenecks, each a real dim warm light, a fire escape), three loading doors on the left wall (steel frames, ribbed
roll-up doors in their colors, hazard-striped steps, canopies) each with an ENAMEL NUMBER SIGN over it. Up the lane
comes the game's truck: a cab-over tractor (green enamel, windscreen, mudguards, chrome grille and bumper, roof lamp)
pulling three wooden flatbeds, each with a taped carton labelled in its door's color; its two HEADLAMPS are real spot
lights (one casting shadows) that sweep the brick and the cobbles as it rounds the bend, with a soft additive beam in
the damp air before each and a flare at each lens (a billboard that keeps the 1:100 scale and is hidden by whatever
stands in front of it); red tail lamps and their glow behind. Each door's sign lights in its color as the truck passes
(`_sign_mats`), its figure turning to dark ink. THE LANE IS NEVER EMPTY (2026-11-18, the user: never a time without a
car, and it vanished at the front instead of going all the way down): each truck starts just behind the far bend
(`ENTER_D`), where the walls still hide it and its light is already on the brick, drives all the way down past the end
of the lane and under the camera (`_at` runs straight on past the path's end) until its last cart is out of the foot of
the picture, and the next comes round the bend at that moment. Depth fog in the night's blue. 2026-11-18: rebuilt live -- the night had
been a 2-D veil with holes cut for the beams, and the beams, glare and door badges were drawn over everything ("many
many 3d ordering bugs"). First frame ~250 ms (the lane is built and its shaders compiled then). Made up, never the board.

## Audio (2026-11-19)

its menu was SILENT -- the loop is registered as "motor", which `globals.gd` now names in `menu_ambient_names`; the MENU has its own loop (`art/sounds/delemfp_menu_ambient.ogg`, `devtools/make_ambient_sounds.py` `delemfp_menu`): the game's music with the poster's world in front -- an owl, a dog far off, a truck; the GAME loop carries its world too, gentler (`GAME_WORLDS`): an owl, a dog far off.

## Animations bound to their node (2026-12-06)

Every animation this game starts through `MainGlobals.make_tween()` is bound to the node it animates
(`.bind_node(self)`; a cart flying into its dock to its truck). The tweens run on the scene root, and their closing code touches the animal -- in
Wolves an animal freed in the middle of one crashed the whole app (signal 11). Bound, a tween stops with its node.
Nothing visible changed; the game was played after the change by the level bots with no errors.

**One record for every level (2026-12-24).** The level's record is saved the moment it ends (`game.emit_sig_level_is_done`
right after the verdict), won or lost. A play that ends because its allowance or its clock ran out is marked NOT PASSED like any other
(`on_game_is_done` -> `note_level_result`); it used to say neither. Leaving to the menu after the end no longer saves
that level a second time (`_did_per_level_save` is set in `on_game_is_done` too).

**The time of a round trip (2026-12-24)** runs from its setting off, in game time (a pause does not count), and every one is kept. Times
over 60 s used to be thrown away, so the slower a player was the more of their times were missing, and the FASTER they looked
(Dispatch: a weak bot player 39 s, a sharp one 52 s).

**A play lost to the clock (2026-12-24)** is saved the moment it ends, once, as not passed. It was not saved until the player went back to
the menu, and then as a level they had left.

## The roads are drawn once (2026-12-24)

Tile by tile, with their curbs and rounded corners, the roads were ~1,300 draws a frame. What never changes on a tile (`pipe.gd`
`still_parts`) is part of the board's one still picture now (`level._bake_ground`, `scripts/still_ground.gd`); doors, docks, lamps and
everything that moves stay live over it.

**The poster** has more than eight lights in its live view, and a mesh takes at most eight, so its live solids are joined only within 420
units of each other (`menu_world.gd` `_gather_cell`; `scripts/mesh_gather.gd`): 473 -> 197 draws a frame, and its first opening on an
empty shader cache 1,423 -> 904 ms.
