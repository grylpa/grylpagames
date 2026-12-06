# Pneumo — design

"Manage your pneumatic tubes deliveries." Capsules travel a network of tubes by themselves. Each
belongs at one particular receiver, and the player routes them there by turning **doors** at the
junctions. Two capsules that touch destroy each other.

Same skeleton as `deliverem` and `parkem`; the distinguishing rule is the collision.

## Files

```
pneumo/
├── scripts/
│   ├── globals.gd       PneumoG autoload: num_packets, starting_level
│   ├── level_config.gd  PneumoLevelConfig: 9 levels, every per-level number
│   ├── collision_icon.gd  PneumoCollisionIcon: the crash counter's icon, drawn
│   ├── main.gd          orchestrator, HUD wiring, scoring
│   ├── level.gd         board generation, dispatch, doors, delivery, collisions
│   ├── agent.gd         a capsule: glides tile to tile, carries a transaction_id
│   ├── door.gd          one junction door: three rotations
│   ├── target.gd        a sender or receiver
│   └── pipe.gd / empty_space.gd   board tiles
└── scenes/  main, level, agent, player, pipe, empty_space, target, door
```

## Doors

`on_clicked_door()` cycles a door 0 → 1 → 2 → 0. In `tick()`, a capsule entering a tile with a
turned door has its heading rotated ninety degrees — which way depends on the rotation and on the
heading it arrived with. With no door, or an open one, the capsule carries straight on, turning at
a dead end and reversing if boxed in.

Unlike parkem's hatches these do **not** time out; a door stays as the player left it.

**A door turns whenever it is tapped** (2026-11-12, as in Valet). It used to refuse while anything was
in or entering its cell (`scripts/door_guard.gd`), and a steady stream could keep the one door that
mattered locked, leaving a round unsolvable. Now a capsule COMMITS to the door as it enters the cell -- its
`door_at` / `door_type` metas, set in `tick()` -- and leaves by that same setting, so a door turned under
it no longer re-routes it mid-cell; only those that enter afterwards take the new way. Only the head
reads a door (the body follows its trail). The corner it plans as it enters (`turn_dir`) is therefore always the
one it takes.

