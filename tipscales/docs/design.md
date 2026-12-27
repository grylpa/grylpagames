# Tip the Scales (`tipscales`)

A weigh-house logic puzzle, in the Einstein-riddle family. The design comes from Mor's desktop game
"Scales" (`mor/einstein/` in the private repo: `plan.md`, `assumptions.md`, `project.md`, a mockup);
this is that game remade for a phone, in Godot. Category: Brain twisters. Folder and save key
`tipscales`; autoloads `TipscalesG` (`scripts/globals.gd`) and `TipscalesLevelConfig`.

## The puzzle

- Crates come in COLOR SETS (rows). A color has `crates` crates, A, B, C..., which weigh 1..`crates` kg,
  each weight once: two crates of one color never weigh the same; crates of different colors may.
- The clues are BALANCE SCALES, every one true for the hidden weights (`puzzle.gd` `T`):

| Type | Picture | Meaning |
|---|---|---|
| EQUAL | A level with B (different colors) | A = B |
| OFFSET | A level with B plus a brass weight k | A = B + k |
| SUM_EQ | A + B level with C | A + B = C |
| SUM_LIGHTER | C down, A + B up | A + B < C |
| PAIRS_EQ | A + B level with C + D | A + B = C + D |
| BETWEEN | three crates on a shelf, the middle one raised | A lies between B and C (either order) |
| HEAVIER | A down | A > B |
| SUM_HEAVIER | A + B down | A + B > C |

- Every puzzle has exactly ONE answer and is solvable by LOGIC ALONE (`puzzle.gd`): the generator picks
  the hidden weights, adds random true clues until two rule families -- the CLUE RULE (keep only the
  weights some satisfying combination of a clue's crates uses) and the COLOR RULES (a crate down to one
  weight takes it from its color; a weight only one crate of a color can still take is that crate's) --
  fix every crate, drops every clue the rest can do without, then adds the level's `spare` clues. For
  deeper puzzles it makes `tries` and keeps the one needing the most ROUNDS OF DEDUCTION (`depth_of`).
  All of this is Mor's design, ported from the specification (the Java source was not in the folder).
- `devtools/probe_tipscales_gen.gd` checks it, per level: one answer by search, solvable by logic, every
  clue true, and a blank board finished by HINTS alone with no wrong step; and times the generator.
  Measured (GDScript, desktop): 1 ms for 2x4 up to about 1.2 s for 6x6 -- so a puzzle is generated on a
  WORKER THREAD (`WorkerThreadPool`), the next one while the current one is played.
- **THE PUZZLE BANK** (2026-12-06, `scripts/puzzle_bank.gd`, `data/puzzle_bank.tres`): the game no longer generates
  while playing. 8,700 puzzles made ahead of time by the same generator, one try each (400 / 400 / 600 / 800 / 1000 /
  1500 / 4000 for levels 1-7), each level's SORTED BY DEPTH and stored with the settings it was made for (`signature`:
  colors, crates, mix, spare, k_max). A level draws at rank `u^(1/tries)` of its list, which is exactly "the hardest of
  `tries` puzzles", with its colors (rows) and the crates within each row shuffled -- the logic is unchanged by both --
  and skips any of the last 60 drawn. Puzzles are short codes (`encode`: the answer, then each clue's type, crates in
  base 36 and its number). 1.2 MB of text, 570 KB zipped. Why: generating took about 1.4 s a try at level 7 on a desktop,
  several times that on a phone, and the web build has no threads, so the endless steps (more tries) froze the screen.
  A level whose settings no longer match its bank generates as before (and the tutorial always does). **Rebuild it
  whenever a level's colors, crates, mix, spare or k_max change**: `bash devtools/bots/make_tipscales_bank.sh` (about
  20 minutes on 14 cores; seeded, so a rebuild is the same bank). The depths found, rounds of deduction: level 1 mostly 2-3,
  level 4 5-9, level 7 9-18 with a median of 13 and a tail to 29.

## Made for a phone (what changed from Mor's desktop version)

