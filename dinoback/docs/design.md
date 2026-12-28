# Dino N-Back — design

## Overview

An **n-back working-memory** game, built on the Dino shell (same card, same swipe, same buttons,
same HUD, same bottom bar, same level-done flow).

One card at a time. The player answers whether it matches the card **exactly N positions back** —
swipe RIGHT / "Match", or swipe LEFT / "No". A card left unanswered past its time limit is a miss.
Each level runs a fixed duration, then completes and advances.

**This is not Dino.** Dino asks "have I seen this card at all this round"; here the pool is small
and every card recurs constantly, so familiarity tells the player nothing — only *position in the
stream* does.

Cards come from five categories. Two are photographs (`dinos`, `people`) and three are drawn
(`letters`, `digits`, `shapes`). The drawn ones carry a second, implied dimension: **color**. A
level's rule therefore asks about the symbol, the color, or both.

## File structure

```
dinoback/
├── scripts/
│   ├── globals.gd       # DinobackG: categories, symbol pools, color palette, settings
│   ├── level_config.gd  # DinobackLevelConfig: LEVELS array
│   ├── symbol_art.gd    # the DRAWN card face (letter / digit / filled shape)
│   ├── level.gd         # pool, sequence generation, phases, swipe/buttons, scoring
│   └── main.gd          # orchestrator: menu, HUD, help, score/progress wiring
├── scenes/{level,main}.tscn      # all UI built in code
├── art/game_screen_200.png       # chooser tile, built by docs/make_thumbnail.py
└── docs/{design.md,make_thumbnail.py}
```

Shared assets only: the card is `res://shared/scripts/card.gd` as an old print (`set_photo(true)`; the zigzag
until 2026-11-18), images come from `res://art/dinos/` and `res://art/people/`, the
wall behind the cards is its own (`art/wall_<m|d>.webp`), sounds from `res://art/sounds/`. No file references
another game.

## Autoloads

- `DinobackG` — `globals.gd`; owns `GenericGameUtil.new("Dino N-Back", "dinoback", 0, 2, 0)`,
  the symbol pools and color palette, export-safe image loading (`ResourceLoader.exists` probing,
  never `DirAccess`), settings save/load.
- `DinobackLevelConfig` — `level_config.gd`; `LEVELS` + `get_level` / `level_names` /
  `id_to_index` / `max_level`.

## Level config

| field | meaning |
|---|---|
| `n_back` | how many cards back to compare against — the main difficulty axis |
| `source` | category or comma list: `shapes`, `letters`, `digits`, `dinos`, `people` |
| `rule` | `symbol` (same shape/letter/digit/picture) \| `color` \| `both` |
| `pool_size` | how many DISTINCT faces are in play |
| `num_colors` | distinct colors; `1` = no color dimension |
| `card_size` | `small` \| `med` \| `big` |
| `card_time_sec` | timeout before a non-answer counts as a miss |
| `gap_sec` | blank pause between cards |
| `duration_sec` | level length |
| `target_rate` | optional, default 0.30 — fraction of scored cards that ARE a match |
| `lure_rate` | optional, default 0.15 — non-matches deliberately made to match N±1 |
| `partial_rate` | optional, default 0.40 — rule `both` only: non-matches that match exactly one |

**`pool_size` must stay small (4–8).** This is what makes it an n-back task at all. With a large
pool every non-target is brand new, so "is it a match" collapses into "have I seen it" and the
player never has to track position — which is the *other* game.

**Photographs cannot express color.** `_load_level` forces `num_colors: 1` and `rule: "symbol"`
whenever any source is an image category, and downgrades `color`/`both` to `symbol` when
`num_colors < 2` — a rule needs at least two of whatever it reads or no non-match could be built.
Configs are corrected rather than trusted.

### Difficulty ramp

Shapes first (a filled shape in one color is the least to hold in mind), then color arrives as a
*distractor* before it becomes the *rule*, then N grows.

**Photographs recur at every N** — 1-back at 4–5, 2-back at 11–12, 3-back at 15–16 and 18–19 —
rather than only at the end. A dino has no name to rehearse, so it is its own axis of difficulty
independent of N; meeting it first at N=1, where the task itself is already understood, isolates
that one new thing instead of stacking it on a bigger N.

19 levels, 1-back → 3-back. Level 19 was a 20-minute practice level that never advanced; since 2026-12-05 it is a normal 160 s level with a 75% pass mark (as are 17 and 18, which had none), endless the shared way (below).

