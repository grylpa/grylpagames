# Dino — design

## Overview
Dino is a **continuous recognition-memory** game. One image card appears at a time.
The player decides whether they have **already seen that card earlier in the current
round** (swipe RIGHT / "Seen" button) or whether it is **new this round** (swipe LEFT /
"New" button). A card left unanswered past its time limit counts as a miss. Each level
runs for a fixed duration and then completes, advancing to the next level.

The cards are photographs drawn from one or more image folders (`dinos`, `people`).
Every card has the shared card's OLD-PRINT frame (`set_photo(true)`: aged card stock with a deckled, nicked edge and a scorched stretch, each card's wear its own random draw; it was a zigzag border until 2026-11-18, the author), as Weris and Friends.

## File structure
```
dino/
├── scripts/
│   ├── globals.gd       # DinoG autoload: image-source loading, settings, GenericGameUtil
│   ├── level_config.gd  # DinoLevelConfig autoload: per-level params (LEVELS array)
│   ├── card.gd          # code-built card: zig NinePatch border + image (no .tscn)
│   ├── level.gd         # gameplay: pool, sequence, phases, swipe/buttons, scoring
│   └── main.gd          # orchestrator: menu, HUD, help, score/progress wiring
├── scenes/
│   ├── level.tscn       # CanvasLayer + level.gd (all UI built in code)
│   └── main.tscn        # Main + Level + HUD + GameTick + Help
└── art/
    └── game_screen_200.png   # chooser tile (REQUIRED; see "Pending")
```
Backgrounds are **shared** assets: `res://art/dinos/bk1.jpg` (used only when a level's
source includes `dinos`) and `res://art/grass.png` (the weris background, used otherwise).
The card is the shared `res://shared/scripts/card.gd` in its photo style.

## Autoloads
- `DinoG` (`dino/scripts/globals.gd`) — owns `game := GenericGameUtil.new("Dino","dino",0,2,0)`,
  loads image folders (export-safe: dinos probed as `dino1..N` via `ResourceLoader.exists`,
  people from an explicit shared name list — DirAccess can't enumerate res:// images in
  exports), per-folder default border colors, background selection, settings save/load.
- `DinoLevelConfig` (`dino/scripts/level_config.gd`) — `LEVELS` array + helpers.

## Level config params (per LEVELS entry)
| field | meaning |
|-------|---------|
| `name` | compact label ("5 DP") for the HUD, scores table and chart legend — all three are narrow |
| `menu_name` | descriptive name for the level **dropdown** only, where there is room (" 5 Dinos+faces"). Ordered by difficulty so choosing a starting level does not mean decoding "6 D". Space-padded so the ids line up in the dropdown's mono font; `menu_names()` falls back to `name` |
| `card_size` | "small" \| "med" \| "big" — on-screen card size |
| `card_time_sec` | seconds a card is shown before a non-answer = miss |
| `gap_sec` | blank pause between cards |
| `start_cards` | working-set size at round start (the difficulty lever) |
| `new_after` | a new image is unlocked each time a card has been shown this many times (default 2 → ~50/50 new/seen) |
| `duration_sec` | level length; the level completes when it elapses |
| `source` | folder(s): `"dinos"`, `"people"`, or a comma list `"dinos,people"` |
| `border_colors` | optional; one Color per folder (same length). Omitted → per-folder default (dinos=white, people=yellow) |