**Arriving drives INTO the dock** (`agent.drive_into_dock`, 2026-11-12, as in Valet): the capsule whose head
reaches the cell before its dock goes on at `DOCK_SPEED_K` (2x) to that cell's center and straight
into the dock; every part follows the trail and fades and shrinks only as it crosses the dock's mouth
(`_fade_into_dock`; the joining line is cut at the dock's center), and it is removed once its last tube is in.
It used to stop dead and shrink and fade where it stood. An arrived capsule is never in a crash. The capsule's drawing (`capsule_art.gd`) now follows its
carrier's alpha as well as its scale, so the fade shows.

## Capsules

`add_agent_at()` sends a capsule with a `transaction_id`; `find_closest_target()` marks a sender,
and a receiver carrying the same id is the destination. `get_adjacent_target_id()` only returns a
match when `agent.transaction_id == target.transaction_id`, so passing any other receiver does
nothing at all.

Two outcomes:

- **Delivered** — adjacent to its own receiver: `game.dec_packet()`, and the level is won when
  `packets_left` reaches 0.
- **Collided** — `check_agent_collisions()` marks both capsules hit, plays the explosion, and two
  seconds later resets both transactions so they have to be sent again.

**The capsule starts coiled inside its dispatcher** (`seed_in_dock`, 2026-11-12, after Detour): at spawn the
trail is laid straight back through the dispatcher, so every tube has its place and heading from the
first move and slides out in turn; a part still behind the dispatcher's center waits there, hidden
(`_hide_in_dock`). Before, a part only appeared once the head had driven far enough to lay a trail for
it -- a gap, then the part popping in with its link. The trimming of the trail keeps the seeded stretch
while any part still needs it. The waiting stops for good once the whole capsule has come out
(`_out_of_dock`): "behind" is measured across the dispatcher's whole edge line, and in Detour a creature
going into a dock on that same edge was counted as back inside, its link stretched across the board.
**Each tube stays UNDER the dispatcher until it has itself passed the mouth** (`_hide_in_dock` sets an
effective z under the gates' 100 while it is within half a tile and half a tube of the center): the
capsule rises above the gates once its HEAD is clear (`_rise_above_gate_once_clear`), which lifted the
tubes still in the mouth over the dispatcher too.

**A waiting capsule turns in place** (`capsule_art.gd`, `IDLE_ROLL_PER_S` 0.6, 2026-11-12): its band
only turned with travel, so a capsule waiting in the mouth to be thrown sat dead still. Not while the
game is paused.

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

## The capsule train

A capsule is a head plus one tube per packet it carries (five at level 9), with `Skeleton` drawn
through them. The tubes come from `scenes/tube_animation.tscn`.

**Z order — everything here is RELATIVE.** A child's effective z is the agent's plus its own, and
the agent sits at `Z_IN_GATE` 90 / `Z_ON_BOARD` 110, so a child written as `z_index - i - 1` came
out at 179, not 89. Measured effective values, which are the ones that matter:

| | effective z |
|---|---|
| `Skeleton` | 70 |
| tubes | 89, 88, 87, 86, 85 |
| head | 91 (from the scene's `z_index = 1`) |
| dispatcher | 100 |

The head keeps the 1 the scene gives it — that is what holds it under the dispatchers. `Skeleton`
is a flat `-20` (it used to be `z_index - 10`, effective 170, drawing over the head *and* the
dispatchers) and tube *i* is `-(i+1)` (it used to be `z_index - i - 1`, effective 179, drawing over
the dispatchers). Setting the head to `z_index` instead is wrong: it lands at 180 and the whole
train covers the dispatchers.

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

**The tubes' sprites keep the 24-frame rolling animation of the head** (`art/tube_anim_frames.png`, a 180x100 atlas of 24 30x25 frames) -- hidden under the drawn canisters (see Look) --
staggered a third of a cycle apart with `((i+2) % 3) * 8`; a third of 24 frames is 8, which is what
the old `(i+2)%3` did over 3.

**The trail.** `time_back_positions` stores raw (unrounded) positions, and
`pos_back_along_trail(dist)` returns the point exactly `dist` back, interpolating inside the
segment it lands in. **It measures from the head's live `position`, not from the newest
recorded sample.** A sample is only appended when the tile target changes, so on the frames in
between the newest sample is stale and every follower lands at the wrong offset, snapping back
the next frame: the lead tube's gap was breathing between 33.5 and 34.0 px while the head
advanced smoothly. Anchored to the head it holds 34.0 exactly. `back_total_len` is only advanced when a sample is actually appended.

**`next_transaction_id_idx` is reset wherever `transaction_ids` is rebuilt.** The list is rebuilt
per level from `ntargets`; a cursor left at the previous level's position indexes past the end of a
shorter list, which crashed `add_agent_at()` on playing level 9 and then level 1.

**The dispatch stays on the `GameTick` timer.** Unlike delemfp and deliverem, `tick()` here does
**not** gate itself on `major_tick_time_ms` -- the check at the top is commented out -- so calling
it every frame runs the whole body three times as often and makes the capsules jerky even on
level 1. Do not move it to `_process` without restoring that gate first.

**No stop between tiles** (2026-11-12, "the whole capsule chain moves in jumps", level 9). Two causes,
measured over level-9 runs (stalled frames 7-13% before, 1% after -- those left are the bounce's
deliberate squash):
- The next leg came only on the 50 ms `GameTick`, so a capsule that finished one between ticks stood
  still until the next: at 4x a leg is ~150 ms. Now a finished leg emits `sig_leg_done` and the level
  runs `tick()` at once (`_on_agent_leg_done`, same guard as main.gd's); each agent is still gated by
  its own `need_to_major_tick()`, so this is not the every-frame tick warned about above.
- Even then the frame the leg ran out stood still (it only asked). The hand-over now happens at the
  START of that frame, before the move, and the new leg's clock is backdated to when the old one was
  due (`_leg_start_ms`, at most `MAX_LEG_CATCHUP_MS` = one frame, Delemfp's lesson).

**No turn at a bounce: an ELASTIC CHAIN, then it backs up** (2026-11-12, "there shouldn't be a 180 turn
-- some elastic reaction"; then "all body parts should bounce, in order").
- **Contact.** A capsule turned back runs on until its NOSE meets the face it hit (the cell's edge, less
  `PneumoCapsuleArt.LEN`). It used to start bouncing at the cell's center, short of the receiver.
- **The bounce is a small simulation along the track** (`start_bounce`, `_sim_step`): the head and every
  tube are equal masses, all coming on at the capsule's speed (never less than `SIM_MIN_SPEED` 260 px/s,
  so a slow one's bounce shows), with TWO kinds of spring: the LINKS are soft (`SPRING_K` 500), so the
  chain closes up until the tubes touch end to end and every link is gone; the TUBES are firm but
  squishy (`CONTACT_K` 4000): past touching, a part -- and the part at the face, pressed into it -- is
  squashed only by how far it is pressed in (`_set_squash`, along its own axis, at most to
  `MIN_ALONG` 0.6), so the ends stay together. The compression runs down the chain and it springs back
  out. Squashed by its springs' compression instead, a tube shortened while its center closed up only
  a quarter of the spacing, and the links came out no shorter than at rest. Measured at level 9: centers
  close to 27.6 px (rest 34, touching 30), parts squashed to 0.81 of their length. It ends once every part is moving
  back and the spacing has settled; leftover spacing eases out over `POST_RELAX_MS`. The level's clock is
  held meanwhile, and the backing-up leg it set is started fresh at the end (`_end_sim`). Two versions
  before it: the whole chain closing up at once (read as a train reversing), and a fixed timeline -- each
  tube sliding in at constant speed and stopping dead, the head held a third of a second -- which did not
  look natural. At 2600 the springs compressed 3 px at 150 px/s: a rigid rod.
- **A lone capsule (no tubes) meets the face at its OWN speed, on a softer face** (2026-12-06, the user: good for the
  chains, "not for a single level 1 tube"): with nothing behind it to keep it pressed in, the tubes' `CONTACT_K` gave it
  ~40 ms at 0.81 -- two frames. Raising its impact speed to show it made it lurch into the face and drop back to its
  pace after ("the tube jumps ahead before the bounce ... some jump after"). Now the face's stiffness is worked out from
  its speed, `(v / SINGLE_SQUASH_PX)^2`, so it is pressed in 5.2 px (0.65 of its length) at any speed -- ~0.3 s at level
  1 -- with no damping (`SINGLE_DAMP` 0), so it comes off exactly as fast as it came in. Two more jumps went the same
  day: the bounce now takes the very frame the level sets it (the ordinary move ran on the new leg for a frame first, a
  hitch), and a capsule backing past the end of its trail (just let out, into its own dispatcher) goes on straight back
  (`_retreat`) instead of standing still while it squashed and then jumping. Measured: frame steps of 0.93-1.08 px all
  through the bounce.
- **A slow chain plays the same bounce in slow motion** (2026-12-06, the user: "some multi chain tubes also have this
  jump. not all"): every chain was hit at `SIM_MIN_SPEED` (260 px/s) whatever its pace -- up to 4x its speed at level
  6, a lurch in; the fast ones, already at or over it, did not jump. Now it meets the face at its own speed, with every
  stiffness scaled by `(v / SIM_MIN_SPEED)^2` and every damping by `v / SIM_MIN_SPEED` (`_k2`, `_k1`): exactly the same
  motion -- depths, squashes, the wave down the chain -- only slower. At or over 260 px/s nothing changes.
- **Then it picks up speed, smoothly** (same day): the dampers soak up much of the rebound, so a chain came off at a
  third of its pace and the next leg snapped it to full speed -- the jump after. Once the chain has settled, each part
  speeds up over `LAUNCH_S` (0.12 s) to exactly the next leg's speed (`_leg_speed`) and only then hands over. Out of its
  own dispatcher the head can be two cells short of its target: that leg is given the time its length needs at the
  ordinary pace (`_end_sim`); in one tick it went at double speed. Measured over 87 bounces at levels 1-9: the change
  in speed from one frame to the next through a bounce is no bigger than in ordinary travel.
- **Then it backs up**: `reversed` is set and the level sends it back through the cells it came by (the
  agent's `cells`, appended on every forward move; no door is read while backing up), its nose still to
  the wall (`angles[0]` faces against the motion) and its last tube leading. The head moves back along
  its own trail (`_retreat`, each leg as long as the trail to the next cell's center, `_trail_dist_to`),
  so every part slides back along the path it laid: nothing turns and nothing passes through anything.
  The trail is kept `TRAIL_KEEP_PX` (4000) past the capsule's length for this.
- **Backing into its own dispatcher it BOUNCES OFF ITS EDGE**: its last tube leads, so that is what meets
  the dispatcher's face; when it would within the coming leg (`room_to_sender`), the level starts the
  same simulation the other way round (`start_tail_bounce`: the face ahead of the LAST tube, the wave
  running tail to head) and turns it to go forward again by the ordinary rules. It first slid into the
  dispatcher and came out again, the tubes passing out past the board's edge. Measured: the leading
  tube stops 1.0-1.5 px short of the face.
- **It never backs INTO its dispatcher** (2026-12-06, the user: some tubes "only bounce after reaching the center of a
  target instead of on its edge"). Three ways it did: a leg backing up was as long as the trail to its nearest SAMPLE,
  and the stretch seeded back through the dispatcher is one long segment -- it went on to that segment's far end
  (`_trail_dist_to` now finds the nearest point ON the segments, the first along the trail); a leg backing up is never
  longer than the room to the dispatcher's face (`_rev_leg_len`, at the bounce and again when the bounce ends); and one
  that bounced RIGHT OUTSIDE its dispatcher was sent back into it (the cell behind was the dispatcher: it now stays
  in its cell and its last tube bounces off the face next tick). Past the end of its trail it backs along the
  dispatcher's line (`_retreat`). Where the trail passes a cell twice (a door's curve out of the dispatcher, the seeded
  stretch under it) the FIRST pass counts; a chain still packed up from a bounce is allowed for (its last tube backs
  further as it spreads out); and the last tube's bounce starts only within HALF a cell of the face (within a whole
  cell it could still be on a door's curve, and the bounce slid it straight off the curve). Measured over 212 bounces
  at levels 1, 2, 3, 4 and 6: every one meets the face at its edge (the squash's own 3.6-5.2 px the deepest).
- **A door that turns it toward a gate one cell on takes the SAME wide turn as every door** (2026-12-06). A tight turn
  inside the door's own cell was tried that day for these (the corner doors) and taken back: the capsule went over the
  flap and turned nearly on the spot ("for other doors, the tubes slide smoothly ... on one side of the diagonal without
  ever touching it"). With one cell of room there is no space to come out level BEFORE the wall: the wide turn (radius a
  tile) is level exactly as it touches -- traced: the heading follows the curve within 1 degree and is 0 in the frame the
  bounce starts -- and a tighter one would scrape the flap (at a tile's radius the capsule, 21 wide, clears the flap's
  line by ~6 px). After the bounce it backs round the same curve. Only a door that turns it into a side with NO pipe at
  all (`knock`, level `tick`) gets the tight quarter turn in its own cell (`_knock_path`), since the wide one would end
  inside the wall.
- **After a bounce, the leg is planned again from where the head is** (`_end_sim`) -- toward the CELL the level asked
  for (`_leg_p`, with its turn and knock), and with the way it travels taken from its direction, not the exact line to
  the cell's center (2026-12-06; the user set the four corner doors of level 1 to close their corners and followed one
  capsule shuttling: one trip took the curve, the next ran two straight diagonals and hit the wall tilted 22 degrees,
  the next went straight over the door and turned on the spot. The plan was made again toward the curve's MIDPOINT, and
  a head half a pixel off its line failed the right-angle test and took no curve). Now ten trips in a row follow the
  same path within half a pixel, the heading follows the way it goes, and it is level as it meets each gate.
  Planned at the bounce, a curve through a door started from where the head stood then; and when the rebound carried
  the head PAST the leg's target, that leg is counted done and the next asked for at once -- driven back
  to it, the head turned round to face it and round again for the leg after. A frame with no movement
  sets no heading (`angle_to_point` of a point to itself is 0, which swung the head toward the right).
- **One capsule at a time, for trying things out**: `PneumoLevelConfig.ONE_CAPSULE_AT_A_TIME` (false)
  holds the dispatch until the board is empty.
- Before all this the head was turned round at the deepest point of the squash and each tube ran on to
  the wall, spun 180 degrees in one frame and came back through the tubes still arriving.

**A spent sender is DIMMED, not see-through** (level `activate_transaction`, 2026-11-12): faded to 40%
alpha, the gate's drawing (`scripts/dock_art.gd`, overlapping shapes) showed its inner parts through
itself -- a block at the mouth that sat there long after the capsule had gone. It goes to a darker,
opaque `Color(0.5, 0.5, 0.5)`.

**Top speeds came down** (`level_config.gd`, 2026-11-12, "the fastest trains in level 9 are way too
fast"): `max_speed_scale` 1.0 / 1.2 / 1.4 / 1.5 / 1.6 / 1.8 / 1.9 / 2.0 / 2.2 (it climbed to 3.0 at
level 6 and 4.0 at level 9). A capsule's color tells its speed band, so the bands followed: below 1.3,
below 1.75, above (they were 1.8 and 2.6, and the third color would never have shown).

**The roll does not speed up with the capsule** (`capsule_art.gd`, `ROLL_PER_S` 1.6): the band turned
by the distance traveled, so a level-9 capsule at 4x spun about nine turns a second and strobed. It now
turns at a fixed rate whenever the capsule moves. The tubes' heading is eased at the head's `TURN_SPEED`
(a right angle in 0.12 s at most, `set_rots`); it came straight off the trail and could snap.

## Known, measured, unfixed

Measured at level 9 with five packets over ~1400 frames: the lead tube still steps backwards
**twice**, by up to 0.67 px (it was 6 times at up to 1.02 px before the lookup was anchored to the
head). The head never does. Whether the two that remain are genuine bounce reversals rather than
jitter is not settled.

## Difficulty

Every per-level number lives in `pneumo/scripts/level_config.gd` (`PneumoLevelConfig.LEVELS`), read
by `increase_difficulty()` through `get_level()`. It used to be a `match level:` ladder inside
`level.gd`, with a `LEVELS` array next to it that stated `rounds: 1` nine times and was read by
nothing but the menu slider's range.

| key | meaning |
|-----|---------|
| `time_between_dispatches_ms` | gap between capsules being sent in |
| `num_more_packets` | extra body segments on each capsule — how LONG it is |
| `max_speed_scale` | fastest a capsule may move |
| `allowed_collisions` | crashes allowed before the game is over |
| `min_deliveries` | capsules that must be landed for the level to be PASSED |
| `level_time` | seconds the level lasts |

The board grows with the level (`9 + level * 2`, less on mobile), which is not in the table.

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`time_between_dispatches_ms` x0.94 a step (to 1300), `min_deliveries` +1 a step (to 16), `max_speed_scale` x1.03 a step (to 2.8). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
there says "This is the top level: the next one is a step harder." `min_deliveries` is read through the wrap at the level's end too, so the pass test asks what the level asked.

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

A collision already cost score and time through the shared `score_for_collision` default
(`[-1, -10]`); what it did not do was ever end anything.

**A crash during the TUTORIAL spends nothing.** The tutorial's own text names a collision as
something that happens there ("Both capsules were destroyed"), so without the exemption a fumbled
lesson ends the session mid-caption — which is exactly what the tutorial probe caught.

`_deliveries` counts what the player landed in this level. Nothing ENDS on it; it is what the gate
reads, and it is the first row on the level card next to how much of the allowance the crashes took:

```
Delivered: 3 of 5
Crashes:   2 of 4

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

`agent.gd::_process` runs its auto-start delay and its tile-to-tile interpolation against the
**wall clock**, not a Tween — so it does not stop when the game pauses. `_process` therefore pushes
both baselines forward by the paused duration: a capsule holds still mid-tile while a caption, the
help screen or a popup is up, and resumes without jumping.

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
  `tutorial_receiver_pos`, `tutorial_next_door_pos`.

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

The capsule's head is drawn from `_head_angle`, which chases the logical heading rather than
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
  a heading change while the capsule was at rest still snapped.
- **The first heading of a capsule's life is not a turn.** `_head_angle_set` seeds the drawn angle
  outright the first time it is known, in `set_rot()` as well as on the first eased frame — otherwise it swings into place in full view as it
  appears.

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

`art/game_screen_200.png` is **drawn** (`devtools/make_thumbs.py`, `pneumo()`), not grabbed: ONE glass
tube on the game's riveted steel plate, coming in from the left and turning down on a wide radius (the
rounded junctions `pipe.gd` draws) to a yellow beacon pad (a receiver: its chevrons point out), with
two carriers riding in it -- red in the straight, yellow on its way down to the pad -- and the glass's
sheen and highlight drawn over them. The carriers are the realistic ones (`_carrier`: a cylinder with
rounded, slightly pointed noses and a dark rubber wear ring at each end, shaded as one cylinder).

History: the old tile was a screen grab of the whole board (busy at chooser size). The drawn ones
first had pipework that read wrong (on the lawn, zig-zagging, concentric bends) and then dropped it
for three carriers alone on slate, which at chooser size read as crayons (2026-10-30). The game now
draws glass tubes on steel, so the tile does too, with one tube, not a network.

## Look and sound (the 2026-10-25 pass)

- **The ground is a PLANT-ROOM FLOOR, not a lawn** (`level.gd` `_fit_ground_to_board` /
  `_draw_plant_floor`): dark steel plates in staggered rows, each a shade lighter or darker, lit along
  its top-left edge, with seams, corner rivets and a faint brushed sheen. It is drawn on the shared
  `GrassField` node (its draw replaced, its grass blades hidden), so the sizing, its place behind the
  board and `probe_lawn` all still hold. A lawn under glass tubes was "not the most appropriate
  background for a pneumatic system" (user, 2026-10-25). **The plating shows only in the gaps:** under
  every tube and port cell the floor is one plain plate, so the glass shows clean steel -- seams and
  rivets crossing the transparent ducts read as confusing cross-sections inside them. The floor is
  redrawn once the board is built (`create_board`), so the plain plates follow each new board.
- **The tubes are clear glass guides** (`pipe.gd` `_draw_tube`): the floor shows through a faint tint
  (the fill is the whole tile, so tiles join into one tube with no seams), and only the walls are
  drawn -- a thin bright line along each side with no tube beyond it and a soft sheen just inside it,
  mitered at bends, with a small joining piece at an inside corner. The shared road sprites are kept
  for their shape and made invisible (`self_modulate`). History: asphalt with a dashed line and thick
  stone walls; the sprites painted flat gray with thin walls ("just blocks of gray"); shaded opaque
  tubes with couplings and junction boxes ("way too distracting -- we need to remember the game",
  user 2026-10-25). Keep it quiet: the capsules, the doors and the ports are the game.
- **Sounds** (`devtools/make_pneumo_sounds.py`; names in code kept): `motor` = MUSIC since 2026-11-09
  (`pneumo_ambient.ogg`, `make_ambient_sounds.py` `pneumo`: the tube post office as clockwork -- pizzicato, a ticking woodblock, a capsule's thunk, a marimba tune; -6 dB; it was a compressor hum and air, heard as noise), `dispatch` = a capsule loaded (a hatch and a pressure hiss),
  `swoosh` = a capsule launched (a pneumatic "pfft"), `door` = a junction valve turned (a short clack,
  the player's every move), `delivery` = a capsule arriving (whoosh, thud, ding), `explosion` = two
  capsules colliding (a hollow metal clang). The old set was a car engine, a car crash, a door creak,
  a bell and an arcade coin.

**Corners join** (`_draw_curb` / `_draw_kerb` / `_draw_walls` in `pipe.gd`): on a bend the two strips are mitered on the 45-degree diagonal, and at an inside corner (two open sides, but no tube across the corner) the tile draws the small corner piece joining its neighbors' strips, lit edge and shadow carried round; `set_rot` records the diagonal neighbors (`_diag`). Plain full-length strips, the first version, overlapped on bends and left a square hole at every inside corner.

**The walls are thin**: a 1.5 px strip and a 4 px shadow. At 3 px with an 8 px shadow they were thick and distracting (user, 2026-10-25).

## Look (2026-10)

- **Capsules are drawn** (`pneumo/scripts/capsule_art.gd`): pneumatic-post canisters seen from
  above -- a cylinder in the capsule's color shaded across its width, steel end caps cut from its own
  outline with dark seal rings, a light band that rolls round it at a fixed rate while it moves; the lead
  capsule has two small lamps in its front cap. A sibling that copies the carrier's transform, so the
  bounce squash and the turn still apply.
- **Ducts**: inside corners rounded outward by `FILLET_R` (6) into the empty cell (`fillet_corners`,
  `fillet_polygon`; neighbors trim their walls `_trim`; the floor leaves the fillet plain), a soft
  highlight stripe along each duct's axis so it reads as a tube. The empty cells' rim is drawn
  (`empty_space.gd _draw_rim`) and follows the fillets.
- **Lobbies were drawn twice** (added by `add_target` and again by the grid loop): `add_pipe` now
  skips a cell that already has a duct.
- **Open door**: the original bracket sprites (the user's pick after arcs, a hub and corner leaves).
- **Docks** are beacon pads (`scripts/dock_art.gd`); live senders/receivers never get orange or
  brown (`skip_color_idxs` + `DOCK_LOOKALIKE_COLOR_IDXS`), which looked like the idle docks.
- **Board size**: `init_sizes_odd()` and `buttons_height = 0`.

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
(`.bind_node(self)`; the level's dimming of a spent sender to that sender). The tweens run on the scene root, and their closing code touches the animal -- in
Wolves an animal freed in the middle of one crashed the whole app (signal 11). Bound, a tween stops with its node.
Nothing visible changed; the game was played after the change by the level bots with no errors.

## Speed (2026-12-06)

At level 6 the game ran at ~32 fps on a laptop's Intel graphics (14,100 draws a frame, 86% of frames over 25 ms), and the
bounce's few frames of squash fell between frames -- "the squishing is gone". The lawn, the glass tubes and the empty
cells are now drawn once per board (`level.gd` `_bake_ground`, `scripts/still_ground.gd`), and each door is one quad
(`scripts/door_art.gd` draws each look once). The doors stay LIVE: baked with the board, every tap rebuilt the picture,
two slow frames a tap. Now ~900 draws, 0.3% slow frames, none at a tap. `devtools/bot_players/pneumo.gd` taps a random
door every 1.5 s for the harness's play mode.
