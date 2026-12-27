# Gorilla — Game Design

## Concept

A dual-attention game (redesigned 2026-11-09). The player eats apples in a maze that fills the
screen while monsters chase them. While they do, things happen in OTHER parts of the maze that they
have to notice and go and deal with:

- **A lost baby gorilla** appears quietly somewhere far away and wanders. A few seconds later the
  nearest monster starts hunting it. Get there first and it is rescued; let the monster reach it and
  it is lost. The level is judged on the share of babies rescued.
- **The baby's mother**: each rescue brings a grown gorilla out somewhere ELSE, holding a sword, for
  a few seconds (`gift_ms`). Taking it is exactly eating the old super-food (which no longer
  exists): the same timer ring and colors, the monsters run and can be eaten until it runs out.
- **A bunch of bananas** lies somewhere for a few seconds: a bonus, gone if nobody gets there.

There is no question at the end. Noticing is measured by what the player DOES: whether they get to
the baby, and how soon.

The previous design (gorillas walking past OUTSIDE a small room, and "how many did you count?" at the
end) was dropped: nothing made the player look at the room rather than the edges, the walking
gorillas were slow enough to be watched directly, and one number a minute was a weak, late check.

**The floor holds FOOD, not coins** -- the *code* still says `coin` everywhere (`has_coin`,
`_fill_coins()`, `coins[]`, `PipeCoin1`).

## Game Flow

1. A round starts: the player in the center of a full-screen maze, `apples` apples scattered over it
2. Monsters roam the maze (contact = a life lost, and the round with it)
3. From about 5 s in, lost babies appear one at a time (`babies` per round), each far from the player
   (`baby_far` of the farthest walking distance); after `hunt_ms` the nearest monster hunts it
4. Banana bunches turn up now and then (`bananas` per round), each for `banana_ms`
5. The round ends when every apple is eaten AND every baby has appeared and been dealt with, or when
   the clock (`round_sec`) runs out -- a baby still out then counts as lost
6. After `rounds` rounds the level is judged on babies rescued (see "Passing a level")

If all lives are lost: game over.

## Controls

- Arrow keys / touch drag: move player
- N: new game (with confirmation)
- M: main menu (with confirmation)
- H: help

## Scoring

- **+1** per apple
- **+15** per baby rescued; a lost baby scores nothing
- **+5** per banana bunch
- **+10** per monster eaten while the sword's power is on
- **-15** per life lost

## The lost baby (level.gd "the events")

- `_spawn_baby()` picks an empty floor cell at least `baby_far` x the farthest walking distance from
  the player (`_bfs_from`, through the walls), at least 3 cells from any monster, not a portal.
- It **arrives silently**: no sound, a 0.6 s fade-in (`baby_gorilla.gd`). The game is about noticing
  it out of the corner of the eye; a sound would tell the player when to look.
- It toddles to a neighboring cell every `BABY_STEP_MS` (sometimes not), never into a monster, and
  once hunted never toward the hunter.
- After `hunt_ms` the nearest monster by walking distance becomes `hunter`; on each of its steps it
  takes the shortest way to the baby with probability `hunt_chance` (`_step_toward`), otherwise it
  moves as usual. The baby trembles once hunted (`scared`).
- **Rescued** when the player comes within 0.6 of a tile: +15, `rescue` sound, "Rescued! +15" rises
  from the spot, `game.add_correct_or_mistake(1, 0)`, and the time since it appeared goes into
  `rescue_times`. **Lost** when any monster comes within half a tile: `lost` sound, "Lost!",
  `add_correct_or_mistake(0, 1)`. A baby still out when the round ends (clock, or a life lost) is
  lost too, silently.
- Each baby is logged as a trial `{dist, rescued, ms}` (walking distance when it appeared).
- The next baby comes 4-8 s after the last is resolved. The round cannot end on the last apple while
  a baby is out or still to come, so a baby is never lost to the round simply ending under it.

**The figure** (`baby_gorilla.gd`) is A BABY: a big round head with a pale face, large
dark eyes, small ears, a round belly, short legs, little arms; trembling and
wide-eyed once hunted. SCULPTED since 2026-12-24 (`things.gd`, eight pictures a stride from the side, the front and the
back). The first version reused the adult figure (silverback and all) at a smaller
size and was taken for a grown gorilla. It still extends `peripheral_gorilla.gd` for the views
(side / front / rear, from the way it walks), at `BABY_TILES` (0.80) of a tile,
moving cell to cell on the level's say-so (`head_to`). A rescue needs the player to touch it
(within 0.75 of a tile) or reach its cell.

## The mother and her sword

`mother_gorilla.gd`: the adult figure (`peripheral_gorilla.gd`, front view, silverback) standing and
breathing, a sword held up beside her with a glint running up the blade; she fades in, starts to
fade in her last second, and fades out when the sword is taken or her time is up. `_spawn_mother()`
puts her at least 0.40 of the farthest walking distance from the player (`_far_free_cell`), 0.7 s
after a rescue; `MOTHER_TILES` 1.25, so she is plainly bigger than a baby. Reaching her (within 0.8
of a tile, or her cell) calls `player.ate_power()` -- the super-food's own power, ring and colors --
and plays `gift` (a metallic ring). Counted as `gifts_taken` / `gifts_missed`; not judged. There are
no super-food apples any more (`powers_in_level` is forced to 0).


**Armed, and seen to be** (2026-12-08, the author: after taking the sword "the player is gone and only the surrounding
power timer exists, and killing a monster with it still got the player killed"):
- the powered head keeps its OWN blue, breathing a little brighter (`POWER_LIGHTEN`); `POWER_TINT` (1.3, 1.9, 1.0)
  washed it to a white blob;
- the player HOLDS THE SWORD while the power lasts (`player.gd` `PlayerSword`, the mother's sword at the player's
  size, upright at its side with the running glint), fading over the power's last second -- the ring alone could not
  say when the sword was gone, since the hunger clock takes the same ring over at once;
- an eaten monster's replacement never appears within `SPAWN_CLEAR_OF_PLAYER` (4) cells of the player (`level.gd`
  `_near_player`): on the border it could come out beside the player, or on its cell, a second after the kill.

## Bananas

`banana_art.gd`: three bananas hanging from a stem, sculpted (`things.gd`, 2026-12-24), fading in, blinking in their last
second. `_spawn_banana()` puts a bunch at least a third of the farthest walking distance away, on an
empty cell without an apple. Walking onto it **fills the hunger ring right up**: the allowance is at
least `BANANA_FULL_MS` (16 s) whatever the nearest apple (`_restart_hunger(true)`), which pays for a
trip far from the apples -- to a lost baby, or to its mother and her sword. Plus 5 points, the apple
crunch and "Full!". Counted as `bananas_taken` / `bananas_missed`; not judged.

## Passing a level

A round is one board. A **level is `rounds_per_level` rounds** (`rounds` in `GorillaLevelConfig`),
and it is passed on the share of its BABIES rescued (`game.corrects` / `game.mistakes` count babies):

```
passed = game.session_pct_correct() >= GorillaLevelConfig.pass_pct_for(level)
```

