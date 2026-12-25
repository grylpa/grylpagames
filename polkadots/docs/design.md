# Polka Dots — Game Design & Implementation Document

## Overview

**Game name:** Polka Dots
**Folder:** `polkadots/`
**Singleton:** `PolkadotsG`
**Save key (short name):** `polkadots`
**Initial time:** 5 minutes
**Background color:** `Color(0.155, 0.180, 0.215)` (dark slate, the cloth's own color)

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
│   └── dots_display.gd       (Control subclass, renders dot pattern + letter reveal)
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
| 1 | 3 | 1.5 | 16 | 4s | 5 | never |
| 2 | 3 | 0.9 | 16 | 4s | 5 | never |
| 3 | 4 | 0.5 | 12 | 4s | 5 | never |
| 4 | 4 | 0.5 | 12 | 3s | 5 | 5s |
| 5 | 5 | 0.4 | 10 | 2s | 5 | 4s |
| 6 | 5 | 0.5 | 9 | 2s | 6 | 3.5s |
| 7 | 5 | 0.5 | 8 | 2s | 6 | 3s |
| 8 | 5 | 0.5 | 8 | 2s | 6 | 2.5s |

---

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`timeout_sec` x0.94 a step (to 1.2), `option_display_sec` x0.94 a step (to 1.5). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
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
4. **Player taps**: Option button pressed → reveal animation (`DotsDisplay.reveal_letter()`) → feedback popup → `_next_or_finish()`.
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
| 6-7 | 12 | 75 | 9/12, 3 misses |
| 8 | 12 | 83 | 10/12, 2 misses |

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

It is now **what polka dots are**, not the game's own card: a blue polka-dot mug of coffee, steaming,
on a warm terracotta ground (on beige the white steam was invisible). No handle -- drawn beside the
cup it read as a separate object -- and a slight slant, narrower at the foot than at the rim. It is
drawn in perspective: the eye is above it, so the ellipse at its foot is rounder than the rim's;
each row of dots runs along the ellipse of its own height at that height's width, every dot narrows
as it turns away, the shading follows the same width, light comes from the upper left, and the steam
rises from the middle of the coffee. A bow tie and an umbrella in polka dots, a color-vision plate
and a letter of dots were tried on the way.

## Sounds

Made for this game by `devtools/make_answer_sounds.py` (synthesized, seeded; one timbre per family of
games): a bell chime for right, a soft low bell note for wrong. They replaced an arcade coin and a swoosh shared by nearly every game in the app.

**A dressmaker's table** (2026-11-12; it was green felt, `felt.gdshader`, now deleted):
- **The tablecloth** (`linen.gdshader`, 2026-11-15, on the full-screen ColorRect in the CanvasLayer at
  -10 that `main.gd` adds): a dark, cool slate LINEN -- a fine plain weave at very low contrast, a faint
  slub here and there, a soft light from the top left. NOTHING lies on it. It replaced wooden boards
  (`worktable.gdshader`, deleted) with a yellow tape measure, a spool and a tomato pin cushion round
  the bottom edge: the wood was "more distracting than beautiful", the tape looked out of place, and
  the cushion showed through the menu button. The panels are the stimulus; the ground stays all but plain.
- **Cloth** (`polka_cloth.gd`, `PolkaCloth`, laid by `level._dress_cloths()` UNDER the dots and the
  letters): the dot panel is a square of fabric (corners 5, not 16) pinned at its corners with
  yellow-headed pins (red vanished on the red panels), each going into the cloth, under a little fold, and out again; every option is a cloth label. Both carry a faint
  weave and a STITCHED seam inside the edge, since 2026-12-24 by a shader (`cloth.gdshader`: threads over and under, a turned hem, soft folds, a dip at each pin) that lays on LIGHT AND SHADE ONLY and is drawn once. The option letters are EMBROIDERED (`stitched.gdshader`: satin stitch, shade only) and each dot is a BEAD sewn on (`dots_display.gd` `_bead`: full color nearly to its edge, a thin shadow), so sizes and colors read as before. Their colors all come from the level's panel color, which is
  never changed: it is part of the stimulus.

**The panels' FORM, not their colors** (`level.gd` `_apply_layout`): the panel, letter and dot colors are
set per level and are part of the stimulus, so they are untouched. The dots panel is rounded (16) with
a soft shadow (`_style_panel`); the options are RAISED tiles, lifted on ONE soft shadow that shrinks
when pressed (a darker lip under each as well read as a double shadow). One light, from the top left:
every shadow falls down and to the right. No `clip_contents` on the options or on the two holders --
it cut the shadows off square. The two holder `PanelContainer`s draw
nothing (their default pale frame sat round the panels like a mat), the dots are anti-aliased (same
size and color), and the floating feedback ("+N", "-> K") has a thick dark outline so it reads over a
panel of any color -- red on a red panel was invisible.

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

`scripts/menu_world.gd` (`main.gd` `menu_backdrop()`), REAL 3-D on the shared `scripts/menu_poster3d.gd`: A RAILWAY
STATION AT DUSK AND ITS FLIP-DOT BOARD (2026-11-18; before it a dressmaker's atelier with a polka-dot dress, which the
user liked but worried was too feminine, and fireflies before that). Under an iron-and-glass shed -- cast-iron columns
(`_column`), arched ribs, purlins and glass, a lattice girder -- hangs a black steel cabinet, riveted, a DEPARTURES
header in enamel, holding a 14 x 18 grid of discs, yellow on one face and black on the other (`_disc_material`: a
shader colors each face by the mesh's normal). The board never rests (the user, twice: "no pauses. at all"): a wave runs across it left
to right -- each disc turning over on its axle in a fifth of a second with a small overshoot -- SPREAD OVER ITS WHOLE
PHASE, so the next wave sets off from the left as this one reaches the right, and the magnets' pulse rocks every disc it
does not turn (a small nod as the front passes), so the sweep shows even where little changes -- from a random CLOUD of polka dots (`_state`, a new one each time, `CLOUD_FILL` of the discs) into the next
CHARACTER (`GLYPHS`: A, 7, K, 4, R, E, Z, rasterized onto the cells by `_raster`, clean -- `STRAYS` is 0, the user
wanted no stray dots round it), which the next wave breaks up into the next cloud (`CLOUD_S` 0.9 s, `GLYPH_S` 1.8 s). The
SHED's roof is a glazed barrel vault (`_vault`, `_vault_mat`: panes of old glass with the dusk through them, soot and
putty lines), iron glazing bars along the arch, a louvered lantern on the ridge. Behind: the shed's end wall with a great glazed lunette against the dusk, a green train standing at the
platform with its windows lit, globe lamps of OPAL GLASS (`OPAL`, a shader: a hot core, cream round it, amber at the rim seen edge-on, faint molded ribs;
brass fitter, gallery and finial; a 2-D halo round each in `_paint_top` -- they were flat white discs, 2026-11-19), a station clock on a column bracket, a bench, a floor of honed stone flags.
The station and every disc (black side out) are baked, one picture per platform (`menu_station.webp`,
`menu_station_d.webp`); the discs that ever turn are live, one MultiMesh. Made up, never the board.

## Audio (2026-11-19)

the MENU has its own loop (`art/sounds/polkadots_menu_ambient.ogg`, `devtools/make_ambient_sounds.py` `polkadots_menu`): the game's music with the poster's world in front -- the flip-dot board clattering, a departure chime, a train passing; new action sounds (`devtools/make_game_sounds.py`): `dots` as the dots appear.
