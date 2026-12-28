# Mosaic (folder `mosaic`) — design

A picture is shown for a countdown, then cut into square pieces and shuffled. The player drags the
pieces back to where they were, from memory. A **round** ends when the picture is whole again, or
when the round's time runs out. **The same picture comes back for every one of the level's rounds**
-- shown again, reshuffled, rebuilt -- whether the round before was rebuilt or not, so what is
measured is **how much faster the player gets at the exact same picture**: memory, and how fast a new
memory is learned.

## Files

```
mosaic/
├── scripts/
│   ├── globals.gd        MosaicG autoload: starting level, failed rounds per level (saved)
│   ├── level_config.gd   MosaicLevelConfig: the level table (see below)
│   ├── picture.gd        MosaicPicture: the pictures, and the rule that no two pieces look alike
│   ├── main.gd           orchestrator: menu, HUD, instructions, score row
│   └── level.gd          the board, the phases, drag to swap, tap to rotate, the round flow
├── scenes/  main.tscn (Level, HUD, GameTick, Help), level.tscn (a CanvasLayer; all UI built in code)
└── art/game_screen_200.png   the chooser tile
```

## Levels -- `level_config.gd`

One level is one picture. Every field is per level:

| key | meaning |
|---|---|
| `cols`, `rows` | the grid the picture is cut into (square pieces) |
| `picture` | **a list** of kinds -- `scenery`, `poster`, `quilt`, `dino` (below); each play of the level picks one at random, so a dino level is not limited to the finite set of cards. **An empty list means every kind** (on a rotation level, every kind that can be rotated: all but dino) |
| `study_sec` | **the countdown**: how long the whole picture is shown before the shuffle -- in the first round, and again after a round that ran out of time |
| `restudy_sec` | the **shorter** countdown before a round that follows a rebuilt one: the picture is known, so the look is a reminder, not a study |
| `round_sec` | one round's time limit |
| `rounds` | how many rounds the level plays, all on the same picture |
| `pass_pct` | the level is passed when the **last round is rebuilt and** at least this percent of all its rounds were |
| `rotation` | pieces are also rotated when shuffled, and a tap rotates one a quarter turn |

**"scenery", not "landscape"**: the picture takes the board's shape, often taller than wide, and the
word "landscape" promised a wide one.

**Rotation is the table's choice**, and the table uses it only on pictures with full image content
(scenery, poster), where how the picture continues tells you which way up a piece goes. Quilts are
pure memory with no leading clues, so the table gives them **small boards** (3 x 3, 3 x 4) and **no
rotation** -- but the code does not forbid it (a 2 x 2 quilt with rotation, say). The one thing the
code does refuse is rotating a **dino card**: it keeps its whole picture, so its pieces are not square
and a quarter turn would not fit back in the cell. On a rotation level a list leaves dino out
whenever it has anything else; a list of dino cards only plays without rotation.

| level | picture | grid | rotation | first look / later look / round / rounds / pass |
|---|---|---|---|---|
| 1 | scenery | 3 x 3 | | 8 s / 4 s / 45 s / 4 / 50% |
| 2 | scenery or dino | 3 x 4 | | 10 s / 5 s / 60 s / 4 / 50% |
| 3 | poster | 4 x 4 | | 12 s / 6 s / 75 s / 4 / 60% |
| 4 | scenery | 4 x 4 | yes | 12 s / 6 s / 80 s / 4 / 60% |
| 5 | quilt | 3 x 3 | | 10 s / 5 s / 60 s / 4 / 60% |
| 6 | dino, scenery or poster | 4 x 5 | | 14 s / 7 s / 90 s / 4 / 60% |
| 7 | poster | 5 x 5 | yes | 16 s / 8 s / 110 s / 5 / 60% (70% until 2026-12-28: the average player lost the first two rounds to the clock and never passed) |
| 8 | quilt | 3 x 4 | | 12 s / 6 s / 75 s / 5 / 70% |
| 9 | scenery | 5 x 5 | yes | 18 s / 9 s / 120 s / 5 / 70% |

The quilt levels (5 and 8) have FEWER pieces than the level before them, which read as a step back: their briefing card
adds "Note: fewer pieces, but they look alike" (2026-12-05).

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`study_sec` x0.93 a step (to 10), `restudy_sec` x0.93 a step (to 5), `round_sec` x0.95 a step (to 80). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
there says "This is the top level: the next one is a step harder."