**Ids are the play order.** `new_game` advances with `current_level_id + 1`, so ids must stay
sequential and match the array order — inserting a level means renumbering everything after it,
which also re-labels any already-saved score rows (they store the level id).

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`card_time_sec` x0.95 a step (to 1.2), `lure_rate` +1 every 50 steps (to 0.4). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
there says "This is the top level: the next one is a step harder."

## The sequence generator

The heart of the game. Each trial is `{item: int, col: int}`; `_seq` holds every trial in order.

- **Priming.** The first `n_back` cards have no predecessor, so they are shown to be memorized:
  no answer accepted, no score, a neutral blue timeout bar, dimmed buttons and their own prompt
  ("Remember this card / 2 more, then you answer"). They run for `_prime_ms()`
  (55% of card_time, clamped 0.9–2.2 s) — there is nothing to decide, and a full card_time of
  staring at card 1 of 3 is dead air.
- **Targets** at `target_rate`: copy whatever the rule reads from the N-back card. The *other*
  attribute stays random, so the distractor keeps varying on a match too — that is what stops the
  distractor from leaking the answer.
- **Lures** at `lure_rate`: a non-match built to match the **N−1 or N+1** card instead. This is
  where n-back difficulty actually lives; without lures the task is far easier than its N suggests.
- **Partial matches** (`rule: both`) at `partial_rate`: match exactly one of symbol/color — the
  half-right card, by far the easiest thing to answer wrongly.
- `_break_match` is the safety net: any candidate that accidentally matches is forced apart on
  exactly the attribute the rule reads.

`_make_neither` exists as an explicit case for `rule: both` rather than leaving clean non-matches
to `_break_match`. Without it, `_break_match` changed the symbol and left the color standing, so
**67%** of non-targets came out half-right against a configured `partial_rate` of 0.40 — the knob
did not mean what it documented. With the explicit split it measures 0.41–0.44.

## Card faces

- **Photographs** use the card's `ASPECT` fit, so the frame matches the image and the whole photo
  shows uncropped (as in Dino).
- **Drawn faces** use `FILL` fit with a **square** card, and `symbol_art.gd` is added as a **child
  of the card** — `card.gd` is a `Node2D`, so the deal/swipe-out tweens carry the art without
  knowing it exists. It draws a dark slate plate plus one big symbol: shapes at 80% of the box, glyphs
  at 76% of its height. Each symbol is a raised, GLAZED piece (`piece.gdshader`, 2026-12-25: bevelled edges lit from the
  upper left, a sheen, its shadow on the slate), its color kept plainly the level's color, since some levels ask about it.
- **Glyphs are sized and placed by their actual INK BOX**, queried from the text server, not from
  font metrics. `ascent - descent` only approximates cap height and is wrong by different amounts
  per face — here it measured 0.69 em against a real cap ink of 0.74 em, so glyphs came out **7%
  oversized and sat high**. The ink box is exact, per glyph, and needs no per-font constant, which
  matters because this is a `SystemFont` that resolves to a different face on a phone.
  `_draw_glyph_by_metrics` is the fallback if a face cannot report ink. Centering error after the
  change: **0.00 px**. The size search then steps down until inside both caps, so a symbol never
  touches the frame; a wide glyph is width-limited by design (a `W` cannot be as tall as an `A`),
  and the invariant is "inside both caps, maxed on one of them", not "all the same height".
- Shape radii are **per-shape multipliers** that equalize *perceived* size: a triangle or star
  inscribed in the same circle as a square looks much smaller because so much of the circle is
  empty.
- **Every polygon is bounding-box centered** (`_centered`). Building a shape around its
  circumcenter does *not* center it: a point-up triangle reaches a full radius up but only half a
  radius down, so it sat visibly high in the card; a 5-point star and a pentagon are off by ~0.1
  radius the same way. Symmetric shapes (square, plus, hexagon) are unaffected, so it runs for all
  of them rather than special-casing. Measured centering error after the fix: 0.00 px on all six
  polygon shapes.
- **No diamond** — a rotated square is not a distinct shape (project rule).
- **Frame**: every card is an old print (the color passed to `setup` is no longer shown). The frame never encodes the card's own
  color, or the color rule would be readable off the frame instead of the symbol.

## Chooser tile

`docs/make_thumbnail.py` (PIL, run by hand) composites `art/game_screen_200.png` from the **real
dino photographs** in `res://art/dinos` — the game is called Dino N-Back, so the tile should not be
abstract shapes. Three cards in a row, white-framed as dino cards are in game, all at full
strength: **the outer two are the same dino**, the middle a different one; below them an arc
joining the matching pair, with the `N` it all turns on. That is the whole game in one picture.
The middle card is deliberately *not* dimmed — that read as "this card is inactive" rather than
"these two are the same one".

