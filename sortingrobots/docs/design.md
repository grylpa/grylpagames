# Sorting Robots — design

**QUALITY CONTROL** (2026-11-15). Two conveyor belts run down the screen, each with its **own rule** on
the sign at its head. Parcels ride both belts through a **scanner gate** fixed at each belt's middle (like
an airport scanner, not an X-ray); the parcel inside the gate is in question; the gate is lit, steadily. **Tap the scanner** (or anywhere on its belt) to have its robot grab the parcel
when it passes THAT belt's rule; **let it ride** (don't tap) when it doesn't. Parcels come at irregular
spacing on both belts, so calls come every second or two and often nearly together -- and the rule to
apply switches with the belt the parcel is on. The belts speed up as the player gets better. Part way
into a level **the rule labels fade** and both rules must be held in mind; on later levels **the belts
trade rules** now and then (a banner, the signs up again briefly).

**Why it changed.** It used to frame ONE parcel at a time, which crawled down for a swipe right/left,
with long watching in between: 3-15 decisions a minute, up to 22 s before the first ("still a boring
game", even after the depot look). Measured after: ~28 decisions a minute, a median of 1.8 s apart,
the first at 4.6 s.

**What it keeps, and why.** Each parcel carries TWO cards -- one for each rule (a letter and a number, a
shape and a color...) -- and the BELT it is on decides which rule applies: the task-switching experiment
in which the stimulus's place cues the task (Rogers & Monsell 1995), with the rules held in memory once
the labels go. Letting a parcel ride is a deliberate non-response, so it trains holding back too
(go/no-go). The new switch-cost record is that research's own measure.

## Files

```
sortingrobots/scripts/
├── globals.gd        SortingRobotsG autoload: starting_level, save/load settings
├── level_config.gd   levels: the RULE POOL, hide_after, rounds, belt_spd, swap_sec, pass_pct
├── main.gd           orchestrator: menu, HUD, instructions
├── level.gd          belts, item generation per rule, the judging window, scoring
├── tap_hint.gd       "Just tap the belt", for a player who swipes
├── tutorial.gd       the coached tutorial
```

├── hall.gd           the board's picture and what is laid over it (`hall.gdshader`, `hall_over.gdshader`, `rollers.gdshader`, `scan.gdshader`)
├── robots.gd         the two robots in 3-D (`robot.gdshader`; parts in `art/robot/`)

Shared, in `scripts/`: `parcel_art.gd` (the items), `sleek.gd` (palette). The old belt, floor and arm drawings (`belt_tread.gd`,
`belt_hood.gd`, `factory_floor.gd`, `robot_arm.gd`) are now only Apprentice's (hidden).

## Rules and pairing

`level_config.gd` lists a **pool** per level; the two rules actually shown are drawn from it at
random each time the level loads, so which rules appear and which belt each lands on varies between
plays. Rule keys: `digit`, `square`, `even_odd`, `vowel`, `prime`, `filled`, `hollow`, `stroop`,
`color_shape`, `lines`.

`_are_confusable()` keeps overlapping rules apart — a filled square satisfies both "is it a square?"
and "is it filled?", so those two are never shown together. A pool may safely contain both.

## A round: the scanner

- **The scanner** (one per belt, part of the hall's picture; `scan.gdshader` its light): fixed at `scan_frac` of the belt (hall.gd
  `gate_share()`), a post at each corner, a striped beam where parcels go in and out, a lit strip along each side. Its light is CONSTANT:
  baked on the rollers, and ADDED, gently, to the parcel inside (stronger, it bleached the cards), with a soft band passing down through it
  every 2.2 s -- deliberately NOT a flicker (it irritates, and can bother people sensitive to it).
  Tried and dropped: a thin scanner LINE alone (it did not read as a place to act), and a light that reacted to the parcel or the
  answer. The verdict is the red stamp on a missed parcel and the robot taking a right one.
- `_update_scanner()` each frame: a parcel whose middle comes within `SCAN_HALF` of the gate's middle
  (mostly inside it) becomes LIVE on its belt (`set_spotlight`); one that has left the gate unjudged is
  resolved as LET RIDE.
- `_tap_belt(b)` -- a touch on the belt's half of the screen (`_belt_at`), or the left / right arrow key --
  resolves the live parcel on that belt as GRABBED; with nothing live there a tap costs nothing. The tap counts where and when the
  finger LANDS; what it does afterward does nothing: the "left" / "right" actions the app makes of a sideways slide are
  ignored (2026-12-27; a tap that slipped tapped the other belt too).
- **"Just tap the belt"** (`tap_hint.gd`, 2026-12-28): the author had always SWIPED here and never knew it is taps (a swipe works: it is
  a tap where the finger lands). A finger that goes 60 units or more brings up a small plate with those words under the gates for 2.2 s, at
  most once in 6 s; after 4 clean taps in a row it never comes again (until the app is started anew). Whoever taps never sees it; not in
  the tutorial, where the coach says it.
- `_resolve(b, entry, tapped)`: the truth is the parcel's card for the rule THIS belt asks
  (`_truth_on`, through `_belt_rule`). A grab of a match: +10 and a speed bonus, the claw takes it
  (`_claw_pull`). A let-ride of a non-match: +`REJECT_POINTS`, with a small green "✓ +2" floating up from the
  parcel as it leaves the gate and fading in half a second (`_tick_let_ride`), silent -- before, the
  points landed with nothing on screen, so a correct "no" felt like nothing happened; it stays quieter
  than a miss because about half the parcels earn one. A grab of a non-match or a
  let-ride of a match: a miss, stamped red on the parcel. Each counts toward `rounds`; the labels hide
  after `hide_after`; the level ends at `rounds`.
- **The staircase** (`_adapt_speed`): `SPEED_STREAK` (4) right in a row, the belts x`SPEED_UP` (1.05); a miss, x`SPEED_DOWN` (0.88);
  between `SPEED_MIN` (0.60) and `SPEED_MAX` (1.40) times `belt_spd`, which is set for a desktop-sized parcel and
  scaled by the parcel's height (`SPEED_REF_ITEM_H`), so a phone runs at the same pace.
- **Spacing** is irregular (`QC_PITCH_MIN`..`QC_PITCH_MAX` parcel heights) and independent on the two
  belts, so calls sometimes come together.
- **Rule swaps** (`swap_sec`, `_update_rule_swap`): the belts trade rules (`_belt_rule`), a "RULES SWAPPED"
  banner, the signs up for `SWAP_SHOW_MS` and hidden again if they were.
- **Grading is BALANCED accuracy** (`pct_correct`): the mean of matches grabbed and non-matches let ride.
  Plain accuracy gave a player who never tapped ~50% and random tapping 59% -- within reach of a pass;
  balanced, both are 50% (chance). `pass_pct` is set against it (70 at level 1 to 80 at the top).
- **Switch cost** (`switch_cost_ms`, on the level card): how much slower a right grab is just after a
  judgment on the other belt than after one on the same belt. Each trial records `belt`, `switch` and
  `go` beside `rule`, `right`, `hidden` and `ms`.

## Tutorial

`sortingrobots/scripts/tutorial.gd`, entry `main.gd::start_tutorial()`. Rewritten for Quality Control.

Two things confuse a first-timer: a parcel is judged by the rule of ITS belt, not the one being read;
and letting a parcel ride is an answer too. So the belts STOP with a parcel at the scanner
(`tutorial_hold_at_scanner` -> `qc_held`), once with one to grab (`tutorial_want_truth` 1 makes the parcels
that come matches) and once with one to let ride (0), the coach naming the belt and reading its rule
(`tutorial_held_belt`, `tutorial_rule_text`); then the labels fade on cue (`tutorial_hide_labels_now`).
**Only a parcel of the wanted kind is held** (2026-12-09): `tutorial_want_truth` shapes only parcels made after it is
set, and the ones already on the belt were random -- the author was told "doesn't match" about a digit on the digit belt,
let it ride, and got an X. While the coach waits for a hold, a parcel of the other kind rides through UNJUDGED (no
stamp), and the coach words its verdict from the held parcel's own truth (`tutorial_held_truth`). No speed staircase and no swaps in the tutorial; `rounds_before_hide` is out of reach. The let-ride step
waits on `qc_rode` (a let-ride), not `judged`, because the answer there is NOT tapping. Events:
`qc_live`, `qc_held`, `judged`, `judged_right/_wrong`, `qc_rode`, `labels_hidden`.
`devtools/probe_tut.gd -- sortingrobots` drives it (it taps the held belt when the parcel matches).

---

## Visual style: a parcel depot (2026-11-02)

The game looked plain for a long time -- white glyphs on dark tiles, grey steel, then a "workshop at
night" in warm wood -- and the items were the problem, not the room. Now:

### The items are parcels (`scripts/parcel_art.gd`, `ParcelArt`)

Each pair is ONE real 3-D cardboard box with the pair's two items on **two equal cards** on its lid.
**The pair stays two equal things** (the author's point, and the game's: the player must first work out
which of the two the rule is about) -- same size, side by side with a gap, each card turned its own
way; a wide card (a stroop word) only gets wider. Drawn 2-D boxes were tried first, several times,
and read as cartoons; this is a mesh with a CC0 cardboard material (`art/cardboard/`, ambientCG
Cardboard004 at 512 px, `README-LICENSE.md` beside it), crumpled, dented, with BOTH tape strips on
every box (lengthways and crossways, each off-center and a little slanted), a lamp behind it so the
lid is lit and the front fold reads, boxes of slightly different sizes turned 6-14 degrees so a side
shows. The camera looks down at 50 degrees (62 read as flat lids).

**Cheap on a phone:** 16 box variants are rendered ONCE per item size into images; every item picks
one; there is no 3-D while playing. The **cards are 2-D**, drawn through the exact (affine,
orthographic) mapping of the lid, so they stay sharp and their colors are EXACTLY the game's --
`level.gd` builds the same Labels the rules always made and hands only what each says (text or shape,
color, font) to `ParcelArt.make` (`_item_desc`).

**The rule tests compare item colors for EQUALITY** (`item["color"] == _color_values[word]`), so
every color must still come from `Sleek.PALETTE`; the cards draw them unlit for the same reason.

The belt starts EMPTY and parcels only enter from the top (`_init_belts` spawns above the belt only):
filling it at once made them pop in one by one at random places as their pictures finished rendering.

### The hall (2026-12-25; the author: play was "quite dull compared to its poster")

**One picture per layout holds everything that stands still** (`art/hall_m.webp`, `hall_d.webp`): the floor, the wall with its doors and
the board for the average time, both conveyors, the tunnel each comes out of with the rule's display on it, the scanners, the housings at
the belts' ends, goods standing about. It is ray-marched by `devtools/make_sorting_hall.py` (`devtools/scenes/sorting_hall.glsl`) with a
camera without perspective at the parcels' own 50 degrees, so a belt is an upright rectangle and the parcels belong in the picture.
**The board's numbers are in two places, `hall.gd` `PHONE` / `DESK` and the script's `L`: change both and render again.**
- Its alpha is 1 where a thing stands OVER the parcels and a half elsewhere (never 0: a lossy picture loses the colors under a clear
  pixel -- the first one came out smeared). `hall.gd` `_draw_tops` draws those strips again above the parcels, with the shade they throw.
- **The rollers' turn** is one quad a belt (`rollers.gdshader`): a glint and scuffs over the still steel. Each roller is `GLINT_STEP` behind the
  one above, so a RIPPLE runs down the belt at the parcels' own pace (a physically true turn puts each nearly half a turn behind the next,
  and the eye cannot tell which way it runs).
