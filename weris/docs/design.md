# Weris — Game Design & Implementation Document

## Overview

**Game name:** Weris
**Folder:** `weris/`
**Singleton:** `WerisG`
**Save key (short name):** `weris`
**Initial time:** 5 minutes
**Background:** the poster's gallery wall, dim (`art/wall_<m|d>.webp`, see "The look")

Weris is a face-recognition speed game. The player studies one person (with their name), then must find that person in a grid of faces as fast as possible — without any name labels — and again, a few rounds running, in a new crowd each time (2026-12-26). How much faster each round is than the one before is the person being remembered better, and is what the stats show.

---

## File Structure

```
weris/
├── docs/
│   └── design.md           ← this file
├── scripts/
│   ├── globals.gd            + globals.gd.uid
│   ├── main.gd               + main.gd.uid
│   ├── level.gd              + level.gd.uid
│   ├── menu_world.gd         the menu's poster: a gallery wall searched with a magnifying glass
│   ├── menu_photos.gdshader  the poster's portraits, laid into their frames
│   ├── menu_lens.gdshader    the glass of the poster's magnifying glass
│   └── card.gd               + card.gd.uid
└── scenes/
    ├── main.tscn
    ├── level.tscn
    └── card.tscn
```

**Art dependency:** People images are loaded from `res://friends/art/people/` and the card border uses `res://friends/art/zig1.png` (intentional cross-game reference — weris reuses the same friends art assets). No local art copies.

**Self-containment:** All scripts and scenes are in `weris/`. The only external references are to top-level shared resources (`res://scenes/`, `res://scenes/in_game_yellow_button.tres`, `res://friends/art/`) and the required shared singletons.

---

## UIDs

| File | UID |
|------|-----|
| `scripts/globals.gd` | `uid://wer0a1b2c3d4n` |
| `scripts/main.gd` | `uid://wer2a3b4c5d6f` |
| `scripts/level.gd` | `uid://wer4a5b6c7d8h` |
| `scripts/card.gd` | `uid://wer6a7b8c9d0j` |
| `scenes/main.tscn` | `uid://wer1a2b3c4d5e` |
| `scenes/level.tscn` | `uid://wer3a4b5c6d7g` |
| `scenes/card.tscn` | `uid://wer5a6b7c8d9i` |

---

## Registration (files outside weris/ that were modified)

### `project.godot`
Added autoload entry after `StormG`:
```
WerisG="*res://weris/scripts/globals.gd"
```

### `scripts/config.gd`
Added entry at end of games array:
```gdscript
["weris", "Weris", "Memorize a person, then find them in a crowd as fast as you can"],
```

---

## Scene Structure

### `scenes/main.tscn`
Root node `Main` (Node, main.gd). Children:
- `Level` — instance of `level.tscn` (CanvasLayer)
- `HUD` — instance of `res://scenes/generic_game_hud.tscn`
- `GameTick` — Timer, wait=0.05s, autostart
- `Help` — instance of `res://scenes/help.tscn`, unique_name_in_owner, hidden

Connections:
- `HUD.start_game` → `_on_hud_start_game`
- `GameTick.timeout` → `_on_game_tick_timeout`

### `scenes/level.tscn`
Root node `Level` (CanvasLayer, level.gd). Static children:
- `TextureRect` — tiled grass background (`res://friends/art/grass.png`, fills screen)
- `InstructionsLabel` — shows "This is {name}" during study phase (z_index=5, font_size=34), at offset_top=116 to offset_bottom=162, hidden by default
- `FindLabel` — shows "Where is {name}?" during find phase (z_index=5, font_size=28), same position as InstructionsLabel, hidden by default
- `FeedbackLabel` — the answer in words ("Correct!" / "Wrong person!"), at the TOP where the question stood (y 99-153, set in `level.gd`; it lay over the faces), z_index=10, hidden by default
- `CountdownLabel` — large countdown number (z_index=5, offset_right=680, offset_bottom=70, font_size=60); position.y is set dynamically in code, hidden by default

Cards are instantiated dynamically at runtime. No StudyButton.

