# Air Tubes (pneumo) — design

"Route every capsule to its gate without a crash." Capsules ride a network of air tubes by themselves. Each belongs at
the gate of its own color, and the player routes them there by turning **doors** at the junctions. Two capsules that run
into each other are both lost.

**The name** (2026-12-07): it was "Pneumo", which sounded medical and said nothing of the game; the user wanted the name
to carry the pneumatic tubes. Only the shown name and pitch changed (`MainCfg.games`, `globals.gd`, the poster, the
instructions, the tutorial): the folder, `PneumoG` and the save key stay `pneumo`, as with Pockets and Night Wire, so no
scores are lost. The site's link page is `games/nomizo/air-tubes/`; the old `pneumo/` one still opens it
(`devtools/make_game_links.py` `OLD_LINKS`), and `?game=pneumo` still works (a link may name the folder).

## Files

```
pneumo/
├── scripts/
│   ├── globals.gd          PneumoG autoload: num_packets (saved, no longer used), starting_level
│   ├── level_config.gd     PneumoLevelConfig: 9 levels, every per-level number
│   ├── collision_icon.gd   PneumoCollisionIcon: the crash counter's icon, drawn
│   ├── main.gd             orchestrator, HUD wiring, scoring
│   ├── level.gd            board, dispatch, doors (decide / door_used), delivery, crashes, the tube network
│   ├── agent.gd            a capsule: a track it is laid on cell by cell, its bounce
│   ├── capsule_art.gd      PneumoCapsuleArt: the drawn canister
│   ├── tube_net.gdshader   the tubes: worn plastic ducts and open junctions, drawn once per board
│   ├── plant_floor.gdshader  the floor: poured concrete slabs at an angle, drawn once per board
│   ├── door.gd             one junction door: three settings
│   ├── target.gd           a sender or receiver (a gate)
│   ├── tutorial.gd         the coached tutorial
│   ├── menu_world.gd       the main menu's poster
│   └── pipe.gd / empty_space.gd   board tiles
└── scenes/  main, level, agent, player, pipe, empty_space, target, door
```

## One capsule, no chains (2026-12-07)

