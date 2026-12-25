# Valet (folder `guidem`) — design

"Deliver all the cars to the parking spots." Cars drive themselves out of the orange docks round the
edge of a street grid; the player never steers them. What the player controls is the **junctions**:
tapping one turns its door, and a car driving through a turned door is deflected ninety degrees.
A car that reaches a teal parking dock is parked. Two cars that meet crash, and a level can take only so many
crashes (the two crashing cars in the top strip).

Display name **Valet** since 2026-09-28; it was "Guidem", which the folder, the autoloads
(`GuidemG`, `GuidemLevelConfig`), the save files and the backend keys (`"Guidem"` in `BE` calls)
still carry -- renaming those would orphan players' saved scores.

## Files

```
guidem/
├── scripts/
│   ├── globals.gd        GuidemG autoload: num_packets, starting_level, the GenericGameUtil
│   ├── level_config.gd   GuidemLevelConfig: the per-level table (see below)
│   ├── main.gd           orchestrator: menu, HUD, instructions, score rows
│   ├── level.gd          board, doors, dispatch, driving (tick), parking, collisions, camera
│   ├── agent.gd          one car: head, body segments, trail
│   ├── door.gd           a junction's door (3 positions)
│   ├── target.gd         a dock: orange = where cars come from, teal = parking
│   ├── pipe.gd / empty_space.gd   a road tile / a non-road tile (draws walls against roads)
│   ├── player.gd
│   ├── crash_icon.gd     the crash allowance's icon in the top strip (two of the game's cars hitting head-on, Pneumo's icon adapted)
│   └── tutorial.gd       the coached tutorial (see main/docs/tutorials.md)
└── scenes/
```

## The board

`create_board()` in `level.gd`:

- **Roads** are every interior cell on an even row or an even column, so the board is a grid of
  streets with a road-less square between every four junctions.
- **Docks** sit on the four edges, one at every even row / column: left and top docks are all
  orange (cars start there); on the right side the docks below the middle, and on the bottom those
  right of the middle, are **teal** (`destination_type` 1, parking); the rest are orange. Each dock's
  **lobby** is the road cell just inside it.
- **Doors** go on every cell with three or more road neighbors. One in the outer two rings of
  cells, or in a corner zone, is fixed straight (`door_type` 0); the rest start at a random one of
  the three positions.

**The board size must be ODD in both directions.** With roads on the even rows and columns, an odd
size ends every side on a row of short stubs, with the docks beyond them. An even size puts the
last full road right against that side's docks -- which is what the bottom row looked like on
desktop from level 5 until 2026-09-28: the desktop screen holds 16 rows, and levels 5+ (17 and up)
were cut to 16. `_fit_board_to_screen()` now applies the level's size, lets `init_sizes()` cap it
by the screen, and if the result is even in either direction takes one off and fits again (so it
stays centered). Desktop levels 5-9 are therefore all 17x15; a phone holds 17 columns and up to
25 rows, so there the board keeps growing in height.

## Moves every frame, steps chained (2026-12-06)