Below the bar the SAME level is played again; at or above it, the next one. `_finish_level()` runs
when `round_in_level` reaches `rounds_per_level`, and `_advance_if_needed()` -- called from
`new_game()` -- acts on its verdict.

**The percentages have to land on a rung.** Levels 1-3 have 3 rounds of 2 babies (6 in all), so
66 = 4 of 6; levels 4-8 have 4 rounds of 2 (8), so 50 = 4 of 8. A round cut short by a lost life
has fewer babies, which only moves the rungs between whole babies. Recheck whenever `rounds` or
`babies` changes.

The last level (8) is judged the same way but never promotes: `is_last` keeps
`need_to_increase_level` false and the card says so.

## "complete!" only when it was

The end of a level now shows the shared level card (`show_level_done_popup`) with the gate result
as its `passed` argument, so it reads "Level N complete!" with a check badge or **"Level N not
passed"** with none. Under it: the last round's own verdict ("Babies rescued: 1 of 2"), then
`Babies rescued: 4 of 6`, `Average time to a rescue: 6.3 s`, and a line saying what happens next --

- passed -> `Level passed. On to level N.`
- failed -> `You need to rescue at least 66% of the babies to pass to the next level.`

Mid-level rounds end on a small `show_game_popup` "Round over" panel with the round's babies.
`MainGlobals.global_level_is_done()` takes the gate result, so the fanfare does not play over a
level that was not passed.

**The tutorial is exempt.** Its session is one board, not a level: `on_time_over` returns after
the round popup when `game.tutorial_mode` is set, so the coach's rounds never add up to a
level end and no card lands on a caption.

## A replay starts clean

`new_game()` is called after EVERY round (main's `_on_level_sig_level_is_done`), so it cannot clear
the level's counters unconditionally. `_level_is_over` is set by `_finish_level()` and is what tells
the next `new_game()` that it is starting a LEVEL: only then does it reset `round_in_level`,
`game.corrects` and `game.mistakes`. Otherwise a retry would inherit the misses that failed the
level and could not pass it even played perfectly.

`rescue_times` is cleared at a level boundary too: the score row's rescue time is the level's.

## A failed level earns nothing

`_score_at_level_start` is stamped when a level begins and a level that misses the gate goes back to
it (`_rollback_score_on_next_level`, applied in `new_game()` when Continue is pressed). Otherwise
the gate is a scoring exploit: the score is cumulative across a session, so every failed attempt
banked its food and the retry cost nothing.

The rollback lands on Continue rather than at the moment the level ends, because watching the score
drop out from under a summary you are still reading is alarming. gorilla does not emit
`game.sig_level_is_done`, so unlike the games that save a score row per level there is nothing to
swap the kept value in for.

## Lives

- 3 lives (set in `globals.gd` via the `GenericGameUtil` constructor)
- A life goes when a monster catches you or you starve (see "Hunger"); nothing gives one back

## The old peripheral gorillas

Removed with the 2026-11-09 redesign, along with the lanes round the room, `_playfield_world_rect()`
and the count question (`AnswerOverlay` stays in the scene, unused). `peripheral_gorilla.gd` stays:
the baby gorilla is drawn by it.

## Inside Monsters

- Move on the board grid within the room
- Cannot overlap each other (one monster per cell at all times)
- Cannot enter brick cells
- Each step, in this order (`_move_agents_on_tick`, 2026-11-11):
  1. **the hunter** (the monster after the current baby) takes the shortest way to it, `hunt_chance`
  2. **a real chase**: the shortest way through the maze to the player, `smart_chase` (0 at levels
     1-2, up to 0.50 at 8). Before 2026-11-11 no level had one -- every "chase" was the loose lean.
  3. **the loose lean**: a step along the longer axis toward the player, `directed_chance`; a wall
     stops it, so it reads as drifting your way rather than hunting you
  4. otherwise straight on, or a random open way when blocked
- **While the sword's power is on they FLEE**: the chase step becomes the farthest step away
  (`_step_by_distance(..., away = true)`), and there is no lean toward the player. The doc always
  said they ran; the code never did, and a real chase would have walked them onto the sword.
- The player's walking distances are worked out once per tick (`_bfs_from`), only when needed.
- Player color (blue) is excluded from possible monster colors

## The overgrown temple (2026-11-12)

The maze was a flat floor in a random color with thin white wall bars -- among the most dated looks in
the app. It is now the ruins of a temple in the jungle:
- **Floor** (`temple_floor.gdshader` on each tile's `PipeFloor3`, its own material, told its `cell` in
  `pipe.gd` `set_rot`): worn sandstone flagstones, ONE PER CELL (everything moves cell by cell), each its
  own tone with grain, weathering, a few cracks, worn edges, and MOSS creeping out of the joints, thicker
  in the damp parts. The level's floor color only tints it a little (20%).
- **The walls are BUILT OF STONE** (2026-12-24; they were flat pale strips): `level._draw_temple_walls`, once after the maze
  is carved, from the cells' `fences`: three sculpted blocks along each edge and a post where edges meet (`things.gd`,
  `devtools/make_gorilla_things.py`: pale worn blocks, moss on some), standing up off the floor -- each shows its top and, below
  it, the face toward us (`WALL_DROP`) -- laid from the back of the maze to the front, so a nearer block covers what stands
  behind it, with a shadow on the floor. Slim on purpose (`TEMPLE_WALL` 6; at 13 they "hide everything"). The bar sprites are
  not made (`pipe.gd` `show_fence` only records the side).
- **Contrast** (once the walls were slim, "no contrast between the walls and the floor"): the floor is a
  darker sandstone (0.48-0.55), the walls PALE bleached stone; the outer wall the same.
- **Outer wall**: the same blocks and posts, at the SAME thickness, along every edge where the floor ends. It was a
  thin white bar; then heavier than the walls inside, which read as twice as heavy (2026-11-12).

## Maze Visuals

- **The maze is the whole board** (`room_rect` = the board), and the board fills the screen: `cols`
  across and as many rows as the screen's shape gives (`_apply_level`; desktop keeps a 34 px strip
  for the level label). There is no ring of empty cells round it any more.
- Floor colored with a random color (from `AGENT_COLOR_INDICES`); player `Color(0.1, 0.5, 0.99)`
- The maze is carved by a randomized DFS from the center, then `extra_passages` extra walls removed
  (never opening a 2x2 block). Bricks are not used (`_add_bricks` is not called).
- `_fill_coins()` puts apples on `apples` random empty cells (plus the super-foods and two portals),
  not on every cell: a full-screen board could not be eaten in a round.
- `game.zoomed_in = true` always set (the whole maze always visible)

## Speed

