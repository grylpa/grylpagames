# Friends — Game Design & Implementation Document

## Overview

A recognition-memory game. The player is shown a small group of **friends** — face cards, each
with a first name under it — and told to memorize them. The group then disappears and strangers
start arriving one at a time. For each arrival the player answers one question: *is this one of my
friends?* — **Say Hi** if yes, **Ignore** if no.

The pressure is the arrival itself. A newly shown person starts tiny and grows to full size over
`dtime_to_ignore_when_no_answer_ms` (4 s); when it reaches full size, an unanswered person counts as
"Ignore" automatically. Answering early is worth more points than answering late.

Faces and card backs come from the shared `res://art/people/` and `res://art/cards/` sets, the same
pool dino and couples draw on.

## File Structure

```
friends/
├── art/
│   ├── game_screen_200.png     chooser thumbnail
│   ├── grass.png               (unused: the background is dusk.gdshader)
│   └── zig1.png
├── docs/design.md              this file
├── scenes/
│   ├── main.tscn               Main (Node) — Level, HUD, GameTick, Help
│   └── level.tscn              Level (CanvasLayer) — board, buttons, captions
└── scripts/
    ├── dusk.gdshader           the evening backdrop
    ├── globals.gd              autoloaded as FriendsG
    ├── level_config.gd         FriendsLevelConfig — LEVELS
    ├── level.gd                the game
    └── main.gd                 orchestrator: menu, HUD, scores, save
```

The cards themselves are the SHARED card: `res://shared/scripts/card.gd`, preloaded as
`CARD_SCRIPT`. It is pixel-sized (`set_width()`, `scale` 1.0 = full size), which is why the growth
animation sets `new_person_card.scale` directly.

## Scene Structure

`level.tscn` (CanvasLayer):

| Node | Role |
|------|------|
| `TextureRect` | holds the dusk backdrop (`dusk.gdshader` on a child `ColorRect`) |
| `ReadyButton` | "I have memorized them" — ends the study phase early |
| `HBoxContainer` | the two answer buttons: `SayHiButton`, `IgnoreButton` |
| `Instructions` | the line above the board; changes with the mode |
| `CorrectText` / `WrongText` | the reaction caption ("Ann also says Hi" / "Ann looks puzzled") |

The friend cards and the arriving person's card are created in code and added to the Level, not
placed in the scene.

## Globals (`FriendsG`)

`GenericGameUtil.new("Friends", "friends", 0, 5, 0)` — a 5-minute session clock.

- `_people_file_names` — the 49 faces used, by filename in `res://art/people/`.
  `load_people()` loads each texture once and derives the display name from the filename
  (underscores → spaces, capitalized). `first_name()` / `last_name()` split it.
- `_people_idx` is a shuffled index. `get_person_image(idx)` / `get_person_name(idx)` go through it,
  so a card id is stable within a game but maps to a different face after `shuffle_people()`.
- `board_to_px()` / `px_to_board()` place cards on a `p_scale`-sized grid measured from `board_top`,
  which `_ready()` sets to just under the Instructions label.
- Settings array: `[starting_level]`.

## Gameplay Flow

Two modes, `modes.DISPLAY_ALL_FRIENDS` and `modes.DISPLAY_SOMEONE`.

1. **Study.** `create_board()` lays the friends out in up to two rows (`num_friends` is per row),
   each card showing its face and first name, with the Ready button under them. The phase ends when
   the player presses Ready or after `dtime_to_show_all_friends_ms` (60 s).
2. **Recognition.** The friend cards hide, the answer buttons appear, and `display_new_person()`
   shows one person — sometimes a friend, sometimes a stranger — at `scale` 0, growing to 1.
   `get_rand_person_id()` draws from `max_id_used * 2` ids, so roughly half the arrivals are friends.
3. The player presses **Say Hi** or **Ignore**, presses the right or left arrow key, or swipes
   right or left; not answering counts as Ignore once the card is full size. The caption names the
   person and says what they did, then the next person arrives after 2 s.
4. After `num_corrects_for_next_level` correct answers the level ends (`level_is_done(true)`).

Card sizing is measured, not assumed: `create_board()` instantiates one throwaway card, sets its
width, waits a frame and reads `scaled_size()` — once with a label and once without — so the row
geometry and the double-size arrival card both follow whatever the shared card actually renders at.

## Difficulty Scaling

`increase_difficulty()` matches on `level` (1..`max_difficulty` = 6):

| level | friends (per row) | corrects to advance |
|-------|-------------------|---------------------|
| 1 | 2 | 5 |
| 2 | 3 | 10 |
| 3 | 4 | 5 |
| 4 | 3 + 2 | 20 |
| 5 | 3 + 3 | 20 |
| 6 | 4 + 3 | 20 |