`DINO_A` / `DINO_B` at the top pick the photos by index (1..48) — currently dino5 (repeated) and
dino9 (middle); the script prints which files it used.

## Scoring

- Correct: `+10 + speed bonus` on a **match**, `+5` on a non-match. Only ~30% of cards are matches,
  so a player who always answered "No" would otherwise bank most of the level's score for free.
- Wrong / timeout: `-min(3, score)`. Feedback distinguishes **Missed** (a target answered "No")
  from **Wrong** (a false alarm).
- **Accuracy is the AVERAGE OF TWO RATES** (2026-12-06, `level.gd` `pct_correct`): the share of the matches caught
  and the share of the non-matches let go. It was the share of all answers right, and with only ~30% of cards
  matches, answering "no" to everything scored ~70% and passed about one level in four (the level bots' blind
  guesser). Now always "no", always "match" and coin-flipping all score about 50% and fail every level (checked at
  levels 1, 11 and 18). A player equally good on both kinds scores within ~3 points of the old number (the bot
  player at 80% and 90% right, `devtools/bot_players/dinoback.gd`), so the pass marks stay. An unanswered card is
  wrong in its own kind; a level that showed only one kind uses that rate alone, and no answers at all is 0 (never
  a division by zero). The popup still shows `Matches found: k/m` beside it.
- Score row `[didwin, wasaborted, level_id, mean_response_time_ms, pct_correct]`
  (`POS_SCORE_LEVEL_ID=6`, `MEAN_TIME=7`, `PCT=8`).

## Level names, the HUD, and the intro

Three places say what a level is, and each says a different amount on purpose.

Two names per level, because the places that show them have very different room:

- **`menu_name`** — the dropdown only: `"<id> N<n> <what to match>"`, space-padded so the ids line
  up in the list (`" 9 • N2 Shape+color"`, `"10 • N2 Letter+color"`). `only` means the other
  attribute is a distractor to ignore, `+` means both must match, `/` separates mixed categories.
- **`name`** — the compact label (`"9 N2"`) for the **scores table and the chart legend**. The
  scores level column is weighted 4 of 16, about a quarter of the table width, and the legend is
  narrower still, so a 20-character name would overflow both. `menu_names()` falls back to `name`,
  so a level may omit `menu_name`.

There is no `3+` or similar — **N is a fixed per-level integer and never varies during play**; an
earlier `"17 Di3+"` read as a dynamic N and was wrong for that reason alone.

Fitting those names took two things. `main.gd` passes the caption **"Level"**, not "Starting
level": the caption's minimum width is subtracted from the dropdown's, and at "Starting level" the
dropdown got only 282 px of a 600 px row — 13 mono characters. "Level" leaves it **465 px**, and
the widest name renders at 389 px, at the full theme font size. `main_menu._fit_option_font` then
shrinks the mono size only if a list still would not fit, so this cannot clip whatever a game does.

**The HUD** shows `Level 9   N=2` — not the long name. Which cards you are looking at is obvious
from the screen; N is not, and it is the one thing worth having permanently on display.

**The intro** opens with the two facts needed before the first card:

```
Cards: Letters and digits, in 4 colors
N = 2

MATCH = same SYMBOL as
the card 2 back.
The color does not matter.
...
```

then the rule in full -- it changes by level. The swipe directions and the opening cards that are
only watched are the instructions screen's (they were repeated on every level's card until
2026-11-12). It
names the symbol dimension the way this level's categories make sense (`SHAPE` / `LETTER` /
`DIGIT` / `SYMBOL` / `PICTURE`). **Card time is deliberately not shown.**

## Key pitfalls

- `game_over_on_time_out` must stay **false**: the duration is a per-level budget, not a game-over.
- `_register_answer` ignores priming cards entirely — a tap during priming must not score.
- A swipe must BEGIN during the current card: press state is reset in `_show_next_card`,
  `new_game` and `stop_level`, and an answer in the first 150 ms of SHOW is dropped.
- Card sizing is in **actual pixels**; never size the card via `Node2D.scale`.
- The `_seq` array is never trimmed — it is the level's whole history and `_lure_ref` reads back
  into it. A 20-minute level holds a few hundred small dictionaries, which is fine.

## Verification

