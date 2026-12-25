# Taxi — design

You own a taxi station. Customers appear around the city, taxis fetch them and drive them to their
destination, and they pay on arrival. Everything else is cost: fuel burns per tile moved and per
second idling, a new taxi costs money, and a taxi that runs dry is gone for the rest of the game.
The score IS the money — the game ends when it reaches zero (`game_over_on_zero_score = true`,
`initial_score = 5000`).

## Files

```
taxi/scripts/
├── globals.gd        TaxiG autoload: starting_level, prices, fuel constants, save/load settings
├── level_config.gd   TaxiLevelConfig.LEVELS — 9 levels, one round each
├── main.gd           orchestrator: menu, HUD, buy-taxi button, saved-game state
├── level.gd          the city: board, taxis, customers, targets, gas stations, pathing
├── agent.gd          one taxi OR one customer (is_taxi tells them apart); fuel lives here
├── target.gd         a building: sender / receiver / gas station, and its lobby + dropoff tiles
├── door.gd, pipe.gd, empty_space.gd, player.gd   board furniture
```

## Board and difficulty

`TaxiLevelConfig.LEVELS` (`level_config.gd`) is the whole progression, read by `increase_difficulty()` (since
2026-12-05; the values sat in an `if level ==` ladder there while the table said only "1 round"): `board_size`,
`max_board`, `dispatch_ms`, `num_taxis` and `idle_tank` per level. Level 1 is a 21×21 board with 4 taxis and a customer every 5 s;
by level 6 it is 31×31, and dispatch intervals tighten step by step to 2 s. The fleet is the table's (4 at level 1, one more a
level); it used to be set at level 1 and grown by one per pass, so a level started from the menu could get a
different fleet than the same level reached by playing up. On mobile the board is cut by (10, 6) tiles.

**A gentler climb (2026-12-25): `idle_tank`**, how many times longer a STANDING taxi's tank lasts than the minute of
`time_to_empty_fuel_tank_on_idle_sec` (1 at level 1 up to 4.4 at 9; `TaxiG.idle_tank`, set by `increase_difficulty()`, read by `agent.gd`).
Every tank emptied in a minute, so each taxi the fleet grew by was one more trip to the pump a minute: a player giving an order every
two seconds passed level 1 and nothing after it (0 of 32 plays on 2-9; all lost to dry tanks). The trips a minute now stay at about 3.
Passengers used to come faster on level 2 (every 2.5 s) than on 3 to 7; now 5, 4.2, 3.8, 3.5, 3.2, 3, 2.8, 2.4 and 2 s. The same player
passes levels 2 to 5 about four times in five, 6 and 7 about half the time or better, 8 two in six and 9 one in six; one who gives an order
a second passes 9 every time (3 of 3).

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`dispatch_ms` x0.94 a step (to 1300). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
there says "This is the top level: the next one is a step harder." The level table holds every value since 2026-12-05 (see "Board and difficulty").

## Moves every frame, steps on time (2026-12-06)

The user: the actors' motion was "not very responsive". The level's `tick()` runs from `main._process` every frame, not from the 50 ms `GameTick` (which keeps the clock, the buy button and the saves). The next step is due a step's time after the last was DUE (`last_major_tick += step`), not after the tick that noticed it -- with the old strict `>` on a 50 ms tick that was a whole tick late, the taxis standing still at every cell; a step that starts a little late is that much shorter (`agent.set_board_pos(q, late_ms)`). Held frames (BOT_HELD with `devtools/bot_players/taxi.gd`, which sends the taxis to random cells): 6.8% -> 0.9%.

## The loop

- **Select then send.** `on_taxi_pressed()` toggles selection (only one taxi at a time). With a
  taxi selected, `on_agent_pressed()` on a waiting customer calls `move_taxi_to_agent()`, which
  assigns the transaction, appends the customer's tile and then the destination tile to
  `taxi.goal_pos`, and A*s a path. Pressing a taxi that already has a transaction CANCELS it.
- **Gas.** `on_clicked_target()` with a gas station and a selected taxi sets `going_to_fill_gas`
  and sends it to the station's `dropoff_pos`.