**A capsule is one canister in one cell.** Levels 3-9 used to send CHAINS -- a head and up to six tubes following it
(`num_more_packets`). A chain lies across several cells while only its leading end reads the doors, so a door changed
under it -- by a tap, or opening again after use -- left the rest of the chain going round a corner the door no longer
showed, and after a bounce (when the last tube leads) it came back round turns a single capsule would never take. Fix
after fix moved the trouble elsewhere (the user: "something is horribly wrong here"); the user chose single capsules.
The levels now get harder by sending capsules faster and more often (see Difficulty). The chain code in `agent.gd` (the
parts, the elastic chain's springs) still works and is simply given no tubes: `add_agent_at` sets `body_ids = []`.

## The capsule's track (agent.gd, rebuilt 2026-12-07)

The capsule is laid on a TRACK -- one smooth line through the cells, sampled every 2 units (`_tp`, its forward tangent
`_ta`, the length so far `_ts`) -- and is a distance along it (`_head_s`). Everything else -- the cell it is in
(`board_pos`), the way it goes (`direction`), whether it is in a lobby -- is read from that place. It replaced a capsule
that kept two records (the level's cells and the head's trail of points) and a dozen special cases to keep them in step;
whenever they parted, a capsule crossed a door against its setting, backed the way it came, or stood frozen.

- **Laid a cell at a time by the end that LEADS**, going forward or backing up after a bounce, by one rule both ways
  (`level.decide(cell, din, by_head, agent)`): a door turns it; a cell with no door takes it where the tube goes
  (round a corner, on at a dead end's side); a wall, or a gate that is not its own, makes it BOUNCE; its own gate, met
  running straight in from the lobby, takes it in (DELIVER). Each decision is a node (`_nodes`: the cell, in and out
  sides, kind GO / BOUNCE / DELIVER / COIL, the door's setting it used).
- **A cell is decided as the leading end reaches the center of the cell before** (the turn's arc starts there,
  `_extend`), and then stays decided -- unless a door changes while the capsule is still far enough out to take the new
  way smoothly (`_replan_lead`, called by `door_changed` on every door change): at least `RELAY_MIN_FRAC` (0.6) of a
  cell from the door's center for a turn, 0.25 for straight on, and still running within `RELAY_MAX_TILT_DEG` (10
  degrees) of straight in. Closer, the flap would strike it, and it keeps the way it decided. (Before, a tap while the
  capsule was still plainly outside a door was ignored and it "passed through a door for no apparent reason".)
- **Geometry**: a turn is one arc of radius a tile (`TURN_RADIUS_FRAC`; 0.75 on the first leg out of the dispatcher)
  from the previous cell's center to the next one's; a door that turns it into a side with no tube at all (a KNOCK) is
  a tight arc inside its own cell; a bounce's face is where its nose touches the cell's edge, with `WALL_EXTRA_TILES`
  (0.5) of track beyond for the squash to press into; a delivery runs on deep into the gate. Track more than
  `KEEP_BEHIND_TILES` (2) behind the trailing end is dropped.
- **When it reverses** (a bounce) the new leading end decides again from the next cell on, by the doors AS THEY ARE
  NOW: the way it came is never retraced blindly. A cell crossed against the way it was laid counts as plain GO (any cell
  lets it back out the way it came in -- without this a capsule bounced in place, 5 units each way, ~200 times in two
  minutes at level 1).

## Doors

`on_clicked_door()` cycles a door 0 (open) -> 1 -> 2 -> 0; a turned door sends a capsule off sideways, which way
depending on the setting and the side it comes in by (`level._door_turn`). **A door turns whenever it is tapped**
(2026-11-12; it used to refuse while anything was in its cell, which could keep the one door that mattered locked).

**Doors open again after use** (2026-12-07, the user's idea; `"doors_reset": true`, on at every level in
`level_config.gd`): once the capsule has LEFT a cell it turned in, the level opens that door (`door_used`) -- only a
turn counts (straight through an open door uses nothing), and a door the player has turned again meanwhile is left as it
is. A tap costs a door action; an opening does not. It suits single capsules: nothing is still lying across the door
when it opens. The instructions and the tutorial's door step say so.

## Capsules

`add_agent_at()` sends a capsule with a `transaction_id`; `find_closest_target(only_free)` picks a free gate as its
sender, and a receiver carrying the same id is its destination.

- **It waits, or is sent at once**: a new capsule waits `time_to_auto_start_moving_ms` (5 s, `GenericGameUtil`) in its
  dispatcher's mouth, then sets off. A TAP on its sender, its receiver or the capsule itself sends it at once (level
  `on_clicked_target` / `on_agent_pressed` -> `activate_transaction`: a swoosh, both gates flash, the sender dims as
  spent). It was in no text until 2026-12-07 (the user); the instructions, the tutorial's capsule step and the games
  document now say it.
- **It starts coiled inside its dispatcher** (`start_at(cell, dir)`: a COIL node, the track laid straight back through
  the gate) and comes out on its own; under the gate (`Z_IN_GATE` 90, under the gates' 100) until its nose is clear of
  the mouth, then above (`Z_ON_BOARD` 110), so it never pops in.
- **Delivered**: its LEADING END -- either end of a single capsule, so also when it is backing up after a bounce (2026-12-08: only the head could, and a capsule backing toward its own receiver "refused to enter" it, bouncing off it as off a wall) -- crosses the middle of its own receiver's lobby running straight in -> `on_capsule_delivered`
  (counted at once), then it drives into the gate at `DOCK_SPEED_K` (2x), UNDER the gate (it went in over the gate's pad
  and never read as going inside, the user), fading as it passes the mouth (`_fade_into_dock`), and is removed. An
  arrived capsule is never in a crash. Passing BESIDE its receiver does nothing.
- **Crashed**: two capsules whose drawn outlines overlap by MORE THAN HALF the smaller one's area (2026-12-07, the user;
  `agent.outline()`, level `_overlap_frac` with `Geometry2D.intersect_polygons`) -- it was their centers within a
  quarter tile, and two could lie half over each other and pass. `check_agent_collisions()` marks both hit, plays the
  explosion, and two seconds later resets both transactions so they are sent again.
- **It holds still** (`_held()`) while the game is paused, not playing, the level done, the capsule not ready, or the
  coach holds it (`tutorial_hold`): its place on the track advances only by the frame's time while not held, so it
  never jumps after a pause.

**A waiting capsule turns in place** (`capsule_art.gd`, `IDLE_ROLL_PER_S` 0.6, 2026-11-12): its band
only turned with travel, so a capsule waiting in the mouth to be thrown sat dead still. Not while the
game is paused.

## The bounce

A capsule that meets a face (a wall, a door into a side with no tube, a gate not its own, or its own dispatcher's face
when backing up) does not turn round: it is SQUASHED against the face and comes off it backwards. It is a small
simulation along the track (`_start_sim` / `_sim_step` / `_end_sim`), built for chains and kept: a lone capsule meets the
face at its own speed, on a face whose stiffness is worked out from that speed so it is pressed in `SINGLE_SQUASH_PX`
(5.2 units, 0.65 of its length) at any speed, with no damping (`SINGLE_DAMP` 0), so it comes off exactly as fast as it
came in, and speeds up over `LAUNCH_S` to its pace. Then it backs up, its nose still to the face -- and its new leading
end (the back) reads the doors as they are now (see the track).

**The bounce squashes `$Head` along the head's OWN axis.** `scale` is applied in the head's
rotated frame and the head faces the way it is going, so its local +x is the direction of travel:
compress local x, bulge local y, and the squash lines up with the impact whichever way the tube
runs. Picking the axis from `_bounce_axis` -- a WORLD vector -- and applying it to a rotated child
was wrong, because at 90 degrees local x is world y, so the compression came out across the tube
instead of along it. Measured: 382 of 435 squash frames compressed the wrong world axis; now 0.

**It squashes `$Head`, never the agent.** `scale` on the agent scales every child's
*position* too, and the tubes are placed at offsets read off the trail -- so on each impact the
whole train telescoped in towards the head. Measured with five packets: 170 px of train collapsing
to about 21 px. An empty capsule looked fine, which is why it only showed up with packets.

## Drawing order

Effective z: the tubes' bottom and the floor (baked) under everything; doors 10; a capsule in a gate's mouth 90; gates
100; a capsule on the board 110; the tubes' TOP (`TubeTop`, `level.TUBE_TOP_Z`) 150 -- over capsules and doors in the
ducts, nothing over the junctions (see Look).

**A spent sender is DIMMED, not see-through** (level `activate_transaction`, 2026-11-12): faded to 40%
alpha, the gate's drawing (`scripts/dock_art.gd`, overlapping shapes) showed its inner parts through
itself -- a block at the mouth that sat there long after the capsule had gone. It goes to a darker,
opaque `Color(0.5, 0.5, 0.5)`. **The GATE runs the dimming** (`target.gd` `dim_spent`, 2026-12-07) and stops it,
back to full brightness, whenever it takes a new role (`set_receiver` / `set_sender`) or is reset: the level ran it
as a loose 1.7 s tween, restarted by every tap on the capsule, so a gate freed by a quick delivery and handed out at
once as a NEW receiver faded to the spent sender's gray ("the target gets the after-dispatch color", the user).
Reproduced by forcing that order (brightness 1.0 falling to 0.50 within 1.5 s); with the fix it stays at 1.0. A tap
while it is already dimming no longer starts it over.

**Top speeds came down** (`level_config.gd`, 2026-11-12, "the fastest trains in level 9 are way too
fast"): `max_speed_scale` 1.0 / 1.2 / 1.4 / 1.5 / 1.6 / 1.8 / 1.9 / 2.0 / 2.1 (it climbed to 3.0 at
level 6 and 4.0 at level 9). A capsule's color tells its speed band, so the bands followed: below 1.3,
below 1.75, above (they were 1.8 and 2.6, and the third color would never have shown).

**The roll does not speed up with the capsule** (`capsule_art.gd`, `ROLL_PER_S` 1.6): the band turned
by the distance traveled, so a level-9 capsule at 4x spun about nine turns a second and strobed. It now
turns at a fixed rate whenever the capsule moves. The tubes' heading is eased at the head's `TURN_SPEED`
(a right angle in 0.12 s at most, `set_rots`); it came straight off the trail and could snap.

**`next_transaction_id_idx` is reset wherever `transaction_ids` is rebuilt.** The list is rebuilt
per level from `ntargets`; a cursor left at the previous level's position indexes past the end of a
shorter list, which crashed `add_agent_at()` on playing level 9 and then level 1.

## Testing the motion (devtools/bot_players/pneumo.gd)

The play bot (`probe_bot_play.tscn -- pneumo <level> play <seconds> 0 1`) taps a random door every 1.5 s, or:
- `PNEUMO_WATCH=1` watches from outside: every door exit of the leading end checked against the door's setting
  (right / wrong / after a change within two legs), stuck capsules (2 s), ghosts (arrived but kept > 4 s), missed crashes,
  jumps, heading snaps (> 25 degrees a frame), bounces, and bounces off an open tube;
- `PNEUMO_CORNERS=1` sets the four corner doors to close their corners and follows one capsule shuttling;
- `PNEUMO_FLIPBACK=1` turns a door beside a gate toward the gate, then back as the capsule bounces;
- `PNEUMO_ROUTE=1` sets the doors on each new capsule's shortest way to its receiver (it does not avoid crossings).

At the rebuild (single capsules, levels 1-9, all four modes): about 1,300 door exits, none wrong; no stuck capsule, no
ghost, no missed crash, no jump, no bounce off an open tube, no script error; with routes set, 15-18 deliveries in 100-120
s at level 1.

## Capsule head

`scenes/agent.tscn` carries its own `SpriteFrames` named `HeadEyes` — pneumo does **not** use the
shared `scenes/head_anim.tscn`. The art is `art/agent_head_slot.png`, a 24-frame sheet of 30x25
cells generated from the original `agent_head1/2/3.png`.

The picture is a white capsule with a black line across it (the line is black, not a hole in the
sprite). The line is placed as if it were painted on a cylinder turning about its long axis: its
position follows `sin(theta)` and how squarely it faces us follows `cos(theta)`, so it sweeps
across, fades as it reaches the silhouette, and passes round the back. Two lines sit 180 degrees
apart, so as one rolls off an edge the other is already fading in on the far edge — the roll never
jumps and never reverses.

**The line is snapped to a whole row.** Placing it at sub-pixel positions and spreading one row's
worth of darkness across two rows by coverage looks correct on paper but flickers: the peak
darkness rises and falls frame to frame, so the line appears to change thickness. Snapping keeps
it exactly one pixel thick in every frame; the roll still reads as smooth because the *fade* is
what varies continuously, not the geometry.
Because the two lines are half a turn apart, **half** a turn already returns the capsule to the
same picture, so the 24 frames span `theta` from 0 to PI. A full turn would repeat every frame
twice and roll at double speed.

The extremes (rows 6 and 18) and the cycle length are the ones the original three frames had:
`speed = 40` against the `speed_scale = 0.5` that `agent.gd` sets gives one traverse per 1.2 s,
the same cadence as the old 3-frame version, but at 20 fps instead of 2.5.

(The bounce used to turn the head 180 degrees and step these frames to `posmod(-frame, n)` to hide
it; since 2026-11-12 a bounced capsule backs up without turning, so there is no flip any more.)

## Colors and transaction ids

**Palette index 10 is never handed out here.** `#004d33`, deep yellowish green, measures
rgb(0.00,0.30,0.20) against this game's own background at rgb(0.00,0.32,0.11) -- a distance of 0.17
when the next nearest palette color is 0.88 away, so a capsule wearing it nearly vanishes.
`main.gd` sets `game.skip_color_idxs = [10]` and `GenericGameUtil.next_color()` steps over it,
leaving 12 colors.

Colors are comfortably sufficient: measured at level 9, the peak was **5 concurrent transactions**
against 13 colors, and no frame ever had two live receivers wearing the same color. Worth knowing
if dispatch rates are ever raised, though: level 9 has 48 targets, so up to 24 concurrent
transactions is possible in principle, which would exceed the palette.

**Transaction ids come from a counter that only ever goes up, and is deliberately not reset between
levels.** They used to be drawn from a shuffled pool of `ntargets` ids cycled by index, so an id
could in principle be live twice at once -- and `reset_sender_receiver(id)` clears EVERY target
holding that id, two seconds after a delivery. A capsule still in flight could then have its
receiver wiped by an unrelated delivery, after which the freed target was picked up by the next
transaction and changed color mid-flight. Note this is a *reasoned* mechanism, not one that has
been reproduced: a headless run at level 9 issued only 10 ids from a pool of 48, so the cursor
never wrapped. The counter is kept because a unique id cannot alias whatever the cause turns out to
be, and it removes at its root the crash that came from a stale cursor indexing a shorter pool
after level 9 then level 1.

## Difficulty

Every per-level number lives in `pneumo/scripts/level_config.gd` (`PneumoLevelConfig.LEVELS`), read by
`increase_difficulty()` through `get_level()`.

| key | meaning |
|-----|---------|
| `time_between_dispatches_ms` | gap between capsules being sent in |
| `max_speed_scale` | fastest a capsule may move (each is sent at a random speed from 0.8 to this) |
| `allowed_collisions` | crashes allowed before the game is over |
| `min_deliveries` | capsules that must be landed for the level to be PASSED |
| `level_time` | seconds the level lasts |
| `doors_reset` | a door that turned a capsule opens again once it has left (on at every level) |

Since single capsules (2026-12-07): sent every 5000 / 2500 / 3000 / 2200 / 2200 / 2000 / 1800 / 1700 / 1600 ms, top
speed 1.0 / 1.2 / 1.4 / 1.5 / 1.6 / 1.8 / 1.9 / 2.0 / 2.1, crashes allowed 5 5 4 4 3 3 3 3 3, deliveries 3-11, 90-170
s. Levels 8 and 9 were eased on 2026-12-25 (every 1600 and 1400 ms, top speed 2.2 at 9, 2 crashes allowed): even a player of three taps a
second (`devtools/bot_players/pneumo.gd`) never passed them; now 6 and 4 of 6, as on level 7 (4 of 6). The board grows with the level (`9 + level * 2`, less on mobile), which is not in
the table.

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`time_between_dispatches_ms` x0.94 a step (to 1000), `min_deliveries` +1 a step (to 16), `max_speed_scale` x1.03 a step
(to 2.8). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
there says "This is the top level: the next one is a step harder." `min_deliveries` is read through the wrap at the
level's end too, so the pass test asks what the level asked.

## Ending a level and passing it are two different things

The level runs for `level_time` seconds; **reaching the end of the clock is what ENDS it** —
`on_time_over()` calls `level_is_done(true)`. What PASSES it is having landed at least
`min_deliveries` capsules.

The second half is not optional, and leaving it out was a real bug: with "survive the clock" as the
whole rule, a player who touched nothing crashed nothing and was promoted — the level advanced
without a single capsule delivered. parkem's version of this rule needs no such minimum because
doing nothing there LOSES: creatures reach their spots on their own and spend the allowance.

Deliveries are still what the player scores; the minimum is a floor under the promotion, not a
quota that ends anything.

That is why `main.gd` sets `game.game_over_on_time_out = false`: with it on, the shared HUD ends
the whole SESSION at zero (`generic_game_hud.gd::check_time_run_out`), which is the opposite of
what the clock means here.

Two guards sit on `on_time_over()` and both are load-bearing:

- **`game.level_is_done`** — with `game_over_on_time_out` off the HUD does not stop its timer; it
  re-emits `sig_time_over` on every tick while the clock sits at zero, which would stack level
  cards.
- **`game.tutorial_mode or _tutorial_board`** — a tutorial easily outlasts a 90 s level, and a
  level-done card landing on the coach's caption is the failure mmm taught us to guard against.

## The counter at the top is a crash allowance

`game.packets_left` — drawn by the shared HUD's `PacketsContainer` — is how many collisions the
player may still afford. It starts at the level's `allowed_collisions` and ticks DOWN with each
crash; at zero, `sig_no_more_packets` reaches `main.gd::on_game_no_more_packets()`, which stops
play and calls `game.game_is_done(false, false)`.

It used to count DELIVERIES still owed, with the level won at zero, and it wore
`res://art/tube-1-4x.png` (since deleted) — a capsule, which said "deliveries" correctly for the old meaning and
says nothing about the new one. It now wears `res://art/bomb1.png`, a hazard, at scale 1.0 (the
file is 32x32, which is exactly the size the shared HUD lays the icon out at).

A collision costs one point (`score_for_collision` `[-1, 0]`) and a delivery pays ten (`score_for_deliver_one`
`[10, 0]`) -- POINTS ONLY, NO SECONDS (2026-12-08, `main.gd`). The shared defaults also added 10 s a delivery and took
10 s a crash; the level's clock is its length, and a player landing a capsule every 10 s kept level 1 from ever ending
("it just never ends that way", the user).

**A crash during the TUTORIAL spends nothing.** The tutorial's own text names a collision as
something that happens there ("Both capsules were destroyed"), so without the exemption a fumbled
lesson ends the session mid-caption — which is exactly what the tutorial probe caught.

`_deliveries` counts what the player landed in this level. Nothing ENDS on it; it is what the gate
reads, and it is the first row on the level card next to how much of the allowance the crashes took:

```
Delivered: 3 (5 required)
Crashes:   2 (4 allowed)

You need to deliver at least 5 capsules to pass to the next level.
```

The crash row is the count alone — the allowance is not a bar to reach but one to stay under, and it
is on screen the whole level anyway.

A level that misses the minimum gives its points back: `_score_at_level_start` is stamped at the top
of `new_game()` and `_rollback_score_on_next_level` restores it when Continue is pressed, so failing
repeatedly cannot farm the score.

## The crash counter's icon

`pneumo/scripts/collision_icon.gd` (`PneumoCollisionIcon.make()`) builds it as a 64x64
`ImageTexture`, halved to the 32px the shared HUD lays out. It is **this game's own capsule**:
`res://art/tube_segment.png`, the 30x25 tube segment the capsules on the board are made of,
scaled, tinted and rotated onto the diagonal — TWO of them, running at each other along one 45
degree track, each snapped off short of the middle with a ragged bite out of its end. The burst sits
in the gap between the two torn ends, with impact strokes thrown out across the track.

It is a HEAD-ON collision because the arrangement carries the meaning. Laid out as an L — one tube
along the bottom, one down the side, meeting at a corner — the same pieces read as a pipe junction,
and the burst has nowhere to sit but off to one side of it. Facing each other, the gap between the
ends IS the impact, and the picture fills the frame corner to corner.

`_place_tube()` maps every DESTINATION pixel back into the tube and samples it, rather than throwing
the tube's pixels forward: a forward blit at 45 degrees leaves a lattice of gaps wherever two source
pixels round to the same destination.

The colors are passed in by `main.gd` from the game's own palette (`color_by_index(6)` and `(7)`,
cyan and magenta), so the icon shows two capsules of different colors hitting each other exactly as
the board does.