The user: the actors' motion was "not very responsive". Now the level's `tick()` runs from `main._process` every frame (`main.process_priority = 100`, so after the actors' own updates), not from the 50 ms `GameTick`, which now keeps only the clock and the saves; and a step that follows on from the last one is CHAINED -- `set_target_pos` starts it at the last one's end point and END TIME (and the next is due a step after that), and the last frame of a step lands exactly on the cell. Before, a step began when the level got round to it, a frame or more late: a held frame at every cell. Held frames (BOT_HELD, idle level 1): 2.8% -> 0%.

## Driving

`tick()` moves every car one cell per major tick. At a door it turns by the door's position
(`door_type` 1 or 2 deflect ninety degrees, left or right depending on the direction of travel);
elsewhere it goes straight, or turns where the road turns, or turns back at a dead end. A car next
to a teal dock of its own type parks (`game.dec_packet()`); when `packets_left` reaches 0 the level
is won. `check_agent_collisions()` crashes any two moving cars closer than a quarter tile.

**The crash allowance** (2026-12-06, the user: "i dont see a penalty when two cars collide"). A level has
`allowed_crashes` (3 to 9, growing with the level); the top strip shows what is left beside the cars-to-park counter, under TWO OF THE
GAME'S CARS HITTING HEAD-ON (`crash_icon.gd`: the strip's own car, `art/engine_icon.png`, twice on a diagonal, one
repainted red, a burst between their crumpled fronts -- Pneumo's crash icon, `pneumo/scripts/collision_icon.gd`, adapted
and copied; a road warning sign drawn from scratch came first and the user preferred Pneumo's; baked once in code at 64 px, shown at 40, the car's size, through
`hud.set_lives_icon` + `hud.show_tally`, Ants' way; the HUD scene puts both counters at the strip's center, so `main.gd`
moves the cars left and the crashes right by `STRIP_PAIR_SHIFT` -- until then the crash count was hidden under the cars'). Each crash takes one (`level.gd` `_count_crash`, counted BEFORE
`collision` is emitted so the strip shows the new number); the crash that brings it to 0 ends the level failed --
dispatch stops, and `main.gd` `_on_level_crashes_used_up` ends the play (`game_is_done(false, false)`, the Game Over
the clock gives). The tutorial never counts crashes. A crash still costs a point but no longer 10 s of the clock
(`game.score_for_collision = [-1, 0]`): that cost was the only one, and nobody noticed it.
Why: the level bot (`devtools/bots/REPORT.md`) found that cars left alone wander into docks, and with 3 to park
doing nothing passed 20 of 36 runs. With more cars to park and the allowance, doing nothing fails every level
(78 of 78 runs, idle and random taps; it parks 0-4 cars before the allowance runs out).
**How the numbers were set** (2026-12-06; nobody had time to play-test them): a steering player
(`devtools/bot_players/guidem.gd`) that follows every car to its next door and sets it toward the nearest free bay
played every level at three skills -- good (3 taps a second, looking 6 cells ahead), fair (2, 4), slow (1.2, 3) --
with crashes NOT counted, to see how many each needed to park them all: the good one 0-1 on levels 1-5 and up to 8 on
8-9, the fair one 0-2 on 1-5 and 3-9 on 6-9, the slow one up to 15. Each level allows a little more than the fair
player's usual count: 3, 3, 4, 4, 4, 6, 7, 8, 9. With crashes counting, the good player passed all 16 runs of levels
6-9, the fair one 7 of 16 there, and doing nothing still failed every level. To rerun: `probe_bot_play.tscn
-- guidem <level> play` with `BOT_TAPS_PER_S` / `BOT_LOOK_CELLS`, and `BOT_FREE_CRASHES=1` to lift the allowance.

**A door turns whenever it is tapped** (2026-11-12). It used to refuse while anything was in or
entering its cell (`scripts/door_guard.gd`), and in a busy round a stream of trains could keep the one
door that mattered locked: rounds became unsolvable. Now a train COMMITS to the door as it enters the
cell -- its `door_at` / `door_type` metas, set in `tick()` -- and leaves by that same setting, so a
door turned under it no longer re-routes it mid-cell (the old reason for the guard); only the trains
that enter afterwards take the new way. The carts follow the engine's trail, so only the engine ever
reads a door. (For a moment the door can stand at its new angle while a train crosses it the old way.)

**Parking drives INTO the dock** (`agent.drive_into_dock`, 2026-11-12). The car that arrives (its
engine in the cell before its dock) drives on at `DOCK_SPEED_K` (2x) to the center of that cell and
straight into the dock; every cart follows the trail as always and fades and shrinks only as it
crosses the dock's mouth (`_fade_into_dock`; the drawbar is cut at the dock's center), and the car is
removed once the van is in. It used to stop dead and shrink and fade where it stood, carts out on the
road. An arrived car is never counted in a crash, and at twice the speed its van pulls away from a
car following it into the same dock.

A new car is sent out every `dispatch_ms` from a random orange dock; with a short interval
(3000 ms or less) the next dock must be more than 4 cells from the last, so two cars do not
leave side by side.