- **The moves run EVERY FRAME** (2026-12-06, the author: "jittery in all levels ... not very responsive"): `main.gd`
  `_process` calls `level.tick()`; the 50 ms `GameTick` only keeps the game clock and the saves. On the timer the
  gorilla and every monster stood at each cell until the next tick (up to 50 ms) before setting off again, and a
  turn waited for it too -- measured, 60 of 79 cell changes had a standstill, 1.1 s in 25 s of play; after, 5 of 72.
  And **a step that follows on from the last starts where and WHEN that one ended** (`player.gd` / `agent.gd`
  `set_target_pos`, Wolves' fix of 2026-11-13): it started when the level got round to it, from wherever the
  animal then was; a monster's next step is due a step after that end too (`last_major_tick_ms`).
  The level's moves run AFTER the animals' own updates (`main.gd` `process_priority` 100): a step ends in the
  animal's `_process`, and with the level first the next one began a frame late (a held frame, then a jump, at every
  cell); a chained step is placed where it is due at once, and a step that stops lands ON its cell.
- **The still ground is ONE PICTURE** (2026-12-06, `level.gd` `_bake_ground`, `scripts/still_ground.gd`): the forest
  floor and ferns, every flagstone, the wall shade, the walls, their shadows and the rim are drawn once per board,
  after the camera is set, and shown as a picture; food, bricks, wormholes and animals stay live above it. They were
  ~1,500 draw calls a frame -- on a laptop's Intel graphics 15 ms of GPU time and 14.5% of frames over 25 ms, the
  jitter the author felt; after, 0.2%, and the ground identical pixel for pixel.

- **Player**: `speed_scale = 1.5` (fixed)
- **Round timer**: `round_sec` (75-95 s), or the round ends early (see Game Flow)
- **Monster speed tiers** (every level's `agent_speed_max` is under the cap of the player's 1.5 less
  0.2; 1.4 and 1.5 used to be silently capped, so levels 6-8 had one speed): each monster gets a
  speed spread evenly from `agent_speed_min` to
  `agent_speed_max` by spawn index, capped below the player's speed.

## The super-food

**There are no super-food apples since 2026-11-09**: their power now comes from the mother's sword
(see above), which calls the same `player.ate_power()`. What follows is about that power -- its ring,
its timer, its colors -- which is unchanged.

`powers: 3` per level (`level_config.gd`) places three super-foods, the one collectible that keeps
a texture rather than being drawn: `res://art/coin-orange-w-power.png`. Eating one calls
`player.ate_power()` and opens a
**five-second window** (`DURATION_TO_STOP_POWER`) in which touching a monster kills the MONSTER for
+10 instead of killing you.

**Only the clock closes the window.** Eating a monster used to spend the power — one kill and it was
over — which made it worth exactly one monster. It no longer does, so a well-timed run through
a crowd is worth several, and that is the reason to go out of your way for one.

**The clock stands still inside a wormhole.** `warp_to()` calls `pause_power_clock()` and the far
end calls `resume_power_clock()`, which pushes `time_started_power` forward by however long the trip
took. Entering a wormhole has to be free: a player who dives in with two seconds left has to come
out with two, or they take the trip meaning to reach a monster on the far side and find the power
gone on arrival. Read elapsed time through `power_elapsed_ms()` / `power_left_ms()` /
`power_left_fraction()`, never by subtracting `time_started_power` by hand — that is what the pause
accounting exists for.

### Telling how much is left

The powered head used to be a looping tween — a one-second breath, scale 1.0↔1.2 with a green tint —
identical in the fifth second and the first. It said "powered" and never "powered for how much
longer", and with a monster's touch fatal the moment it lapses, that difference decides the round.

Two failed attempts are worth not repeating:

- **Ramping the breath from slow to fast, alone.** Rhythm is the only thing that changes, and a
  rhythm is not a quantity — the honest report was "I don't see any effect other than the change in
  rhythm". A state cue cannot double as a gauge.
- **Ending the power with a 6 Hz square-wave flash of the whole head.** It reads as a strobe and is
  genuinely unpleasant to look at, quite apart from what high-contrast flashing does to
  photosensitive players. **Do not flash this game's art.**

So the two jobs are split across two things:

| | |
|---|---|
| the head **breathes** | a smooth sine ramping `PULSE_HZ_START` 1.0 → `PULSE_HZ_END` 2.2 Hz across the five seconds, scale ×1.2 and a green tint over the player's blue. The STATE cue: powered, and running down. Nothing flashes, and the rate tops out well below anything strobe-like |
| the ring **empties** | `PowerRing`, an arc **on the gorilla's own contour** — radius 16, the head's half-size — draining a full circle → nothing and colouring green → amber → red. The QUANTITY: a glance says how much is left without counting breaths, and the colour is a second reading of the same number for a glance too short to judge length |

`PowerRing` is an inner class of `player.gd`, drawn at `z_index = z_index - 1` so it is a halo behind
the head rather than a hoop over its face, with 64 segments — checked against the *zoomed* radius,
which is the mistake Witness's 12-gon direction dots made. It is a copy of the same widget didi has,
not a shared one: games here do not reach into each other's scripts.

**Its radius is the head's, and it breathes by the same factor.** The head is a 128px frame at scale
0.25 — 32 units across, radius 16 — and `_update_power_look()` sets `_power_ring.scale` to the same
`swell` it gives `$Head.scale`. Both numbers come from the Head node, not from this game's player
scene: the 0.25 lives inside `scenes/head_anim.tscn`. A wider ring (it was 22) reads as a separate
hoop the gorilla is standing in, and one that does not breathe lets the head swell out through it.

`_update_power_look()` runs from `_process` off the power **clock**, not from a tween, for two
reasons. A looping tween cannot change its own duration, so the ramp is not expressible in one. And
tween progress does not stop in a wormhole while the clock does — the old pulse froze during a warp
while the power really was draining, so it lied at exactly the moment the player was deciding
whether to dive in.

The ring keeps updating through a warp (it is drawn at the player's origin and the warp only scales
the head), so it simply stands still, which is what the frozen clock means. The head's half of the
update is skipped while `_power_paused_at_ms > 0`, because the warp animation owns its scale then,
and while `was_hit`, because `mark_hit()`'s death tween does. `stop_power()` hides the ring and
restores `orig_head_scale` / `orig_head_color` exactly.

## Monster Spawn Safety

- `MIN_ESCAPE_DIST = 4` cells: a monster may spawn facing the player only if it is ≥ 4 cells away. If closer, its initial direction must not point toward the player. This guarantees the player always has time to react before an approaching monster reaches them.

## Difficulty Scaling

Retuned 2026-11-11, and eased from level 4 up on 2026-12-24 (`level_config.gd`):