### `scenes/card.tscn`
Root: `Node2D` (card.gd) — matches friends' resizeable_card structure.
- `Container` — Control, anchors_preset=5 (CENTER_TOP), mouse_filter=STOP. Card is horizontally centered at Node2D.position.x.
  - `GlobalMarginContainer` — MarginContainer (uid=30003), anchors_preset=5, offset_left=-118, offset_right=118, offset_bottom=334. Unscaled size = 236×334. The whole Node2D is scaled via `scale = Vector2(sf, sf)` to resize the card.
    - `NinePatchRect` — fills GlobalMarginContainer (size_flags h=3,v=3), `res://friends/art/zig1.png`, yellow tint `self_modulate=Color(1,0.8,0,1)`, patch_margin=4, axis_stretch=TILE_FIT(2). Provides zigzag yellow border.
    - `ContentLayer` — plain Control (size_flags h=3,v=3), fills GlobalMarginContainer. Children use anchor layout relative to ContentLayer.
      - `TextureRect` — unique_name_in_owner=true, anchors_preset=15 with 6px offset inset on all sides (fills 224×322), stretch_mode=KEEP_ASPECT_COVERED (6). Image always fills the inner area.
      - `NameLabel` — unique_name_in_owner=true, anchor_top=1/anchor_bottom=1 (bottom-anchored), offset_top=-52/offset_bottom=-6 (bottom 46px strip). Yellow StyleBoxFlat, bold font (font_size=40, LabelSettings font_size=46). Hidden by default; overlaid on image when visible (study mode).

When `NameLabel.visible=false` (find mode): TextureRect fills full inner area — NameLabel visibility has no effect on TextureRect size since they use anchor layout, not VBox. When visible (study mode): NameLabel overlays the bottom strip of the image.

**Card sizing API (card.gd):**
- `set_width(w)`: sets `scale = Vector2(w/236, w/236)`, proportional scaling
- `setup(idx, show_name)`: loads image + name, shows/hides NameLabel
- `scaled_h()`: returns `334 * scale_factor`
- `UNSCALED_W = 236.0`, `UNSCALED_H = 334.0`
- Click detection via `_unhandled_input` + Rect2 hit test: `Rect2(position.x - sw/2, position.y, sw, sh)`

**Positioning in CanvasLayer:**
- Node2D.position.x = horizontal center of the card
- Node2D.position.y = top edge of the card

---

## People Data

50 people loaded from `res://friends/art/people/{name}.jpg`. Same list as `FriendsG`. Names are stored with underscores-to-spaces conversion and `.capitalize()`. WerisG maintains a shuffled index array so different people appear in different orders each game.

---

## Gameplay Design

### One person, several rounds (2026-12-26, the author)

A level shows `people` persons, one after another. Each is shown ONCE and then looked for `rounds_per_person` times, every
time in a new crowd and never in the cell they stood in the round before; both numbers are per level (`level_config.gd`). The level
ends with the last person's last round, right or wrong, so every play has the same number of answers and a full set of rounds
(it used to end at a number of right answers). The question says which round it is: "Where is Irina?   Round 2 of 4".

```
STUDY → FIND → FEEDBACK → FIND → FEEDBACK → ... (rounds_per_person) → STUDY (the next person) → ...
```

`WerisG.shown_lately` keeps the names of the last 12 people shown, across games: none of them is shown again so soon, so a person's
first round really is their first.