## The pictures -- `picture.gd`

Made on the CPU, so a headless probe makes the same pictures the game does. `PIECE_PX` (224) is one piece's own resolution; it is
shown at 130-340 pixels. A picture is TRIED SMALL (`DRAFT_PX`, 32 a piece) and only the one that passes the rule below is made at full
size -- so the same seed must give the same picture at any size: nothing in `draw()` may draw random numbers in a count that
depends on the size.

The four kinds are a **difficulty dial for how much of the score is memory**. A continuous picture can
be rebuilt by matching edges, like a jigsaw, without remembering anything:

- **scenery** -- nineteen LANDSCAPES (2026-12-24; they were flat hills and disc trees): mountains, lakes, coasts, fields, woods,
  canyons, ray traced once (`devtools/mosaic_scene.gdshader`, `make_mosaic_scenes.gd`) and shipped in `art/scenes/`. A round takes a
  window of one, somewhere in it, as it is or mirrored, so the same landscape comes back cut in other places. Coherent,
  memorable; edges help a lot.
- **poster** -- CUT PAPER: a background and a few large shapes, each casting its shadow (`_cut_out`, `_lay`, `art/paper.png`). Fewer
  edge cues.
- **quilt** -- every piece its own square of stuffed, stitched cloth (`art/cloth.png`): stripes, dots, checks, rings, chevrons, a big
  dot, in its own color, nothing crossing an edge. Pure memory of where each piece was.
- **dino** -- one of the shared dino cards, **whole, never cropped**: scaled to the board's width, its
  height following the card's own proportions (rounded to whole rows), so the board takes the card's
  shape and its pieces are a little taller than wide. Finite, so it shares its levels with other kinds.

**No two pieces may look alike.** Two plain-sky squares are interchangeable, so a correct answer could
look wrong. `make()` draws, compares every pair of pieces at 6 x 6 px (mean channel difference under
`SAME_BELOW` is "the same") and draws again until they all differ. On a level with rotation it also
compares each piece with itself turned -- its right way up must be knowable. ONE visible difference is enough for a person -- a bird in
a corner of open sky -- and hardly moves an average, so a pair, or a piece against itself turned, also counts as different when
its most-changed ninth does (`SPOT_SAME_BELOW`). What makes that pass:

- a soft **light falloff** across the whole picture (`_light`): a big flat shape can cover whole pieces in one color, and this gives
  each a lighter and a darker side (posters, and scenery on a rotation level);
- **`busy`** drawing on rotation levels: more, smaller shapes on a poster;
- a **darker shaded corner** on every quilt square, at a random corner;
- **a bird in open sky, another dot on cut paper** (`_help`): laid in the pieces that still look like another or like themselves
  turned.

`margin()` says how far a picture clears the rule (1 or more passes); a try must clear it by `SURE` (1.12), since the full-size
picture is not quite the same. If a kind still fails after `TRIES`: **without rotation a poster falls back to a quilt**, which always
passes -- the rule matters more than the kind; otherwise the closest attempt stands, with `_help`.

## How it looks (2026-12-24)

The board is the poster's own hall: a WALL of dressed stone in candle light (`wall.gdshader`) with a sunk bed for the picture and a
border of glass and gold tesserae round it, drawn once (`StillGround`). Whole, the picture is seamless; cut, each piece is a glazed
TILE of its own (`piece.gdshader`): rounded corners, a beveled edge lit from the upper left WHICHEVER WAY THE PIECE IS TURNED -- so
the light never tells which way is up -- and a gap to its neighbors.

## A round -- `level.gd`

Phases: `STUDY` -> `SHUFFLE` -> `PLAY` -> `SOLVED` or `TIMEUP` -> `ROUND_CARD` -> `REVEAL` -> `STUDY`
... and after the last round, `DONE`.

- **The level intro** gives the rounds, the pieces, the picture kind picked, each round's time, whether
  pieces are rotated and the share of rounds needed to pass.