- **Stripes mean "look here"**: only the scanners have them. The author once found the screen "quite a bit of yellow".
- The displays go dark when the rules hide (`_light_signs`, eased); they stay in place, so the hall is never empty. The board on the wall
  shows the level's name first (the HUD's own label, `level_name`), then the average time.
- Belts, labels and displays are PLACED by hall.gd's numbers (`_place`), taken out of the scene's columns. On a phone the belt comes out at
  430 of 1200 and the scanner is at 720.

### The item in question, and the verdict

- **In question**: the flat yellow frame is gone (it looked pasted on over a 3-D box). The parcel's
  `set_spotlight(true)`: amber LEDs along both of the belt's rails level with it, a lit strip behind
  them and a chase running through them, and a warm glow on the belt UNDER the box (over it, it dimmed
  the cards). The window panel stays, INVISIBLE, for the tutorial's spotlight and the claw's grip.
  **The box also stands in a BAND OF LIGHT** (2026-11-15, `ParcelArt._draw_underglow`): told the
  lights alone were not indicative enough. A rectangle of the LEDs' amber across the belt from one
  row of LEDs to the other (`RAIL_X`) and as tall as they are, brightest beside them
  (`UNDERGLOW_MID` in the middle), its top and bottom feathered in 14 thin layers
  (`UNDERGLOW_FEATHER`), drawn under the picture. It replaced the old faint ellipse glow under the box.
  Tried and turned down: the box lifted into lamplight, a red scanner laser, every OTHER parcel
  dimmed (most boxes sat dark and less nice, and all lit up again between one question and the
  next), a gold line round the box's 2-D silhouette (it ran along the box's front face and top
  like a sticker: not clear whether a 3-D or a 2-D frame, and gold, not the LEDs' amber), and an
  amber pool hugging the box's footprint (badly shaped).