- **Drive anywhere.** A selected taxi tapped onto an empty road cell (`_on_pipe_pressed`) drives there; that gives up a
  trip to the pump (`going_to_fill_gas` cleared). **Re-planning never drops the selection** (2026-12-08,
  `taxi_recalc_path` -> `send_taxi_to(..., false)`): a blocked cab re-plans every step, and that used to deselect it,
  so a cab queued for a busy pump lost its selection before the player's second tap. With a stranded cab in the pump
  lobby's other way out, the filled cab and the queued one were jammed for good (the user, at the top-right pump).
- **Customers.** `_on_agent_dispatch_timer_timeout()` fires while `start_dispatch` is on, picks a
  free start tile at least 4 away from the last one, and `add_mission()` pairs a sender building
  with a random receiver, colors both, and spawns the customer.
- **Money.** `score_delivered_passenger()` is +200 (and +10 s); picking up scores separately;
  buying a taxi costs `TaxiG.prices_for_taxi` (5000) and adds a life.
- **Fuel.** `agent.gd` burns `dt / tile_size / num_tiles_for_empty_fuel_tank` while moving and
  `time_idle_ms / (time_to_empty_fuel_tank_on_idle_sec * idle_tank)` while stopped — so a parked taxi with its
  motor running still drains. At zero, `out_of_gas` latches and that taxi never moves again.

## How it looks (the 2026-10-24 pass)