**Known gap:** `FriendsLevelConfig.LEVELS` states the same `rounds` numbers and is read only for the
menu's level slider range — the values that actually drive the game are the hardcoded `match` above.
The two can drift. Moving the per-level attributes into `level_config.gd` is the same cleanup
deliverem and delemfp need.

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`study_ms` x0.94 a step (to 18000), `answer_ms` x0.95 a step (to 3000). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
there says "This is the top level: the next one is a step harder."

## Scoring

`initial_score = 100`, `game_over_on_zero_score = true` — the score can be played down to zero, and
that ends the session.

| event | score | time |
|-------|-------|------|
| correct | `max(1, 10 - ms_since_shown / 200)` | +15 s |
| wrong | −1 | −5 s |

So a correct answer within 200 ms is worth the full 10 and the value decays to 1 by 1.8 s. Answer
times feed `times_to_answer` (a rolling window of the last 10), whose mean goes on the level card and
into the score row.

## Score Row Format

`get_game_score()` → `[didwin, wasaborted, last_level, mean_time_to_answer_ms]`, with
`POS_SCORE_DIFFICULTY = 6` and `POS_SCORE_MEAN_TIME_MS = 7` naming the columns the stats screen
plots. `last_level` is walked back by one when the level ended with no corrects in it, so an
abandoned level is not recorded as reached.

## Key Signals

| Signal | Direction | Purpose |
|--------|-----------|---------|
| `Level.started_playing` | level → main | `game.playing = true`, start the session clock |
| `Level.sig_level_is_done(didwin)` | level → main | Continue was pressed → `new_game(false)` |
| `game.sig_level_is_done(didwin)` | level → main | the level ended → save the score row |
| `MainGlobals.sig_level_done_popup_closed` | popup → level | Continue on the summary card |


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
misses that failed the level could not pass it even played perfectly. `times_to_answer` was never cleared at all — a rolling window of the last 10 answers that spanned levels — so the card's "Average time" row and the saved score row described a mixture of the level just played and the one before it.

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


## Answering: right is Hi, left is Ignore

Three ways in, all saying the same thing: the two buttons, the left/right arrow keys, and a
horizontal swipe over 60px (`_input`, the same shape sortingrobots uses).

**Say Hi is on the RIGHT.** It used to be the left-hand button, which is a trap the moment a right
swipe means the same thing — `_apply_look()` moves it with `move_child` and labels the pair
`← Ignore` and `Say Hi →` so the buttons, the arrows and the gestures all agree. Keeping those
three in sync is a standing rule in this project.

`_input` returns early on `answered_current_person`, not just on the row's visibility: the row is
hidden inside `answered()`, but two events can arrive in the same frame before that happens.

## The round that stopped dead

`display_new_person()` is reached from a 2-second `do_after` after every answer. It used to open
with:

```gdscript
if !_can_play() or mode != modes.DISPLAY_SOMEONE:
    return
```

and nothing ever called it again. `_can_play()` is false while ANY screen is up (help, the level
card, the pause), while the app is out of focus, and before `game.playing` is set — so any of those
landing inside that two-second window killed the round: the last person's reaction ("Ann says Hi")
stayed on screen with no way forward but a new game.

It now waits instead of giving up — `MainGlobals.do_after(0.5, display_new_person)` — and only
returns for good when the mode has changed or the level is over.

## The look

`_apply_look()`, called from `_ready()`. Everything was redone on the user's request ("better visuals,
background, buttons, messages, everything"):