- **Verdict**: `ParcelArt.stamp(ok)` -- a solid seal (a green ✓ or red ✗ in a filled disc, white
  mark) thumps onto the box's FRONT EDGE below the cards, facing the viewer, with a small squash of the
  box. Thin ink outlines were lost on both the cards and the cardboard.
- **One active item at a time**: flagging a new item clears the last one's seal (`clear_stamp`).
- **No belt wash**: `_flash_belt` (the whole belt flooding with the verdict color) is removed -- the
  author disliked it, and the seal is the answer. A miss still shows: the main timeout path stamps a red
  ✗ on the box before it leaves the belt.

### The robots (`robots.gd`, 2026-12-25)

Real 3-D: sculpted parts (`devtools/make_sorting_robot.py`, then `make_hustler_res.gd`, `add_lods.gd` and `trim_shapes.gd`), a camera that looks as the picture's does,
so `on_plane` / `to_screen` tie a point of the hall to a spot of the screen. Two equal links laid out from shoulder to wrist each
frame; the gripper always hangs straight down. `take(belt, flyer)` (from `_claw_pull`): 0.30 s out and down on the lid, 0.10 s grip, then up
and round out of the picture, **the parcel going exactly where the gripper goes**; taken again before that ends, the last parcel goes on by
itself. On a desktop they stand on the floor beside the belts; on a phone, where the belts fill the width, on the tunnels' backs, waiting
folded toward the viewer (straight up, the elbow stood over the clock). Between parcels they wait still and now and then shift their
stance; **while neither moves the view is not rendered**. Lit in their own shader, no engine lights. Before: thin drawn sticks, mostly off
a phone's screen.