- **The road is asphalt** (`asphalt.gdshader`, set in `pipe.gd`'s `_ready`), in WORLD coordinates so
  it runs on across tiles whatever a tile's rotation; its current look is under "Look (2026-10)"
  below. The tile art (flat gray squares with a yellow dot) is unchanged; the shader keeps only its
  alpha. A first version had stains everywhere and read as camouflage.
- **No curbs**: `pipe.gd` draws only a soft 3 px shadow on the asphalt along each side of a road tile
  that has no road beyond it (`_open`, filled in by `set_rot` from the neighbors it already checks).
  A pale concrete curb with a lit edge used to run round the lot; in a parking lot it served no
  purpose and read as thick walls (user, 2026-10-25).
- **Cabs cast a soft shadow** down and to the right, turning with the cab (`agent.gd` `_draw`, a
  rounded rectangle along the cab's length, two faint layers). The cab sprite's long axis runs along
  its local X.

## Sounds

All made for this game by `devtools/make_taxi_sounds.py` (synthesized, seeded). The names in code
are the old ones:

| name in code | file | when |
|---|---|---|
| `motor` | `taxi_ambient.ogg`, 44 s loop, -6 dB | while a game runs: MUSIC, a city cab groove (`devtools/make_ambient_sounds.py` `taxi_groove`: syncopated bass, electric-piano stabs, soft kick and rim, a sax-like tune, a far horn). It replaced `taxi_city.ogg` (traffic rumble and wind) (2026-11-09: players heard the old loop as noise) |
| `dispatch` | `taxi_call.ogg`, -9 dB | a new customer: the dispatch radio's two-tone chirp |
| `swoosh` | `taxi_door.ogg` | a pickup: a car door shutting |
| `delivery` | `taxi_fare.ogg`, -3 dB | a fare paid: a cash register |
| `honk` | `taxi_horn.ogg`, -6 dB | a cab blocked: a short double toot, through `_honk()`, at most one every `HONK_GAP_MS` (1.5 s) -- it fires on every blocked step |
| `customer_gaveup` | `taxi_gaveup.ogg` | a customer gave up waiting: a low falling "meh" |
| `breakdown` | `taxi_dead.ogg` | a cab out of fuel: the engine sputtering out |

They replaced a heavy bell, an arcade coin, a swoosh, a long honk, a bump and a clash.

## Turning

`agent.gd::set_rot()` keeps `angles[0]` as the logical heading and
tweens a separate `_head_angle` that the sprite is drawn from, over `TURN_TIME_SEC` (0.12 s) and
always the short way round. `_process` applies it every frame: `set_rots()` does not run on a
standing taxi, so applying it only there left a stopped taxi snapping to its new heading.

## Saved game

Taxi is the only game with a full mid-game save: `main.gd::save_game_state()` writes
`$Level.get_state()` through `SaveManager` every `TaxiG.dtime_to_save_state_ms` (30 s), on focus
loss, on help, and on returning to the menu. `main_menu.show_continue_and_start_new()` offers
Continue when that file exists. `get_state()` returns `{}` when `can_use_state` is false, which is
how a finished game stops being resumable.

**This save is outside `GenericGameUtil`, so none of its tutorial guards cover it.** See below.

## Tutorial

`taxi/scripts/tutorial.gd`, entry `taxi/scripts/main.gd::start_tutorial()`. Taxi is the game whose
instruction text is longest in the app (eight numbered rules, ~580 characters) and almost none of
it is observable: fuel cost per tile, idle cost, "stranded forever", customers giving up. Those are
learned by losing, which is exactly what a tutorial is for.

What it does that is specific to this game:

- **The saved game is protected.** `save_game_state()` returns early in `tutorial_mode`, and
  `_restore_tutorial_globals()` puts the player's own state back into the level afterwards, so
  neither the file nor the in-memory "Continue" is disturbed by a tutorial.
- **Dispatch is held** (`tutorial_hold_dispatch`) and customers are produced on demand by
  `tutorial_request_customer()`, so a lesson never has to wait out the 5 s timer or get buried by
  arrivals it did not ask for.
- **The city has one taxi** (`_tutorial_setup` sets `num_of_taxis = 1` before `create_board`).
  `can_go_to()` only refuses a tile occupied by another taxi, so with a single taxi no jam is
  possible — a taxi blocked mid-fare used to deadlock the lesson, and clearing it is rule 3, which
  the tutorial does not teach until its last step. `tutorial_unblock()` remains as a net for a
  player who buys a second taxi during the tutorial.
- **Fuel does not move at all.** Both burn rates (`time_to_empty_fuel_tank_on_idle_sec` and
  `num_tiles_for_empty_fuel_tank`) are set out of reach for the duration and restored afterwards,
  so the tank sits wherever the lesson put it however long the player takes. Idle burn alone was
  not enough: driving to the pump burns by the tile, and a stranded taxi cannot even be tapped.
- **The refuel is watched, not just ordered.** `sent_to_gas` fires on the tap, so the coach used to
  move on while the taxi was still driving — the player never saw it arrive or fill. A step now
  waits for `gas_filled` (from `on_finished_filling_gas`). It also says the taxi turns green while
  filling: `activate_gas_station_anim()` sets `modulate` to green, on a city whose clear color is
  dark green, and players read that as the taxi having disappeared.
- **No timeouts on the steps that wait for the player.** A 120 s limit on the pump step silently
  advanced a slow player to "Ready", so their next tap appeared to produce the wrong text. Skip and
  ESC remain the way out.
- **Fuel is staged.** `tutorial_drain_taxi()` drops one taxi's tank low so the fuel lesson has
  something real to point at instead of describing a bar that is nearly full.
- Events reported to the coach: `taxi_selected`, `customer_assigned`, `picked_up`, `delivered`,
  `sent_to_gas` — all `game.tutorial_notify`, no-ops outside tutorial mode.

## The lawn

The ground is ONE continuous field of drawn grass over the whole board — `scripts/grass_field.gd`,
shared by the eleven grass games — not a tile. `level.gd`'s `_fit_ground_to_board()` is the whole
installation:

```gdscript
GrassField.fit(self, get_node_or_null("TextureRect") as CanvasItem, game, 20)
```

It hides the tiled `TextureRect` it replaces, attaches a `GrassField` control to the Level layer itself, as its first child so it
draws behind everything, sizes it to the board plus a four-tile margin (merged with the full canvas,
so a board smaller than the screen still has grass to the edges), and sows it. The seed is this
game's own — 20 — so no two games show the same field.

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

## No snake body

This game's agents are a head and nothing else. `agent.gd` used to carry the whole
trailing-body rig copied from the delivery games — `body_ids`, `bodies`, `nbody_parts`, a
`time_back_positions` trail, `find_closest_dist()`, `add_body`/`remove_body`/`final_remove_body`, a
`Skeleton` `Line2D` to string the segments on, and a `tube_animation.tscn` built from
`agent_body2.png` / `agent_body3.png` — but the level always assigned an EMPTY `body_ids`, so the
build loop never ran and not one segment was ever created. Measured by running the game and counting
the nodes, not by reading it.

All of it is gone: the script, the `Skeleton` node in `agent.tscn`, the
`tube_animation` scene and script, and the two PNGs. `angles` keeps a single entry, the head's
heading, which is all `set_rots()` ever read.

**parkem is the one game that really does grow a body** (four segments on level 1, two on level 2),
so its rig stays. Do not copy this game's `agent.gd` there, or the reverse.

## What this game measures

Session records are the v6 named-dictionary format (see `scripts/generic_game_util.gd`
and `scripts/session_stats.gd`). Metrics reset centrally in `reset(from_scratch)`.

Jobs assigned against jobs canceled. Canceling an assigned taxi that has not picked anyone up is the clearest available trace of a plan the player had to undo.

**Its counts are now metrics.** `jobs_cancelled` is registered in `StatsOverview.METRICS` as a plan revised after it was made, lower being better. Before that this game recorded two counts that nothing could read, and had no Summary rows.

A raw count is only comparable against the same task, which is exactly what a baseline is built from — the same reasoning that already let Crack the Safe's `cycles_opened` work.

**The passengers' waits (2026-12-03).** `pickup_wait_ms` lists, per passenger picked up, the time from appearing to being picked up, kept as a distribution (`wait_mean`, `wait_sd`, ... via `record_times`); `assign_wait_ms` is the time to the first taxi sent for them (a re-send after a cancel is the same wait); `passengers_lost` counts those who gave up. The waits are the planning reading -- did the right taxi go early -- and `wait_mean` is the Progress tab's own reading.

## The chooser tile

`art/game_screen_200.png` (400 x 400, the size this game has always shipped) is **drawn**
(`devtools/make_thumbs.py`, `taxi()`), not grabbed. The old tile was a screen grab of the lot: four
cabs, two pumps, a customer and a door arrow, each a few pixels, on asphalt and gravel.

It is now a CONCEPT tile, not a crop of the game: a yellow cab head-on at night, headlights glowing, with a small glowing green map pin above it -- a fare waiting to be picked up. The lawn is `GrassField`'s colors; the road is the
lot's 65/65/65 asphalt between gravel kerbs, with its yellow dots moved into two faint rows so the
route is the only line along the middle. Checked at chooser size: cab, route, customer and pump all
still read.

**Corners join** (`_draw_curb` / `_draw_kerb` / `_draw_walls` in `pipe.gd`): on a bend the two strips are mitered on the 45-degree diagonal, and at an inside corner (two open sides, but no road across the corner) the tile draws the small corner piece joining its neighbors' strips, lit edge and shadow carried round; `set_rot` records the diagonal neighbors (`_diag`). Plain full-length strips, the first version, overlapped on bends and left a square hole at every inside corner.

## Look (2026-10)

- **The square**: rough-textured asphalt with a faint painted grid on the cell lines
  (asphalt.gdshader) -- the grid the cabs move on, nothing under them. Rooftop blocks between streets
  and a wet neon asphalt were tried and dropped (blocks narrower than the cabs; a haze over the screen).
- **Round it** (`taxi/scripts/city_surround.gd`, `STYLE`): "night" -- dark brick sidewalk with amber,
  magenta and cyan shop-light pools drawn UNDER the street, so they never wash over the board; the
  curb is dark (`empty_space.gd RIM`). "paving" (warm terracotta) is kept as an option. A golden-hour
  light with building shadows was tried, read as smudges, and was removed, as were the rooftop
  blocks' shader code and the road stud.
- **The cab is drawn** (`MonsterArt._draw_taxi`, inside the head node so the selection marks stay on
  top): yellow body, windows, checkered roof sign, lights. As the tank empties a see-through red wash
  creeps over it from the back (read from `GasSprite.region_rect`). **Passengers** are a badge -- a disc
  in their color with a white figure (dark on a light passenger) that bobs now and then.
- **Gas station**: a drawn yellow sign with a black pump (`taxi/scripts/gas_station_art.gd`).
  **Buy button**: `taxi/art/buy_taxi.png`, a shopping cart with a diagonal cab, at right angles to the
  disabled slash; **lives icon** `art/taxi_icon.png` (both `make_thumbs.py taxi_icons`).
- **Doors**: none in play. `add_door_at`, `on_clicked_door` and the door cost in path-finding are kept from
  the game it was built from, but nothing places a door (checked 2026-11-12).
  Live docks skip orange and brown. **Board**: `init_sizes_odd()`, `buttons_height = 0`.

## The night plaza (2026-11-12)

The square and its surroundings were the most dated look in the app ("a bare grid") and were redone as
a CITY TAXI PLAZA AT NIGHT, seen from above. The cabs still drive over every cell: everything on the
square is flat paint and texture.
- **The square** (`asphalt.gdshader`; `pipe.gd` `set_rot` passes each tile its `cell` and, for a BAY, the
  way to the square): the notches along the edge (road on one side only) are taxi BAYS outlined in worn
  yellow paint; a few cells carry an iron MANHOLE COVER (rim, hatching, rust) or an OIL STAIN (a ragged
  blot with a faint rainbow sheen); a few small PUDDLES are darker smooth asphalt with only a faint tint of
  the street's neon and a soft moving highlight (in full neon, and big, they read as smears of paint;
  dark, as dirt). The faint cell grid stays: it is the grid the cabs move on.
- **Round it** (`city_surround.gd`): a SIDEWALK ring (`SIDEWALK` 1.35 cells; at 2.4 the rooftops were off
  the screen) of dark concrete slabs on the board's grid, measured from the SQUARE's own road cells
  (`_square_rect`; the board is larger, its outer rows hold the docks); STREETLIGHTS along it every 4
  cells with warm pools; beyond it the ROOFTOPS of the blocks round the plaza (tar, gravel, metal and
  brick-red roofs with lit parapets, AC units, water tanks, skylights, and now and then a NEON sign on
  the edge facing the square). Shop-light pools now spill from the building line. All the light is
  added under the street. The brick paving ("night" STYLE) and the terracotta option are gone.
- **No awnings.** A striped shop awning behind every pickup point was tried and removed the same day: a
  row of them read as a fair, not a city, and did not say "pickup point".
- **Verdict on this pass:** "not really sure what's so different" -- the square's details are subtle.
  Taxi needs a bolder change later.

## Restoring saved taxis (2026-11-11)

A saved taxi is put back only onto a ROAD cell of the board as it is now (`create_board`). A save
made on a different board -- a desktop's is larger than a phone's, and a level's size can change --
put taxis off the board: `add_taxi_at` failed on the index and `set_fuel_level` then hit nothing.
One that does not fit, or whose cell is taken, starts at a free starting spot instead
(`_add_taxi_at_free_start`) with its own fuel, so the player keeps every taxi they had.

## The main menu's poster

`scripts/menu_world.gd` (`main.gd` `menu_backdrop()`, extending the shared `scripts/menu_poster.gd`;
the shared `main_menu.gd` keeps only a slim panel at the foot): A CITY AVENUE AT NIGHT and the player's CAB STATION, in 3-D through one camera. The STILL SCENE IS A PICTURE shipped with the game, `taxi/art/menu_city.webp` (baked by `devtools/make_menu_bake.gd` through this script's `bake_mode`, at twice the size, centered on `BAKE_CY`; the layouts only slide it up or down): the sky, the road and sidewalks in lit tiles, the blocks (drawn far to near; every window a recess with its reveal, soffit and sill, lit rooms or dark glass, recessed shopfronts with awnings), the lamp posts, and the station built in REAL 3-D by `taxi/scripts/menu_station3d.gd` -- concrete forecourt, painted-brick building with a lit garage (a cab, tires) and shop, the canopy with its checker and CITY CABS, steel columns, a raised island with bollards, two rounded glossy pumps (lit displays, nozzles, hoses), a price sign -- at 1:100 so the engine's lights reach (they fall off by metres), with both faces of its meshes drawn. At run time only what moves is drawn: THE CARS IN REAL 3-D (2026-11-18, `taxi/scripts/menu_cars3d.gd`; the hand-projected 2-D cabs were "childish and cartoonish"): a see-through 3-D view with the poster's own camera, lit by the street's lights; each car a LOFTED BODY (sections along its length: a rounded lower body, a shoulder, the glasshouse leaning in) with dark glossy glass, chrome-rimmed wheels, bumpers, lit lenses, mirrors -- a cab with its checker band and roof sign (lit when free), one car in three private -- and a soft shadow; depth FOG in the city's haze, so a car far down the avenue comes out of it and the near lane's cars come from behind us (they spawned inside the picture, "suddenly"). In 2-D: the lamps' and the cars' glows (one soft texture: stacked circles showed rings) and streaks on the wet road, the neon's breath. One cab comes up from behind us to the pump, waits, and pulls out -- gathering speed evenly to the lane's, its heading taken over a stretch of its path (from one segment to the next it jumped: the jitter) -- and drives off down the avenue, the next cycle's cab already on its way; lane cars that would meet it where it shares their lane are left out (`_merge_conflicts`). Re-bake when the still parts change. Without the picture the poster falls back to drawing the city itself. The station's sidewalk is a raised curb with two DRIVEWAYS (2026-11-20, `menu_station3d.gd` `DRIVE_IN` / `DRIVE_OUT`, `ramp_mesh`): a dropped curb and a concrete apron sloping from the road up to the forecourt where the cab turns in and pulls out; the cab rides them (`_ground_y` at its front and rear axles: its height between them and its pitch, passed to `menu_cars3d.gd` `set_cars` as an item's sixth value) -- it used to step 4 units in one frame, "falling" onto the road.
Made up, never the board: the menu also opens mid-game.