Five things were got wrong before landing here, and they are all worth not repeating:

- **`res://art/bomb1.png`** reads as a hazard sitting on the board, not as two capsules hitting each
  other.
- **Drawing it from scratch as line-art** threw away the one picture that already says "capsule".
  The art exists; the icon should be made OF it.
- **Four arms** — each tube continued past the break as an offset far half, to fill the frame — just
  reads as a cross.
- **A train of small segments per run** came out as four little blocks at 32px on screen, with no
  room left for the break between them. One segment is the whole tube.
- **One tube horizontal, one vertical, meeting at a corner** reads as a pipe junction. By then every
  PIECE was right — the broken tubes, the burst, the strokes — and the ARRANGEMENT was what was
  wrong.
- **Blitting the sprite as it comes** produces a white icon: the board tints it at runtime
  (`agent.gd` modulates each capsule), so the icon has to tint it too.

`main.gd` passes `Color.WHITE` as the icon's modulate. The HUD's `PacketsIcon` carries a yellow tint
from the scene to match the yellow number beside it, which is right for a one-color pictogram and
turns real sprite art to mud.

`PneumoCollisionIcon.ascii()` renders the result as text, which is how each of those attempts was
judged without opening an image.

## Pause

A capsule's place on its track advances by the frame's time only while it is not held (`agent._held()`: paused, not
playing, level done, not ready, or held by the coach), so it holds still mid-tube while a caption, the help screen or a
popup is up, and resumes without jumping.