### Rule labels use the prose font

Rule labels wrap ("Shape is / blue or red?"), and they used `get_system_sans_font()`, whose line box
is **2.09x** the font size because a Font's line height is the MAX over its fallbacks and the Noto
Symbols fallback is very tall. That nearly doubled the gap between the wrapped lines.

They now take `MainGlobals.get_text_font()` (1.41x); only the ✓/✗ keeps the symbol face.
The same trap applies to every wrapped label in the app.

### How hard it is (2026-12-27; the author: "way too hard")

Measured with a PLAYER WHO IS A PERSON (one parcel at a time, seconds to judge that depend on the rule, slower when the other belt asks, forgetting
rules once the signs are dark, mixing the belts up after a swap; in three skills, the middle one fitted to real plays of level 1, which had 83-95%
right and one match in five missed).

| level | rules | signs dark after | belts | belts trade rules | to pass | passes, before -> now (slow / middle / sharp player) |
|-------|-------|------------------|-------|-------------------|---------|---------------------------------------------|
| 1 | 2 | never | 62 | no | 70% | 3 of 3 -> 5 of 5, for all three |
| 2 | 3 | 20 of 30 | 62 | no | 75% | 3 of 3 -> 5 of 5, for all three |
| 3 | 6 | 14 of 32 | 68 | no | 75% | slow 1 of 3, middle 2 of 3 -> all 5 of 5 |
| 4 | 5 | 12 of 36 | 70 | no | 80% | slow 0 of 3, middle 2 of 3 -> 3 of 5, 5 of 5 |
| 5 | 6 | 10 of 40 | 72 | every ~32 s | 80% | slow 0 of 3, middle 0 of 3 -> 1 of 5, 4 of 5 |
| 6 | all 10 | 8 of 40 | 76 | every ~26 s | 80% | slow 0 of 3, middle 0 of 3 -> 0 of 5, 4 of 5 |