| Level | Rounds | Pass | Cols | Apples | Sec | Monsters | Speed | Smart chase | Loose lean | Babies | Baby far | Hunt after | Hunt chance | Sword | Bananas (ms) | Extra ways |
|-------|--------|------|------|--------|-----|----------|-------|-------------|------------|--------|----------|------------|-------------|-------|--------------|------------|
| 1 | 3 | 66 | 11 | 34 | 75 | 3 | 0.30-0.70 | 0 | 30% | 2 | 0.45 | 7.0 s | 55% | 9.0 s | 2 (7000) | 30 |
| 2 | 3 | 66 | 11 | 38 | 75 | 3 | 0.40-0.85 | 0 | 35% | 2 | 0.50 | 6.0 s | 65% | 8.5 s | 2 (6500) | 24 |
| 3 | 3 | 66 | 13 | 44 | 80 | 4 | 0.50-0.95 | 10% | 40% | 2 | 0.55 | 5.5 s | 70% | 8.0 s | 3 (6000) | 26 |
| 4 | 4 | 50 | 13 | 48 | 80 | 4 | 0.50-0.95 | 10% | 40% | 2 | 0.52 | 6.0 s | 66% | 7.8 s | 3 (5500) | 28 |
| 5 | 4 | 50 | 13 | 50 | 85 | 4 | 0.52-0.96 | 11% | 41% | 2 | 0.53 | 5.9 s | 67% | 7.5 s | 3 (5000) | 28 |
| 6 | 4 | 50 | 15 | 56 | 100 | 4 | 0.53-0.97 | 12% | 42% | 2 | 0.54 | 5.8 s | 68% | 7.5 s | 4 (4500) | 34 |
| 7 | 4 | 50 | 15 | 60 | 100 | 4 | 0.54-0.98 | 13% | 43% | 2 | 0.55 | 5.7 s | 69% | 7.3 s | 4 (4000) | 34 |
| 8 | 4 | 50 | 15 | 64 | 108 | 4 | 0.56-1.00 | 14% | 44% | 2 | 0.56 | 5.6 s | 70% | 7.2 s | 4 (3500) | 34 |

- **Why it was eased.** With the gentler hunger clock (2026-12-06) the bot (`devtools/bot_players/gorilla.gd`) passed levels
  1-3 every time and 4 two times in three, but never 5-8: caught three times within a minute, or beaten to the babies (a
  hunter set off after 3.5-5 s, for a walk of 6-8 s). Those levels had 5-7 monsters at up to 1.15-1.30, chasing 25-50% of
  their steps, 18-22 extra ways, three babies from level 6 and a pass mark of 75. Now it passes 4 and 6 two times in three, 5
  one in three, 7 and 8 two in five.
- **From level 4 the baby stays about as reachable as at level 3**, and the monsters are what gets harder.
- **Eased again on 2026-12-25.** Levels 4-8 were still passed about one time in three, by a bot that dozes as by one that never does. Slower
  monsters, less chasing, babies nearer and safe longer, and more ways round (the table) hardly changed how many it saved -- about
  half -- so the mark is now 50: 4 of 8, the same four babies as level 3's 4 of 6. In the two batches together the never-dozing bot passes 20 of 35 plays on 4-8, the dozing one 19 of 35. Level 8 had three babies a round; every
  level has two.
- The loose lean only applies to the steps the smart chase did not take, so the share of steps that
  move toward the player still rises level by level.

`game.game_over_on_time_out = false`: time-over ends the round.

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`round_sec` x0.96 a step (to 70), `num_inside_monsters` +1 every 2 steps (to 10), `agent_speed_max` x1.03 a step (to 1.6). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
there says "This is the top level: the next one is a step harder."

## Settings

- `starting_difficulty` (1–10): slider in main menu

## Save Files

Uses standard `GenericGameUtil` file system with prefix `gorilla`:
- `settings_v5_gorilla.gry`
- `scores_v5_gorilla.gry`
- `ongoing_score_v5_gorilla.gry`

## Camera, Zoom and the Background

`create_camera()` fits the board to the screen:
`zoom = min(tiles_in_screen_w / board_size.x, tiles_in_screen_h / board_size.y)`. The board is
`cols` wide (11, 13 or 15) and as tall as the screen's shape allows, so the zoom **changes with the
level** (it used to with the room size).

Two consequences that have each caused a bug:

- **One camera, reused.** `create_camera()` must update the existing `game_cam`, never make a new
  one. Godot only auto-promotes a `Camera2D` to current when the viewport has none, so creating one
  per board leaked a camera each level *and* left the very first one current — the zoom stayed
  frozen at whatever the starting level needed. Starting on level 10 and walking back to level 1
  kept the level-10 view forever, while starting on level 1 looked right the whole way up.
- **The background is screen-space.** `BackgroundRect` lives under `BgLayer` (a `CanvasLayer` at
  `layer = -1` with `follow_viewport_enabled` off), *not* under `Level`, which does follow the
  viewport. At zoom 0.9412 the visible world is 722 px wide against a 680 px viewport, so a
  world-space background leaves ~21 px of bare screen down each side. In screen space it covers at
  any zoom.

**World pixels are not screen pixels here.** Anything positioned from `MainGlobals.screen_size` but
placed in world coordinates is wrong by the zoom factor — off-screen at zoom > 1, short of the edge
at zoom < 1. (`_playfield_world_rect()`, which converted the visible band into world coordinates for
the old peripheral gorilla lanes, went with them.)

## Maze Wall Corners

Each interior wall is a `fence_inner_wall.png` sprite drawn **inside** its owning cell along one
edge — `_create_maze()` only ever uses fence dirs 0 (right) and 1 (bottom), so a right fence covers
the 2 px strip just left of the cell boundary and a bottom fence the strip just above it.

That inset means the four L-junction orientations are not equivalent. Where a wall runs **right**
from a corner and another runs **down** from it, the two bars meet only at a point and the corner
square itself is covered by neither. The other three orientations are covered by one bar or the
other, which is why only the top-left L ever looked wrong:

```
top-left (was broken)   top-right      bottom-left     bottom-right
   ?----                   ----+           +              +----
   |                           |           |----       ----|
```

`pipe.gd show_corner_patch()` fills that square with the matching corner of the wall texture, so
the wall's own shading carries through. A cell owns the patch for its **own** top-left corner.
`_patch_wall_corners()` runs at the very end of `_create_maze()`, after every fence is final —
running it earlier would patch corners that the extra-passage pass then opens up.

**Only a bare elbow gets a patch.** Needing a bottom fence above and a right fence to the left is
not sufficient: if a wall *continues* past the corner the square is already covered, and repainting
those 2 px lands slightly off and shows as a seam — a T looked like its stem poked above the head.
Both continuations belong to the **diagonal** cell (x-1, y-1): its bottom fence is the wall running
left of the corner, its right fence the wall running up from it. If either exists, no patch.

| junction | diag bottom | diag right | patched |
|----------|-------------|------------|---------|
| bare elbow ⌐ | – | – | **yes** |
| T, head runs left | ✓ | – | no |
| T, stem runs up | – | ✓ | no |
| cross + | ✓ | ✓ | no |

The bar thickness is **measured from the texture's alpha once at runtime** (`_wall_thickness()`,
cached in a `static var`) rather than hardcoded, so the patch stays correct if the wall art is
redrawn. It currently measures 2 px, against a 40×40 texture drawn 1:1 over a 40 px tile.

## Key Implementation Notes

- **Every animation is bound to the node it animates** (2026-12-06, `player.gd`, `agent.gd`, `pipe.gd`:
  `MainGlobals.make_tween().bind_node(self)`): the tweens run on the scene root and their closing code touches the
  gorilla, a monster or a portal; in Wolves the same pattern crashed the app when an animal was freed mid-animation.

