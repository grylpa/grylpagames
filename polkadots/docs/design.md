# Polka Dots — Game Design & Implementation Document

## Overview

**Game name:** Polka Dots
**Folder:** `polkadots/`
**Singleton:** `PolkadotsG`
**Save key (short name):** `polkadots`
**Initial time:** 5 minutes
**Background:** the poster's pond at night, darkened (`art/wall_<m|d>.webp`, `devtools/make_behind.py polkadots`), its water moving (`scripts/pond.gdshader`); no board: the dots are fireflies over the water, the choices stand on lily pads

Polka Dots is a letter/number recognition game. Each round shows a pattern of dots arranged so they outline a letter or digit. The player must identify which character the dots form by tapping one of the displayed options.

---

## File Structure

```
polkadots/
├── docs/
│   └── design.md           ← this file
├── scripts/
│   ├── globals.gd            (PolkadotsG autoload)
│   ├── level_config.gd       (PolkadotsLevelConfig — per-level params array)
│   ├── main.gd
│   ├── level.gd
│   ├── dots_display.gd       (the fireflies, and the letter shown behind them at the end)
│   ├── lily_pad.gd           (a lily pad with a choice on it)
│   ├── pond.gdshader         (the pond, its water moving)
│   └── menu_world.gd         (the menu's poster)
└── scenes/
    ├── main.tscn
    ├── level.tscn
    └── hud.tscn
```

---

## Level Config (`PolkadotsLevelConfig.LEVELS`)

| Key | Type | Description |
|-----|------|-------------|
| `num_options` | int | Number of letter choices shown (3–5) |
| `dot_density` | float | Fraction of eligible letter pixels turned into dots |
| `dot_radius` | float | Radius of each dot in screen pixels |
| `timeout_sec` | float | Auto-advance as wrong after this many seconds |
| `rounds_per_level` | int | Correct rounds required before level-done signal |
| `option_display_sec` | float | 0 = always visible; >0 = hide option labels after N sec |
| `letter_size` | int | Font size of the option buttons |

| Level | Options | Density | Radius | Timeout | Rounds | Hide options |
|-------|---------|---------|--------|---------|--------|--------------|
| 1 | 3 | 1.5 | 16 | 4 s | 10 | never |
| 2 | 3 | 0.9 | 16 | 4 s | 10 | never |
| 3 | 4 | 0.5 | 12 | 4 s | 10 | never |
| 4 | 4 | 0.5 | 12 | 4 s | 10 | after 2.6 s |
| 5 | 5 | 0.4 | 10 | 3.8 s | 10 | after 2.1 s |
| 6 | 5 | 0.5 | 9 | 3.5 s | 12 | after 1.7 s |
| 7 | 5 | 0.5 | 8 | 3.2 s | 12 | after 1.35 s |
| 8 | 5 | 0.5 | 8 | 2.9 s | 12 | after 1.0 s |

The choices now really FADE from level 4 on (2026-12-28): they were due to go after 5-2.5 s in rounds of 3-2 s, so nobody ever saw it and levels 5-8 were one level. The time they stay is the same share of a
round at any pace. An average player passes levels 5-8 95-99% of the time in simulation (`devtools/bots/people_sim.py`), needing a little more of the board each time.

---

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`timeout_sec` x0.95 a step (to 1.8), `option_display_sec` x0.95 a step (to 0.6). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
there says "This is the top level: the next one is a step harder."

## Globals (`PolkadotsG`)

| Variable | Default | Description |
|----------|---------|-------------|
| `starting_difficulty` | 1 | Level index to start at (1-based) |

Settings saved as `[starting_difficulty]`.

---

## Gameplay Flow

1. **Dot display**: A `SubViewport` renders the current letter at the configured font size. Eligible pixels (inside the letter, after erosion by `dot_radius`) are sampled using a stratified 6×6 grid + jitter. Dots are placed within the `DotsDisplay` control using `set_dots()`.
2. **Option buttons**: `num_options` letter choices are created dynamically in a VBoxContainer. The correct letter is always included; wrong options avoid confusable character groups.
3. **Uniqueness check** (every round decidable, see "Every round is decidable" below): each wrong option is rendered in the SubViewport and must leave at least `MIN_OUT` (2) of the dots, and at least `MIN_OUT_SHARE` (30%) of them, OUTSIDE its shape. One that does not is replaced by trying candidates one at a time, each measured, until one passes -- never the correct character's look-alikes (`CONFUSABLE_GROUPS`).
4. **Player taps**: Option button pressed → `_show_result()` (see "Right or wrong") → `_next_or_finish()`.
5. **Timeout**: If no tap within `timeout_sec`, the round counts as wrong.
6. **Option hide**: If `option_display_sec > 0`, option labels are hidden after that time (the player must have already noted them).

