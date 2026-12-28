# Night Wire (typit) — Design Document

## Overview

**Night Wire** (Typit until 2026-12-05; the folder, the autoload `TypitG`, `TypitLevelConfig` and the save key all
stay `typit`, as other renamed games kept theirs). The player works the night shift at a telegraph office. Each
telegram comes in on strips of tape pasted on a form; the player types it out on the office's on-screen keyboard and
presses **Send** before its train leaves -- the wall clock shows the time left.

**The goal is to type quickly AND cleanly.** Typit's levels only shrank the keys, which trains aiming at small targets,
not writing; the author asked what the goal was (2026-12-05). Now a LEVEL is a PACE (words a minute) with growing
texts, and the KEYBOARD'S SIZE is a setting. The instructions give the reason the game is in the collection:
"Typing on glass takes eyes and fingers working together: small targets, hit fast, without looking away from the
words."

## File Structure

```
typit/
├── scripts/
│   ├── globals.gd        # TypitG: settings (level, instructions seen, key_size), key-data path
│   ├── level_config.gd   # TypitLevelConfig: LEVELS, ENDLESS, KEY_SIZES, the telegram pools, deadline_sec()
│   ├── main.gd           # menu, instructions, score columns, chart labels, the scores scene
│   ├── level.gd          # the office: telegrams, the clock, the keyboard, the measurements, the drawing
│   ├── typit_scores.gd   # the scores window + the Keys tab (per keyboard size)
│   └── menu_world.gd     # the poster: a typewriter typing a telegram at a night window (menu_steam.gdshader: the train's steam)
├── scenes/
│   ├── main.tscn
│   ├── level.tscn        # Level (CanvasLayer, level.gd) + TypeCanvas (a full-rect Control the layers live in)
│   └── typit_scores.tscn
└── art/                  # the poster's scene_*.webp and part_*.webp (devtools/make_scene.py typit), steam.webp, game_screen_200.png (the chooser tile)
```

`typit_canvas.gd` (the old text panel) and the old SessionOverlay / ResultsPanel nodes are gone.

## Gameplay

- A level: a briefing card (`show_game_popup`: "Pace: N words a minute", "Telegrams: 6", "Capitals: yes/no",
  "Numbers: yes/no"), then 6 telegrams, then a result card.
- A telegram SLIDES IN from the left (`SLIDE_MS` 420, eased), is typed, and on **Send** slides off to the right; the
  next comes in. Send with nothing typed does nothing.
- **The deadline**: `deadline_sec(text, wpm, case_sensitive) = taps / (wpm * 5 / 60) + GRACE_SEC (4)`, counted only
  while typing and not paused. `taps_for` counts the taps a perfect typist needs on this keyboard: a letter 1, a capital
  2 where the case counts (Shift holds for one letter), a digit or a mark 1 plus 1 to switch to "123" (and 1 to switch
  back to "ABC" for the next letter), space 1 on either layer, and Send 1. It counted LETTERS until 2026-12-06, which
  asked a telegram full of capitals and marks for up to 8% more than the level's pace (`devtools/bots/typit_taps.py`). The clock's wedge of time left goes from sage green through amber to brick red. **When it runs out the
  train has left** (`_train_left`, 2026-12-05: "since it's a game now"): the telegram goes as it is, a red MISSED THE
  TRAIN stamp comes down on it (`_draw_stamp`, held `MISSED_HOLD_MS` 900), and the next comes in.
- **Every telegram is judged and stamped as it goes** (2026-12-05): it PASSES when sent before its train with at most
  `_allowed_wrong()` letters wrong or left out ((100 - `pass_pct`)% of its letters, at least 1). The stamp's big word is
  the verdict -- PASSED in blue-violet ink, NOT PASSED or MISSED THE TRAIN in red -- and under it how it went: "CLEAN",
  "1 MISTAKE FIXED", "2 LETTERS WRONG · 1 ALLOWED", "5 OF 30 LETTERS TYPED". Held `SENT_HOLD_MS` 750 (a miss 900), in
  the form's lower part clear of the words.
- **The plaque counts the telegrams passed** (the author: a count, not a running %): "Passed 3 of 4" -- green while the
  level can still pass, amber once it cannot -- and "need 5 of 6".