- `has_player` and `has_agent` are separate fields on `OneCell` — monsters can enter the player's cell (collision by pixel distance), but cannot enter cells already occupied by other monsters
- `_can_agent_go_to()` checks `has_agent` only; `can_go_to()` (player) checks neither
- Random walk monsters: keep current direction unless blocked by wall/brick/agent; only pick new direction when blocked
- Directed monsters: steers toward player; falls back to random if path blocked; final `has_agent` guard prevents two directed monsters claiming same cell in same tick
- `game.init_sizes()` must be called inside `increase_difficulty()` before `create_board()` so `board_size` is valid
- Bricks shown via `pipe.gd set_rot()` inside the `game.zoomed_in` branch
- `_ensure_room_connected()` runs after all bricks placed; BFS flood-fill from player start; removes border bricks iteratively until all non-brick room cells are reachable
- `coins[p]` stores `true`; erased on pickup; `coins.is_empty()` triggers the gorilla question
- `_fill_coins()` iterates all room tiles after bricks are placed; only puts coins on `is_fillable()` cells
- All sounds loaded from `res://art/sounds/` (shared root folder); gorilla-specific art in `gorilla/art/` (graphics only)
- Pickup sound: `Retro PickUp Coin 07.ogg` (the file keeps its name; the object is food)

## Scene / Script Structure

```
gorilla/
├── art/
│   ├── floor1-2.png       (copied from mmm)
│   └── grass.png          (copied from mmm)
├── docs/
│   └── design.md
├── scenes/
│   ├── main.tscn               (root scene)
│   ├── level.tscn              (CanvasLayer with the maze; its AnswerOverlay is unused since 2026-11-09)
│   ├── agent.tscn              (inside monster)
│   ├── player.tscn             (player character)
│   ├── pipe.tscn               (room floor tile)
│   ├── empty_space.tscn        (wall tile ring outside the maze; none since the maze is the board)
│   └── peripheral_gorilla.tscn (the old edge-crossing gorilla; no longer spawned)
└── scripts/
    ├── globals.gd              (GorillaG autoload)
    ├── main.gd                 (orchestrator)
    ├── level.gd                (core gameplay)
    ├── agent.gd                (inside monster logic)
    ├── player.gd               (player movement)
    ├── pipe.gd                 (room tile logic)
    ├── empty_space.gd          (wall visibility logic)
    ├── things.gd               (the sculpted things: blocks, posts, food, the baby, the mother and her sword)
    ├── apple_art.gd            (an apple)
    ├── gorilla_body.gd         (the poster's sculpted gorillas: skin and fur, + fur.gdshader, hide.gdshader)
    ├── peripheral_gorilla.gd   (the figure the baby extends: which way it looks, its stride)
    ├── baby_gorilla.gd         (the lost baby: the figure, small, walking cell to cell)
    └── banana_art.gd           (a bunch of bananas)
```

## Tutorial

Coached tutorial in `gorilla/scripts/tutorial.gd`; see `docs/tutorials.md` for the framework.
Rewritten for the 2026-11-09 redesign:

1. the maze and the apples; 2. this is you; 3. swipe to turn (waits for a real steer,
   `player_steered`, because the player walks by itself);
4. **a lost baby**: its setup places one (`tutorial_spawn_baby`) and the step spotlights it with the
   game frozen; 5. **rescue it**: waits for `baby_rescued`;
6. **its mother** (`tutorial_spawn_mother`, who waits as long as it takes in the lesson), spotlit;
7. **the sword**: waits for `gift_taken`; 8. keep eating (the hunger ring); 9. **bananas**
   (`tutorial_spawn_banana`, which waits in the lesson), spotlit; 10. eat it (`banana_taken`);
11. monsters (`tutorial_show_a_monster` puts one far away, named and pointed at); 12. the gate.

`_tutorial_setup()` switches off the automatic babies and bananas and sets one baby per round, so
the coach's board can end once the baby it placed is saved. `new_game` sets
`num_inside_monsters = 0` in tutorial mode: being killed halfway through a lesson teaches nothing,
and with no monsters the placed baby is never hunted.

**Movement wording**: this game does NOT have the drawn-path movement wolves and storm use. A swipe
sets a direction and the player keeps walking that way until they turn.

### Tutorial: the last step

gorilla's tutorial ends with four talking steps in a row (4-7), which made it the loudest victim of
a bug in the shared runner: one tap was delivered as both a touch and a synthesized mouse event, so
each tap advanced two steps and the tutorial ended on the tap meant to reveal its final caption.
Only 4 of 7 steps ever reached the screen. Fixed in `scripts/tutorial.gd` (`_tap_advance`,
debounced); see `docs/tutorials.md`. Nothing in this game changed — but adjacent talking steps are
what expose that class of bug, so keep the harness check that every step is displayed.

## The lawn

The ground is ONE continuous field of drawn grass over the whole board — `scripts/grass_field.gd`,
shared by the eleven grass games — not a tile. `level.gd`'s `_fit_ground_to_board()` is the whole
installation:

```gdscript
GrassField.fit(get_node_or_null("BgLayer"), get_node_or_null("BgLayer/BackgroundRect") as CanvasItem, game, 13)
```

It hides the tiled `TextureRect` it replaces, attaches a `GrassField` control to `BgLayer` (a nested `CanvasLayer`, `layer = -1`, `follow_viewport_enabled`) so it
draws behind everything, sizes it to the board plus a four-tile margin (merged with the full canvas,
so a board smaller than the screen still has grass to the edges), and sows it. The seed is this
game's own — 13 — so no two games show the same field.

It is called twice: at the end of `_ready()`, so the lawn is already there before the first board is
built, and at the START of `create_board()`, for a level that changes the board's size. `fit()`
re-sows only when the rect actually changed, because the field is a `MultiMeshInstance2D` of tens to
hundreds of thousands of blades and room it is not something to redo between rounds.

Every empty cell used to carry its own 40x40 `grass.png`; `empty_space.gd`'s `_ready()` now hides it.
That per-cell sprite was the real reason the board looked tiled — the background alone was never
it — and the per-cell random rotation some of these games applied made it worse, because the tile
wraps seamlessly and turning a cell breaks the wrap.

`probe_lawn.gd` checks all eleven: the field exists, is the first child of its layer, is sown before
any board is built, covers the board and the canvas, retires the tiled ground only once it has
something in it, and that no cell shows its own grass again.

**Gorilla covers that lawn with a RAINFOREST FLOOR** (2026-10-30, `gorilla/scripts/forest_floor.gd`;
the author asked for a background that suits gorillas and picked this direction). The GrassField stays
exactly as above -- node, size, sowing, so the probe still holds -- but its blades are hidden and two
children are laid over it:
- `Forest`, a rect with `forest_floor.gdshader`: dark soil, soft patches of rich moss, a litter of small
  fallen leaves, and dappled canopy light, continuous in the field's coordinates. Its noise is hashed
  from coordinates kept small (`mod 289`): a plain fract-hash ran out of float precision at board
  coordinates and came out in hard-edged squares. `ForestFloor.lay()` from `_fit_ground_to_board()`.
- `Plants`, drawn once the board is built (`ForestFloor.plant()`, end of `create_board()`): a few ferns
  and big fallen leaves at random spots on ground cells, never on the room's floor nor next to it,
  and big tropical leaves overhanging from OUTSIDE the board's rect (a leaf that would reach into it
  is not drawn). Under everything, so nothing the player watches is covered.