**The top level (level 8)** ends like every other: its pass or fail, its record and the card ("This is the top level: the next one is a step harder."), and the next one is a step harder. Until 2026-12-24 it looped silently with its counts running on (`keep_stats`, gone), so after the first pass every single answer "ended" a level and saved a record.

---

## Dot Generation Algorithm

1. Render current character in `$CharViewport` (SubViewport, fixed 256×256).
2. Erode inward by `dot_radius` pixels (circular kernel) — only pixels entirely inside the letter remain. If full erosion leaves no pixels (thin strokes), halve the radius and retry until pixels are found.
3. Stratified 6×6 grid: distribute eligible pixels into 36 cells, sample one dot per cell until 70% of non-empty cells are covered, then fill remaining count from leftover pixels. Dots closer than 2.2 radii are dropped, then the set is TOPPED UP from anywhere in the character to at least `MIN_DOTS` (5); a character that cannot hold 5 at this level's dot size is swapped for another (`_start_round`, up to 8 tries).
4. Uniqueness: render each wrong option (`_count_inside`, two frames after setting the text) → it must leave enough dots outside → otherwise try candidates until one does.

### Every round is decidable (2026-11-13)

Measured over 60-100 rounds per level (a scratch harness rendering every option and counting the dots
inside it), the old generator made rounds that could not be answered: up to 14 in 60 on level 1 had 3
dots or fewer, some only 2, and about one round in 30 on every level had a wrong option holding EVERY dot
(a 3 that was also an 8, an S also a 5, a P whose dots were all in the 0 beside it). Four causes, all fixed:
- the check was skipped under 3 dots, and level 1's big dots left room for only 2 on thin characters
  (now at least 5, or another character);
- its rule, "no more than 30% of the dots inside a wrong option", is failed by nearly ANY two characters
  -- they share the frame -- so the 3 passes ran out and the last pass's replacements went on screen
  unchecked (now: enough dots OUTSIDE each wrong option, and every candidate is measured);
- the replacements could be the correct character's look-alikes (now excluded);
- it measured each option ONE frame after drawing it, when the viewport could still hold the previous
  character (now two, `_count_inside`).
After: 400 rounds over levels 1, 3, 5 and 8, none with fewer than 5 dots, none with a wrong option holding
every dot or leaving too few outside. A round takes as long to appear as before (~0.8 s, most of it the
0.5 s pause between rounds).

---

## Sound Effects

- Correct answer: `res://art/sounds/FreeSFX/GameSFX/PickUp/Retro PickUp Coin 07.ogg`
- Wrong answer / timeout: `res://art/sounds/swoosh.mp3`

---

An AMBIENT (`polkadots_ambient.ogg`, `devtools/make_ambient_sounds.py`: a light jazz waltz -- piano
chords, a plucked bass, brushes, a vibraphone tune) plays while the board is up (`main.gd`
`show_level`, -6 dB) and stops at the menu. The game had none.

## Scoring

- Correct tap: `+10` points
- Wrong tap or timeout: `+0` (no deduction)
- `update_score.emit(delta)` → `main.gd` calls `game.add_score_and_time(delta, 0)` + updates HUD

---

## Stats Screen

Score row format: `[unixtime, score, corrects, mistakes, didwin, wasaborted, level_id, avg_time_ms, pct_correct]`

- `progress_level_pos = 6` → level column in Scores tab
- `progress_time_pos = 7` → avg response time (ms) in Speed tab
- `progress_pct_pos = 8` → % correct in Speed tab

---

## Implementation Pitfalls