#### STUDY Phase
1. Pick a random `target_idx` from the people pool
2. Instantiate a large study card centered on screen, showing image + first name
3. Show `InstructionsLabel` (person's first name) and `CountdownLabel` below the card
4. Countdown auto-advances to FIND when it reaches 0; player cannot skip
5. Countdown updated every tick: `ceili((study_time_sec*1000 - elapsed) / 1000.0)`

Study card sizing:
- `avail_h = screen_h - (LABEL_BOTTOM+4) - buttons_h - 70 - 20` (70 for countdown label, 20 for gaps)
- `card_w = int(min(screen_w * 0.45, avail_h * 236/334))`
- `card_h = int(card_w * 334/236)` — from the unscaled 236×334 aspect ratio
- Position: Node2D at `(screen_w/2, LABEL_BOTTOM+4)` — horizontally centered, top at label bottom
- CountdownLabel.position.y = LABEL_BOTTOM + 4 + card_h + 28

#### FIND Phase
1. Remove study card, hide countdown, show `FindLabel` ("Find this person!")
2. Create `grid_cols × grid_rows` cards without names
3. One cell holds `target_idx` at a random position
4. Remaining cells hold random distinct people (no duplicates, no target)
5. Player taps a card → `_on_find_card_pressed`
6. Auto-timeout after the level's `find_ms` (checked in `tick()`)

Grid sizing:
- Usable top: `LABEL_BOTTOM + 4 = 166`; the photos keep 22 clear of each side (they hang a little crooked) and 12 from each other
- `card_h_from_rows = int((usable_h - CARD_GAP*(rows-1)) / rows)`
- `card_w = int(card_h_from_rows * 236/334)` — height-first portrait ratio
- If `card_w > card_w_from_cols`: width-constrained, recalculate `card_h = int(card_w * 334/236)`
- Grid centered horizontally and vertically in usable area
- Card Node2D positioned at center-x of each cell: `start_x = (screen_w - total_grid_w)/2 + card_w/2`

#### FEEDBACK Phase
1. **The player's own pick answers** (`_show_pick`, 2026-12-26, the author): the photo tapped always grows a little (`PICKED_SCALE` 1.10,
   about its middle, kept on the screen and under the words), with a GREEN light round it when it is the right person and a RED one when it
   is not. **The right person is never pointed out after a miss**: the same face is looked for again in the next round. Out of time,
   nothing is lit. The crowd stays up and nobody is dimmed (it "defeats the purpose"). The answer in words stands at the top for
   `FEEDBACK_DURATION_MS` (1500 ms).
2. Then the next round, the next person, or the end of the level.

---

## Scoring

### Correct find:
- Speed bonus: `max(1, 10 - int(elapsed_ms / 200))` → 1 to 10 points
- +15s time
- Response time recorded in `times_to_answer` array (last 20 kept, for future speed report)
- Sound: `res://art/sounds/FreeSFX/GameSFX/PickUp/Retro PickUp Coin 07.ogg`

### Wrong tap or timeout:
- -1 score
- -5s time
- +1 mistake counter
- Sound: `res://art/sounds/swoosh.mp3`

---

## Difficulty Scaling

| Level | Crowd | People | Rounds each | Study time | Time to find |
|---|------|---|---|------------|---|
| 1 | 2×2 (4 faces) | 4 | 3 | 5 s | 15 s |
| 2 | 3×2 (6 faces) | 4 | 3 | 4 s | 14 s |
| 3 | 3×3 (9 faces) | 3 | 4 | 3 s | 13 s |
| 4 | 4×3 (12 faces) | 3 | 4 | 3 s | 12 s |
| 5 | 4×4 (16 faces) | 4 | 4 | 2 s | 11 s |
| 6 | 5×4 (20 faces) | 4 | 4 | 2 s | 10 s |

`WerisG.study_time_sec` is updated by `increase_difficulty()` in level.gd.

---

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`study_ms` x0.94 a step (to 1200), `find_ms` x0.95 a step (to 6000). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
there says "This is the top level: the next one is a step harder."

## Score Saving Behavior

- When the player presses 'm' to go to the main menu: `_on_level_show_main_menu` calls `_save_ongoing_score()` then `game.convert_ongoing_score_to_permanent()` — score is saved immediately (no continuation from main menu)
- Periodic auto-save every 60s via `game.save_ongoing_score()` during gameplay
- Both `save_ongoing_score` and `save_score` are gated on `game.score_was_changed` (set in `GenericGameUtil.add_score_and_time` when `score != initial_score`). Scores at the unchanged initial value are never written to disk.

The scores button in the bottom bar shows a small orange dot badge whenever a new score is saved (any game). The badge disappears when the player opens the scores table. This is handled by `scripts/bottom_option_buttons.gd` via `MainGlobals.sig_new_best_score` / `sig_scores_viewed` signals, and persists across sessions via a flag file `user://new_best_v1_weris.gry`.

---

## Key Signals

| Signal | Direction | Purpose |
|--------|-----------|---------|-
| `Level.started_playing` | level → main | restart HUD timer |
| `Level.sig_level_is_done(bool)` | level → main | level complete → new game |
| `game.sig_game_is_done` | GenericGameUtil → main | game over |
| `game.sig_level_is_done` | GenericGameUtil → main | save ongoing score |

---

## Response Time Tracking