No CLI test pipeline. Everything below was checked with temporary headless probes (since deleted):

- **Generator, 6000 trials per level × all 19 levels.** Every trial's scored label agrees with the
  rule; no trial out of pool/color range; target rate 0.29–0.32 against 0.30; lures present above
  half the configured rate; `rule: both` partials 0.41–0.44 against 0.40.
- **The distractor does not leak the answer** — the key property. P(distractor also matches) is
  within 0.02 between targets and non-targets on every multi-color level (e.g. 0.336 vs 0.336,
  0.253 vs 0.251). If a target were more likely to also match on color, "same color" would become
  a free hint for a "same shape" level.
- **Play-through, 60 trials on levels 1/8/12/14.** Exactly `n_back` priming cards, none scored;
  scored count = trials − n_back; a perfect player scores 100% and hits every target.
- **All 26 drawn faces render** (7 shapes, 14 letters, 5 digits) with no glyph shrunk to the size
  floor.
- Headless boot of the game and of the whole app is clean; source-lint clean for `:=`,
  base-class shadowing, unused locals and British spellings.

**Not verified: how any of it looks.** Headless has no renderer. The shape multipliers, glyph
sizing, plate contrast and card sizes all need an eyeball in the editor.

## Tutorial

`dinoback/scripts/tutorial.gd` (12 steps), entry `dinoback/scripts/main.gd::start_tutorial()`,
level 1 (1-back, four shapes, one color). See `docs/tutorials.md` for the step schema.

What a first-timer gets wrong, and what the tutorial does about it:

- **They play it as Dino** — "have I seen this card?". With a pool of four, every card is one they
  have seen, so familiarity answers nothing. The tutorial says this outright, and says it *late*,
  once the player has answered a match and a non-match and can feel what the question really is.
- **The priming cards.** The first N cards have nothing to compare against: answers are refused and
  the buttons are dimmed, which reads as a broken game unless someone explains it first.
- **The bar is a deadline.** No answer scores like a wrong one.

Specific to this game:

- **No freeze work was needed.** `_can_play()` requires `not game.paused()`, and the card deadline
  is measured in `game.game_time`, which excludes paused time — so a caption stops the stream and
  the countdown bar together. Verified by seeding: removing `not game.paused()` from `_can_play()`
  breaks the run (the harness catches it as a step ending on its timeout).
- **`tutorial_force_target`** (1 = match, 0 = non-match, -1 = normal) short-circuits the
  `target_rate`/`lure_rate` roll in `_next_trial`, so a clean match and a clean non-match are each
  taught on demand instead of whenever the generator obliges.
- **`tutorial_hold_cards` is defensive, not load-bearing.** Removing it does not break the run —
  the pause already stops `_process` on every talking step. It is kept to close the window between
  an answer being registered and the next caption pausing the game, which on a slow device could
  in principle be long enough to deal a card.
- `new_game()` skips the "Level 1 / N = 1 / MATCH = same shape as…" intro popup in tutorial_mode:
  the tutorial *is* that explanation, delivered one beat at a time.
- `_level_done()` returns early in tutorial_mode, so `duration_sec` running out mid-lesson cannot
  drop a level-completed popup on the coach.
- **The captions on card steps are deliberately short.** A "big" card is ~427px tall on a 748px
  screen, leaving only ~150px of clear space above it; a longer caption has nowhere to go that does
  not bury the card it is pointing at.
- **No talking step says "swipe".** The board is frozen while a caption is up, so an instruction
  there cannot be obeyed — and the player's attempt just dismisses the step. Every swipe
  instruction lives on the action step that accepts it.
- Events reported to the coach: `card_shown`, `priming_card`, `scored_card`, `target_card`,
  `plain_card`, `answered`, `answered_right`, `answered_wrong` — all `game.tutorial_notify`,
  no-ops outside tutorial mode.
- Points for the coach, all in screen coordinates: `tutorial_card_rect`, `tutorial_bar_rect`,
  `tutorial_buttons_rect`.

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

The task signature stores `source` and `n_back`. "2-back with faces" and "2-back with shapes" are different tasks that would otherwise share only a level number.

**Lure errors (2026-12-03).** A non-match that matches the card one place nearer or further back (N-1 or N+1) is the classic n-back lure. `_show_next_card` marks it (`_cur_is_lure`) whether the lure was planted or arose by chance; `lures` counts those shown and `lure_errors` the "match" answers to them, and the record derives `lure_error_pct`. A lure error is interference, not lost capacity -- the four answer counts fold it into false alarms. The Progress tab shows it as the game's own reading.