- **STUDY**: the whole picture, the countdown in the caption ("Remember the picture · 6") and in the
  bar. The number is not on the picture: it would cover part of what is being remembered. Its length
  is `study_sec` in the first round and after a round that ran out, `restudy_sec` after a rebuilt one
  (`study_now_ms()`, read live from the level's values).
- **SHUFFLE -- not shown as movement.** Pieces sliding to their new places would be a trail to follow
  back. Every piece flips over where it stands (a staggered wave), the board is briefly all backs,
  every piece takes its new place and turn, and every piece flips up again (staggered). Only a few
  pieces are left where they belong (at most one in eight); with rotation at least half are rotated.
- **PLAY**: every piece wears an outline until the picture is whole again. The round's time is the
  bar.
- **SOLVED** ("Whole again!") or **TIMEUP** ("Time's up" -- counted in `failed_rounds` and in
  `MosaicG.fails_by_level` across sessions, saved in the settings), for a second.
- **ROUND_CARD**: a short card between rounds -- the result, the time (if rebuilt) and the rounds left. Closing it starts the next round. Not after the last round: the level card
  covers it. (In a tutorial there is no card; the next round follows directly.)
- **REVEAL**: every piece flips back home and upright, and the countdown starts the next round -- the
  same picture, whether the round before was rebuilt or not.
- **DONE**: the level card lists every round's time (or "time ran out"; one row each up to six rounds,
  past that five to a row, "Rounds 6-10 (sec): 22, 18, -, 15, 12", since the card does not scroll), the last rebuild against the
  first ("35% faster"), the rounds rebuilt, "Total level moves" (all its rounds) and rotations. Only this play: the
  all-time count of failed rounds is recorded (`failed_rounds_level_total`), not shown. **Passed** (`passed()`) when the last round was rebuilt and at least `pass_pct` of the
  rounds were.

### Input -- drag to swap, tap to rotate

Mouse button and mouse motion only: touch is emulated as mouse, and taking both would see every touch
twice. A press on a piece and a move beyond `TAP_SLOP` lifts it (bigger, on top) and it follows the
pointer; on release, **the piece's middle** -- not the finger, which covers it on a phone -- picks the
cell, and the piece there goes to where the lifted one came from. A release with no drag is a **tap**:
on a level with rotation it rotates the piece a quarter turn, otherwise nothing.

## What is recorded

The score row (`score_columns`): `didwin, aborted, level, last_round_ms, first_try_pct, rounds_played,
moves, failed_rounds`.

- `last_round_ms` -- the **last round's** time, **only when that round was rebuilt** (0 when it ran
  out). It is the Speed tab ("Last round") and its chart; a 0 is skipped there.
- `solve_ms` -- the same time, in the metrics, and **only present when there is one**: the Summary row
  reads every record that has the key, and a 0 would count as the fastest rebuild ever
- `first_try_pct` -- the share of pieces in place when the first round ended (100 if it was rebuilt)
- `rounds_played`, `failed_rounds`, `moves` (swaps)
- metrics: `round_times_ms` and `round_solved` (every round, in order -- the learning curve on one
  picture), `first_solve_ms`, `faster_pct` (the last rebuilt round against the first rebuilt one, in
  percent; 0 with fewer than two rebuilt rounds), `solved_rounds`, the rebuilt rounds' times as a
  `round_*` block, `turns`, `rounds_allowed`, and `failed_rounds_level_total`
- task signature: grid, picture kind, rotation, both countdowns, round time and rounds

**The stats screens.** Speed lists each session's last-round time, one level at a time (picked from
the level bar above the table, which every game's per-level table now has), in seconds (the scores
screen switches an ms column to seconds once every time in it is 3 s or more). Charts has "Last
round" (the same, one line per level, by session) and Mosaic's own view, **"Rounds"**
(`GameInstrument._round_curves`): one line per level, x = round 1, 2, 3 ..., y = the mean time to
rebuild that round over every session at that level, rebuilt rounds only -- a round that ran out has
no rebuild time, and its limit would draw a time nobody took. It is read from the session records,
not from trials.

The Summary shows Time to rebuild the picture (last round), How much faster by the last round, Pieces
right in the first round, and Rounds that ran out of time (`GameInstrument.SUMMARY_ROWS`,
`StatsOverview.METRICS`). Points: what was left of each rebuilt round, plus 20 for rebuilding it at
all.