`level.gd` keeps the times of the level's right finds in `times_to_answer` (the whole distribution goes on the record) and, round by
round, `round_times` / `round_right` / `round_asked`. The level's card says "Time by round: 2.4, 1.9, 1.5 s".

Score row format: `[didwin, wasaborted, difficulty, mean_time_ms, pct_correct]`

`POS_SCORE_PCT_CORRECT = 8` — `pct_correct = int(100 * game.corrects / (game.corrects + game.mistakes))` across the full session. Enables the % Correct metric in the Chart tab.

---

## Passing a level

Finishing a level's rounds is not the same as passing it. `Level.level_is_done()` measures the accuracy of
the level just played — `game.session_pct_correct()` over that level's own `corrects`/`mistakes` —
against a bar that rises with the level:

```
need = mini(60 + 5 * (level - 1), 80)
```

Below it the SAME level comes round again; at or above it, the next one. The gate's result is
`game.need_to_increase_level`, which `new_game()` feeds to `increase_difficulty(game.need_to_increase_level)`.

Before this, `need_to_increase_level` was set to `true` unconditionally — finishing the rounds WAS
passing, so a player could get every single answer wrong and still be moved up, which made the
accuracy on the summary card decorative.

The bar is stated to the player as "at least NN%", so the test is `>=`. The last level
(`max_difficulty`) is judged too, and shows the same card (2026-12-05: it was exempt and went straight on with no
card, so every finished top-level run counted as a pass and the endless steps climbed whatever the accuracy -- found by
`devtools/probe_bot_play.gd`, which passed it doing nothing). Passed there, the card says "Level passed. This is the top
level: the next one is a step harder."; failed, "You need at least NN% accuracy to pass this level."

## "complete!" only when it was

This game can now END a level without PASSING it, so `show_level_done_popup` is called with the
gate result as its `passed` argument. The card reads "Level N complete!" with a check badge on the
success color, or **"Level N not passed"** with no badge on the warning color — a tick over "you
need at least NN% accuracy" is the card congratulating the player for failing.

The card also says what happens next in words, because a percentage on its own does not tell the
player the one thing they want to know:

- passed → `Level passed — on to level N.`
- failed → `You need at least NN% accuracy to pass to the next level.`

`MainGlobals.global_level_is_done()` is given the same result, so the level-done fanfare no longer
plays over a level that was not passed.

## A replay starts clean

Failing the gate brings the same level round again, and that has to be a fresh attempt.
`new_game()` clears `game.corrects`, `game.mistakes` and `times_to_answer` on **every** level start, not
just `if from_scratch`.

The counters matter twice over. The visible half is the HUD still showing the failed attempt's
tally. The half that decides the game is that the GATE reads them — a replay which inherited the
misses that failed the level could not pass it even played perfectly. The timing list is the same argument applied to the card's "Average find time" row, and to the mean time `main.gd` writes into the score row.

`score` deliberately does NOT reset here — it accumulates across a session, and only
`game.reset(true)` clears it.

The HUD repaint is already covered: `main.gd`'s `new_game()` calls `hud.update_all()` immediately
after `$Level.new_game()`. (polkadots is the game where that was missing, which is why the shared
note about repainting next to the clearing exists.)

## A failed level earns nothing

`_score_at_level_start` is stamped at the top of `new_game()` — after the rollback, so consecutive
failures all measure from the same point — and a level that misses the gate goes back to it.
Otherwise the gate is a scoring exploit: the score is cumulative across a session, so every failed
attempt banked its points and the retry cost nothing — fail forever, earn forever.

**When** it happens is split on purpose:

- The score ROW is written the moment the level ends (`main.gd` saves on `game.sig_level_is_done`),
  so the kept value is swapped in just for that emit and swapped straight back. Without it, failing
  the same level repeatedly would farm the score list. This is why the gate is computed at the TOP
  of `Level.level_is_done()`, before anything is emitted.
- The VISIBLE score keeps showing what the player played with while the summary card is up:
  watching the number drop out from under a summary you are still reading is alarming. The visible
  rollback lands in `new_game()`, behind `_rollback_score_on_next_level`, when Continue is pressed.

Only the failed level's points go back; everything earned in levels already passed is untouched.

## Recreating From Scratch