- **Wrong keys**: NOTHING SAYS "WRONG" BUT A FAINT INK BLOT under the letter (the author, 2026-12-05: "i dont want the
  person to know, except from maybe the ink blot"): the letter is typed in the same ink as any other, the key gets no
  ring, the sound is the same strike. The verdict comes only with the stamp, once the telegram is sent.
  The back key (⌫) removes the last letter. A wrong letter left in is sent wrong; letters never typed count as wrong.
- **Pass**: at least `_need_passed()` telegrams passed -- all but `late_ok` (1) of them, 5 of 6. A pass goes on to the
  next level; a fail repeats it. The card shows the telegrams passed ("4 of 6 (5 required)": a count and, in brackets, its bar, as on Air Tubes' and
  Valet's cards), the words a minute and the letters right (still
  saved for the stats: a telegram sent early counts all its letters, the untyped ones wrong; a missed one only what was
  typed).
- **Score** = words a minute: (letters right / 5) per minute of typing time (the sum of each telegram's time).

## Levels (`level_config.gd`)

| Level | wpm | Texts | Capitals | Most letters |
|---|---|---|---|---|
| 1 | 10 | short | no | 24 |
| 2 | 14 | short | no | 30 |
| 3 | 18 | long | no | 40 |
| 4 | 22 | long | first letter (Shift shown) | 46 |
| 5 | 26 | long | first letter | 54 |
| 6 | 30 | marks (capitals, numbers, punctuation) | yes | whole |
| 7 | 35 | marks | yes | whole |

Texts are cut at a word (`_truncate_to_words`). Pools: `SHORT` (20), `LONG` (20, old wire style with "stop"),
`MARKS` (15, written with their own capitals and numbers). Nothing sad, nothing about money owed.

**The top level is endless** (`ENDLESS = {"wpm": ["mul", 1.05, 80.0]}`): each pass of level 7 makes the next 5% faster,
up to 80 words a minute; the plaque says "Level 7, 2 steps harder".

## The keyboard size (a setting)

The menu shows the "Keyboard" row ALWAYS, under the level's (`show_all_options(true)`: no cog; the poster
moves its picture up only as far as the panel needs). `TypitLevelConfig.KEY_SIZES` -- Large 62×58, Medium 50×46, Small 38×34 on a desktop; on a phone the keyboard spans
`mobile_w` (1.0 / 0.92 / 0.84) of the width and the keys are `mobile_key_h` (60 / 52 / 44) tall. It is the menu's
"Keyboard" list. Typit's old saved level (1-5, which WAS the key size) is read as a
size the first time (≤2 Large, 3 Medium, else Small) and the level starts at 1 (`globals.gd load_settings`).

## Keyboard layout

Alpha layer: QWERTYUIOP / ASDFGHJKL / (⬆ when the level has capitals) ZXCVBNM ⌫ / 123 · space · **Send**.
Number layer: 1-0 / - / : ; ( ) $ & @ " / . , ? ! ' + = % * ⌫ / ABC · space · Send. Its third row holds nine signs and the back key,
wider than the ten keys over it: it starts where the others do and its keys are a little narrower (2026-12-25; centered, its first and
last keys ran off both sides of a phone).
Each key is a Dictionary: `label, action, key_type ("char" | "space" | "backspace" | "done" | "num_toggle" |
"alpha_toggle" | "shift"), cx, cy, w, h, hit_w, hit_h, font_size`. The hit areas (`w + gap`, `h + row gap`) tile, so
every tap on the keyboard hits one key; a tap OFF the keyboard is left alone (the bottom bar must work). Taps are
debounced 30 ms (`emulate_touch_from_mouse` sends a touch and a mouse event for one tap).

## Measurements

Per level (one saved record per level):
- `wpm` -- the score, above.
- `correct_chars`, `total_chars` (the telegrams' letters), `mistakes` (wrong keys pressed, fixed or not),
  `mistake_rate` = mistakes / keystrokes %, `first_time_pct` = 100 - mistake_rate.
- `late` -- trains missed.
- `dist_pct` -- the aim: the RMS distance of each tap from the EXPECTED key's middle band (a capsule: a horizontal
  spine `h/2` in from each end), as a % of half a key's height; taps further than 1.5 half-heights (another key) are
  left out.
- `key_size` -- the keyboard the level was played on.

Save array: `[4]=level [5]=correct_chars [6]=total_chars [7]=mistakes [8]=wpm [9]=dist_pct [10]=mistake_rate
[11]=first_time_pct [12]=late [13]=key_size` (named by `game.score_columns`).

Charts: Score = "Words a minute"; the time tab "Off center" ([9], %); the % tab "Wrong keys" ([10]).
Details tiles (`game_instrument.gd`): "Words a minute", "Right first time", "Off the key's center" (no "Mistakes"
tile: it says the same as "Right first time").

**Old records**: `StatsMigration` step 8 RENAMES Typit's score, ongoing, uploaded, new-best and trial files to
`*.pre_nightwire` (kept, not deleted) so Night Wire's records start fresh; the key data and settings stay.

## The Keys tab (`typit_scores.gd`)

The one game that adds a tab to the shared scores window (`typit_scores.tscn` inherits `scores_list.tscn`). Its
picker is now **"Keyboard: Large / Medium / Small"** (`LevelPicker`), and it reads only Night Wire's key sessions
(`"ks": true`, filed with `"level"` = size + 1) -- Typit's were filed by its old levels, other sizes. Per key:
`[n, sum_dx, sum_dy, sum_dx2, sum_dy2, key_w, key_h, sum_ax, sum_ay, sum_ax2, sum_ay2]` in
`keydata_v5_<user>_typit.gry`, the last 50 sessions.
Rules that keep it in step with the shared window: every size through `MainGlobals` (`ui_font_size`); the picker is
the shared `LevelPicker`; sibling tabs are FOUND (`_sibling_tabs()`), never named; switching goes through
`_show_only()` and the page is registered in `_content_areas`. `devtools/probe_typitkeys.gd` checks it (desktop and
`force_mobile`).

## Look (2026-12-05): a night telegraph office

Drawn in layers under `TypeCanvas`:
- `_bg` (DrawnOnce, per layout): a deep green wall with a picture rail; a WINDOW onto the night (moon behind cloud,
  rooftops with lit windows, rain on the glass, a sash and sill -- all of it clipped to the glass, the moon's halo
  too, and the lamp's sheen on it a soft fade, 2026-12-05); the brass clock's bezel and the plaque's plate;
  the walnut desk (a lit lip, grain lines, knots, the banker's-lamp pool from the upper left, dark corners); the
  keyboard's black enamel deck with a brass edge and gold pinstripe.
- `_form` (moved by its position only): its paper is a DrawnOnce (cream stock, fibers, a red double-ruled border,
  "TELEGRAM / NIGHT SERVICE · RECEIVED BY WIRE", a dotted field line under both, a faded "NIGHT" stamp); its text a Control
  redrawn on each key, in TWO BLOCKS (2026-12-05, the author: not a typing line under each strip -- "give the whole text
  and below it the empty input lines"): the whole telegram first on ONE STRIP OF TAPE as tall as its lines and as wide as
  the longest (torn ends, a shadow, the text in JetBrains Mono; a strip per line left a torn end mid-sentence), then a gap (`SECTION_GAP`), then the RULED LINES, wrapped the same way,
  where the typed letters go in ink, wrong ones in the same ink over a faint blot. The text size is the largest that
  fits (`_fit_text`, `_block_h`).
- `_keys` (DrawnOnce, redrawn on Shift or a layer switch): round typewriter keys (chrome ring, ivory cap, a letter in
  the text face) and chrome-rimmed bar keys (an ivory space bar, a red Send).
- `_live` (each frame, cheap): the pressed key drawn down, the blinking caret and a red mark
  under the tape letter it waits for, the CLOCK's face (a wedge for the time left, sage green
  turning amber then brick red, reaching exactly as far as the hand, `HAND_LEN` 0.66 of the face -- short of the hour
  marks; the hand a slim lance with a sharp point; "N s" beside it while typing) and the PLAQUE ("Level N[, k steps
  harder]", "Telegram n of 6", "Passed n of m · need 5 of 6").

Nothing changes in one frame: the form slides, the stamp holds before the form leaves.

## Sound (2026-12-05: the old clicks, chime and lo-fi beat were "all wrong" for the office)

A TYPEWRITER (`devtools/make_action_sounds.py` `tw_*`): `key` a strike -- the key's click, the slug on the platen, a
faint ring of steel (-11 dB, pitch 0.94-1.06); `back` a lighter, duller strike and the carriage stepping back; `miss`
(two typebars jamming) is still registered but no longer played -- a wrong key plays `key`; `done` (Send) the carriage bell and the return's ratchet;
`missed` a rubber stamp thumped down, the paper rustling. `typit_ambient.ogg` (`make_ambient_sounds.py` `typit` +
`_world_typit`): A QUIET PIANO NOCTURNE -- slow arpeggios through warm chords in D flat at 60 bpm, a low note under each
bar, a few celesta notes of tune, a very soft chord bed, no drums -- a train's whistle far off now and then, and
UNDER IT ALL THE TIME a train rolling far off (`_train_bed`, 2026-12-05, the author: "constant weak train noises"; steam
chuffs were "a heavy breathing dog" and too loud): a smooth muffled roar in the low mids (300-900 Hz), swelling as each
train passes over 26-40 s with the next already coming, a slow lilt in it, and now and then a faint sing of wheels on a
curve; and THE OFFICE AT WORK (`_office_murmur`, the author: "some chatter ... make it weak"): three or four people talking
quietly through the wall, speech-like but never words (`music.babble`), 250-1100 Hz, swelling and settling slowly. Both
laid under the finished mix (`_with_trains`: the trains at 11% of its typical loudness, the talk at 7%), after the
leveling, so these constant sounds do not push the whistle down.
NOTHING THAT TAPS OR CLICKS (the author, 2026-12-05: a lo-fi beat, a jazz ballad, and an office of Morse sounder, clock
ticks, rain drips and rail clatter were all "not appropriate and distracting"; tapping sounds fight the typewriter).
`typit_menu_ambient.ogg`: the same, the poster's typewriter seen but not heard.

## The main menu's poster

`scripts/menu_world.gd`, one of the RAY-MARCHED posters (`main/docs/pictures.md`; 2026-12-28, a typewriter of simple solids before): THE NIGHT TELEGRAPH OFFICE
(`devtools/scenes/typit.glsl`). A black enamel machine under a green desk lamp, an alarm clock, a telegraph key and a pad of forms; outside the window the last train
stands under steam. Made up, never the board.

- **It types by itself, without a pause** (`_now()` says where it is: `CPS` 9 letters a second, `RETURN_S` 0.5, `PAGE_S` 1.1): the key goes down, a typebar swings up from its own side
  of the basket, the letter stands on the paper at the striking point (between the guide and the bail, `STRIKE_Y`), the carriage steps on; at a line's end it glides home as the form feeds up a
  line; a finished form goes up and out, fading, with the next one coming in behind it.
- **What moves is a picture of its own** (`make_scene.py typit parts`, `PARTS`): the carriage; the form blank and TYPED ON (a letter appears by showing its piece of the typed one, so the words
  are in `typit.glsl` `WORDS` and `LINES` here: change both and make the parts again); the bail and the guide over it; the keys ALL DOWN, shown only round the key being struck, fading out at its edge; three
  steps of a typebar.
- The plume and the low steam are one small shader behind everything that stands before them (`menu_steam.gdshader`; `steam.webp`, soft noise that repeats). The clock's second hand is live. The
  lamps breathe a little. 15 draws, 1.2 ms a frame on a laptop.
- A soft dark lies behind the poster's name, which stands on the window's sky. `solids()` is for `devtools/probe_motion.gd`: the carriage and the form pass in front of the lamp and the clock.

**The chooser tile is NOT this machine** (2026-12-05): it is a CREAM portable modeled for the tile by
`devtools/make_typit_tile.gd` (a lofted shell with a sloping key bed, four stepped rows of domed keys, the type-bar fan,
spool covers, the carriage and a short sheet) and composed by `devtools/make_thumbs.py typit` -- the black machine was one
dark blot at chooser size.

## Pitfalls & Notes

- **No `:=`** anywhere.
- Taps are measured against the EXPECTED key (`_key_hits` keyed by the expected letter), so the Keys tab shows aim at
  the target, not at what was hit.
- The look may never change a key's rect: taps are measured against it.
- A briefing or result card is up while `MainGlobals.visible_screens` holds it; the clock counts only while typing
  and `game.paused()` is false.
- The result card is given its OWN text (`show_level_done_popup(self, "", lines, level, "", passed)`): added to the
  generic text it showed "Total score" and "Time left", which meant nothing here.
- Score is saved only when a letter was typed right (`score_was_changed`).

**The stats tabs (2026-12-24)** read Speed / Aim / Charts / Details / Keys: with "Words a minute" and "Off center" on them all six
shrank to an unreadable size. Aim (tab, chart and tile) shows only when the player has tapped the screen's keys; on a real keyboard
there is nothing to measure.