- **The evening** (`scripts/dusk.gdshader`, on a `ColorRect` inside the Level's `TextureRect`): dusk,
  deep indigo at the top warming to plum and a low amber glow, with three layers of soft out-of-focus
  lights drifting slowly, thickest toward the bottom like a lit street, and a vignette. Kept dark so
  the photos are the brightest things on screen; it matches the evening-stroll ambient. It replaced
  the shared green backdrop (`ScreenBackdrop`), which had replaced a tiled `grass.png`.
- **The cards are printed photos** (the shared card's `set_photo(true)`): OLD prints -- aged card
  stock with a deckled, nicked edge and a scorched stretch along one side, each card its own -- with a
  soft shadow and the name in dark ink on the frame's bottom margin, in place of the zigzag border and
  yellow name bar. The friends shown at the start are each tilted a few degrees (`randf_range(-3.5,
  3.5)`), laid on the table by hand; the arriving stranger stands straight. The edge is ONE SHAPE that
  scales with the card (`shared/scripts/card.gd` `_paper_outline`: a fixed number of points per side,
  its waver measured as a fraction of the side and of the margin), so a card growing or shrinking does
  not jitter at its cuts and burns; the scorch's outer boundary is the cut edge itself, so no thin
  bright line of stock shows under it.
- **Raised buttons** (`_style_button`, the game's own): a darker lip along the bottom, a soft
  shadow, a gloss across the top half; pressed, they sink. Say Hi a warm green, Ignore a muted plum,
  Ready a warm gold with dark text.
- **The friend's reply is a speech bubble** (`CorrectText` green, `WrongText` plum): rounded, with a
  shadow, inset 70 px from each side -- it was a full-width bar in bright green or red with a yellow
  border.
- The instruction caption is a warm cream with a soft shadow.

## What this game measures

Session records are the v6 named-dictionary format (see `scripts/generic_game_util.gd`
and `scripts/session_stats.gd`). Metrics reset centrally in `reset(from_scratch)`.

Response times are handed to the shared session record as a whole distribution, not just a mean: `game.record_times()` in `main.gd::get_game_score()` stores spread, median, within-session slope and lapse count beside the mean. The spread is the point — it moves before the mean does.

Accuracy is stored as four counts, not a percentage: `game.record_answer(said_yes, was_yes)` at the decision point. A percentage cannot separate how well the player tells the cases apart from how willing they are to say yes, and someone compensating for a slip by guessing more holds the percentage steady while both hits and false alarms rise. Unanswered trials go to `record_no_answer()` and never into the four counts — no decision was made, so calling it a "no" would invent one.

Say Hi is the yes. The auto-Ignore that fires when a card reaches full size sets `_auto_ignoring` first, so an unanswered arrival is recorded as a non-answer rather than as a deliberate Ignore — it would otherwise inflate the miss count with decisions the player never made.


## The chooser tile

`art/game_screen_200.png` (200 x 200) is **drawn** (`devtools/make_thumbs.py`, `friends()`), not
grabbed. The old tile was a screen grab of the "these are your friends" card, with names under the faces.

It is now **an evening stroll**, which is what the game simulates -- people met one at a time, not
picked out of a crowd: a two-lane road running into a low sun, trees and a street lamp. Near, on the
left side of the road, a friend waving; far off in the right lane, smaller, someone coming toward us,
waving back with the right hand (on our left, since they face us). Both are **silhouettes** with the
sun's rim of light on the side toward it, and each casts its own long shadow across the road toward
us, away from the sun behind them (`_cast_shadow()`: the mask mapped onto the ground).

Drawn faces and bodies were tried first and all read wrong (a blob, a stiff figure, a robot). The
silhouette (`_person_silhouette()`) is built in real adult proportions, about seven and a half heads,
from tapered limbs, then blurred and re-thresholded so every join flows like a body. That blur scales
with the figure: a fixed one thinned the small far figure's wrist until its hand came loose, and
filled the gap between its legs. The waving hand is drawn after the smoothing, sharp -- the blur
melted fingers into a fist -- and built as a hand is: a palm on the end of the forearm, taller than
wide; four fingers each rising from its own place along the palm's top edge, the middle one longest;
the thumb out of the palm's inner side from partway up.

## Sounds

Made for this game by `devtools/make_answer_sounds.py` (synthesized, seeded; it makes the same set
for Witness, Pinpoint, Lineup, Glimpse, Friends and Moving Cards, each in its own key and with its own
"shown" sound). Names in code kept: `dispatch` = the target appearing (a soft step and a small chime), `delivery` = a right
answer (a rising two-note chime), `swoosh` = a wrong one (a soft low note), and `ambient_audios` holds
one STEADY loop (`friends_ambient.ogg`: an EVENING STROLL -- a far town murmur, cars passing now and then, a mellow horn far off, blackbirds answering across the street, a breeze in the leaves; made by `devtools/make_ambient_sounds.py`. It was a pad on hiss, which the user found bad). They replaced a heavy bell, an
arcade coin, a swoosh and three stock ocean-wave loops picked at random.

## The main menu's poster

`scripts/menu_world.gd` (`main.gd` `menu_backdrop()`), REAL 3-D on the shared `scripts/menu_poster3d.gd`: AN EVENING
STROLL DOWN A STREET OF TOWNHOUSES, the game's people at their lit windows (2026-11-18, round 3; before it the people's
photos hung on a string in a room -- the user: "the concept is stark. you hang people pictures to remember them", it read
as a memorial wall; and before that an evening park of photo cards and 3-D walkers, "both cards and funny people?").

THE STREET (baked, one picture per platform, `menu_houses.webp`, `menu_houses_d.webp`): a row of narrow townhouses at
dusk -- red brick (`_brick`), cream stucco with a rusticated ground floor and sage-green stucco (`_stucco`), an ochre one
and another of brick at the ends for a desktop's wider picture -- every face a texture with a normal map, laid as quads
at a fixed scale (`_face`); stone string courses, a frieze, a row of dentils and a jutting crown cornice, parapets,
chimney stacks with clay pots; each window (`_window`) a painted sash in a stone surround standing proud (`FRAME_Z`) with a
molded hood, a keystone and a bracketed sill -- drawn curtains glowing (`lit`), an unlit room holding the dusk (`dark`),
or a box of red geraniums (`box`). The cream house's front door (`_door`): deep-blue panels, a brass knocker and knob, a
glowing fanlight with its spokes, a pilastered doorcase and arch, up three stone steps between iron railings with spear
heads, a clipped bay tree in a planter either side. A cast-iron street lamp at the left, its LANTERN (`_lantern`, 2026-11-19; it was a glowing four-sided block) a
Victorian one: a cast collar and a ladder bar with ball ends, four frosted panes (`_pane_tex`: warm white round the
mantle, amber to the corners) in an iron frame, a crown with lit vents, a hood and a finial, and a soft 2-D halo round it
in `_paint_top` (kept clear
of every window with a person in it: those are live and would be drawn over it), flagstones (`_flags`), a granite curb,
a bicycle with a wicker basket leaning on the right-hand railing, downpipes between the houses; the evening sky with its
first stars and a crescent moon. Light: the last of the daylight (a cool, low directional light with shadows), the
street lamp (shadows), warm spill from each lit window and the fanlight.

THE PEOPLE (live 2-D): five windows (`FACES`) hold the game's people -- ONLY WOMEN (`WOMEN`, named by hand: the photos
carry no gender; with men's faces staring out of the dark houses the user found it "a bit scary"), each CUT OUT of her
studio backdrop, hair and all (`devtools/make_friends_cutouts.py` -> `art/menu_women/*.webp`, lossy with alpha: the
backdrop fitted as a smooth surface from the photo's edges, flooded in from them while the color changes gently, a soft
matte at the hair; a fixed feathered ellipse round the head had cut into everyone's hair -- "why do all those women look
like you shaved their heads?"; five photos whose backdrop matched their hair or clothes were left out). `_person` steps
through the list by a stride sharing no factor with its length (7 through 21 showed three women, one in three windows), each in a lit ROOM (`_draw_rooms`: a warm wall shaded
from a hanging lamp's glow, a framed picture on the far wall) -- the photo standing up to the sill (`_draw_people`,
`PERSON_W`, `PERSON_U`), warmed and shaded like the room, so the person stands in the room (filling the glass, the photos
read as portraits hung in windows);
over them (`_draw_fronts`) the head's shadow on the glass, a pair of CURTAINS on a brass rod (`_draw_curtains`: a run of
folds shaded strip by strip), a faint sheen and the
street lamp's glint. Everything in a window is clipped to the part of its glass seen past the surround's soffit and sill
(`_visible_poly`: the glass's outline intersected with the opening's front edge; `_uv_of` maps back onto the glass).
ONE WINDOW AT A TIME (2026-11-19, the user: "spread them out more, and only reveal one at a time"; five at once filled
the middle row): the six `FACES` windows, spread over both floors of all three houses and listed in TURN ORDER so each turn
jumps across the street, take turns of `TURN_S` 1.22 s -- curtains opening (`OPEN_S` 0.6) on the next woman, held only `HOLD_S` 0.12 s
(the user: the pause while open "to almost zero"), closing (`CLOSE_S` 0.5) -- and the next window starts opening `LEAD_S` before they quite meet (the two eases' slow ends
had made a still moment between turns: "much less pauses after the curtain close"); a shut window has nobody behind it,
the next photo loads during the turn before, and a window whose photo is late keeps its curtains shut (the photos load on
threads). EVERY CURTAIN IS OPAQUE cloth -- teal, mustard, velvet, rose, moss, navy: two were lace, and closing they still
showed the woman, who then vanished at once. Made up, never
the board.

## Audio (2026-11-19)

new action sounds (`devtools/make_game_sounds.py`): `steps` as a stranger walks up, `deal` as the friends' cards are laid out.

## Menu poster frame rate (2026-11-19)

To hold 60 fps on a mid-range phone (see CLAUDE.md, "Menu frame rate"): the rooms are drawn once (`_layer` is a DrawnOnce); the fronts of the SHUT windows are drawn once (`_shut_fronts`, a child of `_front`, redrawn only when a window opens or shuts); `_draw_fronts(d, live)` draws the shut or the open ones.

## Speed (2026-12-06)

The evening backdrop (`dusk.gdshader`) was 14.6 ms of GPU time a frame on a laptop's Intel graphics: every pixel worked out 27 light cells in full. A cell is now left as soon as the pixel is outside its light, and the disc is written `1 - smoothstep(0.8r, r, d)` (the same curve; reversed edges are undefined in GLSL). The same picture; slow frames 28% -> 2%.