## No snake body

This game's agents are a head and nothing else. `agent.gd` and `player.gd` used to carry the whole
trailing-body rig copied from the delivery games — `body_ids`, `bodies`, `nbody_parts`, a
`time_back_positions` trail, `find_closest_dist()`, `add_body`/`remove_body`/`final_remove_body`, a
`Skeleton` `Line2D` to string the segments on, and a `tube_animation.tscn` built from
`agent_body2.png` / `agent_body3.png` — but the level always assigned an EMPTY `body_ids`, so the
build loop never ran and not one segment was ever created. Measured by running the game and counting
the nodes, not by reading it.

All of it is gone: both scripts, the `Skeleton` node in `agent.tscn` and `player.tscn`, the
`tube_animation` scene and script, and the two PNGs. `angles` keeps a single entry, the head's
heading, which is all `set_rots()` ever read.

**parkem is the one game that really does grow a body** (four segments on level 1, two on level 2),
so its rig stays. Do not copy this game's `agent.gd` there, or the reverse.

## The caption keeps off everyone (2026-12-09)

The author: the tutorial's captions covered "the player, the big gorilla etc". No step had a `keep_clear`, so the caption
docked at the bottom over whatever stood there. Now EVERY step keeps clear of everyone on the board -- the player, the
baby, the mother, a banana, up to four monsters (`tutorial.gd` `actors`) -- and the shared coach places the caption off
them and moves it when one walks under it. Two more things the check turned up:
- **the mother's frame takes in her sword**: `visual_half` / `visual_offset` (`mother_gorilla.gd`; the tutorial's
  `_tight` reads the offset): her figure runs from -0.5 to +0.5 body heights and the sword's tip to about -1.0, so a box
  round her origin framed her feet and missed the blade;
- **she and the baby finish fading in while the coach holds the game** (`_process`, `tutorial_mode` only): they fade in
  only while the game runs, so "A lost baby" and "Its mother" framed an empty patch of floor.
Checked by a throwaway scene stepping the tutorial and measuring the caption against each actor's frame at every step
(three runs: one 6% sliver of a monster on the last step).

## The tutorial button, and the spotlight

This game passes `$Level` to `game.handle_event(event, parent)`, and the instructions screen used
to test THAT node for `start_tutorial()` — so the "Interactive tutorial" button never appeared
here, nor in Lights Out, Mind Palace, Storm or Wolves, which pass the same thing. The offer walks
up to the main scene now (`instructions_popup.offer_tutorial()`).

**The spotlights are measured, not authored.** `spot_radius` is a number of SCREEN units, and
everything in this game is drawn through a camera that zooms
(`create_camera(min(2.0, 1.0 / board_part_of_width))`) — so no literal can be right: the same 70
is snug at one zoom and a halo the size of the wall at another. Every frame in this tutorial was
too big for that reason, and tuning the numbers one at a time only moved the problem.

`spot` also accepts a Callable returning a Rect2, which `_rect_for()` hands straight back, so
`_tight()` builds the rect from the node's own sprites put through the same canvas transform the
player sees. The zoom cancels out and the authored radii are gone, so there is no dead number
left to tune. The spots came out 46x46 screen units against the 140x140 a radius of 70 produced.

`_visual_half()` cannot just read a node's size, because the player is an Area2D whose picture
lives in a child. It tries three things in order, and each was added because the one before it
left a step with **no frame at all** — which looks exactly like a step that was never written:

1. **The node's own `visual_half()`**, if it has one. The peripheral gorilla is a bare Node2D that
   DRAWS ITSELF: no sprite child exists to measure, so nothing else in this list can see it, and
   the "second job" step showed a bare screen. `peripheral_gorilla.gd` now answers for its own
   extent (`Vector2(body_height * 0.62, body_height * 0.55)`, from the shape it draws). Any
   self-drawing node a spotlight points at has to do the same.