## The parts round the card (2026-12-25)

From the shared `scripts/card_parts.gd` (`PARTS`, loaded by path; Dino and Dino N-Back use all of them, Couples and Weris some):
- **The sign** (`Sign`, "banner"): THE HALL'S BANNER, navy cloth with a gold fringe, hanging from its roof behind the clock and the counters, wider than the screen; the question is on its foot and, under it, how to swipe (2026-12-28).
- **The case** (`Case`, `_lay_rail`): every card STANDS on the marble top of a museum's case that crosses the hall, its paneled front going on down to the screen's foot with the two answers as its brass plates. It is laid once a level,
  where the level's tallest card ends: in the middle of its room on a phone, at the foot of it on a desktop. A card is set down on it from 16 units above as it fades in. Before (the author: "the question area is also wrong. what is that
  bar under the shapes? doesn't belong to anything"): a brass label and a brass ledge, both hanging in the air of the hall.
- **The buttons** (2026-12-28; the author found the lit pills "boring"): engraved BRASS PLATES, a museum's, each with a round lamp on it, a red one with a cross and a green one with two cards alike, that hops as the
  answer is given, by a press, a swipe or a key (`scripts/card_parts.gd` `answer_button`, `kick`; pictures in `art/answers/`, `devtools/make_answer_buttons.py`). Plate, thing and words are
  drawn together from the button's draw mode, so they cannot part when the pointer is dragged off a held button.
- **The verdict** (`Verdict`): a round seal, a check or a cross, that pops in over the card's middle with the word under it. It was the word
  "Correct" 130 units tall across the board.

**A desktop leaves room for the tutorial's caption**: it is short, so 8% of the card's height is kept free over the card (`_layout`);
without it a caption covered the card it pointed at.

## Sounds

An ambient (`dinoback_ambient.ogg`, `devtools/make_ambient_sounds.py`: the jungle at NIGHT -- frogs, crickets, katydids, an owl, a far groan, a sparse kalimba; it was a slow pad of drifting chords) plays while the board is up (`main.gd` `show_level`, -6 dB) and stops at the menu (`show_main_menu`). The game had no ambient before.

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

`scripts/menu_world.gd` (`main.gd` `menu_backdrop()`), one of the RAY-MARCHED posters on `scripts/scene_poster.gd` (`main/docs/pictures.md`; 2026-12-28, an old map on a desk before): THE GREAT HALL OF
A MUSEUM AT NIGHT, the moon looking in through its glass roof on a tyrant's skeleton (`devtools/scenes/dinoback.glsl`). The game's own pictures come down the hall in gilded frames, one behind the other, a new
one every `STEP` 1.1 s (longer was "too long" a pause); when the new one is the same as the one `N_BACK` before it, a spark flies from one to the other, both frames shine, and the lights at the
skeleton's feet come up. Every place a frame hangs (`PLACES`) is in front of the skeleton's rail, for the frames are drawn over the picture. Made up, never the board.

**60 fps on a mid-range phone** (2026-12-28; 60 ms a frame before, measured at the phone's own sharpness): the rail and its rods are drawn once (`_laid_out`), each hanging
picture is one draw with its points worked out in place, none for one off the screen, and the little wheels are one small picture. A poster's layers have NO SIZE of their
own: "off the screen" is asked of `MainGlobals.full_screen_size` (asked of the layer, every picture was off it).

## Audio (2026-11-19)

new action sounds (`devtools/make_game_sounds.py`): `swipe` as a card is thrown off, `deal` as the next lands.

The rule line and the swipe hint are each ONE line, never wrapped (`_fit_line`): the label's own size, shrunk only as far as its text needs to fit the width. Wrapped, "Same PICTURE as 1 back?" put "back?" on a second line over the hint (its box is one line tall) -- seen in the store screenshot, 2026-11-20.

## The wall behind the cards

**THE MUSEUM'S HALL** (2026-12-28; the author, of the rock face with fossils that stood here for a day: "somewhat better but not jaw dropping"): the poster's own world from another place, as one finished picture for a phone and one for
a computer (`art/wall_m.webp`, `wall_d.webp`, by `devtools/make_behind.py dinoback`), darker where the card and the words stand. The time bar is the shared `scripts/lit_bar.gd`: a groove with a rounded, shaded filling.

**The tutorial's spotlight** (`tutorial_card_rect`) frames the card where it WILL stand: a card is set down from a little above, and the
light moved with it while the caption was up.