## Audio (2026-11-19)

its menu was SILENT -- the loop is registered as "motor", which `globals.gd` now names in `menu_ambient_names`; the MENU has its own loop (`art/sounds/taxi_menu_ambient.ogg`, `devtools/make_ambient_sounds.py` `taxi_menu`): the game's music with the poster's world in front -- horns, a siren, a taxi whistle, traffic; the GAME loop carries its world too, gentler (`GAME_WORLDS`): traffic, a siren far off (no horns: the "honk").

## The city round the square (2026-11-19)

`city_surround.gd` draws the blocks round the sidewalk IN PERSPECTIVE from a camera over the square's center (`_proj`, `eye_h` 30 tiles): rows of lots out to the view's edge (`_lay_lots`), far rows first and the lower first in a row; each building shows the walls facing the camera (from the top of whatever stands against it) with floors of windows, a shop front with a striped awning on a street front and neon on some (`_wall`), and a roof with a lit parapet cap, gravel / tar / ribbed metal, moonlight, stains, a drain, and 3-D fixtures with moon shadows -- AC units, stair bulkheads, water tanks on legs, skylights, vents (`_roof`). It was flat colored slabs ("strange big panels", the user) and stopped at the lawn's edge, so with the camera zoomed out on a big board the lawn showed above and below. It is ONE DrawnOnce (`cover_view`): drawn once per level, covering whatever the camera shows.