2. **`_sprite_half(n)` on the node ITSELF** — not only its children, so a Sprite2D handed over
   directly (the super-food's `PipeCoin1`) is measurable.
3. **Its children**, for the player and the monsters.

Sprite2D and AnimatedSprite2D get DIFFERENT questions: only the first has `get_rect()`, and
asking both the same one is what made every spot silently fall back to nothing on the first
attempt.

The **Super-foods** step had a different fault with the same symptom — it carried no `spot` key
whatsoever. `superfood_spot` scans `level.board` for the first pipe with `has_coin == 1000` and
points at its sprite.

Because the failure is invisible, `probe_gorilla` now asserts that **every** step carrying a
`spot` resolves to a Rect2, and places a baby first (`tutorial_spawn_baby`) so the baby's spot
has something real to measure instead of passing vacuously. Checking "at least
two resolved" is what let two broken frames ship.

Sixteen games' tutorials still use authored `spot_radius` values, and eleven of them also zoom or
pan a camera, so the same mismatch is latent there. Left alone deliberately: nobody has reported
them, and `_tight()` is here to be copied when someone does.

## Hunger: the centre task is mandatory

The point of this game is what you notice at the EDGE of your attention while your hands are
busy. Nothing used to keep them busy — a player could park in a corner, watch the gorillas and
answer perfectly, and the count stopped measuring divided attention at all. Eating is now a
deadline.

**The allowance comes from the BOARD, not from a clock.** `_restart_hunger()` sets it to
`HUNGER_BASE_MS` plus the walking time to the nearest remaining food
(`_steps_to_nearest_coin() * _step_ms() * HUNGER_SLACK`). The board empties as a round goes
on, so a fixed timer would turn the last four apples in four corners into four death sentences;
sized this way they are four generous windows. Set when something is eaten and when the round
opens, and never shortened afterwards — walking away from the nearest food is the player's own
choice, not a moving goalpost. Manhattan distance under-counts a path around a wall, which is
what the slack is for.

**The clock only runs while the player can actually eat.** Two things stop it, and both are
cases where no food is reachable:

- **power** — you are chasing monsters, not eating, and a super-food that starved you would
  be a trap rather than a reward.
- **warping** — `_move_player_on_tick()` returns immediately while `player.warping`, so food
  cannot be eaten at all. This one was a real bug: a wormhole near the end of a round starved
  the player mid-flight, and because a warp shrinks the player to a point it looked as though
  they had simply vanished and then died of nothing. The count question never arrived. The POWER
  clock had always been paused across a warp for exactly this reason (`pause_power_clock`);
  hunger was not.

**ONE EMPTIED RING IS A DEATH.** An expired clock briefly got a second chance, re-measured from
where the player stood — which meant the ring filled TWICE before a death, and that makes the
whole graphic mean nothing: a gauge that quietly restarts is worse than a tight one. Marking the
second pass red did not save it either; the honest way to be kind is a generous allowance, not a
gauge that lies once.

`HUNGER_BASE_MS` is 9000 and `HUNGER_SLACK` is 4.0, against a walking speed of one tile per
400ms. Anyone heading for food reaches it, even going round a monster; standing still for ten
seconds does not. (2026-12-06: it was 5000 and 3.0 -- the author and the bot player both starved on
nearly every play, with a monster between them and the food.)

**The floor holds FOOD, not coins.** Coins are treasure: you pick them up because they are worth
something, and leaving one behind costs you a prize. The rule is now "keep eating or starve", and
nobody starves for want of a coin — so the objects match the rule. They are SCULPTED
(`gorilla/scripts/apple_art.gd`, 2026-12-24; they were a few circles, the shared `scripts/food_bit.gd`, now gone).
`pipe.gd` hides `PipeCoin1` for food.

**What makes it an apple is the SILHOUETTE, not the colour.** The first attempt tried to earn
contrast by choosing a hue that stood off every floor, which meant giving up the stalk and the
leaf — and what was left was a yellow disc, barely different from the coin it replaced and food
only if you were told so. The identifying marks are back: two lobes with a dip between them, a
stalk, and a leaf.

**Contrast is the OUTLINE's job, which is why the colour can be free.** The room floor is
`color_by_index(room_id).darkened(0.3)` with the index drawn at random from
`AGENT_COLOR_INDICES`: dark red, green, yellow, blue, orange, purple, cyan, magenta, pink, olive,
deep green, brown. No hue is safe — red vanishes on the dark red floor, green on the green and
olive ones. A TWO-TONE outline, dark outside and light inside, separates the shape from all of
them, because a mid-dark floor cannot be close to both. Measured across the palette the weaker of
the two still manages **4.48** contrast at worst (the dark ring alone drops to 1.42 on the deep
green floor, the light ring to 2.47 on the dark yellow one), and `probe_gorilla` walks every
index and requires 3.0, so a change to either the apple or the shared palette cannot quietly
break it.

`_lobes()` inflates each circle by the same number of PIXELS rather than scaling the shape, which
is what keeps the outline an even width at any radius. The stalk and leaf are laid down with the
dark rim behind them first, so the outline wraps the whole silhouette and not just the body.

**THE SUPER-FOODS keep their own texture.** `coin-orange-w-power.png` at 1.5x with the pulse tween,
as it always was. They were never big coins and must not become big apples either: size
says "more of the same", and this one does something different. What size cannot say — that they still have to be
eaten before the room is clear, so the round will not end while one is left — the instructions
and the tutorial say in words.

They are never called coins to the player, in either of them. They are FOOD: eating one resets
the hunger clock through the same branch as any apple, so the word has to match the rule.
"Super-food" because it is a term people already know; "pill" was avoided on purpose, since this
app keeps clear of medical framing everywhere else and there is nothing to gain by inviting it
here. PLURAL throughout: `level_config` gives every level `"powers": 2`, so a player never meets
just one. A player who took it for scenery cleared every
ordinary piece, stood about waiting for the count question, and starved, which is the likeliest
explanation for the one starving report the wormhole fix does not cover.

`_tick_hunger()` accumulates the paused time rather than restarting, so the clock resumes where
it stopped — and on the falling edge of a warp it takes a FRESH allowance, because `board_pos` is
still the near end while `warp_to` is running and the food nearest the far end is a different
apple. It also stands down entirely for `in_answering_mode`, a paused game, and a player that has
been hit or removed.

**One ring, two clocks.** Power and hunger never run at once — eating a super-food stops the
hunger clock — so they share the contour instead of fighting over the body. `PowerRing` takes a
`hunger_mode` flag and draws the same arc from a cooler palette, so the ring always means one
thing, "time left on whatever is running", and a glance still says which clock it is. Both
palettes end red, because at the end both mean the same thing.

A wedge drawn inside the gorilla was the first attempt and it was wrong: two gauges on one small
sprite, when the two quantities can never be shown at the same moment anyway.

Power owns the ring while it lasts — `set_hunger()` returns early if `has_power` — and
`stop_power()` deliberately does NOT hide it, because `_tick_hunger()` takes it back the next
frame and a ring that blanks for a frame between the two reads as a glitch.

The blink in the last sixth is held back on purpose: urgency that arrives as a NEW behaviour cuts
through, urgency that is just more of the same gets tuned out.

## Lives are the currency of a round

- A life goes on being caught or on starving, through `_lose_life()`. That round ends, a baby out at
  the time is lost, and `LIFE_PENALTY` comes off the score. The run ends only when the last life
  goes, through `sig_lives_depleted` -> `on_lives_depleted`: the level is reported FAILED
  (`MainGlobals.global_level_is_done(false)`), a baby out is lost, and `game.game_is_done(false, false)` gives the
  shared Game Over.
- **Fixed 2026-12-06** (found by the Gorilla bot player, `devtools/bot_players/gorilla.gd`): (1) A CATCH COST TWO LIVES:
  `main.gd` `_on_level_collision` called `hud.collided()`, which takes a life itself (`check_killed_and_lives_run_out`),
  and the level's `_lose_life` took another, so the third life was never played. It now only refreshes the HUD.
  (2) THE LAST LIFE DID NOT END THE RUN: `on_lives_depleted` sent `sig_level_is_done`, whose handler in `main.gd`
  starts a new game -- starving on the last life restarted the level with no lives left, no verdict on its record, and
  the next catch froze the game with no card. It ends the run now (above).
- Nothing hands a life back any more (it used to be an exact count).

`devtools/probe_gorilla.gd` drives the real scene: the tutorial's spotlights (the baby's included),
the hunger allowance, that starving spends a life and ends the round, and the cap on lives.

## What this game measures

- **The score row**: `[didwin, aborted, level, rescue_ms, pct_correct]` (since 2026-11-10).
  `rescue_ms` is the level's mean time from a baby appearing to its rescue (9999 when none was
  rescued; deliberately NOT named `rt_mean`, so such a round is never read as an answer time).
  `pct_correct` is the share of babies rescued, so every stats screen reads it as this game's
  accuracy. The scores screen's "Rescue" tab plots `rescue_ms` (`progress_time_pos` 7) with
  "% Rescued" beside it (`progress_pct_pos` 8), split by level (`progress_level_pos` 6 -- it was
  never set, so every session was pooled into one) with a level picker.
- **Answer-time metrics** (`rt_mean`, `rt_cv`, ...) come from `game.record_times(rescue_times, "rt")`,
  and only when there were rescues. `record_count("rounds_lost")` as before.
- **Trials**: one per baby, `{dist, rescued, ms}` (`dist` = walking steps from the gorilla). The
  instrument panel's own chart, "Rescue" (`game_instrument.gd` `_rescue_distance`): the time to a
  rescue against the distance, in bands of 4 steps, with the cost of each extra step as its slope.
- **Old data is hidden, not deleted.** The counting game's sessions and trials (count_error,
  true_count) measured something else, so `GenericGameUtil.DATA_FORMATS["gorilla"] = 2`: every record
  saved since carries `fmt: 2`, and `read_sessions()` / `read_trial_blocks()` skip anything older. An
  updated install shows Gorilla's statistics empty. The files keep the old records, and the cloud
  sync reads them with `read_sessions(true)`, so it syncs them as before and never drops them.

## Sounds