## Tutorial

`pneumo/scripts/tutorial.gd` (9 steps), entry `pneumo/scripts/main.gd::start_tutorial()`.
See `docs/tutorials.md` for the step schema.

What a first-timer gets wrong:

- **They try to steer the capsule.** It rides the tubes by itself; the doors are the only control.
- **They do not know capsules are matched.** Several receivers sit on the board and a capsule only
  counts at the one carrying its own color — passing any other does nothing.
- **They ignore the collision rule entirely**, which is the whole reason you cannot simply open
  every door and walk away. With one capsule on screen there is nothing to hint at it, so the
  tutorial states it outright near the end.

Specific to this game:

- **Capsules are frozen for the door steps** (`tutorial_freeze_capsules`). Those are ACTION steps,
  so the game is unpaused and a capsule would glide off the very door being pointed at while the
  player hunts for it. The freeze suspends the capsule's clocks too, so nothing ages while it
  waits; it is released for the delivery step.
- **`tutorial_hold_new_capsules()`** holds the dispatcher while the coach talks about the capsule
  already in the tubes — which also stops a second one colliding with it before the player has
  been told what a collision costs.
- **Frames are 1.5 tiles across, derived from `tile_size`**, with `spot_pad` zeroed: the runner
  adds its default 10px pad ON TOP of the radius, which is what turns an intended 1.5 tiles into 2.
  A larger frame swallows a cluster of junctions and stops naming one thing.