1. Create folder structure above
2. Write `globals.gd` — `GenericGameUtil.new("Weris", "weris", 0, 5, 0)` plus config vars and people loading
3. Write `card.gd` — `extends Node2D`; constants `UNSCALED_W=236, UNSCALED_H=334`; `setup(idx, show_name)`, `set_width(w)` sets uniform scale, `scaled_h()`; `_unhandled_input` with Rect2 hit test emits `card_pressed(person_idx)`
4. Write `level.gd` — three-phase STUDY/FIND/FEEDBACK state machine; `increase_difficulty()` sets `WerisG.study_time_sec` per level; card sizing uses CARD_W_UNSCALED=236/CARD_H_UNSCALED=334; countdown replaces study button
5. Write `main.gd` — identical pattern to other games, replace FriendsG with WerisG
6. Write `scenes/card.tscn` — Node2D root (card.gd); Container(Control, anchors_preset=5, mouse_filter=STOP); GlobalMarginContainer(236×334, anchors_preset=5, offset_left=-118, offset_right=118, offset_bottom=334); NinePatchRect (zig1.png, yellow tint, size_flags h=3,v=3, patch_margin=4, TILE_FIT) + InnerMargin (size_flags h=4,v=4, margin=6) as siblings; VBoxContainer → TextureRect (FILL+EXPAND, stretch_mode=2) + NameLabel (yellow StyleBoxFlat, bold, hidden)
7. Write `scenes/level.tscn` — CanvasLayer, grass background, InstructionsLabel/FindLabel at y=108-152, FeedbackLabel centered, CountdownLabel (font_size=60, offset_right=680, offset_bottom=70); no StudyButton
8. Write `scenes/main.tscn` — standard game main with GameTick
9. Add `WerisG="*res://weris/scripts/globals.gd"` to `project.godot` `[autoload]`
10. Add `["weris", "Weris", "...description...\"]` to `scripts/config.gd` games array

## The look

`_apply_look()`, called from `_ready()`. The photos are PINNED TO THE POSTER'S GALLERY WALL:

- **The wall** (2026-12-28, `art/wall_m.webp`, `wall_d.webp`, by `devtools/make_behind.py weris`): green damask over a walnut rail and paneling, one finished picture for a phone and one for a computer. Dim and low
  in contrast on purpose: the faces are the game, and a busy wall would make finding one harder in a way the game does not mean to measure. (Before: a drawn corkboard, a green backdrop, a grass tile.)
- **The cards are printed photos** (the shared card's `set_photo(true)`: an old print -- aged card
  stock, a deckled, nicked edge, a scorched stretch -- with a soft shadow, in place of the yellow zigzag), each with a **pushpin** at its top (`_add_pin`: a
  collar, a waist and a round head standing up from the print, lit from the upper left, with its shadow; the color is fixed by the card's
  place in the tree). A photo is PUT UP, not switched on: it comes its last 12 units as it appears (`_arrive`), the grid's one after another.
  The grid's photos are tilted a couple of degrees each (`randf_range(-2.5, 2.5)`); the one to study
  stands straight.
- The captions (instruction, "Where is ...?", the countdown) are a warm cream with a shadow, to read
  on the wall. The feedback is a **speech bubble** (`_feedback_bubble`): green with light text when
  found, red when wrong or out of time. It was dark green or red text on a translucent dark box.

Nothing about the layout, the flow or the logic changed: only what it is made of.

## What this game measures

Session records are the v6 named-dictionary format (see `scripts/generic_game_util.gd`
and `scripts/session_stats.gd`). Metrics reset centrally in `reset(from_scratch)`.

Response times are handed to the shared session record as a whole distribution, not just a mean: `game.record_times()` in `main.gd::get_game_score()` stores spread, median, within-session slope and lapse count beside the mean. The spread is the point — it moves before the mean does.

**Round by round** (2026-12-26). The record keeps `round_times_ms` (the mean time of the right finds in every person's round 1, round 2, ...),
`round_solved`, `round_right`, `round_asked`, and `faster_pct` (the last round against the first). The stats screen shows them as:
- the **Rounds** chart, the game's own (`GameInstrument.ROUND_GAMES`, as in Mosaic): time to find against the round, a line per level;
- a tile on Details, "How much faster by the last round";
- a sentence on Details: "At Level 3 you find a person in 2.4 s the first time you look for them, and in 1.2 s in round 4", with how
  often the right person is picked in each where that changes.

Each find logs the crowd's size, the time, the person and the round to the per-trial log. What each extra face costs (the slope of time
against crowd) is said in words on Details; it is worked out from FIRST rounds only, a later one being quick because the person is
remembered. It was the game's chart until the rounds came.