Taking the mother's sword plays `gift` (a short swish and a bright metallic ring). A baby rescued plays `rescue` (a bright rising marimba figure), a baby lost plays `lost` (two soft
falling notes): `devtools/make_gorilla_baby_sounds.py`. A baby's ARRIVAL has no sound, on purpose.

Caught by a monster plays `oof` (a bonk and a comic falling "wah"); eating a monster while the power is on plays `gulp` (a chomp, a rising bloop, a sparkle -- it used to pass in silence). Both from `devtools/make_action_sounds.py`. 

Made for this game by `devtools/make_action_sounds.py` (synthesized, seeded; names in code kept): `explosion` caught (a soft thump; was a car crash), `delivery` an apple eaten (a crunch; was an arcade coin), `start` a short whistle, `swoosh` the warp through a portal (a rising sweep), `feet` the gorilla knuckle-walking on leaf litter (`gorilla_steps.ogg`, a 1.4 s loop of foot, hand, foot, hand, each a dull thud and a dry crackle of leaves; it replaced a Kenney grass footstep on 2026-11-01, to suit the rainforest floor and drop the app's last third-party sound effect).

**Ambient** (2026-10-30; the footsteps were all it had): `gorilla_ambient.ogg`
(`devtools/make_ambient_sounds.py` `gorilla`), a sunny park -- a kalimba and a marimba trading a
bouncy figure in G, a frame drum, a flute tune now and then, birds -- at -6 dB under the footsteps
while the board is up (`main.gd` `_show_level`), stopped at the menu.

**The board's edge casts a soft shadow inward** (`level._add_wall_shade()`, `WALL_SHADE` 0.35 of a
tile, faint), so the room reads as enclosed rather than a flat tile sheet on the lawn. The floor
sprites are at z -1 (`pipe.gd` `_ready`) so the band lies over the floor and under the apples, bricks
and fences. It loops over the board array, not `game.board_size`.

## Look (2026-10)

- Monsters, bombs and the player are drawn by `scripts/monster_art.gd` (a menacing bug; a glossy black
  bomb with a colored band, brass collar, curling fuse and spark, upright and centered; the player a
  glossy round creature with eyes that blink -- no feet since 2026-12-11, they flashed); turns and corners eased by
  `scripts/head_anim.gd` + `scripts/path_smoother.gd`.
- The wormhole is a drawn violet vortex with spiral arms and motes (`gorilla/scripts/wormhole_art.gd`).

## The board's rim (2026-11-11)

The room is closed by `level.gd` `_draw_rim` along every edge where floor meets anything that is not
floor: the same stone blocks as the inner walls, at their thickness, along
the edge (see "Inner walls" / "Outer wall" above). The soft inward shadow (`_draw_wall_shade`) stays
under it.

## The main menu's poster

`scripts/menu_world.gd` (`main.gd` `menu_backdrop()`), REAL 3-D on the shared `scripts/menu_poster3d.gd` (2026-11-20; it was
flat vector art -- star-shaped leaf clusters, the game's cartoon figures -- "looks like a one year old child's book"):
THE RAINFOREST FLOOR AT DAWN, seen low from the side.

- **The forest, baked** (`menu_forest.webp`, `menu_forest_d.webp`; `_build_still`): great trunks (`TREES`) with furrowed
  bark (`_bark`), buttress roots (`_buttress_mesh`), moss, LEAFY CLIMBERS wound up them and leaf clusters all the way up,
  ferns growing out of the bark; lianas hanging with leaves down them and one looped between the near trunks (`_lianas`);
  ferns (`_fern_mesh`) and broad-leaved plants (`_leaf_mesh`, `_leaf_tex`) on the floor (`_understory`) -- never in front
  of the walk; a midstory of young trees with leaf masses at every depth (`_midstory`); canopy clumps close round the
  trunks (`_canopy`; scattered single leaves read as floating, bare branches as poles); a leaf-litter floor (`_litter`).
  The low sun behind the forest (shadows baked), a cool fill, a light haze and a RICHER GRADE (saturation 1.22, contrast
  1.12 -- the bake only: in the live view it turned the gorillas red; the trees were "empty" and the colors "washed out").
- **The log** (`_log`): dark wet bark, irregular moss cushions over its top (a row of equal pads read as a caterpillar), a
  cut end with growth rings and a bark rim (`_rings`); a HAND of five banana fingers fanning from their crown (laid side by
  side they merged into "a yellow triangle flag") and two apples.
- **The silverback, live**: SCULPTED since 2026-12-24 (`devtools/make_gorillas.py`, smooth blends of simple solids; it was put
  together from balls and capsules): a knuckle-walker's stance -- the shoulders well above the hips, the back sloping from the
  hump to a small rump, the head small and LOW in front of the hump, a heavy brow, a bare leathery face, hands and feet
  (`hide.gdshader`), a SILVER SADDLE. Its FUR is real (`gorilla_body.gd`, `fur.gdshader`): the skin drawn again ten times, each a
  little further out, thinning to single hairs combed the way they lie -- all the layers of a part are ONE MultiMesh, so one draw.
  Every point's color in the mesh says how long the hair is there, how silver, how shaded. Arms and legs are two bones each
  solved by IK (`_ik`, fixed lengths) to hands and feet PLANTED while they push (a lateral-sequence walk, `GAIT_T`, `DUTY`; the
  stride from the speed).
  It walks from just out of sight at the left to just out of sight at the right and starts again AT ONCE (`_walk_span`:
  no pause with an empty forest). Its soft shadow is a blob (`_blob`).
- **The baby, live** (sculpted and furred the same way), on the log on a contact shadow: breathing, legs swinging, an apple in its hand bitten every few
  seconds, its head following the silverback when near and the butterfly otherwise.
- **Live too**: two 3-D BUTTERFLIES (a blue morpho, an orange one; wings on pivots flapping about a raised angle so their
  faces show from the side), leaves drifting down, hanging fronds nodding at the top corners; in 2-D the light shafts and
  motes, and the title.

## Audio (2026-11-19)

the MENU has its own loop (`art/sounds/gorilla_menu_ambient.ogg`, `devtools/make_ambient_sounds.py` `gorilla_menu`): the game's music with the poster's world in front -- chest-beats and hoots far off, parrots, monkeys; the GAME loop carries its world too, gentler (`GAME_WORLDS`): birds and monkeys far off.

## Menu poster frame rate (2026-11-20)

The forest is a baked picture; only the gorillas, butterflies, falling leaves and fronds are live 3-D. In the live view the
sun casts NO shadow map (`shadow_enabled = bake_mode`: the forest's shadows are baked, the gorillas have blob shadows) and the
live ellipsoids and capsules are coarser (24 x 12 and 16 x 6: a few dozen pixels across, as round). Measured on the phone
(a mid-range one): 60 fps before and after, the frame's draws 258 -> 158 and triangles 238k -> 54k.

**One record for every level (2026-12-24).** The level's record is saved the moment it ends (`game.emit_sig_level_is_done`
right after the verdict), won or lost. A failed level keeps the points it began with. Leaving to the menu after the end no longer saves
that level a second time (`_did_per_level_save` is set in `on_game_is_done` too).