- **`_tutorial_board` guards level completion, not `tutorial_mode`**, so a win reported after the
  coach has finished cannot drop a level-done popup on the closing caption.
- The delivery step's caption is **reactive** (a `text` Callable), so a collision is named the
  moment it happens rather than in the abstract.
- `BE.upsert_game_state` and `BE.send_event` are skipped in tutorial_mode.
- Events reported to the coach: `capsule_sent`, `door_turned`, `delivered`, `capsules_collided` —
  all `game.tutorial_notify`, no-ops outside tutorial mode.
- Points for the coach, all in screen coordinates: `tutorial_capsule_pos`,
  `tutorial_receiver_pos`, `tutorial_next_door_pos` (the door straight ahead, for the door step).
- **A capsule must go INTO its gate** (2026-12-07): passing beside its receiver no longer delivers, so the delivery
  step's hint says "Turn the doors ahead of it so it runs into its own receiver", the door step tells the player a used
  door opens again, and `probe_tut.gd` routes it with `tutorial_route_door_pos()` -- the first door on the capsule's way
  to its receiver (searched by `decide`'s rules) that is set wrong. Tapping the door straight ahead, as before, could
  never deliver it. The probe passes all 9 steps.

## Doors swing

`door.gd::set_rot()` changes `rot_idx` — which is what routes a capsule — at once, and eases only
the drawing, the same split the capsules use for their heads.

**The swing is deliberately much faster than the capsules' `TURN_SPEED`:** PI/2 per 0.035 s, about
two frames, against the heads' 0.12 s. It used to match the heads, which made it the odd one out,
because only one of the three taps animates at all — see below. Worse, it lagged its own logic: a
tap routes capsules the new way immediately, so a 0.12 s swing left a window where the door sent a
capsule one way while still drawn pointing the other. Measured at 60 fps: 133 ms then, 50 ms now,
against 0 ms for the other two taps.

**Only the diagonal-to-diagonal transition is animated.** The three states are open, one diagonal,
the other; open uses `$DoorOpen` and both diagonals use `$DoorDiag` at rotation 0 or PI/2. Swinging
between the two diagonals is the same flap moving, so it is worth animating; arriving from open
swaps to a different sprite, where rotating would read as a glitch rather than as a movement.

## Turning

The capsule's drawn heading (`_head_angle`) chases the track's tangent at a constant `TURN_SPEED` (a right angle in
0.12 s at most, the same swing as Taxi), always the short way round, so even a knock's tight arc never snaps it round in
one frame. Its first heading is set outright (`start_at`), so it does not swing into place as it appears.

## The lawn

The ground is ONE continuous field of drawn grass over the whole board — `scripts/grass_field.gd`,
shared by the eleven grass games — not a tile. `level.gd`'s `_fit_ground_to_board()` is the whole
installation:

```gdscript
GrassField.fit(self, get_node_or_null("TextureRect") as CanvasItem, game, 17)
```

It hides the tiled `TextureRect` it replaces, attaches a `GrassField` control to the Level layer itself, as its first child so it
draws behind everything, sizes it to the board plus a four-tile margin (merged with the full canvas,
so a board smaller than the screen still has grass to the edges), and sows it. The seed is this
game's own — 17 — so no two games show the same field.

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

Deliveries, collisions and door turns. Turns per capsule is the look-ahead measure: it climbs when planning gives way to firefighting, before the delivery count itself suffers.

**Its counts are now metrics.** `collisions` is registered in `StatsOverview.METRICS`, lower being better. Before that this game recorded three counts that nothing could read, and had no Summary rows.

A raw count is only comparable against the same task, which is exactly what a baseline is built from — the same reasoning that already let Crack the Safe's `cycles_opened` work.

## The chooser tile

`art/game_screen_200.png` is **drawn** (`devtools/make_thumbs.py`, `pneumo()`), not grabbed: ONE clear plastic duct
coming in from the right and bending down on the left to a yellow beacon pad (a receiver: its chevrons point out), with
two capsules in it -- red in the straight, yellow on its way down to the pad -- drawn as the game draws them, on brushed
steel plates. The game's floor is now concrete (below); the tile keeps its steel floor until it is redrawn.

History: the old tile was a screen grab of the whole board (busy at chooser size). The drawn ones
first had pipework that read wrong (on the lawn, zig-zagging, concentric bends) and then dropped it
for three carriers alone on slate, which at chooser size read as crayons (2026-10-30). The game now
draws glass tubes on steel, so the tile does too, with one tube, not a network. Its capsules are drawn as the game draws them (`make_thumbs.py` `_canister`, after `capsule_art.gd`: a canister seen
from above, steel caps, seal rings, the label band, two lamps in front, a soft shadow); until 2026-12-07 they were
side-view bullets with rubber rings, which the user found wrong. The tube (same day, "less boring", then "that line in the middle doesn't belong ... not pretty enough") is a clear
plastic duct lit from the top left, laid in from the right and bending down on the LEFT so its lit wall is the outer one
all the way round: the floor seen through it, darkened toward the walls; over the capsules a faint film, a lighter body
on the lit half, a broad shine along the lit wall and a glint where the bend faces the light, a bright rim on that side
and a dim one on the other, a few faint scratches; the duct's shadow and gathered light on the floor. A thin streak
offset diagonally (the first try) ran near the middle and crossed the tube in the bend. The floor under it (`_steel_floor`, "the background is a problem": it was small dark plates in an odd grid under a
dark blotch) is big brushed steel plates in staggered rows, bevelled, with domed rivets, faint scuffs and stains, under a
soft warm light from the top left that falls off to a cool shade.

## Look and sound (the 2026-10-25 pass)

- **The ground is a PLANT-ROOM FLOOR, not a lawn** (`level.gd` `_fit_ground_to_board` / `_draw_plant_floor`): drawn on
  the shared `GrassField` node (its draw replaced, its grass blades hidden), so the sizing, its place behind the board and
  `probe_lawn` all still hold. A lawn under the tubes was "not the most appropriate background for a pneumatic system"
  (user, 2026-10-25). **Since 2026-12-07 it is POURED CONCRETE, one shader** (`plant_floor.gdshader`; the user: "maybe a
  totally different background? a concrete floor with rivets and some texture?"): big slabs (150 units -- NOT a
  multiple of the 40-unit cell -- laid at 27 degrees to the board) split by quiet saw-cut joints (square slabs of
  exactly four cells put a joint along a duct every fourth row: "the grid lines match the ducts too much"; at 45
  degrees the joints through the open junctions read as the DOORS' diagonal bars), DARK warm grey (dark so the lighter tube network stands out: "we have somewhat of a contrast problem"), mottled, round grains of aggregate and small pits, faint trowel swirls, oil stains,
  a rare faint hairline crack; where the joints cross, a small bevelled steel plate with four domed rivets; a warm wash
  of light from the top left falling off to a shade; a new seed each board. It runs UNDER THE TUBES, which are
  see-through. Tried the same day: brushed steel plates after the chooser tile's floor ("still all very gray", even
  warmed). Before that the floor was drawn shape by shape with one plain plate under every tube and gate cell, because
  seams through the clear glass read as cross-sections inside it. The rim where an empty cell meets a tube
  (`empty_space.gd`) is a soft thin shadow, no longer a 4-unit black frame.
- **The tubes are worn plastic DUCTS with open JUNCTIONS** (2026-12-07, `tube_net.gdshader`, level `_build_tube_net`;
  see "The tube network" under Look).
- **Sounds** (`devtools/make_pneumo_sounds.py`; names in code kept): `motor` = MUSIC since 2026-11-09
  (`pneumo_ambient.ogg`, `make_ambient_sounds.py` `pneumo`: the tube post office as clockwork -- pizzicato, a ticking woodblock, a capsule's thunk, a marimba tune; -6 dB; it was a compressor hum and air, heard as noise), `dispatch` = a capsule loaded (a hatch and a pressure hiss),
  `swoosh` = a capsule launched (a pneumatic "pfft"), `door` = a junction valve turned (a short clack,
  the player's every move), `delivery` = a capsule arriving (whoosh, thud, ding), `explosion` = two
  capsules colliding (a hollow metal clang). The old set was a car engine, a car crash, a door creak,
  a bell and an arcade coin.

## Look (2026-10)

- **Capsules are sculpted** (`pneumo/scripts/capsule_art.gd`, 2026-12-24, `devtools/make_doors.py` -> `art/capsule.png`):
  pneumatic-post canisters seen from above -- a cylinder in the capsule's color, steel ends, rubber seal rings, two small lamps in its
  nose, a light band that rolls round it at a fixed rate while it moves. A sibling that copies the carrier's transform, so the
  bounce squash and the turn still apply.
- **Inside corners are rounded** outward by `FILLET_R` (6) into the empty cell (`pipe.gd` `fillet_corners`,
  `fillet_polygon`; neighbors trim their walls, `_trim`; the floor leaves the fillet plain). The empty cells' rim is drawn
  (`empty_space.gd _draw_rim`) and follows the fillets.
- **Lobbies were drawn twice** (added by `add_target` and again by the grid loop): `add_pipe` now
  skips a cell that already has a duct.
- **Open door**: the original bracket sprites (the user's pick after arcs, a hub and corner leaves).
- **Docks** are beacon pads (`scripts/dock_art.gd`); live senders/receivers never get orange or
  brown (`skip_color_idxs` + `DOCK_LOOKALIKE_COLOR_IDXS`), which looked like the idle docks.
- **Board size**: `init_sizes_odd()` and `buttons_height = 0`.

## The tube network (2026-12-07)

The user: the clear glass ("a faint tint, a thin bright wall") was the same in every cell -- "not something without
variations"; it could be plastic, with scratches. Then, with all of it under the capsules, "it looks like a big metal map
with dents, and the capsules travel on it instead of in it"; then the user's idea: plastic DUCTS only between the
junctions, the junctions open, so a capsule is seen in full color crossing a junction and inside plastic in a duct.

- **One shader for the whole network** (`tube_net.gdshader`): each tube cell hands it its outline as one texel
  (`pipe.gd net_bits`: walls, wall ends trimmed for a neighbor's rounded corner, rounded corners, corner posts, and
  bit 16 of g for a JUNCTION -- three or four ways out), so the outline is exactly the one the floor and the empty cells'
  rims are cut to. Each pixel finds its distance to the nearest wall, and the direction to the walls BLENDED by nearness
  (the nearest one alone flips halfway between two walls and creased every junction).
- **Two layers.** The BOTTOM (`TubeNet`, a rect just above the floor, baked with it by `StillGround`): inside a duct the
  floor seen through the clear plastic under a light cool LIFT (the plastic gathers the room's light), so the network
  is LIGHTER than the dark floor around it and still shows it (2026-12-07: "i want to see more stuff through the
  transparent ducts", then "a contrast problem" -- ducts, junctions and empty cells were all the same brown); a shadow inside the lit wall, light gathered
  on the far side; grime on the bottom along the walls, dust; outside, the tube's light shadow on the floor. In a JUNCTION
  the floor itself, open, under a fainter lift so the route reads as one path, a soft shade just inside its low steel kerbs (a dark tint and a steel bed there
  made every junction a black square: "why do we need those black squares?"). The TOP (`TubeTop`, a `DrawnOnce`
  rendered once per board, z 150 over capsules and doors, nothing over junctions or outside the tubes): a thin tinted
  film over the whole duct, thicker toward the walls; cloudy and faintly aged patches; milky smudges; long scratches
  ALONG the duct, in lanes that follow its bends, and short scuffs at any angle, each glinting by the way it runs, under a
  WEAR map (some stretches heavily scratched, some nearly new); the walls -- a bright edge chipped here and there, the
  plastic's thickness, a faint inner edge; a broad soft shine and two crisp reflected streaks along the duct, dulled where
  smudged; and where a duct meets a junction its CUT END, a band across the tube with a lit edge. A new board gets new
  wear (`seed`).
- **The capsule's shadow is soft** (`capsule_art.gd`: three widening layers, a little apart from it): a hard copy of its
  outline read as painted on the tube.
- Cost: the bottom is part of the baked floor; the top is one full-board picture a frame. The shader runs only when a
  board is built (and on a resize). Not measured on a phone yet.
- Kept quiet on purpose: the capsules, doors and gates are the game; a capsule's color must stay easy to match through
  the film (a thicker film shifts it).
- `pipe.gd` draws nothing now (it drew each cell's glass until 2026-12-07); the shared road sprites stay invisible.

## The main menu's poster

`scripts/menu_world.gd` (`main.gd` `menu_backdrop()`, extending the shared `scripts/menu_poster.gd`;
the shared `main_menu.gd` keeps only a slim panel at the foot): THE PNEUMATIC POST ROOM: glass tubes with brass collars across a teal tiled wall, a feed in from the edge to a brass JUNCTION whose dial turns (eased) to the next capsule's receiver before it arrives; the capsule (steel caps, a rolling label band) takes that branch and drops into its receiver, whose lamp flashes. Everything round is shaded SMOOTHLY (strips at even angles, colors blended at their edges -- stepped strips were "noticeable stripes"): the tubes, the collars, the capsules, the receivers' bodies, bells and feet, the torus of the valve wheel, the domed knobs. The receivers are split round the tubes -- the far half of the bell's lip and its dark mouth UNDER the tubes and capsules, the body with the near lip OVER them -- so a tube goes into the mouth and a capsule drops in. Every level ring opens by one rule (`_ring_k`: more the lower below the junction's eye level). The layout follows the height there is (`_lay`): every branch drops into its receiver (on the short desktop menu a branch once came up into a receiver and its capsule went on up out of it). The tube's side offsets keep one side through a bend (`_side`; flipping it twisted the tube); highlights follow the light round (`_lit_side`). The silver air pipe runs in from the right past its red valve wheel -- live, a hand working it: a turn one way, a pause, back the other (2026-11-18, the user) -- into the junction's housing; the gauge sits over the feed only where there is room under the title.
Made up, never the board: the menu also opens mid-game.

WHAT NEVER MOVES IS BAKED (2026-11-17): the wall, the tubes' backs and the front (glass, junction housing, receivers, gauge, valve) are still layers (`menu_still_<0..2>_<m|d>.webp`); live are only the capsules and, over everything, the dial's pointer, the gauge's needle, a receiver's lamp when it flashes, and the steam (`_draw_over`). Redrawn every frame it cost 29 ms a frame; now 16.

## Audio (2026-11-19)

its menu was SILENT -- the loop is registered as "motor", which `globals.gd` now names in `menu_ambient_names`; the MENU has its own loop (`art/sounds/pneumo_menu_ambient.ogg`, `devtools/make_ambient_sounds.py` `pneumo_menu`): the game's music with the poster's world in front -- capsules whooshing and landing (often), a stamp, the desk bell.

## Menu poster frame rate (2026-11-19)

To hold 60 fps on a mid-range phone (see CLAUDE.md, "Menu frame rate"): the over layer is three: `_over` (the dial's pointer, the wheel's spokes, the gauge's needle -- live), `_over_still` (the brass knobs, the dial's and gauge's glass, the wheel's rim -- drawn once), `_over2` (the rim's mark, the lamps' flashes, the steam -- live); `_draw_over(d, part)`.

Each capsule is ONE mesh per hue (`_capsule_mesh(hue)`: the shaded body, caps and label band as an ArrayMesh built once), drawn with the capsule's transform (`draw_set_transform_matrix(Transform2D(dir, n, p))`), not its few dozen shapes every frame.

The junction dial's marks and pointer use a FIXED FAN (`_branch_angle`: the leftmost receiver's branch at seven o'clock, the middle at six, the rightmost at five, by the receivers' x). It took each branch's heading 60 units out of the junction; on the phone's taller layout all three still run straight down there, so the marks overlapped and the pointer barely moved (2026-11-19). The marks are in the still layer: re-bake the stills (`make_menu_stills.gd`) after changing them.

## Animations bound to their node (2026-12-06)

Every animation this game starts through `MainGlobals.make_tween()` is bound to the node it animates
(`.bind_node(self)`; a spent sender's dimming to the gate, which now runs it itself). The tweens run on the scene root, and their closing code touches the animal -- in
Wolves an animal freed in the middle of one crashed the whole app (signal 11). Bound, a tween stops with its node.
Nothing visible changed; the game was played after the change by the level bots with no errors.

## Speed (2026-12-06)

At level 6 the game ran at ~32 fps on a laptop's Intel graphics (14,100 draws a frame, 86% of frames over 25 ms), and the
bounce's few frames of squash fell between frames -- "the squishing is gone". The lawn, the tubes and the empty
cells are now drawn once per board (`level.gd` `_bake_ground`, `scripts/still_ground.gd`), and each door is one quad
(`scripts/door_art.gd` draws each look once). The doors stay LIVE: baked with the board, every tap rebuilt the picture,
two slow frames a tap. Now ~900 draws, 0.3% slow frames, none at a tap. `devtools/bot_players/pneumo.gd` taps a random
door every 1.5 s for the harness's play mode.

**One record for every level (2026-12-24).** The level's record is saved the moment it ends (`game.emit_sig_level_is_done`
right after the verdict), won or lost. A play that ends because its allowance or its clock ran out is marked NOT PASSED like any other
(`on_game_is_done` -> `note_level_result`); it used to say neither. Leaving to the menu after the end no longer saves
that level a second time (`_did_per_level_save` is set in `on_game_is_done` too).