Mor's screen put up to 216 candidate numbers, 18 px each, in a 6x6 grid beside a scrolling panel of up
to 28 clue cards, played with left-click (place), right-click (cross out), hover (frame a clue's crates)
and Space (hold). None of that works on a phone, and an Expert puzzle took tens of minutes. So:

- **Short puzzles, more of them.** A level is `puzzles` (3) puzzles; the size grows with the level, from
  2 colors of 4 crates to 6 of 6 (`level_config.gd`), and the depth through the clue MIX (strong clues
  on the first levels, weak "tipping" ones later), the spare clues and `tries`.
- **The WORKBENCH: one crate at a time.** The board only SHOWS the crates (each with a paper tag of the
  weights it may still have, or its weight). Tapping a crate puts it on the workbench under the board
  -- and the crate itself grows a little (`LIFT_SCALE` 1.10, eased in and back out, drawn over its
  neighbors; `_animate_lift`) --
  with its weights as big iron bell weights (the crate itself shown only as its letter on a weight in its
color -- a picture of the crate and its name in words were too much): TAP one to cross it out (or back), LONG-PRESS one
  (`LONG_PRESS_MS`; a gold ring fills round it, shown only once the finger has held for `RING_AFTER_MS` -- from the first moment, every plain tap flashed a quarter of it) to settle the crate on it at once.
- **The papers that name the crate are MARKED.** While a crate is on the workbench, every paper naming it
  has its browned EDGE in the workbench leather's green instead (`RELEVANT`, its hue raised to
  read on the dark counter; the papers are baked twice, `paper.gdshader` `edge_col`, `_tex_paper_rel`) --
  frames drawn round it, thin or thick, were tried and did not look good (the author); the crate's stamp inside is not marked (the author); the rest are left as they are -- NOT dimmed,
  since dimmed is what a paper set aside looks like and the two read the same (the author). Nothing is
  reordered, and if none of the marked papers is in view the first is scrolled to ("SCALES 12 · 4
  RELEVANT"). They used to be the only papers LISTED: the list jumping away and back was confusing (the author). Tapping a ticket FOCUSES it: its crates are framed
  on the board in their own colors (Mor's hover frames). Its brass button sets it aside, to the end of the list
  (Mor's order); a ticket whose crates are all settled is SETTLED and moves down by itself.
- **Crossing out is FREE** (2026-11-16; it was the Einstein game's rule, the true weight protected and a
  refusal counted as a mistake -- but every refusal TOLD the player that weight was the crate's: "a huge
  hint"). Nothing is checked as it is done. A crate down to one weight gets its BRASS PLATE unchecked and its
  weight leaves the rest of its color; a rubbed-off weight is tapped back the same way, which takes the
  plate off again. The plates are derived afresh from the slates after every move (`_recompute`). A
  MISTAKE is counted only when one SHOWS (the counter cannot be used as a probe): a crate left with NO weight
  (a red "?" on its slate: two plates in its color took its last ones), every crate plated but the scales
  NOT BALANCING (said without saying where), or Hint having to point out a weight rubbed off wrongly. Considered and turned down
  by the author: a verdict the moment a crate is plated. The crates' points come when the puzzle balances.
- **The explained hint** (Mor's) SHOWS a step, it does not make it (2026-11-17, the author: pressing Hint
  over and over solved a puzzle at a profit). FIRST, if a weight a crate really has was rubbed off, Hint
  points it out ("Red C can still weigh 3 kg -- nothing rules that out. It was rubbed off by mistake: tap it
  back."), a mistake as well as a hint. Otherwise `puzzle.next_step` finds the simplest deduction from the
  player's own board -- the color rule first, then clues naming fewer crates, the live ones before those set
  aside -- frames the crates it is about (green, `_hint_rings`, 4 s), focuses and scrolls to its ticket, and
  says why: "Hint: from Gold B = Red C + 2, Gold B can't be 1 or 2 kg; Red C can't be 5 or 6 kg." or "Hint:
  Teal D must be 4 kg -- no other teal crate can still weigh 4." The player makes the move.
  A LEVEL HAS `HINTS_PER_LEVEL` (3), shown on the button ("Hint · 2", grey at 0: "No hints left on this
  level."), each -5. A hint this puzzle has already given is shown again FREE (`_hints_given`), and a
  pointed-out mistake is counted once. The tutorial's hints are unlimited and free. The briefing card lists
  "Hints: 3".

## The screen (`scripts/level.gd`, drawn in code)

Top to bottom, laid out by `_layout()` for the 680-wide canvas (phone 1200 tall, desktop 788): the HUD
strip (score, settled : mistakes, the level in the strip -- no clock), the BOARD (column letters above;
the cell height gives way first when the rows do not fit), the WORKBENCH (idle: the puzzle's progress
and the Hint button), the MESSAGE line, the tickets' header, and the TICKETS, two to a row, scrolling by
drag with a fling (or the wheel), stopping above the app's button bar.

THE LOOK (`scripts/scales_art.gd` and four shaders), a WEIGH-HOUSE AT LAMPLIGHT. The first pass followed
Mor's screen grab (a grid of tiles beside a grid of cards, on dark boards) and was "far from amazing ...
you stayed too close to the original grab"; the second builds a place:
- THE RACK (`weighhouse.gdshader`): a back wall of warm plaster under a lamp, walnut posts either side
  of the board and a SHELF under every row of crates -- laid from the board's own geometry, passed in as
  uniforms by `_layout()` -- each lit on its front edge and shading the wall beneath.
- THE CRATES (`crate.gdshader`): pine planks under a coat of the set's paint, the grain showing through,
  rubbed back to bare wood only along the plank edges and in a scuff or two (a blotchier wear read as
  grime at this size); darker frame boards with a lit bevel; iron corner brackets with rivets; nail
  heads. On top (`draw_crate`): the letter sprayed through a stencil, and a SLATE hung on a nail with the
  weights the crate may still have CHALKED on it -- a weight crossed out is rubbed off, leaving a smudge.
  A settled crate wears a BRASS PLATE with its weight stamped in.
- THE WORKBENCH (`leather.gdshader`): green pebbled leather with a gold-tooled double rule, laid on
  the counter -- NO walnut frame round it any more, and the crates start right under the top strip (`top`
  50, just under the strip's counters, `head` 6, bench 94 / 64 tall) with only 6 of rack over the top row (it was 30) and the rack clear
  of the strip: both were room the crates needed, most on the big boards (the author:
  "a lot of wasted space above the crates"); the weights on it are CAST-IRON BELLS lit from above (brass for the
  crate's own once settled), a weight crossed out chalked through.
- THE COUNTER below (the same shader): dark oak boards with a rounded lip, and on it THE CLUE PAPERS
  (`paper.gdshader`): old ledger slips, laid paper with fibers, foxing, browned and DECKLED (torn) edges and
  a soft fold, each lying a little askew (up to 1.4 degrees). On each stands a small BRASS BALANCE (2026-12-25, `art/balance.png`, made by
  `devtools/make_balance.py`: turned brass in parts -- base, shaft, head, beam, pan -- which `scales_art.gd` `_part` puts together at the clue's tilt),
  with little painted WOODEN CRATES in its pans, the same crates as on the rack (`minis`, baked with the other materials). Everything stays on
  the paper and clear of its button. It was an ink engraving with colored ink stamps, hard to tell apart and running off the slip. A paper in focus glows; one whose
  crates are all known gets a red rubber stamp, DONE (it said WEIGHED until 2026-12-11; the author: "a crate can be
  weighed, but not a rule"). **OFF BALANCE** (2026-12-11, the author: with every crate
  plated but wrong, every paper wore the stamp and nothing said what was wrong -- the red message also ran down under the
  rules' header): once a full board fails (the mistake "Every crate has a weight, but N scales are off balance"), every
  settled scale whose plated weights do not balance (`_is_broken_clue`, `PUZZLE.holds`) is shown -- at full strength
  with a red glow, a smaller red OFF BALANCE stamp on a light ground at the paper's TOP edge (across the middle it hid
  the crates), FIRST in the list (`ticket_order`), and the header says "N OFF BALANCE"; the first is put in focus, so its
  crates light on the rack. It lasts until the puzzle ends (`_show_broken`); tapping a weight back unsettles the scale.
  The message keeps to its own band (one line on a desktop, two on a phone), set smaller rather than overflowing.
  BETWEEN is three crates on a walnut shelf, the
  middle one raised, with a SWAP sign under the shelf and "either order" under the caption (a row
  of three alone read as a ruler, lightest on the left).
- The materials are shaders rendered ONCE into textures (`_bake_materials`, at twice the size, drawn
  through mipmaps), again only when the layout's sizes change: every frame only draws textures. Two
  crate variants per color, three papers.
- Six set colors -- Red, Gold, Teal, Violet, Blue, Rose -- named on every paper ("Red C"). Every letter,
  number, label, hint and status line in the app's TEXT font (`MainGlobals.get_text_font()`, Open Sans) for clarity
  (2026-11-20: it had a serif of its own, Noto Serif Bold -- "why does the tip the scales poster use its own font? and a
  serif font!"; the display font, Orbitron by default, is only for the poster's name). A solved
  puzzle swings every scale on its pivot and settles them ("Balanced!"), and `SOLVED_CARD_DELAY_S` (0.9 s) later THE
  SOLVED CARD comes up (2026-12-09, `_show_solved_card`; the author: the small "puzzle solved" line and an instant new
  puzzle went unnoticed and left no moment to get ready): the shared result card with confetti, "Balanced!", the
  puzzle's Time, "Mistakes: 2 (1 allowed)", "Hints: 0 (none allowed)", "Solved cleanly: 1 of 3 (2 required)", a line
  saying whether it was a clean solve, and a button the player presses when ready -- "Next puzzle: 2 of 3", or "See the
  results" after the level's last (then the level card). Enter or Space too; the bot closes it through `close_window`.
  Freed on reset and when the level stops. The tutorial keeps the old short line and `NEXT_PUZZLE_S`: its coach says
  "Balanced!" itself.
- THE RULE IS THE PICTURE. Written-out rules are a menu SWITCH, "Show rules" (`TipscalesG.show_rules`,
  saved as the second settings value), OFF by default: the balance says exactly the same, and without the
  text it has the whole paper, so its crates and brass weights are larger. On, the rule is written under it
  as a ROW of the same colored crate stamps with the math between them in large type (`draw_rule`,
  `rule_tokens`: "Red C" in words took the room the signs needed); BETWEEN reads "[A] between [B] & [C]".
  The papers are a little taller when the rules are on (`_card_h`). Hints still write names in words.
- THE PAPERS MOVE, they do not jump (`_animate_cards`): each eases to its place in the list. Setting one
  aside pushes its button in and dims it where it lies, with a small press (`ASIDE_HOLD_MS` 420), and only then
  does it go to the end, the others sliding up -- at once, "you can't really tell something happened".
  The set-aside control is a round BRASS PUSH-BUTTON in the corner (`scales_art.gd` `_aside_button`, the
  crates' plate brass; it was a plain inked square box): up, a domed button with a double chevron DOWN ("to
  the bottom"); set aside, pushed in (sunk, but full brass -- NOT dimmed with
  its paper, since it still works), a double chevron UP ("back up"). Not a check (it reads as
  "correct", and nothing is checked there) nor an arrow onto a line (the download sign) -- the author. Its touch area is 58 on a phone, 44 on desktop.
- The papers' header ("SCALES 11 · 1 SET ASIDE") is one size, one case (capitals) and one color (the word's gold) for the words and the numbers, 27 on a phone.
- READABLE ON A PHONE (the author: everything under the crates was unreadable): the papers stay TWO TO A ROW
  but are TALLER on a phone (`_card_h`): larger crates and brass weights, and the rule (when written
  out) in large signs. One to a row, the rule beside the
  engraving, was tried first; the author preferred the grid. The Hint button's word (29), the workbench's
  two lines and the message are larger there too. The crate letters and the
  stamps' letters have a dark outline (cream alone vanished on the gold crates); the workbench's text,
  the message line (22) and the papers' header are larger and brighter on a phone.
- MESSAGES ARE FOR NOW: a message fades after a few seconds (`MSG_*_MS`; a hint's reasoning stays 9 s) and
  the player's next good move clears it. One that stayed ("Not so fast ...") read as still true after the
  crate was settled.

## Sound

`devtools/make_tipscales_sounds.py` (synthesized, seeded): `pick` a hollow wooden knock (a crate to the
bench), `chalk` a dry scrape (a weight rubbed off or back), `settle` a brass plate tapped on over the crate's
thud, `wrong` a dull double knock, `hint` one small brass bell, `solved` the pans chiming as the scales
swing and settle, then a rising close. The ambient is `make_ambient_sounds.py` "tipscales": THE WEIGH-HOUSE
ITSELF, no tune -- the market's voices through the wall as the continuous layer (never words), and around
it a handcart on the cobbles, pigeons on the sill, the boards creaking, a scale's chains nudged, a crate
set down in another room, footsteps on the boards. Nothing melodic or rhythmic, nothing like the game's own
chalk, knocks or brass. A first version was music (slow harp arpeggios): "not really appropriate"; of a
soundscape, a piano trio, chamber music or silence, the author chose the soundscape. Started with the level,
stopped at the menu (`main.gd`).

**One highlight at a time** (2026-11-17, the author): a picked crate marks the papers naming it, and a tapped
paper marks its crates, but never both at once. Picking a crate lets a focused paper go; tapping a paper puts a
picked crate down (`_on_view_input`, `_tap_ticket`). Both used to stay up together, so the board's highlight
frames contradicted each other.

## The tutorial (`scripts/tutorial.gd`, in `MainCfg.tutorials`)

The real game on the smallest board (2 colors of 4), its puzzles FIXED (seeded from `TUTORIAL_SEED` in
tutorial mode, so the coach always meets the same board), and the level never ends under it. Steps: the
title; a silent wait until the crates are on the shelves; what the chalk means; tap a paper (`focused`); tap
one of its glowing crates (`selected`); rub off a weight the scales rule out, and that a still-possible one
is refused (`crossed`); Hint shows one step and says why, and the player makes it (`hinted`; the step puts the workbench away first,
`tutorial_close_bench`, since the Hint button shows only without a crate on it); finish the puzzle (`solved`); what a
level is and what passes it. Hooks: `tutorial_board_rect`, `tutorial_ticket_rect`,
`tutorial_focus_crates_rect`, `tutorial_bench_rect`, `tutorial_hint_rect`. `devtools/probe_tut.gd
tipscales` drives it through (`_act_tipscales`).

## The main menu's poster

**Options on show (2026-11-19):** the menu shows this game's extra option beside the level row, with no settings cog (`main_menu.show_all_options(true)` in `main.gd`); the scene MOVES up to clear them -- the level list covered the weights under the right pan on a desktop. The COUNTER the balance stands on is just above the panel (`_counter_y`: 18 / 10 above it, was 70 / 34 -- an empty band the author asked to use), so the balance is taller.

The shared menu (`main_menu.gd`, "THE POSTER") gives the screen to `scripts/menu_world.gd` (`main.gd`
`menu_backdrop()`), with only a slim panel at the foot: "Tip the Scales" in cast brass at the top, the pitch
between two short rules, and THE BALANCE -- a big brass weigh-house scale on the counter (plinth, column,
a DIAL -- a cream enamel scale plate in a brass bezel, nine ticks with a red center one, held over the pivot on two brass arms (2026-11-22: a bare arc there read as nothing) -- whose needle stands up from the beam and sweeps its ticks, pans on chains) with ONE colorful cast weight on each pan, a single
letter on it (2026-11-22, as the chooser tile; there were crates and a "2" weight), never at rest (drawn HEAVY -- a broad plinth, a thick column and
beam, big alternating chain links, each part edged in dark (`EDGE`): thinner, it was lost on a phone against
the engravings and the paneling). THE LOOP, with no pause anywhere (`CYCLE` 4 s per pair, `PAIRS`): the beam tips to
the heavier weight -- the larger one, `LIGHT_SCALE` 0.76 for the other, heavier on the right and the left in turn -- and
as each cycle starts the two weights MORPH into the next pair (`_morph`, over `MORPH` 0.9 s: the new weight's picture
fades in over the old, both at the size between theirs, scaled about the foot, so the weight is whole at every moment)
while the beam swings over (`_beam_angle`: each cycle adds a damped spring step that sets off at zero speed to what the
earlier cycles are still doing, eased in over its first 0.6 s so it sets off without a kick -- no jump, no jerk, never
still; 0.13 rad each way).
Behind it THE WALL, in three layers under the balance (`_draw_wall_layer`; the papered wall and the
dressing drawn once, the view every frame): olive-striped wallpaper with a small gilt motif, aged toward
the corners, a picture rail, an oak chair rail and raised wainscot panels; a tall arched window centered
behind the balance -- a moulded casing with a keystone, a deep reveal, a fanlight and small panes, faint
reflections on the glass, a sill -- looking out on a night sky over a town's roofline (a spire, a few lit
windows), two soft moonlit wisps of cloud drifting across a moon (`_draw_clouds`, a layer CLIPPED to the sky in the glass, 2026-11-22: unclipped blobs drifted out over the wallpaper and the lowest crossed the roofs like smoke) with a halo, a lit limb and its seas; velvet curtains in lit and
shaded folds under a scalloped pelmet on a brass rod with finials, held back by gold cords with tassels;
two engravings (a steelyard, a pair of scales: hatched sky, horizon, the subject in ink) in moulded gilt
frames with a cream mat, hung a touch askew by a cord on two screw eyes from hooks on the picture rail,
casting shadows. The house's brass standard weights stand on the counter, largest to smallest. (Earlier:
the game's rack of crates behind it -- "we don't do that"; then a plain window and flat curtains, a
moonlight slab across the glass, flat frames -- "strange and plain", the author.) Made up, never the board.

## Scoring and levels

- THE LEVELS ARE RANKS in the weigh-house (`level_config.gd` "name"): 1 Porter, 2 Clerk, 3 Weigher,
  4 Bookkeeper, 5 Assayer, 6 Warden, 7 Weighmaster -- "3 · Weigher" in the menu, "Level 3: Weigher" on the
  briefing card, "3 · Weigher" in the HUD strip (its box is 200 wide: the long form ran off its edge).
- WHILE A PUZZLE IS GENERATED (only when a level's bank does not match it, or in the tutorial), a card over the dimmed board says so -- "Stacking the crates..." under a small brass balance
  rocking (`_draw_waiting`); it was a line of text, easily missed.

- +1 a crate, +10 a puzzle, both when it balances, +5 more if CLEAN (at most `CLEAN_MISTAKES` (1) mistake and no
  hint); -2 a mistake, -5 a hint (3 a level, and they do not make the move). Starts at 0. No session clock.
- A level passes when `pass_pct` (66) of its puzzles were solved cleanly: 2 of 3.
- Score row: `[didwin, aborted, level, mean seconds per puzzle, % clean]`; the puzzle times are recorded
  whole (`record_times(..., "puzzle")`), and mistakes, hints and puzzles solved are counted.

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`tries` +2 a step (to 40; it was +1 to 8 while every try was generated in front of the player). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
there says "This is the top level: the next one is a step harder." `tries` is how many puzzles the one needing the most rounds of deduction is the hardest of, so MORE tries is harder: drawn from the bank, step 10 (23 tries) gave puzzles of depth 17-23 where step 0 gave 16-19, and at 40 a puzzle comes from the hardest 2.5% of the level-7 bank.

## Published

In the games document (`docs/the-nomizo-games.md`, Brain twisters) and on the site: the descriptions page
(built), the category shelf in `games/index.html`, the thumbnail columns in `index.html`, `thumbs.js`
`NAMES`, and `thumbnails/tipscales.png` (the chooser tile).

The chooser tile is drawn by `devtools/make_tipscales_tile.gd` into `devtools/thumb_preview/tipscales.png` for
review, then installed with `install_thumbs.py tipscales`; after that, copy it to the site's `thumbnails/` and rebuild
the games document. A redraw (2026-11-22: the chains did not show, the letters were too small, it was dull) waits there
for approval: a big brass balance under a lamp, tipped hard -- on each pan ONE colorful cast weight with a single letter
(red A down, teal B up), heavy chain links with a dark edge -- against a navy damask wall, a walnut wainscot and the oak
counter: big, colorful shapes that read at 200 px.

## Files

```
tipscales/
├── art/game_screen_200.png     (the chooser tile: devtools/make_tipscales_tile.gd)
├── data/puzzle_bank.tres       (the puzzle bank: devtools/bots/make_tipscales_bank.sh)
├── docs/design.md
├── scenes/main.tscn, level.tscn
└── scripts/
    ├── globals.gd          (TipscalesG: starting level; no session clock)
    ├── level_config.gd     (TipscalesLevelConfig: sizes, clue mixes, spare clues, puzzles, pass)
    ├── main.gd             (menu, instructions, scores)
    ├── menu_world.gd       (the main menu's poster: the name in brass, a balance tipping between pairs of weights)
    ├── level.gd            (the screen, the rules of play, hints, the puzzle flow)
    ├── puzzle.gd           (generator, solver, depth, hint steps; pure logic, thread-safe)
    ├── puzzle_bank.gd      (draws a puzzle from the shipped bank, by depth; see "THE PUZZLE BANK")
    ├── scales_art.gd       (crates and slates, iron weights, the brass balances on the papers)
    ├── tutorial.gd         (the coached tutorial)
    ├── crate.gdshader      (a crate's painted front, baked per color)
    ├── paper.gdshader      (the clue paper, baked)
    ├── leather.gdshader    (the workbench, baked)
    └── weighhouse.gdshader (the wall, the rack and its shelves, the counter)
```

## Audio (2026-11-19)

the MENU has its own loop (`art/sounds/tipscales_menu_ambient.ogg`, `devtools/make_ambient_sounds.py` `tipscales_menu`): the game's music with the poster's world in front -- the beam creaking, weights, the clock.

## Layout: room for the rules (2026-11-20)

On the big boards the rack took so much height that "it's almost impossible to see a single row of rules after scrolling
without it being cut" (the author, level 7) -- worst on the short desktop canvas. Now: the CRATES ARE FLAT from five columns
up (0.58 of their width, was 0.80: a crate is its letter and its slate, the rest was planks), and a flat crate gives its
slate most of its height and its letter more of it (`scales_art.gd` `draw_crate`, `flat`), and every slate is fixed
to the planks (it hung on a string from a nail, which on the flat crates read as a stray wire); the message band holds just
its two lines and the "SCALES" header is lower; a DESKTOP shows THREE rules to a row (`_ticket_cols`), a little shorter
(`_card_h`), and THREE WHOLE ROWS of them on every level (`tick_min`; the author: "always try to fit 3 rule rows at the
bottom for desktop, even for level 2") -- its rack packed tighter for it (gaps 4, the message band 28, crates down
to 30 tall; the bench stays 64: its type is sized to its height, and at 56 its second line was too small); a phone shows at least 2.2 rows. The crates give way below that. The list scrolls
freely (snapping to rows was tried the same day and turned down: "very confusing").

## Menu poster frame rate (2026-11-19)

To hold 60 fps on a mid-range phone: the weighhouse backdrop shader (no TIME) is rendered once (a DrawnOnce with `inner_material`); the papered wall and the window dressing with the pictures are drawn once; the foreground is three layers -- the standard weights (once), the balance (live, `_cv = _fg`), the name (once). Only the view through the window and the balance are drawn every frame.
The balance's shadow, plinth, column and dial face are drawn once with the weights (`_draw_balance(full, true)` in `_fg_back`); only the needle is live (`_balance_live`, antialiased); the BEAM is drawn once, level, and turned as a picture about the pivot (`_beam_hold` / `_beam_draw`, 2026-11-20: drawn live its long edges stepped as it rocked), the round cap a still picture over it (`_cap`).
The pans are drawn once each AT REST (`_pan_draw`: a DrawnOnce per pan in a holder NODE2D -- a Control holder is
snapped to whole pixels while unturned, so at the slow end of a swing the pans stepped a pixel at a time against the
smoothly turning beam (2026-11-22); under a Node2D a Control's anchors give it no size, so `_layout` sizes each picture
to the screen (a zero-sized picture never shows) -- in two parts round its weights: the middle chain behind (`_pan_draw`), the two outer chains and the bowl in front, over
the weight (`_pan_front`); each pair's weight is its own DrawnOnce (`_weights`, `render_scale` 1), faded by `_morph` and
scaled about its foot by a Node2D around it (a Control's scaling is snapped too) -- ALWAYS visible, a weight not in use fully transparent: hidden and shown again, a picture is drawn again, and
re-rendered at its scaled size it flickered for a frame at each change of pair, the "jitter" the author saw) and carried
each frame to where the beam's ends hang (`_place_pans()` from `_process`, `_pan_rest` / `_pan_hang` set in `_layout`, `_balance_geom(full)` -> pivot, half length, hang). They are redrawn on a layout change (no crate pictures are baked for the poster any more). Up close they are a hair softer than drawn live.

## What the screen shows is drawn once (2026-12-24)

The rack, the bench and the clue papers are ~700 shapes that change only on a tap, yet they were rendered every frame (9 of a laptop's
15 ms). `_view_pic` and `_tickets_pic` are `DrawnOnce` pictures now, redrawn when something on them changes, and `_bg` (the
weighhouse, a still shader) a third. All three use `fine = false` (an 8-bit picture: half the memory; nothing here needs more).
Pictures held while playing: 571 -> 156 MB. The poster's hidden pictures are given back too (`drawn_once.gd`).