## Animations bound to their node (2026-12-06)

Every animation this game starts through `MainGlobals.make_tween()` is bound to the node it animates
(`.bind_node(self)`; the level's pick-up and drop-off tweens to the passenger they move). The tweens run on the scene root, and their closing code touches the animal -- in
Wolves an animal freed in the middle of one crashed the whole app (signal 11). Bound, a tween stops with its node.
Nothing visible changed; the game was played after the change by the level bots with no errors.

## The still ground is one picture (2026-12-06)

The user: "all games need to be fast on phones, too, and certainly on intels". The lawn with the sidewalk and shop lights round the square (`_bake_ground`, after `create_camera`) never changes while a board is played but was drawn every frame (9.3 of ~19 ms of GPU time on a laptop's Intel graphics). `scripts/still_ground.gd` draws it once per board and shows the picture; everything else stays live above it. Slow frames (over 25 ms) on that GPU: 30% -> 0.8%.

**One record for every level (2026-12-24).** The level's record is saved the moment it ends (`game.emit_sig_level_is_done`
right after the verdict), won or lost. A play that ends because its allowance or its clock ran out is marked NOT PASSED like any other
(`on_game_is_done` -> `note_level_result`); it used to say neither. Leaving to the menu after the end no longer saves
that level a second time (`_did_per_level_save` is set in `on_game_is_done` too).

**A play ends once (2026-12-24).** With no points left the "Game over" screen came up but the game went on behind it, and every
second of the clock ended it again: up to 16 lost levels saved for one play. `GenericGameUtil.add_score_and_time` now stops the
play itself (`playing = false`), and so does `on_out_of_gas`. A passenger removed while riding no longer raises an error each frame.

**A play lost to the clock (2026-12-24)** is saved the moment it ends, once, as not passed. It was not saved until the player went back to
the menu, and then as a level they had left.

## The roads are drawn once (2026-12-24)

Tile by tile, with their curbs and rounded corners, the roads were thousands of draws a frame. What never changes on a tile (`pipe.gd`
`still_parts`) is part of the board's one still picture now (`level._bake_ground`, `scripts/still_ground.gd`); doors, docks, lamps and
everything that moves stay live over it.

**Sculpted (2026-12-24)**: the cab and the passengers' badges, the docks and the doors are the shared lit pictures
(`devtools/make_actors.py`, `make_docks.py`, `make_doors.py`). **The poster's** cars are joined into one mesh per kind of material
(`scripts/mesh_gather.gd`): 245 -> 173 draws a frame.