- **`same_size_as_options` was permanently removed** from `level_config.gd` and all supporting code. The dots panel always uses `size_flags_stretch_ratio = 2.0`. Do not re-add this flag — it caused "no dots visible" bugs because viewport scaling made the erosion radius exceed the letter stroke width, leaving no interior pixels.
- **Erosion fallback**: `erode_px = max(1, ceil(dot_radius * iw / display_size.x))`. If full erosion yields zero pixels (thin strokes), halve `try_erode` and retry until pixels are found or `try_erode == 0`. Always verify this path is preserved when changing dot generation.
- **Option letters are drawn in a child `Label`, not the Button's own text.** Each option Button has no text; instead it holds a mouse-ignoring child `Label` (referenced via `btn.get_meta("glyph")`) that renders the letter. This is deliberate: a Button's *minimum height* is driven by its text, and the option Buttons sit in a size-to-content container chain (`OptionsVBox → OptionsMargin → OptionsPanel → HBox → GameArea`). With the large `letter_size` fonts (90–120), button-text minimum heights summed past the screen height and pushed the whole game area below the screen ("fine when empty, too tall once the letters appear"). An anchor-positioned child does not contribute to its parent Button's minimum size, so the layout stays bounded on any engine. This surfaced on the Godot **4.6 → 4.7** migration. Do NOT set option-letter text back onto the Button itself.
  - **Centering:** the glyph Label is anchored to the Button **center** (all four anchors = 0.5) with `grow_horizontal`/`grow_vertical = GROW_DIRECTION_BOTH`, so it is content-sized and grows symmetrically around the center. This keeps the letter centered regardless of the font's line-box metrics and auto-recenters when the letter/font changes — a full-rect Label relying on `vertical_alignment = CENTER` rendered the big glyphs bottom-aligned. The letter's size is capped to the button (`_configure_option_buttons`), so nothing needs clipping.

- **Any screen over the round holds its timers.** `level.gd` `_process` watches
  `MainGlobals.any_screen_visible()` and calls `pause_round(true/false)` as a screen opens and closes,
  the way main.gd does for the help screen. Pressing I (the instructions) used to leave the round's
  timers running behind it. `pause_round(false)` credits a round only the time since it started, if it
  started during the hold.

## Key Signals

| Signal | Direction | Purpose |
|--------|-----------|---------|
| `Level.sig_level_is_done(level_id, avg_time_ms, pct_correct)` | level → main | level complete → save + popup or loop |
| `Level.update_score(delta)` | level → main | add points to running score |

## Passing a level

Each level in `level_config.gd` carries a **`pass_pct`** — the accuracy needed to move on.
`PolkadotsG.pass_pct_for(level_id)` reads it, falling back to `DEFAULT_PASS_PCT` (70) for a level
that does not state one.

**A level is a fixed number of rounds, so only some percentages exist.** Out of 10 rounds a score
is a multiple of 10; out of 12 the rungs are 8, 16, 25, 33, 41, 50, 58, 66, 75, 83, 91. A
`pass_pct` off those rungs makes the card promise a bar that cannot be met — "need 65%" out of 10
rounds really means 7/10, i.e. 70%. The values are chosen to land exactly:

| level | rounds | pass_pct | really |
|---|---|---|---|
| 1-2 | 10 | 60 | 6/10, 4 misses |
| 3-5 | 10 | 70 | 7/10, 3 misses |
| 6-8 | 12 | 75 | 9/12, 3 misses |

Recheck them whenever `rounds_per_level` changes.

`_next_or_finish` ends the level after `rounds_per_level` rounds PLAYED. It used to end after that
many rounds WON — a wrong answer just bought another round, so the level could not be failed and
you always finished on a win, which leaves an accuracy gate nothing to measure.

Before the gate, `_on_level_sig_level_is_done` set `game.need_to_increase_level = true`
unconditionally: finishing the rounds WAS passing, so a player could get every round wrong and still be moved up,
which made the accuracy number on the summary decorative. It is now `= passed`, and
`MainGlobals.global_level_is_done(passed)` reports the same truth.

The summary says which happened, because "80% correct" on its own does not tell the player whether
they are moving on:

- passed -> `Level passed — on to level N.`
- failed -> `You need at least NN% accuracy to pass to the next level.`

The last level shows the card too (2026-12-24).

## "complete!" only when it was