What was wrong: the belts began at 95-130 and after every THREE right ran x1.12 faster, up to x2.1: whoever did well was driven until parcels went by
unread, so a third of the matches were missed on level 1 and more than half on level 5, by a player who knew every answer. Now they begin slower, gain
little (x1.05 after four right, to x1.4) and the marks to pass are higher: a level is lost by judging wrongly, not by running out of
time. About thirty parcels a minute are judged, on every level. The sharp player passes everything: beyond them is the endless top level.
"Your usual" is made of plays at the new pace only (the task signature's `pace`).

### Passing a level

Each level carries a **`pass_pct`** — the accuracy needed to move on. Below it, the **same level is
played again** rather than the next one.

Before this, 70 was hardcoded in `globals.gd` for every level, and failing only re-queued the level
*behind* the next one — so a player could get every answer wrong and still advance, and the accuracy
shown in the level-done popup was decorative.

- `pass_pct_for(id)` reads the level's own value, falling back to `DEFAULT_PASS_PCT` (70) if a level
  omits it, so adding a level cannot silently make it ungated.
- `record_level_result()` now **returns** whether the player passed, and inserts the failed level at
  the FRONT of the queue.
- `_level_done()` passes that result into `sig_level_is_done` and `global_level_is_done`, so a failed
  level is no longer reported as a win.

The popup says what happens next, either way — "Accuracy: 55% (need 70%)" plus either
*"Level passed — on to level 3."* or *"You need at least 70% accuracy to pass to the next level."* The number alone never told the player the one thing they wanted to know.

Thresholds ramp with difficulty rather than sitting flat.

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`belt_spd` x1.05 a step (to 150), `swap_sec` x0.93 a step (to 10). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
there says "This is the top level: the next one is a step harder."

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

## A replay starts clean

Failing the gate brings the same level round again, and that has to be a fresh attempt: the level's
own `new_game()` clears `total_rounds`, `total_corrects`, `game.corrects`, `game.mistakes` and
`times_to_answer` on EVERY level start, not just `if from_scratch`.

They were per-session before, which is wrong twice over. The visible half is the HUD still showing
the last level's correct/wrong tally. The half that mattered is that `pct_correct()` reads those
counters and the gate reads `pct_correct()` — so a replay inherited the misses that failed the
level, and even a flawless retry could not reach the threshold. (aliens always reset them here;
this is the other games catching up.)

`score` deliberately does NOT reset — it accumulates across a session, and only `game.reset(true)`
clears it.

The repaint sits next to the clearing (`MainGlobals.global_update_hud()`), not in `main.gd`.
Whether the HUD is refreshed after the level is rebuilt differs per game — polkadots never did it —
so the counters read 0 while the labels still showed the level the player had just failed. Clearing
a counter and showing the cleared value belong together.

## A failed level earns nothing

`_score_at_level_start` is stamped when a level begins, and a level that misses the gate restores
it. Otherwise the gate is a scoring exploit: the score is cumulative across a session, so every
failed attempt banked its points and the retry cost nothing — fail forever, earn forever.

**When** it happens is split on purpose. The score row is written the moment the level ends and
must already hold the kept value, or failing repeatedly would farm the score list — so the kept
value is put in place just for that save. The screen, though, keeps showing the score the player
had while playing, because watching it drop out from under a summary you are still reading is
alarming. The visible rollback lands in `new_game()` along with the counters, when Continue is
pressed.

Only the failed level's points go back. Everything earned in levels already passed is untouched.

## Belt spacing scales with the item

The pitch between items is `item_h * randf_range(PITCH_MIN, PITCH_MAX)`, never a pixel range (a flat
80-130 px once made items overlap on a phone). With parcels -- taller than the old tiles -- it is
**1.04-1.30** (it was 1.111-1.806), so the belt holds enough items; the second belt's head start
(`STAGGER_*`) is a fraction of `item_h` too.

## What this game measures

Session records are the v6 named-dictionary format (see `scripts/generic_game_util.gd`
and `scripts/session_stats.gd`). Metrics reset centrally in `reset(from_scratch)`.

Response times are handed to the shared session record as a whole distribution, not just a mean: `game.record_times()` in `main.gd::get_game_score()` stores spread, median, within-session slope and lapse count beside the mean. The spread is the point — it moves before the mean does.

Accuracy is stored as four counts, not a percentage: `game.record_answer(said_yes, was_yes)` at the decision point. A percentage cannot separate how well the player tells the cases apart from how willing they are to say yes, and someone compensating for a slip by guessing more holds the percentage steady while both hits and false alarms rise. Unanswered trials go to `record_no_answer()` and never into the four counts — no decision was made, so calling it a "no" would invent one.

Picking up is the yes and `window_target_truth` the truth. Timeouts are recorded separately in `_score_answer()`.

**Which RULE each judgement was against, and whether its label was still up.**
`_evaluate_answer()` calls `game.record_trial({rule, rule_name, right, hidden, ms})` beside the
four counts. Both belts draw from a pool at random (`_pick_pair_from_pool`), so one percentage
for the session cannot say that the player reads "is it prime?" easily and never sees the Stroop
rule — and the difficulty curve here IS the labels going away, which the same percentage also
hides. `GameInstrument._rule_breakdown()` draws a row per kind of rule under the 2x2, hardest
first, for the level the picker is on.

`RULE_NAMES` is a short noun per key, kept here rather than in the shared stats code: the rule
labels are questions ("Is it a digit?"), which read badly as a row heading, and even_odd's
wording flips between "even" and "odd" while the rule behind it is one thing. The name travels
with the trial, so `scripts/game_instrument.gd` needs to know nothing about this game's
vocabulary.

`hidden` is recorded but nothing draws it yet — the "accuracy before the labels fade, against
after" split is one panel away, and the data is accumulating for it now.

**Before the rule labels fade, against after.** That is the difficulty curve of a level: up to then the rule is on
screen to read, after it the same judgement has to come from memory, and one accuracy for the
session averages the two together. `hidden` travels with every trial and
`GameInstrument._memory_split()` draws the two as accuracy bars under the grid. Generic over the
flag rather than reusing Polka Dots' `_visibility_split`, which reads a shown/chose pair this
game does not keep; both halves need `MIN_PER_BUCKET` rounds or the comparison is not one.

## The chooser tile

`art/game_screen_200.png` is drawn in Godot by `devtools/probe_sort_tiles.gd` (it needs a display): a
single cute robot with six arms (the author's idea) -- a glass-dome head on a metal neck, a narrow tapered torso (a plain pill read as a bean) floating on a glowing hover base -- each arm holding a shape in `Sleek.PALETTE`, on a deep
navy ground. The arms are straight steel limbs with one orange elbow joint each and a two-finger
gripper, dark-outlined so they stand out, and NOT mirrored -- each its own reach and bend (a
symmetric ring of curved arms read as a spider). Each held shape has a fixed spot more than 100 apart from the others and the arm is worked back from it; no square (a big green one read as a slab). Two earlier tries -- a crop of the game screen, then a scene from it (a parcel and the
robot arm) -- did not convey the game; a tile says what the game is about in one look.
The published copies: the games-doc build (`--site`) and the site's front-page `thumbnails/`.

## The colored-shape item's key is "shape"

`_gen_colored_shape` returns `{"shape": ..., "color": ...}`, and everything that reads it
(`_make_colored_shape`, MonkeyC's rule test) reads `"shape"`. A rename of a local `shape` -> `shp`
(it shadows a base-class member) also caught the dictionary KEY in all three sorting games, so the
"Shape is blue or red?" rule crashed building its first item ("Invalid access to property or key
'shape'"); fixed 2026-11-02. Rename the variable, never the key.

## Sounds

A FACTORY ambient, as MUSIC (`sortingrobots_ambient.ogg`, `devtools/make_ambient_sounds.py` `factory_music`: a mechanical groove -- clanks on the beat, air on the off-beat, a plucked bass, a metallic marimba ostinato over moving chords, a steel-pan tune; it was a motor's hum with roller ticks, one held tone) plays while the board is up (`main.gd` `show_level`, -6 dB) and stops at the menu. Its right/wrong sounds were inaudible until the shared registry stopped using positional players (see `scripts/generic_game_util.gd` `add_sound`). The ROBOT is heard too (`devtools/make_action_sounds.py`, "robot"): `grab` (a servo whirring up, the claw clamping, an air whoosh) whenever an arm takes an item (`_claw_pull`), so a correct pick-up (ding and the arm's grab) now sounds different from a correct let-go (the ding alone). It is mastered by its audible band (`music.master`); the old loop's motor hum was below what a small speaker plays, so it seemed to start late, with the first roller tick.

Made for this game by `devtools/make_answer_sounds.py` (synthesized, seeded; one timbre per family of
games): a soft latch and machine chime for an item sorted right, a low note for wrong. They replaced an arcade coin and a swoosh shared by nearly every game in the app.

## The main menu's poster

`scripts/menu_world.gd` (`main.gd` `menu_backdrop()`): THE HALL AT NIGHT, AT WORK (made anew 2026-12-27; the author thought the depot before it could be improved).
The hall is a RAY-MARCHED PICTURE with its lamps apart on the shared `scripts/scene_poster.gd` (`main/docs/pictures.md`): a belt out of a plain tunnel, the
scanner over it, two hatches with a lit sign each, a green check and a red X.
- **One clock**: every `BEAT` (3) seconds the belt moves on by one parcel. One stops under the scanner, whose line goes over it and whose corner lamps say
  green or red; the next stops at the belt's end, where the two robots take turns: each lifts its parcel, swings inward over the belt with its arm drawn
  in, sets it on its hatch's rollers and it slides through the strips, the sign flaring. What an arm does is four short lists of times (`TURN`, `REACH`,
  `RISE`, `TIP`); two links are laid out from the shoulder to the wrist, the elbow up.
- **The scanner is ONE closed housing** (2026-12-28): a screen set in its front between two striped ends, a small round lamp on each front corner. It was two striped
  bars with four lamps, a tunnel with stripes and a screen of its own right behind them: "some mess" (the author). Its line is drawn by the parcel's own shader (`scan`), over the lid and
  down the front, and every glow lies in a layer UNDER the robots: drawn over them all, they crossed the arms.
- **The arms are the game's own sculpted parts** (`art/robot/`), the parcels boxes whose cards a shader draws (`menu_parcel.gdshader`). Both are lit by the hall's
  lamps one by one (`menu_hall.gdshaderinc`, the picture's own places and falloff): the shared light map is taken at the ground, and they are high over it.
  `menu_shade.gdshader` is their shade on the floor and on the belt, and the wear on the rollers going round. A foot stands in the picture too, for its shade.
- `devtools/probe_motion.gd -- sortingrobots` must pass: it takes every moving part as a box (`solids()`) and finds any inside another (with a tenth to
  spare on 2026-12-27) and any that jumps.
- Made up, never the board.

## Audio (2026-11-19)

the MENU has its own loop (`art/sounds/sortingrobots_menu_ambient.ogg`, `devtools/make_ambient_sounds.py` `sortingrobots_menu`): the game's music with the poster's world in front -- servos, scanner beeps, air hisses, the conveyor; the GAME loop carries its world too, gentler (`GAME_WORLDS`): the conveyor, air hisses far off (no servos: the arm's "grab"); new action sounds (`devtools/make_game_sounds.py`): `stamp` on a parcel stamped wrong.

**A play lost to the clock (2026-12-24)** is saved the moment it ends, once, as not passed. It was not saved until the player went back to
the menu, and then as a level they had left.

**The poster's draws (2026-12-24)**: its many small live solids are joined into one mesh per kind of material
(`scripts/mesh_gather.gd`): 364 -> 121 draws a frame; the first opening on an empty shader cache 491 -> 385 ms.