**The train starts coiled inside its dock** (`seed_in_dock`, 2026-11-12, after Detour): at spawn the
trail is laid straight back through the dock, so every car and the van has its place and heading from the
first move and slides out in turn; a part still behind the dock's center waits there, hidden
(`_hide_in_dock`). Before, a part only appeared once the head had driven far enough to lay a trail for
it -- a gap, then the part popping in with its link. The trimming of the trail keeps the seeded stretch
while any part still needs it. The waiting stops for good once the whole train has come out
(`_out_of_dock`): "behind" is measured across the dock's whole edge line, and in Detour a creature
going into a dock on that same edge was counted as back inside, its link stretched across the board.

**Every part turns, none flips** (2026-11-12): when the train turns back, each car turns round at
`ART_TURN_RATE` like the head. `set_rots` set every cart straight to its angle and then called `_pose_art`, whose turn at `ART_TURN_RATE` then had nothing left to turn -- so only the engine and the van (separate drawings) turned and every cart between flipped round in one frame. Measured on a turn-back: no car turns more than about 12 degrees in a frame.

## Themes: day, night, rain (2026-11-12)

"Theme" in the main menu (a list): **Day** (the roads as they were), **Night**, **Rain**, and **Random**,
the default, which picks one for every board. `GuidemLevelConfig.THEMES` is the list; `GuidemG.theme` the choice
(saved as the third settings value -- an older save has none and gets Random), `GuidemG.look` the
current board's, settled at the start of `create_board()` (`GuidemG.settle_look`).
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

## Levels -- `level_config.gd`

Every per-level value is in `GuidemLevelConfig.LEVELS`, read through `get_level()` (past the last
level, the last level). It used to be an `if level == n:` ladder in `increase_difficulty()`, with
the board size computed beside it as `7 + 2 * level`.