This game can END a level without PASSING it, so `show_level_done_popup` is called with the gate
result as its `passed` argument. The card then reads "Level N complete!" with a check badge on the
success color, or **"Level N not passed"** with no badge on the warning color — a tick over "you
need at least NN% accuracy" was the card congratulating the player for failing.

The level id is passed too, so the title names the level instead of saying a bare "Level complete!".
`passed` defaults to true in the shared helper, which is right for every game where reaching the
end of a level IS finishing it.

The accuracy row is the number ALONE — `Accuracy: 50%`, not `50% (need 60%)`. The threshold is
already stated in full by the progress line under the table, and on a level the player passed, the
bar they cleared is not something they need told.

## No session clock

`PolkadotsG.init_globals()` sets `game.uses_session_clock = false`, which hides the HUD countdown
and keeps a "Time left" row out of the level summary.

A session clock only means something if the game RUNS it — `game.playing = true` plus
`hud.restart_time_left_timer()`, after which it counts down and ends the session at zero (whack is
the model). This game never did either: `game.playing` appears exactly once in its scripts, as
`= false`. So the countdown sat frozen at 00:05:00 in the HUD and every level summary printed
"Time left: 00:05:00" — a number that looks like a limit and is not one.

The time pressure here is the **per-round `timeout_sec`**, the bar above the options, and the level
ends after `rounds_per_level` rounds. Neither has anything to do with the session clock.

The `0, 5, 0` in the `GenericGameUtil` constructor is now inert. If this game ever WANTS a cap, the
fix is to run the clock (set `playing`, restart the timer) and drop the flag — not to re-show a
number nothing decrements.

## A replay starts clean

Failing the gate replays the level, and `Level.new_game()` clears `_rounds_done`, `_rounds_correct`,
`_total_response_time_ms` and the HUD's `game.corrects` / `game.mistakes` — the pair the player can
see, which used to still show the failed attempt.

The last level is no exception (2026-12-24): it ends, is saved and starts clean like the rest.

The repaint sits next to the clearing (`MainGlobals.global_update_hud()`), not in `main.gd`.
Whether the HUD is refreshed after the level is rebuilt differs per game — polkadots never did it —
so the counters read 0 while the labels still showed the level the player had just failed. Clearing
a counter and showing the cleared value belong together.

## A failed level earns nothing

`Level.score_at_level_start` is stamped when a level begins (main.gd reads it), and a level that misses the gate restores
it. Otherwise the gate is a scoring exploit: the score is cumulative across a session, so every
failed attempt banked its points and the retry cost nothing — fail forever, earn forever.

**When** it happens is split on purpose. The score row is written the moment the level ends and
must already hold the kept value, or failing repeatedly would farm the score list — so the kept
value is put in place just for that save. The screen, though, keeps showing the score the player
had while playing, because watching it drop out from under a summary you are still reading is
alarming. The visible rollback lands in `new_game()` along with the counters, when Continue is
pressed.

Only the failed level's points go back. Everything earned in levels already passed is untouched.

## What this game measures

Session records are the v6 named-dictionary format (see `scripts/generic_game_util.gd`
and `scripts/session_stats.gd`). Metrics reset centrally in `reset(from_scratch)`.

Each round logs which character was shown, which was chosen, the response time, and whether
the option labels were still on screen when the answer was given (`hidden`). Individual
response times are kept; the game previously held only a running sum, so it had no
distribution to measure spread from.

**Why there is no confusion matrix.** The obvious view here — a grid of what was shown
against what was chosen — was built and then removed, for two reasons that are both
properties of this game rather than of the data collected so far:

- `_build_options()` deliberately excludes the look-alike group (`CONFUSABLE_GROUPS`) that
  contains the correct character, so O/0/Q, I/1, S/5, Z/2, B/8 and G/6 can *never* appear as
  each other's distractor. Precisely the confusions worth measuring are the ones the game
  makes impossible; whatever is left is an arbitrary random distractor.
- The grid would be 36x36 = 1296 cells against roughly 10-12 rounds a session and five
  sessions kept — under two showings per character, let alone per pair.