**Multi-folder selection:** when `source` lists more than one folder, each new distinct
card first picks a **folder with equal probability**, then a random unused image within
that folder. Each card carries its own border color (its folder's). Background = dino bg
if any folder is `dinos`, else grass.

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`card_time_sec` x0.94 a step (to 0.6), `gap_sec` x0.94 a step (to 0.3). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
there says "This is the top level: the next one is a step harder." Level 9 was a 30-minute level ("Dinos+faces, long"); it was then a 300 s level, like level 8; both are 120 s now (2026-12-05), as long as levels 6 and 7 -- what makes them harder is the 1 s a card stays up.

## Gameplay flow
- **Pre-level popup** (`game.show_game_popup`, the shared briefing card (see "The level intro" below; was the Storm-style "tap anywhere to
  start" panel), built by `_intro_text()`. It opens with **what you are about to be shown**
  (`Cards: Dinos and faces` — `_folders_phrase()` says "faces", not the folder name "people"),
  then the duration -- nothing else: what SEEN means and which way to swipe are the instructions
  screen's (they were repeated on every level's card until 2026-11-12). Play + countdown start when it
  closes (its `closed` signal → `_on_game_popup_closed`). `show_text_popup` is a reusable
  `GenericGameUtil` wrapper over `MainGlobals.generic_text_popup()` (`PopupText`); it sizes to its
  text, so format with short `\n` lines (no auto-wrap).
  **Card time is deliberately not listed**: it is a timeout, not something to plan around, and the
  per-card bar under the header shows it far better than a number in a panel already dismissed.
- **The HUD shows `Level 5`, just the number.** It used to show `"Level " + name` — i.e.
  `Level 5 DP` — which leaked the scores-table shorthand onto the play screen where it read as a
  code, and what it encoded (which folders the cards come from) is already visible in the cards.
- **Adaptive card set** (rate-resistant; replaces a fixed pool): the working set starts at
  `start_cards` and grows by one image for every card that has been shown `new_after` times
  ("seen twice → add a card"). New images are drawn from the folder(s) (`_folder_avail`,
  equal folder probability), repeats prefer below-threshold cards (to drive unlocks),
  ~50/50 interleave, immediate duplicates avoided. Because new images keep flowing from the
  folder, the mix never collapses to all-"seen" and self-paces to the player's speed; the
  only cap is the number of images the folder(s) hold (`_folder_avail` empties). Verified by
  simulation: ~47–48% "seen" across 15/30/60-card rounds, balanced even in the last 10 cards.
  Correctness = `(player said "seen") == was_seen`.
- **Phases** (`_process`, driven by `game.game_time`): IDLE → SHOW (card up, awaiting
  answer, with `card_time` timeout) → FEEDBACK (brief "Correct/Wrong/Too slow") → GAP →
  next card.
- **Answering**: swipe (press/release horizontal delta ≥ 60px and > vertical; right=seen,
  left=new) or the on-screen **New/Seen** buttons (left=New, right=Seen, matching swipe
  directions). A tap doesn't reach the swipe threshold, so button taps pass through.
- **Timeout bar**: a per-image bar (`_bar_track`/`_bar_fill`) sits just under the header,
  above the level number, and depletes (green→red) over `card_time` during SHOW; hidden in
  FEEDBACK/GAP/IDLE. The HUD level-number label is moved down (main.gd sets its offsets to
  y≈88-128; 4 up since the strip lost its line, 2026-11-11) so the bar fits between the header and it.

## Main menu

The level row's caption is **"Level"**, not "Starting level". The caption's minimum width is
subtracted from the dropdown's, and at "Starting level" the dropdown got only 282 px of a 600 px
row — 13 characters in the mono face the shared menu uses for numbered lists. "Level" leaves
**465 px**, enough for the widest `menu_name` (432 px) at the full theme font size.
`main_menu._fit_option_font` shrinks the mono size only if a list still would not fit.

## Bottom bar
Dino calls `MainGlobals.update_bottom_bar([...], Color.YELLOW, true)` — the 3rd arg is the
new **reversed theme** flag. The bar itself stays fully transparent; the flag flips the
individual buttons to a dark theme (near-black content over a darker translucent button
background) so they stay readable over dino's light background. It's passed on every
`update_bottom_bar` call (default `false`), so it auto-resets to normal for other games and
on the game chooser. Implemented in `scripts/bottom_option_buttons.gd` (`reversed_theme`,
`_apply_button_bg`, `_REV_*` colors).

## Backgrounds
- **Always** `res://art/dinos/bk1.jpg` (`STRETCH_KEEP_ASPECT_COVERED`), for every source
  including people-only levels (`DinoG.background_for` ignores the folders). The `_load_level`
  code still picks `STRETCH_TILE` for a grass background, but grass is no longer selected.

## Scoring & progression
- Correct: `+10 + speed bonus`, `add_correct_or_mistake(1,0)`, "correct" sound.
- Wrong / timeout: small `-penalty` (capped at current score), `add_correct_or_mistake(0,1)`,
  "wrong" sound.
- Per-level stats reset every level (HUD hits/misses, accuracy, mean response time).
- **Level completes on `duration` elapsing** — `game.game_over_on_time_out = false`, so the
  per-level clock running out fires `sig_time_over` → `_level_done(true)` (advance) rather
  than ending the game. Monotonic level counter (`need_to_increase_level`), level-done popup
  with accuracy + mean time (ptbits pattern); the max level loops with no popup.
- Score row: `[didwin, wasaborted, level_id, mean_response_time_ms, pct_correct]`
  (`POS_SCORE_LEVEL_ID=6`, `MEAN_TIME=7`, `PCT=8`); scores screen shows level name.

## Key pitfalls
- `game_over_on_time_out` must stay **false**: the duration is a per-level budget, not a
  game-over. `_on_time_over` / `_level_done` guard on `game.level_is_done` because the HUD
  keeps firing `sig_time_over` each second once the clock is at 0.
- Card is a `Node2D` added to the CanvasLayer; all its visual children have
  `mouse_filter = IGNORE` so they never eat a swipe. Swipe input is handled in `level._input`.
- **Card sizing is done in actual pixels** (`card.gd` sets the NinePatch/TextureRect sizes
  directly, Node2D scale stays 1). Do NOT size the card via `Node2D.scale` of a bare Control:
  a Control under a Node2D gets its size reset to the viewport (680) on tree-entry, so the
  scale then blows it up far past the screen. Anchors are pinned top-left as insurance.
- **Full image, no crop**: the frame is sized to each image's own aspect ratio
  (`card.setup` reads `tex.get_size()`), and the image uses `STRETCH_SCALE` — so the whole
  image fills the frame with no cropping. `level._show_next_card` fits the card into the
  available area using that aspect and the level's size fraction (small/med/big = 0.56/0.78/0.98
  of the largest fittable card, so they differ clearly). Frame: the print's margin (`set_frame(8, 8)`).
- Image sources must be probed with `ResourceLoader.exists` (export-safe), never DirAccess.
- **No ghost answers across rounds**: a swipe must BEGIN during the current card, so press
  state (`_pressing`/`_press_index`) is reset in `_show_next_card`, `new_game`, and
  `stop_level`; `_register_answer` also ignores an input answer in the first 150 ms of SHOW.
  `main._on_level_show_main_menu` calls `$Level.stop_level()` so a half-shown card/answer
  never leaks into the next round.

## Tutorial

Dino is the first game with a coached tutorial (`dino/scripts/tutorial.gd`). See
`docs/tutorials.md` for the framework; what is specific to Dino:

- **Entry**: the chooser's "How to play" picker sets `MainGlobals.pending_tutorial`, and
  `main.gd::_ready` consumes it via `take_pending_tutorial("dino")` and defers `start_tutorial`.
- `start_tutorial` calls `game.begin_tutorial()` **before** `new_game()`. `new_game()` runs
  `game.reset(true)` → `convert_ongoing_score_to_permanent()`, which would otherwise commit and
  upload whatever unfinished real session the player had going.
- `DinoG.starting_level_id` lives on the autoload, not on the `GenericGameUtil` instance, so it is
  **not** covered by the tutorial snapshot. `start_tutorial` saves it into `_tutorial_saved_level`
  and `_on_tutorial_done` puts it back — without that, taking a tutorial silently rewrites the
  player's chosen starting level to 1.
- **Hooks in `level.gd`** (all no-ops outside tutorial mode): `_show_next_card` emits
  `card_shown` plus `card_shown_new` / `card_shown_seen`; `_register_answer` emits `answered`
  plus `answered_correct` / `answered_wrong`.
- **`_forced_picks`**: a normally-empty array of `"new"` / `"repeat"` consumed one per card at the
  top of `_pick_next`. The lesson needs a card the player has demonstrably seen before, and the
  adaptive picker would only get there by luck. `_tutorial_setup()` sets it to
  `["new", "new", "repeat"]` and raises `card_time_ms` to 20 s, because the drain bar is being
  *explained* and must not expire while the coach talks about it.
- The level's own intro popup is **skipped** in tutorial mode — the tutorial teaches the same
  things, and showing both makes the player dismiss a wall of text before being taught it.
- **`_answered_without_buttons`** records how the current answer was given — set by `_try_swipe`
  and by the arrow keys, cleared by the two button handlers and by every new card. It exists only
  so the tutorial can tell the two input methods apart; `_register_answer` reports
  `answered_without_buttons` / `answered_by_button` alongside the generic `answered`.
- The lesson order follows what first-timers actually get wrong: "seen" meaning *this round*
  first; then the **buttons**, which always work; then the **drag** as its own lesson the player
  must actually perform (the step waits on `answered_without_buttons`, so tapping New again does
  not satisfy it — a passing mention is what left players never discovering the gesture, and a
  hesitant drag under the 60 px threshold does nothing at all, which the hint names); then the
  drain bar as a deadline.

## Pending
- `dino/art/game_screen_200.png` (the chooser tile) is not yet created. Until it exists the
  chooser logs a "Resource file not found" error and the Dino tile has no image. Decide the
  thumbnail source (a dino image, or a custom tile).

### Tutorial: caption placement

The answer buttons sit at the bottom, where the caption used to dock — so "Tap New" was printed
over the New button. `main.gd` passes `_btn_new` and `_btn_seen` as the runner's `keep_clear`, so
on player-action steps the caption moves off them. Talking steps still dock low; the board is
frozen and the buttons are not in use.

### Tutorial: pacing

The coach names the next card the moment the previous answer lands, but the board still had to show
its feedback banner (700 ms) and then wait out `gap_ms` (800 ms) before the card appeared — so the
caption referred to something that turned up a second and a half later, which reads as a hang.
`_tutorial_setup()` cuts these to 150 ms and 250 ms; measured caption-to-card 1.57 s -> 0.58 s.
`feedback_ms` is a var only so the tutorial can shorten it, and `_load_level` restores
`FEEDBACK_DEFAULT_MS`, so real play keeps its own pacing.

## The level intro

The briefing is the shared card (`GenericGameUtil.show_game_popup` -> `scripts/result_card.gd`),
the same one every other game uses, on its BRIEFING tone (cool header, "Start" on the button). It
replaced `show_text_popup` / `PopupText`, a fixed-size yellow panel that sized itself to its text
and so needed every line hand-wrapped with `\n`.

Two things follow from that and both matter when editing the text:

- **Prose is written as sentences.** The card wraps it. Hand-broken lines now come out as separate
  centered fragments.
- **A fact is written `Label: value`** and is set as a table row, label left and value right, with
  a hairline between adjacent facts. So the facts are grouped together, not scattered between the
  prose lines, or they end up as separate one-row tables.

Play still starts when the card closes, now via `MainGlobals.sig_game_popup_closed` (connected
once, guarded with `is_connected`) instead of the popup instance's own `closed` signal.

## What this game measures

Session records are the v6 named-dictionary format (see `scripts/generic_game_util.gd`
and `scripts/session_stats.gd`). Metrics reset centrally in `reset(from_scratch)`.

Response times are handed to the shared session record as a whole distribution, not just a mean: `game.record_times()` in `main.gd::get_game_score()` stores spread, median, within-session slope and lapse count beside the mean. The spread is the point — it moves before the mean does.

Accuracy is stored as four counts, not a percentage: `game.record_answer(said_yes, was_yes)` at the decision point. A percentage cannot separate how well the player tells the cases apart from how willing they are to say yes, and someone compensating for a slip by guessing more holds the percentage steady while both hits and false alarms rise. Unanswered trials go to `record_no_answer()` and never into the four counts — no decision was made, so calling it a "no" would invent one.

Every repeat also logs its LAG — how many cards since that card was last shown — to the per-trial log, which is what the Recall panel plots accuracy against. First showings are excluded rather than counted as lag zero.

The task signature stores `source`, so faces and dinosaurs are never pooled: they are different abilities.

The Recall tab is always present. It needs 3 sessions and at least two lag groups with 4+ repeats each before it draws; until then it says how many sessions are left.

## The parts round the card (2026-12-25)

From the shared `scripts/card_parts.gd` (`PARTS`, loaded by path; Dino and Dino N-Back use all of them, Couples and Weris some):
- **The sign** (`Sign`, wood by `scripts/plank.gdshader`): a walnut board screwed to the wall with the question on it and, under it, how to
  swipe, in the reading face. They were thin outlined words in the display face, straight on the picture.
- **The rail** (`Rail`, `_lay_rail`): every card STANDS on one ledge, whatever its own shape, its foot behind the ledge's lip. The ledge is
  laid once a level, where the level's tallest card ends: in the middle of its room on a phone, at the foot of it on a desktop. A card is
  set down on it from 16 units above as it fades in.
- **The buttons** (`AnswerButton`): lit pills in red and green, each with an arrow the way its swipe goes. The words and the face are
  drawn together from the button's draw mode, so they cannot part when the pointer is dragged off a held button.
- **The verdict** (`Verdict`): a round seal, a check or a cross, that pops in over the card's middle with the word under it. It was the word
  "Correct" 130 units tall across the board.

**A desktop leaves room for the tutorial's caption**: it is short, so 8% of the card's height is kept free over the card (`_layout`);
without it a caption covered the card it pointed at.

## Sounds

An ambient (`dino_ambient.ogg`, `devtools/make_ambient_sounds.py`: a JUNGLE -- insects, tropical birds, a creek, a big animal calling far off, a soft marimba; it was a slow pad of drifting chords) plays while the board is up (`main.gd` `show_level`, -6 dB) and stops at the menu (`show_main_menu`). The game had no ambient before.

Made for this game by `devtools/make_answer_sounds.py` (synthesized, seeded; one timbre per family of
games): a marimba chime for right, a soft low marimba note for wrong. They replaced an arcade coin and a swoosh shared by nearly every game in the app.

## The adaptive pace (2026-11-15)

The level's time limit (`card_time_sec`, the card's time) is only where a player STARTS. Three right answers in a row shorten it by
`PACE_DOWN` (x0.85); any miss -- a wrong answer or a timeout -- lengthens it by `PACE_UP` (x1.20); it stays
between `PACE_MIN` (0.45) and `PACE_MAX` (1.5) times the level's value, and starts afresh with every level.
Not in the tutorial. So the game speeds up as the player gets better, instead of running everyone at one
fixed pace -- the engagement audit found this game "moves on by itself and never adapts". The same
staircase as Pinpoint's flash (`_adapt_pace` in `level.gd`, its own copy).