`devtools/probe_mosaic.gd` checks the picture rule for every full-picture kind on grids up to 5 x 5
with and without rotation and for quilts on small boards without, that a quilt level plays without
rotation whatever the table says and that the table gives quilts small boards; that after a rebuilt
round the same picture comes back whole with the shorter countdown, and after a failed one with the
full countdown; that every round is played and recorded, the round card's contents, and the pass
rule; a whole level (countdown, shuffle, outlines, solving by swaps and by rotations), a round that
runs out (counted, the picture shown again whole), and the real input (a drag swaps, a tap rotates only
with rotation). `devtools/seed_demo.gd` seeds Mosaic's history as the game saves it.

## The chooser tile

`art/game_screen_200.png` (200 x 200) is **drawn** (`devtools/make_thumbs.py`, `mosaic()`): a bold,
simple scenery picture (a big sun, a cloud, hills, a red-roofed house, a tree) cut 3 x 3, square pieces
reaching the tile's edges with gaps between them, and SHUFFLED so the wrongness reads at any
size -- grass on top, sky at the bottom, the house upside down in the center. The game's own pictures
were too detailed to read once cut up and shrunk, and arrows or a lifted piece vanished when small.

## Not yet

No coached tutorial (`MainCfg.tutorials`); the instructions screen explains it.

## Sounds

An ambient (`mosaic_ambient.ogg`, `devtools/make_ambient_sounds.py`: a kalimba ostinato under a glass-bell melody; it was a slow pad of drifting chords) plays while the board is up (`main.gd` `show_level`, -6 dB) and stops at the menu. The swap and solved sounds were registered all along but inaudible until the shared registry stopped using positional players.

Made for this game by `devtools/make_answer_sounds.py` (synthesized, seeded; one timbre per family of
games): `swap` a tile sliding into place, `solved` a full chime arpeggio for the picture solved. They replaced an arcade coin and a swoosh shared by nearly every game in the app.

## The level card (2026-11-12)

The card before a level is its facts only (rounds, pieces, picture, time per round, rotation, pass
mark). It used to end with a paragraph on how to play, repeated on every level; that is the
instructions screen's, which also gained "To pass a level, rebuild it in the last round too."

## The main menu's poster

`scripts/menu_world.gd` (`main.gd` `menu_backdrop()`), one of the RAY-MARCHED posters on `scripts/scene_poster.gd` (`main/docs/pictures.md`; 2026-12-28, a small
mosaic in a dark candlelit hall before): THE MOSAIC MAKER'S WALL IN THE AFTERNOON SUN (`devtools/scenes/mosaic.glsl`), 3720 glazed stones. Inside the border the wall is bare mortar
with the drawing on it, and A PICTURE IS BUILT THERE THING BY THING by stones flying up from the bowls (`_when` says which thing a stone belongs to and when it sets off): the sea rolls in from
the left (`SEA`), the hull (`HULL`), the sail goes up (`SAIL`), the sun grows from its middle (`SUN`), the sky spreads out from it (`SKY`), two fish come in last (`FISH`). A stone just laid
catches the light. The whole glitters and its sun glows (`SHINE`), then it comes down from one corner to the other, back into the bowls (`TAKE`), and it begins again: a round of ~27 s. A menu
opens on the sea and the hull, with the sail going up (`_clock`).
(Before that, patches of a nearly whole picture were filled in over 21 s -- the author: "tiles fly up, then down, but that's it. nothing is built or dismantled"; and at first only its lower right corner -- "everything happens in just one corner". SOMETHING RECOGNIZABLE MUST GROW, within the first seconds.)
- The wall's picture is BARE; the finished mosaic is a second one (`art/part_whole.webp`, `make_scene.py mosaic parts`), and a stone that lies is its own cell of it.
- Every stone is one instance of one mesh, drawn three times over (those that lie, the shadows, those in the air), and works out its flight in `scripts/menu_stones.gdshader` from its two turns: as the picture is laid, and as it comes down.
  Their colors are read from `art/stones_map.png`; `stones_tumble.png` is one plain stone turning over (`devtools/make_mosaic_stones.py`; its `FIRST` and the script's must agree).
- After a change of the scene: the pictures, then the parts, then the stones. Made up, never the board: the menu also opens mid-game.

## Audio (2026-11-19)

the MENU has its own loop (`art/sounds/mosaic_menu_ambient.ogg`, `devtools/make_ambient_sounds.py` `mosaic_menu`): the game's music with the poster's world in front -- tiles clinking, the nipper; new action sounds (`devtools/make_game_sounds.py`): `pick` as a tile is lifted, `flip` as the pieces turn.