**What the Memory view shows instead.** Accuracy in each of the two conditions, one bar
each, built by `GameInstrument._visibility_split()`. The split is a real difference the game
creates on purpose: the same perceptual task with and without a memory load on top. It
appears in the Charts tab under the **Memory** button once a condition has enough rounds,
captioned, with the rounds and the typical answer time under each bar.

**It is not a 2x2, and must not go back to being one.** It was, and that was wrong twice
over. `MatrixControl` shades each cell in proportion to its raw count, and the polkadots
table set `cool_diagonal = false` because "correct" here is a whole column rather than the
diagonal — so nothing was exempted from the heat scale and the two CORRECT cells, being the
largest counts, were painted the hottest red while the worst cell was nearly invisible. The
picture said the opposite of what it meant. Second, two rows of counts only compare when
they hold the same number of rounds, and which levels were played decides that: levels 1-3
produce only on-screen rounds and 4-8 only hidden ones, so a player who mostly plays level 2
gets a large top row and a tiny bottom one. A percentage is comparable by construction.

(The yes/no games' 2x2 in `_four_cells()` keeps `cool_diagonal = true`, so its correct cells
go green and only the mistakes take the red scale. That one is fine. It shows ONE task now,
opening on the one played most, with a `LevelPicker` row to change it and an accuracy line
underneath. It used to sum every session ever played, which is the same mistake in a different
shape: a bias that only appears at the hard levels was diluted by the easy ones. A round left
unanswered is in the accuracy denominator — running the clock down must not read as perfect.)

The rows are named after **what the player sees change**: `option_display_sec` is 0 on
levels 1-3, so the characters stay; from level 4 it is 5s down to 2.5s, after which
`_on_hide_options_timer_timeout()` makes each option button's glyph transparent. The button
itself stays in place showing its index number, so the round is still answerable — from
memory of which position held which character.

**The `hidden` flag must come from `_options_hidden`, not from the buttons.** It used to be
recorded as `not _options_visible()`, and that helper asked whether the option *buttons* were
still visible — which they always are, because hiding only recolors the glyph Label inside
them. The flag was therefore `false` in every round ever logged, on every level, and the
choices-hidden half of the view could not fill at all. Do not reintroduce a check that reads
the buttons.

## Level naming, and where the scores wiring lives

The game supplies its level names as **bare numbers** (`str(cfg["level"])`), from
`main.gd` and nowhere else. The shared display rules produce both forms wanted:
`ScoresList._level_header()` turns a numeric name into `Level 3` for the heading over a block
of rows, and `ChartControl.legend_entries()` turns it into `L3` in a chart legend, where a key
has to stay narrow. Prefixing "L" at the source would give `L3` in both.

`globals.gd` used to set the same names to `"L" + str(level)`, and also set
`progress_level_pos/time_pos/pct_pos` as the literals 6/7/8 beside `main.gd`'s `POS_LEVEL`,
`POS_TIME_MS`, `POS_PCT`. Which form the screens showed therefore depended on which file ran
last - main.gd does, which is the only reason the naming looked right - and adding a column
would have had to be remembered in two places. That block is gone from `globals.gd`; the
scores wiring lives in `main.gd`.

## The chooser tile

`art/game_screen_200.png` (200 x 200) is **drawn** (`devtools/make_thumbs.py`, `polkadots()`), not grabbed. The old tile was a screen grab of the dotted letter and its letter options.

It is **what polka dots are**, not the game's own card: a dotted enamel mug full of coffee on a dotted cloth, ray-marched since
2026-12-25 (`devtools/scenes/tiles/polkadots.glsl`, `devtools/make_tiles.py`). Tidied on 2026-12-28: cream inside,
fewer and larger dots, none cut by the handle, the cloth's dots melting away behind it. For a day it was a star of fireflies over the pond, then letters of lights: true to the game's look, but
noise at the chooser's size. Before it the same mug was drawn (`devtools/make_thumbs.py`).

## Sounds

Made for this game by `devtools/make_answer_sounds.py` (synthesized, seeded; one timbre per family of
games): a bell chime for right, a soft low bell note for wrong. They replaced an arcade coin and a swoosh shared by nearly every game in the app.

## The pond (2026-12-28)

The author: "i wonder whether we can let go of the big board completely and just display those (big) dots as we display them in the poster now. then the selections can be things that belong to the scene - big leaves etc."