`rounds_per_person` is part of the task's signature: plays from before the rounds stay in the scores, but "your usual" and "then against
now" are worked out from the new plays as soon as there is one (`StatsBaseline.same_rules`).

## The chooser tile

`art/game_screen_200.png` (200 x 200) is **drawn** (`devtools/make_thumbs.py`, `weris()`), not grabbed. The old tile was a screen grab of a 4 x 3 grid of faces under a "Where is ...?" title.

It is now **a crowd**: the game's own people (`art/people/*.jpg`), cut out of their photos -- their
plain studio backgrounds flood-filled away from the top and upper sides (`_person()`) -- and stood in
seven loose rows, back to front, each row hiding the cut-off chests of the row behind and the back
rows running past the top edge, everyone in full colour on a warm background. The one you studied is
in there somewhere. Singling one person out with a glow, and a scattered unordered crowd, were both
tried and turned down (the first read as scary, the second as a mess).

## Sounds

Made for this game by `devtools/make_answer_sounds.py` (synthesized, seeded; one timbre per family of
games): a bell chime for right, a soft low bell note for wrong. They replaced an arcade coin and a swoosh shared by nearly every game in the app.

Two AMBIENTS (`devtools/make_ambient_sounds.py`), one per phase (`level.gd` `_ambient`): while the face
is studied, a few slow electric-piano notes over a soft pad (`weris_card_ambient.ogg`, -7 dB); while the
crowd is searched, a room of people talking, glasses clinking, a laugh (`weris_crowd_ambient.ogg`,
-9 dB). The other one is PAUSED, not stopped, so each resumes where it was; both stop at the main menu.
The game had no ambient before.

## The main menu's poster

`scripts/menu_world.gd` (`main.gd` `menu_backdrop()`), one of the RAY-MARCHED posters on `scripts/scene_poster.gd` (`main/docs/pictures.md`; 2026-12-28, the same idea drawn flat before): A GALLERY WALL SEARCHED WITH A
MAGNIFYING GLASS (`devtools/scenes/weris.glsl`). The game's people hang salon-style in carved gilt, walnut and black frames, some oval, on green damask. The BIG one in the middle, under a brass picture lamp, is who is
looked for, the name on its plate. The glass goes from face to face, looks at two others on its way, and stops at the right one: its rim, that frame and the big one light up green (`FOUND`), then the big portrait gives way to
the next (`CYCLE` 7.4 s).
- **Where a portrait hangs is written twice**: `WALL` here and `hung()` in the scene. Change both.
- **The photos are laid over the frames' white insides by MULTIPLYING** (`menu_photos.gdshader`), so the light and the frames' shadows lie on them; loaded on threads, each comes up on its paper as it arrives.
- **In the glass the wall and its photos are drawn again**, `ZOOM` 1.75 times, clipped to the circle; the glass itself is `menu_lens.gdshader`, its rim and handle a picture of their own (`make_scene.py weris parts`).
- The portraits end above the controls: the level bar, PLAY and the buttons stand on quiet dark paneling (the author, 2026-12-24: the bar and what is below it were hard to see). `SEARCH` holds only faces every screen shows, and none of the lowest row: the glass's handle would hang over the controls.
- Made up, never the board.

**Never the same person twice running (2026-11-19):** the study card's person is compared by NAME with the last one
(`WerisG.shown_lately`, kept across games) -- a new game reshuffles which person an index is, so the old index check let
the last face of one game come back as the first of the next. On the poster everyone hangs once,
and the search goes round `SEARCH`.

## Audio (2026-11-19)

new action sounds (`devtools/make_game_sounds.py`): `deal` as the study card appears, `spread` as the crowd's cards are laid out.

**A play lost to the clock (2026-12-24)** is saved the moment it ends, once, as not passed. It was not saved until the player went back to
the menu, and then as a level they had left. A level where nothing was right is kept as THAT level; it was filed under the one below.