Because the staircase settles a player near 80% right wherever the time limit is what holds them back,
every level's `pass_pct` is AT MOST 75: a bar at 80% or more would fail a player for playing exactly where
the game puts them.

## The main menu's poster

`scripts/menu_world.gd` (`main.gd` `menu_backdrop()`), REAL 3-D on the shared `scripts/menu_poster3d.gd` (the
shared `main_menu.gd` keeps only a slim panel at the foot): A TURNING WHEEL of the game's own dinosaur cards
(`shared/scripts/card.gd`, 15 of them) round a great hub below the screen, its upper arc showing, turning steadily
(0.32 rad/s); the card passing the top grows, lifts and brightens as it goes by. The cards are spaced (0.42 rad) so
that no two ever overlap, so their stacking never changes and nothing pops -- a fan whose rising card snapped back
under its neighbor made "disturbing jumps" and was "too slow and boring"; earlier a dealt-and-swiped card looked
playable.

Behind them, A PREHISTORIC LAGOON AT SUNSET (2026-11-18; the darkened backdrop photo, then a painted 2-D lagoon,
read flat): dark water rippled by a normal map, the low sun's glint path running down it toward you off its
specular (the sun light and the sun painted in the sky line up); a volcano with a glowing crater, lava down its
flank and a soft plume of many faint smoke puffs (a few big ones showed their edges); hazy ranges, each with a
shoulder so the ridgeline is broken; a long-necked dinosaur wading in the shallows with ripple rings round it;
palms with ringed, curving trunks and drooping V-section fronds; ferns framing the foot; warm depth fog. The sky's
own top color is the background, so the sky panel's edge never shows. The lagoon is baked, one picture per platform
(`art/menu_lagoon.webp`, `art/menu_lagoon_d.webp`); a light vignette and the cards are live.
Made up, never the board: the menu also opens mid-game.

FAST TO OPEN (2026-11-17): the photos load on threads and the cards are made three a frame (each card cost ~7 ms to
create); each card fades in as its photo arrives. First frame ~38 ms.

## Audio (2026-11-19)

new action sounds (`devtools/make_game_sounds.py`): `swipe` as a card is thrown off, `deal` as the next lands.

## The wall behind the cards

**Painted on an old wall** (2026-12-24, `scripts/mural.gdshader`, shared by Dino, Dino N-Back and Couples): the same picture, now as
paint on plaster (`art/plaster.png`, `devtools/make_plaster.py`), worn, cracked and flaked off in places, lit by one warm lamp over the
cards and dark toward the edges. At full strength the cartoon fought the cards and the white words. The time bar is the shared
`scripts/lit_bar.gd`: a groove with a rounded, shaded filling.