| key | meaning |
|---|---|
| `board_size` | width/height before the screen caps it; odd (9, 11, ... 25) |
| `dispatch_ms` | time between two cars being sent out |
| `num_more_packets` | extra body segments on each car |
| `max_speed_scale` | each car's speed is picked from 0.8 up to this |
| `cars_to_park` | cars to park to pass the level: 5, 6, 6, 7, 7, 8, 8, 9, 10 (2026-12-06; it was 3-6, which luck could park; level 9's was 200, a level that never ended, until 2026-12-05) |
| `allowed_crashes` | the crash allowance: 3, 3, 4, 4, 4, 6, 7, 8, 9 on levels 1-9 (set with the steering bot, see above) |
| `rounds` | 1 everywhere; not read by the game -- a level is one board |

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`dispatch_ms` x0.94 a step (to 1300), `cars_to_park` +1 a step (to 16), `max_speed_scale` x1.04 a step (to 5). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
there says "This is the top level: the next one is a step harder." Level 9 parks 10 cars now; it was 200, a level that never ended.

## Scoring

A score row is `[didwin, wasaborted, level, mean time to answer]`, and the full distribution of
times goes to `game.record_times(..., "rt")`. The score list shows the level
(`progress_level_pos = 6`). Winning a level adds a life and moves to the next.

## What this game measures
Answer times (`record_times` in `main.gd`): from a round's start to the answer, the whole distribution.

**Answer times are per level** (2026-12-03): `times_to_answer` was a rolling window of the last 20 that was
never cleared, so a level's saved times were partly earlier levels' and even earlier plays'. `main.gd`
clears it when each level's record is saved and when a new play starts, and the cap is gone.

**Door turns per car (2026-12-03).** `door_actions` counts every door turn and `cars_parked` every car into its bay; the record derives `doors_per_car` -- planning shows as fewer turns for the same work.

## The chooser tile

`art/game_screen_200.png` (200 x 200) is **drawn** (`devtools/make_thumbs.py`, `valet()`), not grabbed. The old tile was a screen grab of the whole board, each car a few pixels.

It is now one junction above a teal parking bay: the door there has a tap ring round it and a white
arrow points down into the bay, as the red car comes along the road to it; a yellow car follows
from the other side, since there is always more than one car to watch.

The three route games share one drawing kit in `make_thumbs.py` (`_road`, `_door`, `_pad`, `_vehicle`): the vehicle as the game draws it (`_engine`, `_wagon`, `_van` -- copies of `scripts/cargo_train_art.gd`) in a vehicle color, joined by a drawbar in that color over a dark backing, the pale green door bar, and the docks as beacon pads (`_pad`, a copy of `scripts/dock_art.gd`), on `GrassField`'s lawn. No numbers: digits are text, and tiles carry none.

## Sounds

The ambient, still `motor` in code, is cool JAZZ in a concrete garage -- a walking bass, brushes and a ride, sparse electric-piano comping, a muted-horn tune, a car door and a remote's chirp far off, in a long echo (the garage soundscape before it, and the idling engines before that, a phone played as nothing) (`guidem_ambient.ogg`, `devtools/make_ambient_sounds.py`, -6 dB). The first garage was two idling engines low-passed under 900 Hz, which a phone or laptop speaker plays as nothing ("no ambient sound at all"); every ambient is now mastered by its audible band (`music.master`). It replaced the stock `engine-pulling-something.mp3` (deleted on 2026-10-30). The delayed start after a dispatch no longer restarts a loop that is already playing (`play_sound("motor", false)`).

Made for this game by `devtools/make_action_sounds.py` (synthesized, seeded; names in code kept): `dispatch` a new car (a soft two-tone bell), `delivery` one parked (a thud and a ding), `door` a junction turned (a short clack), `explosion` two cars crashing (a soft bonk; it was a car crash). The engine recording stays.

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
- **Docks** are beacon pads (`scripts/dock_art.gd`); the numbered dock shows its number dark on the
  pad. The **depot's cell** carries meta `under_dock`: its road is hidden (`pipe.hide_surface()`) and
  `RoadCorners` treats it as a dock, so the road runs square up under the depot like any dock.
- **Roads**: rounded inside and outside corners (`scripts/road_corners.gd`), curbs above the road
  surface (`_curb.z_index = 1`), straights and bends with a slight crown and two tire tracks, no
  center dashes inside a junction (asphalt.gdshader `open_sides`).
- **Lawn**: short dense blades plus a few small things lying about (`scripts/lawn_scatter.gd`; its trees, bushes and stones sculpted leaf by leaf, `scripts/nature.gd`).
- **Board size**: `init_sizes_odd()` and `buttons_height = 0` (see CLAUDE.md, the drawn art layer).

## The main menu's poster

**Options on show (2026-11-19):** the menu shows this game's extra options beside the level row, with no settings cog (`main_menu.show_all_options(true)` in `main.gd`); the scene MOVES up to clear them -- its parked cars and the street lamp were under the level row on a desktop.

`scripts/menu_world.gd` (`main.gd` `menu_backdrop()`, extending the shared `scripts/menu_poster.gd`;
the shared `main_menu.gd` keeps only a slim panel at the foot): THE FORECOURT OF A GRAND HOTEL AT NIGHT in REAL 3-D (hand-built from flat polygons it was "so bad"): a stone face with windows lit room by room, IN RELIEF (2026-11-18, `_relief`; the painted face read flat): each window in a raised architrave under a lintel cornice, a keystone on alternate floors, iron balconies on balusters on two floors, the pilasters given bases and capitals, dentils under the cornice; the entrance -- a real opening into a lit lobby (marble floor, rug, panelled walls, a reception desk, palms, a chandelier) behind a glazed brass front and a revolving door; a marble platform with steps, the velvet carpet with brass rods, brass posts and ropes, topiary; a copper canopy on brass columns with its fascia, bulbs and VALET; lamp posts with lantern heads -- the globes FROSTED GLASS lit warm from within, amber deepening to the rim (2026-11-18; white, they were "disturbing to the eye"), a halo breathing round each and MOTHS circling them, now in front of the glass, now behind it (`_lamp_life`); a fountain; parking bays; and the forecourt worn and wet -- asphalt with two sizes of aggregate, tar seams and newer patches, faint irregular puddle films (translucent: this renderer reflects nothing, and opaque ones were black holes) catching the lamps, oil stains in the bays, a manhole cover, a drain grate, painted arrows to the bays. The scene stands at 1:100 (the engine's lights fall off by metres). The STILL PARTS ARE A PICTURE, `guidem/art/menu_hotel.webp` (baked by `devtools/make_menu_bake.gd` through `bake_mode`, at twice the size); at run time a see-through 3-D view over it holds only what moves and what can stand in front of a car: the cars (bodies swept from a side profile, paint, glass, wheels, lamps, each with a soft shadow, a cone of light from each headlight and a rear glow drawn on the ground -- the asphalt is in the picture, so no live light reaches it), the chasing bulbs, the revolving door's wings, the lamp posts, the basin and the fountain's spray. Guests come in off the street, stop by the canopy, glide into a bay; the earlier car reverses out (its reversing lights on) and drives away. Re-bake when the still parts change.
Made up, never the board: the menu also opens mid-game.

## Audio (2026-11-19)

its menu was SILENT -- the loop is registered as "motor", which `globals.gd` now names in `menu_ambient_names`; the MENU has its own loop (`art/sounds/guidem_menu_ambient.ogg`, `devtools/make_ambient_sounds.py` `guidem_menu`): the game's music with the poster's world in front -- car doors in the concrete echo, keys, the lift, a tire squeal; the GAME loop carries its world too, gentler (`GAME_WORLDS`): traffic far off, a tire squeal (no doors: the tapped doors).

## Animations bound to their node (2026-12-06)

Every animation this game starts through `MainGlobals.make_tween()` is bound to the node it animates
(`.bind_node(self)`; a car's parts to the car). The tweens run on the scene root, and their closing code touches the animal -- in
Wolves an animal freed in the middle of one crashed the whole app (signal 11). Bound, a tween stops with its node.
Nothing visible changed; the game was played after the change by the level bots with no errors.

## The still ground is one picture (2026-12-06)

The user: "all games need to be fast on phones, too, and certainly on intels". The lawn and what lies on it (`_bake_ground`, after `create_camera`) never changes while a board is played but was drawn every frame (most of ~14 ms of GPU time on a laptop's Intel graphics). `scripts/still_ground.gd` draws it once per board and shows the picture; everything else stays live above it. Slow frames (over 25 ms) on that GPU: 11% -> 0.1%.

**One record for every level (2026-12-24).** The level's record is saved the moment it ends (`game.emit_sig_level_is_done`
right after the verdict), won or lost. A play that ends because its allowance or its clock ran out is marked NOT PASSED like any other
(`on_game_is_done` -> `note_level_result`); it used to say neither. Leaving to the menu after the end no longer saves
that level a second time (`_did_per_level_save` is set in `on_game_is_done` too).

**The time of a car (2026-12-24)** runs from its setting off, in game time (a pause does not count), and every one is kept. Times
over 60 s used to be thrown away, so the slower a player was the more of their times were missing, and the FASTER they looked
(Dispatch: a weak bot player 39 s, a sharp one 52 s). Only the level's LAST car was timed, and counted in `cars_parked`; now every car is, so
`doors_per_car` is really per car.

**A play lost to the clock (2026-12-24)** is saved the moment it ends, once, as not passed. It was not saved until the player went back to
the menu, and then as a level they had left.

## The roads are drawn once (2026-12-24)

Tile by tile, with their curbs and rounded corners, the roads were thousands of draws a frame. What never changes on a tile (`pipe.gd`
`still_parts`) is part of the board's one still picture now (`level._bake_ground`, `scripts/still_ground.gd`); doors, docks, lamps and
everything that moves stay live over it.

**The poster's** live solids are joined into one mesh per kind of material (`scripts/mesh_gather.gd`): 476 -> 359 draws a frame.

**"Game over" -> Restart (2026-12-24)** was connected to nothing here, alone of all the games, and did nothing; it starts a new game now
(`main.gd`).