- **The dots** (`dots_display.gd`) are FIREFLIES hanging over the pond, WHEREVER THE ROUND PUTS THEM, each with a soft glow and its light on the water below. They come and go within 0.12 s and hang quite still in between (the author: they
  "should not move when they are in place"). At the end of a round the letter they lie on shows behind them, green or red (`reveal_letter`).
- **Right or wrong is said WHERE EITHER EYE IS** (2026-12-28; the author: "I can't see now when I'm right or wrong. The rising score is at the bottom while I am looking at the result in the center. Though some people might be looking at the
  buttons"): in the middle the letter and its fireflies turn green or red, and just over the letter, wherever its top is (`_letter_top`),
  the shared round seal comes with its word beside it ("+10", "It was X", "Too slow"; `Verdict` with `beside`). At the letter's foot the seal hid part of the answer; on the pads the right one gets a ring of green light and a check, a wrong pick a red one
  and a cross, and the others go dim (`lily_pad.gd` `verdict`). `_show_result`, `_hide_result`.
- **The choices** (`lily_pad.gd`) stand on ray-marched lily pads (`art/answers/lily_<a|b|c>.webp`) that ride the swell, dip under a finger and send a ring over the water; the letters large and white in the reading face.
- **The water really moves** (`pond.gdshader`, on the shared `scripts/moving_water.gdshaderinc`): the picture read a little beside itself where a ripple bends it. `art/dry_<m|d>.webp` says what is no water, so banks, pads and jetty stay still. The
  lantern's reflection is not in the picture (`make_behind.py` `glint`): baked, it looked like a reed; it is drawn live, broken by the ripples (`lamp`: where, one for a phone, one for a computer in `main.gd`).
- Before: an enameled tray on a dotted cloth, its letters on saucers; before that a dressmaker's table; and for a day a board of discs in rows, which had lost the polka dots.

## The adaptive pace (2026-11-15)

The level's time limit (`timeout_sec`, the time to answer) is only where a player STARTS. Three right answers in a row shorten it by
`PACE_DOWN` (x0.85); any miss -- a wrong answer or a timeout -- lengthens it by `PACE_UP` (x1.20); it stays
between `PACE_MIN` (0.45) and `PACE_MAX` (1.5) times the level's value, and starts afresh with every level.
Not in the tutorial. So the game speeds up as the player gets better, instead of running everyone at one
fixed pace -- the engagement audit found this game "moves on by itself and never adapts". The same
staircase as Pinpoint's flash (`_adapt_pace` in `level.gd`, its own copy).

Because the staircase settles a player near 80% right wherever the time limit is what holds them back,
every level's `pass_pct` is AT MOST 75: a bar at 80% or more would fail a player for playing exactly where
the game puts them.

## The main menu's poster

`scripts/menu_world.gd` (`main.gd` `menu_backdrop()`), one of the RAY-MARCHED posters on `scripts/scene_poster.gd` (`main/docs/pictures.md`; 2026-12-28, a railway station's flip-dot board before): A GARDEN POND ON A SUMMER NIGHT
(`devtools/scenes/polkadots.glsl`): lilies, a frog, a jetty with a lantern, a willow. `MANY` 46 fireflies wander over the water, a scatter of lights that says nothing, then gather, and the scatter is a LETTER, once in the air and
once more in the water; `LOOSE` 14 never join in. The letters spell the game's name, one every `EACH` 4.6 s, standing `HELD` 1.7 s (`GLYPHS`: strokes the fireflies are spread along). In their places they hang STILL; only their reflection moves, with the water (the author, 2026-12-28). Dots that turn out to be a letter: the game. Made up, never the board.

- **The dots of a letter stand APART** (`APART`, `_set_out`; 2026-12-28): each firefly is seen as one, also on a phone (a short letter was a solid line of light). A letter has as many as it has places for (`_count`); the rest go dark while it stands.

## Audio (2026-11-19)

the MENU has its own loop (`art/sounds/polkadots_menu_ambient.ogg`, `devtools/make_ambient_sounds.py` `polkadots_menu`): the game's music with the poster's world in front -- crickets, frogs, drops in the water, an owl (2026-12-28; a railway station before); new action sounds (`devtools/make_game_sounds.py`): `dots` as the dots appear.
