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
    ├── main.gd                 orchestrator: menu, HUD, scores, save
    ├── menu_world.gd           the menu's poster: a walk in the park at sunset
    ├── walker.gd               how a person walks, side-on (the poster's people): the pose, and their shadow
    ├── walkers_view.gd         the people in real 3-D, one picture over the poster
    └── walker_body.gd          one person's sculpted body laid along that pose (+ walker_cloth.gdshader)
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
   **Who walks up** (`get_rand_person_id`, 2026-12-11; the author: on level 1 there were the two friends and only one
   stranger): a friend half the time (`FriendsLevelConfig.FRIEND_PCT`, every level); otherwise a stranger -- a FRESH
   face from the rest of the shuffled deck (~45 of the 50 photos), never shown twice, except a level's `lure_pct`
   share of strangers who are ones ALREADY SEEN this level, coming back as a trap ("I have seen this face" is not
   "this is my friend": 0 on level 1, an intro; 25% on levels 2-4, 30% on 5, 35% on 6 (2026-12-12, the author: from level 2 strangers should come back too), +3% a step above the top to 50%). Never the same
   person twice running. It used to draw evenly from the deck's first 2N-1 people: the N friends and the same N-1
   strangers met over and over (level 1: 67% friends, one stranger, learned within a few arrivals).
3. The player presses **Say Hi** or **Ignore**, presses the right or left arrow key, or swipes
   right or left; not answering counts as Ignore once the card is full size. The caption names the
   person and says what they did, then the next person arrives after 2 s.
4. After `num_corrects_for_next_level` correct answers the level ends (`level_is_done(true)`).

Card sizing is measured, not assumed: `create_board()` instantiates one throwaway card, sets its
width, waits a frame and reads `scaled_size()` — once with a label and once without — so the row
geometry and the double-size arrival card both follow whatever the shared card actually renders at.

## Difficulty Scaling

`increase_difficulty()` reads `FriendsLevelConfig.LEVELS` (through `endless_cfg`) -- the one table:

| level | friends (per row) | corrects to advance | study | answer time | returning strangers |
|-------|-------------------|---------------------|-------|-------------|---------------------|
| 1 | 2 | 10 | 60 s | 10 s | none |
| 2 | 3 | 10 | 30 s | 9 s | 25% of strangers |
| 3 | 4 | 10 | 30 s | 8 s | 25% |
| 4 | 3 + 2 | 20 | 30 s | 7.5 s | 25% |
| 5 | 3 + 3 | 20 | 30 s | 6.5 s | 30% |
| 6 | 4 + 3 | 20 | 30 s | 5 s | 35% |

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`study_ms` x0.94 a step (to 18000), `answer_ms` x0.95 a step (to 3000), `lure_pct` +0.03 a step (to 0.50). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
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

`_apply_look()`, called from `_ready()`. Everything was redone on the author's request ("better visuals,
background, buttons, messages, everything"):

- **The evening** (`scripts/dusk.gdshader`, on a `ColorRect` rendered at 0.45 of the screen's size and shown enlarged in the Level's `TextureRect` -- there is nothing sharp in it, and at full size it was 7 of a laptop's 8 ms a frame, 2026-12-24): dusk,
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
one STEADY loop (`friends_ambient.ogg`: an EVENING STROLL -- a far town murmur, cars passing now and then, a mellow horn far off, blackbirds answering across the street, a breeze in the leaves; made by `devtools/make_ambient_sounds.py`. It was a pad on hiss, which the author found bad). They replaced a heavy bell, an
arcade coin, a swoosh and three stock ocean-wave loops picked at random.

## The main menu's poster

`scripts/menu_world.gd` (`main.gd` `menu_backdrop()`), a 2-D poster on `scripts/menu_poster.gd`: A WALK IN THE PARK AT
SUNSET -- the game's own story (2026-12-11, the author: "a park, a path, a person walking and people coming at him. he
waves at some and they wave back, he ignores some. a warm scene, at sunset. but be extra good with drawing people. you've
been lazy with this in the past and it never works"). Before it: a townhouse street with women at the lit windows
("weird and creepy, below the other posters; the building with windows is OK"), photos on a string ("a memorial wall"),
and a park of photo cards and 3-D walkers ("both cards and funny people?").

THE SCENE, seen from the side: the low SUN on the far shore of a lake behind a town in haze (rooftops, two spires, a
dome), soft streaks of cloud lit rose and gold from below, birds crossing; the lake mirroring the sky and the town, the
sun's track glittering on it (live glints, `sprinkle`), reeds in clumps on the near bank; a lawn, four big trees against
the sun, lamp posts just lit, a bench; the gravel PATH, its glare a soft pool in front of the sun; grass and flowers
along its front edge. The trees (`_tree`): a trunk, limbs into the crown, the crown as a few big LOBES with leafy
scalloped edges (`_lobe`), one dark mass with the sun's gold rim round its OUTLINE only (every lobe's rim drawn first,
then every lobe over it), darker clumps under each lobe, warm light through the top ones, single lit leaves on the sun's
side. EVERY SHADOW FOLLOWS EVERY LIGHT (2026-12-13, the author: the trees cast none on the path -- a wedge drawn before the path covered it -- and the bench's and trees' shadows must follow all the lights): the trees, the bench and the lamp posts each cast one from the SUN (toward us and away from it, the people's projection) and one from EVERY LAMP but their own (away from the lantern, `LAMP_H` 7.15 _hs up: what stands above 0.85 of it casts nothing; fading with the ground distance from the lamp, `LAMP_REACH`, under a faint warm pool of its light), each the object's real parts projected and merged into one shape per light, its edge softened by grown copies (`_cast`, `_tree_parts` / `_bench_parts` / `_lamp_parts`; a tree's form is `_tree_form`, shared by its picture and its shadow); a few flecks of sun come through the crowns. Clouds and glows are drawn with a soft round
texture (`soft()`), never hard polygons. All of that is two STILL LAYERS (`add_still`: the sky; everything below it),
baked by `devtools/make_menu_stills.gd` into `art/menu_still_<0|1>_<m|d>.webp` (re-run it when a still part or the
menu's panel changes); the glints and the birds live between the two.

THE PEOPLE (`scripts/walker.gd`, live, redrawn every frame): a young man (`HIM`, a blue jacket and a red scarf) strolls
along the NEAR side of the path, left to right; people (`PEOPLE`, six, in turn) come the other way along its FAR side,
a little smaller (`_far_k`), and pass behind him. ONE comes by on each of his walks across, met near the middle (`MEET_AT` 0.47), walk n bringing `PEOPLE[n]` -- the
first a FRIEND, so the poster always opens on a greeting (the author), and out at the right he comes
straight back in at the left (the author: "dont wait"; there was a pause between walks). For that, the people walk a little
faster than he strolls (`PACE_THEM` 1.3 times his cadence): only then does every one of them come on screen after his
last walk and leave it before his next -- slower, he passed the next walk's person before meeting them, or met the last
walk's person a second time. A simulation of two minutes, phone and desktop, found no one he passes twice on screen. A FRIEND (`"friend": true`): as they come within 10.5 heads
he raises his near hand and waves, they wave back, he says "Hi!" (a cream bubble over his head) and they answer a beat
later (`ANSWER_S`); the hands come down just before they cross (`_wave_state`). A stranger: they pass. Only the people
of his CURRENT walk can be greeted (a friend from the walk before, still walking off as he came back, waved again).
EVERY PERSON IS A BODY, NOT A DRAWING (walker.gd's header): lengths in head units (~7.6 heads tall), the bones fixed --
knees and elbows SOLVED (two-bone IK), never placed; the gait driven by the FEET: each planted for `STANCE` of the stride
and rolling heel -> flat -> toe about the point on the ground (it never slides), swinging forward between plants; the hip
highest as the ankle passes under it, the planted leg STRAIGHT there (`HIP_TOP` 4.12 = thigh + shin + ankle; lower, "all
of them walk as if bending their knees a bit so all their feet are too much to the front"), dropping `2 * BOB` (0.22) by the
heel strike so the leg still reaches; the trunk
UPRIGHT and the head over the neck (`pose` `lean` 0.015: at 0.07 with the head set forward everyone looked old, the author;
nobody stoops now -- the man in the cap had a `stoop` and "didn't look like an old man"); the FEET UNDER THE BODY, the
heel landing only a little ahead of the hip (`a_heel` 0.21 of the stride: at 0.29 "all of them walk with their feet in
front of their bodies"); NO STALL in the step: the foot leaves the ground already moving and slows only to land (its
swing a blend of linear and smoothstep; from rest, min-jerk, every step held still ~0.2 s after the heel strike, then
rushed -- "a strange pause"), and stands on its toe less long (`HEEL_OFF` 0.44, `STANCE` 0.60); the free foot kicked up
behind as the knee folds early in the swing (`LIFT` 0.62: lower, it skimmed the ground and the legs only scissored);
relaxed arms, the elbow a little bent; his cadence ~0.92 strides a second, theirs 1.3 times that (`_speed`, `_speed_of`: each person's speed on the screen
from their own stride and size); EVERYONE THEIR OWN HEIGHT (`tall` in `PEOPLE`, 0.90-1.08: they were all the same); the arms
swinging against the legs, the elbow bending more forward. EVERYONE SWINGS THEIR ARMS (two had their hands in pockets: "some
people don't move their hands at all. strange").
THE BODIES ARE REAL 3-D since 2026-12-24 (the author, of Pickpocket's new people: "these people look fantastic as does their walk.
maybe you can apply this to the friends poster?"; they were side-on shapes with a rim of light): `walker.gd` stays the one that knows
how a person walks, and `walker_body.gd` lays SCULPTED parts (`devtools/make_passersby.py`, the `friends` set, in the shared `res://art/walkers/`:
heads, hair, hats, coats, skirts, sleeves, hands, trousers, shoes, a scarf, a bag) along that skeleton, turned a little toward us
(`VIEW_YAW`) so a face is seen and not an edge. `walkers_view.gd` renders all of them in one small world with a level, orthographic
camera, a hundred of the screen's units to one of its own, so everyone stands exactly where the poster puts them, in the
poster's light: a low sun behind them, the evening sky round them. The meshes carry simpler versions of themselves (LODs,
`devtools/add_lods.gd`, then `trim_shapes.gd`), the picture is smoothed 2x, and nothing is rendered while the poster is hidden. Their
SHADOWS fall long toward us, away from the sun (`_paint_shadows`: the figure flattened onto the ground), and near a lamp a fainter one away from its lantern (an affine stand-in for the point light, through the body's middle), all drawn into
one `CanvasGroup` so overlapping parts and people are no darker. A walker's shapes are built once a frame (the shadow and
the body share them). Every shape is checked to triangulate in every pose (a scarf's end looped and would not fill: it is
its convex hull). Made up, never the board.

THE SCENERY LIVES A LITTLE (2026-12-11, the author: fireflies round the lamps, the bushes swaying, the clouds moving). Five
still layers, baked (`menu_still_0..4_{m,d}.webp`): the sky and the town; the lake; the lawns and the path; the trees; the
bench, the lamps and the flowers in front. Between them, live:
- the CLOUDS (`_paint_clouds`), drawn once over two screens' width with each cloud repeated a screen apart, the layer
  drifting a screen's width in four minutes (`CLOUD_SPEED`) and wrapping round without a seam;
- the sun's GLINTS on the lake (they were added UNDER the lake's still layer and never showed);
- the REEDS on the near bank, one mesh (`_reed_mesh`: stems as strips with see-through edges, cattail heads) swayed in
  its vertex shader (`REEDS_SHADER`), more at the top, a breath of wind running along the bank;
- the TREES' CROWNS, the trees' picture inside a `CanvasGroup` whose shader (`TREES_SHADER`) reads it back shifted
  sideways -- nothing at the trunk, more toward the top -- a slow lean and a small flutter over the crown;
- INSECTS round each lantern (`_build_flies`), one MultiMesh: a dozen a lamp, centered a little above the lantern, each
  circling it fast on its own tilted loop (either way round), darting in and out, jittering, and flickering as it
  catches the light -- all on the GPU (`FLIES_SHADER`). (First they were fireflies drifting slowly over the lawn and
  blinking; the author: "closer, higher and much more energetic".)
The LAMPS stand on the near side of the trees and are now drawn over them (under the crowns every lantern was hidden), the
lantern's glow a soft spot (stacked circles showed as rings). Re-run `make_menu_stills.gd` for friends (phone and
desktop) after changing any still layer.

The old poster's pictures (`art/menu_houses.webp`, `art/menu_houses_d.webp`, `art/menu_women/`) are no longer used.

## Audio (2026-11-19)

new action sounds (`devtools/make_game_sounds.py`): `steps` as a stranger walks up -- since 2026-12-13 a seamless 2-s LOOP of even steps on gravel that plays exactly while the card grows and stops at the answer (`level.gd` `_walk_sound`), its volume 20 log10 of the card's scale (floor -34 dB), so it comes from far off to the player; nothing low or short in a step (a tonal thock, then a short heel hit, were both heard as "a strange knocking", and a fixed 1.7 s phrase ended long before the card was near), `deal` as the friends' cards are laid out.

## Menu poster frame rate (2026-11-19)

The scenery is baked still layers (see the poster section); the people, their shadows, the glints, the birds, the
clouds (one picture, moved), the reeds (one mesh), the insects (one MultiMesh) and the crowns (one group) are drawn each
frame -- a handful of draws, the motion worked out on the GPU.

## Speed (2026-12-06)

The evening backdrop (`dusk.gdshader`) was 14.6 ms of GPU time a frame on a laptop's Intel graphics: every pixel worked out 27 light cells in full. A cell is now left as soon as the pixel is outside its light, and the disc is written `1 - smoothstep(0.8r, r, d)` (the same curve; reversed edges are undefined in GLSL). The same picture; slow frames 28% -> 2%.

**A play lost to the clock (2026-12-24)** is saved the moment it ends, once, as not passed. It was not saved until the player went back to
the menu, and then as a level they had left. A level where nothing was right is kept as THAT level; it was filed under the one below.
