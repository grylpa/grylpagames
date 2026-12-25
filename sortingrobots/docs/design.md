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
├── tutorial.gd       the coached tutorial
```

Shared, in `scripts/`: `parcel_art.gd` (the items), `belt_tread.gd` + `belt_hood.gd` (the belt),
`factory_floor.gd` (the depot floor), `robot_arm.gd` (the robots), `sleek.gd` (palette, signs).

## Rules and pairing

`level_config.gd` lists a **pool** per level; the two rules actually shown are drawn from it at
random each time the level loads, so which rules appear and which belt each lands on varies between
plays. Rule keys: `digit`, `square`, `even_odd`, `vowel`, `prime`, `filled`, `hollow`, `stroop`,
`color_shape`, `lines`.

`_are_confusable()` keeps overlapping rules apart — a filled square satisfies both "is it a square?"
and "is it filled?", so those two are never shown together. A pool may safely contain both.

## A round: the scanner

- **The scanner gate** (`scanner_gate.gd`, one per belt, `_place_gate`): fixed at the belt's middle
  (`SCAN_FRAC`), its opening `GATE_H` parcels long; a housing with an indicator light on each side of the
  belt and a hazard-striped beam across it where parcels go in and come out, so the parcel inside stays
  fully in view. Its light is CONSTANT: the opening always lit and its lamps always on. The light is
  ADDED to what is under it (a child with an additive material), so the parcel inside is brightened as
  under a lamp; drawn as an ordinary wash it was "too dim", and stronger it fogged the parcel. The
  housings are slim, and each is only as wide as the space beside its belt allows -- the INNER ones,
  where the two belts meet, take just under half the gap (`place(..., side_room)`), so the two gates
  do not overlap in the middle (they did at first).
  **The sweep**: a soft band of extra light moves down through the opening every `SWEEP_S` (2.2 s), so
  the machine reads as scanning -- deliberately NOT a flicker (over a level a flicker irritates, and it
  can bother people sensitive to it).
  Tried and dropped the same day: a thin scanner LINE (it did not read as a place to act -- the user's
  picture was a fixed machine the parcels pass under), and a light that came on as a parcel entered and
  flashed green or red after a judgment, with the parcel's own light band (it started too early, and a
  reacting light was not what was pictured). The verdict is the red stamp on a missed parcel and the
  claw taking a right one.
- `_update_scanner()` each frame: a parcel whose middle comes within `SCAN_HALF` of the gate's middle
  (mostly inside it) becomes LIVE on its belt (`set_spotlight`); one that has left the gate unjudged is
  resolved as LET RIDE.
- `_tap_belt(b)` -- a touch on the belt's half of the screen (`_belt_at`), or the left / right arrow key --
  resolves the live parcel on that belt as GRABBED; with nothing live there a tap costs nothing.
- `_resolve(b, entry, tapped)`: the truth is the parcel's card for the rule THIS belt asks
  (`_truth_on`, through `_belt_rule`). A grab of a match: +10 and a speed bonus, the claw takes it
  (`_claw_pull`). A let-ride of a non-match: +`REJECT_POINTS`, with a small green "✓ +2" floating up from the
  parcel as it leaves the gate and fading in half a second (`_tick_let_ride`), silent -- before, the
  points landed with nothing on screen, so a correct "no" felt like nothing happened; it stays quieter
  than a miss because about half the parcels earn one. A grab of a non-match or a
  let-ride of a match: a miss, stamped red on the parcel. Each counts toward `rounds`; the labels hide
  after `hide_after`; the level ends at `rounds`.
- **The staircase** (`_adapt_speed`): three right in a row, the belts x`SPEED_UP`; a miss, x`SPEED_DOWN`;
  between `SPEED_MIN` and `SPEED_MAX` times `belt_spd`, which is set for a desktop-sized parcel and
  scaled by the parcel's height (`SPEED_REF_ITEM_H`), so a phone runs at the same pace.
- **Spacing** is irregular (`QC_PITCH_MIN`..`QC_PITCH_MAX` parcel heights) and independent on the two
  belts, so calls sometimes come together.
- **Rule swaps** (`swap_sec`, `_update_rule_swap`): the belts trade rules (`_belt_rule`), a "RULES SWAPPED"
  banner, the signs up for `SWAP_SHOW_MS` and hidden again if they were.
- **Grading is BALANCED accuracy** (`pct_correct`): the mean of matches grabbed and non-matches let ride.
  Plain accuracy gave a player who never tapped ~50% and random tapping 59% -- within reach of a pass;
  balanced, both are 50% (chance). `pass_pct` is set against it (65 at levels 1-2).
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
set, and the ones already on the belt were random -- the user was told "doesn't match" about a digit on the digit belt,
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
**The pair stays two equal things** (the user's point, and the game's: the player must first work out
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

### The depot

- **Floor** (`scripts/factory_floor.gd`, `FactoryFloor`, TOP-DOWN -- no horizon): dark warm concrete
  with saw-cut joints, curing marks, stains and trolley scuffs; worn yellow lane lines along each belt
  (the game feeds `belts` from `_position_robots`); litter -- stamped envelopes, torn-off shipping
  labels, strips of tape -- never on a belt or behind the signs; and depot props in the free floor
  (rendered by the parcels' own renderer: a stacked pallet, a loose pile of boxes, a pallet with one or
  two left), one or two a side, each at its own height, size and kind -- four identical pallets in four
  corners read as staged. Too narrow a margin gets none (Sorting Robots' two wide belts leave little).
- **Belts**: a ROLLER conveyor (`scripts/belt_tread.gd`, steel rollers turning, shown by a GLINT -- a thin line of light across each roller's whole width
  rolling over its front (alpha 0.34; 0.16 was too subtle), each roller a small step (`GLINT_STEP`)
  behind the one above, the turn timed so the glints make a RIPPLE running down the belt at exactly the
  parcels' pace (all in step, they pulsed in place; a physically true turn put each roller nearly half a
  turn behind the next, where the eye cannot tell which way the ripple runs) -- that turns at the parcels' own pace (`_scroll_belts` sets the
  treads' `speed` every frame, so it follows the staircase and stops when the tutorial holds the belts);
  until 2026-11-15 a short dark dash at one spot on each roller, at a fixed speed, which read as a black
  artifact -- brass side rails) under
  a dark housing with a brass lip across each end, drawn OVER the items (`scripts/belt_hood.gd`), so a
  parcel comes out from under the top one and goes back under the bottom one. Both games build the
  belt the same way (it used to differ: here items slid in over the belt's top frame). `belt_edge.gd`
  (fade strips past the belt's ends) is deleted.
- **Rule signs** (`Sleek.header`): blue enamel depot signs with a cream rim.
- Belts are 225 wide (310 on a phone); `item_h` follows from it (`belt_w * ParcelArt.ASPECT`).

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
  user disliked it, and the seal is the answer. A miss still shows: the main timeout path stamps a red
  ✗ on the box before it leaves the belt.

### The robots

`scripts/robot_arm.gd` (`RobotBay`) bolts each base to the screen edge and the arm IS the claw:
`hold(bay, flyer)` from `_claw_pull` hands it the flying item, real two-bone IK, jaws open while
reaching. Orange-painted since the warm look. **It visibly reaches** (2026-11-03): the gripper travels
from its resting spot to the item over `RobotBay.REACH_TIME` (0.3 s), closing as it arrives, and
`_claw_pull` waits that long before the lift and the pull; after the item is gone it retracts from
where it let go. It used to jump straight onto the item, so only the pull was animated.

### Rule labels use the prose font

Rule labels wrap ("Shape is / blue or red?"), and they used `get_system_sans_font()`, whose line box
is **2.09x** the font size because a Font's line height is the MAX over its fallbacks and the Noto
Symbols fallback is very tall. That nearly doubled the gap between the wrapped lines.

They now take `MainGlobals.get_text_font()` (1.41x); only the ✓/✗ keeps the symbol face. See the
Fonts section in the project `CLAUDE.md` — the same trap applies to every wrapped label in the app.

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
`belt_spd` x1.05 a step (to 190), `swap_sec` x0.93 a step (to 10). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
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

## The belts hug the inside, the verdict lands on the item

Each belt box is aligned to the INNER edge of its half — `LeftBox` is `size_flags_horizontal = 8`
(shrink-end), `RightBox` is `0` (begin) — so the two conveyors sit together in the middle and the
robots have the outside to stand in. They were both shrink-CENTER, which put the free space between
them and pushed the robots almost entirely off a phone screen.

### The mark is monkeyc's, ported — not a variant of it

`_mark_item()` / `_pop_mark()` here are monkeyc's, copied. Getting there took four wrong attempts,
all of which came from one decision: this game discarded the highlight window BEFORE scoring, so the
mark had nothing to attach to and had to invent its own frame, its own position and its own
lifetime. Every problem followed from that — the tick appearing in the center of the screen, a
second frame around the item, a frame that did not match the yellow one it replaced, and a crash
when the item was freed under the label.

The order is now monkeyc's: **mark first, while the panel is alive; tear down after.**

| | |
|---|---|
| the frame | the highlight panel is INVISIBLE now; the item in question is marked by the parcel's rail lights and amber underglow (see Visual style) and the panel stays only as an anchor |
| the verdict | a seal stamped on the parcel's front edge (`ParcelArt.stamp`); the old ✓/✗ label on the panel is the fallback for a non-parcel item only |
| the punch | the seal lands from above with a small squash of the box |
| growing further | is the PICK-UP, and belongs to the claw (`_claw_pull`). Nothing else swells |

**A miss is marked like any other verdict, on the item, while it is still on the belt.** The timeout
fires at `item_y >= h - item_h` — when the item reaches the BOTTOM of the belt — not at `item_y >= h`,
after it has left. The old trigger came about 11 s after the window opened, at a moment when there
was nothing on screen to attach a verdict to, so letting an item go by really did look like nothing
had happened. It now calls `_mark_item(false)` with the panel still alive: same red X on the item,
same red seal as a wrong answer. Measured: the miss scores at ~9.5 s with the panel
and item both alive, glyph X, frame (1.0, 0.35, 0.0).

(The score is `min(3, score)`, so a miss costs nothing at zero. That is the game's own floor, not a
missing penalty — worth knowing, because it makes a naive "did the score drop?" test fail.)

`_track_window_panel()` keeps the frame on the item every frame while the verdict is up. The panel
only ever followed the item while the window was ROLLING OUT; after an answer nothing moved it, which
never showed while the panel was discarded the instant the player answered. Now that it lives through
the verdict and the belt keeps scrolling underneath, a frame left at a fixed y slides off the item it
marks — measured, it drifted 7.5 units in 18 frames, and holds to 0.0 with the tracking. It does not
track an item the claw has carried off: `_claw_pull` reparents it into a flyer, and chasing a node in
another coordinate space would throw the frame across the screen.

`_discard_window()` is no longer called from `_evaluate_answer()`; `_score_answer()` frees the panel
after the verdict has been seen. The old center `FeedbackLabel` is removed from the tree outright in
`_ready()` — an unused Label left in `ContentVBox` silently reserves its height.

## _size_belts measures the column, it does not list it

The belt gets the room left after everything ELSE in `ContentVBox`, and that "everything else" is
**measured** — every visible child's `get_combined_minimum_size().y`, plus the container separations
and `LeftSide`'s own rule-to-belt separation — rather than written out by hand.

A hand-written subtraction misses a child the moment one is added or one stops being reparented
away, and that is exactly how it broke: sortingrobots lifts its `FeedbackLabel` out of the flow in
`_ready()`, monkeyc left it in at **alpha 0** — invisible but still occupying its height — so the
belt height copied across overshot by that label, the column outgrew its VBox, the spacer collapsed
and the status line rode up under the app's top bar. monkeyc's label is now `visible = false`, since
a transparent Control still takes space and this game does not use the label at all.

Checked at both canvas sizes: the column's combined minimum is inside the room MainLayout gives it,
with slack, rather than overflowing it.

## The belt EXPANDS; the computed height is only a floor

`ContentVBox`, `BoxesRow`, `LeftSide`/`RightSide` and the belt boxes all carry
`size_flags_vertical = SIZE_EXPAND_FILL`, and the two spacers no longer expand — so the belt takes
whatever height is actually left rather than the height `_size_belts()` predicted. That computed
value is now a MINIMUM only, a floor for a very short window.

This is deliberate after two failed attempts at getting the number right by arithmetic: the belt came
out too short, and the sizer could not be checked here because the containers never sort in a
headless run (every node reports the same `global_position.y`, so measured positions are worthless).
Letting the container do the arithmetic removes the guess entirely.

`LeftSide`'s rule-to-belt separation is **12**, not 4, so the belt's top edge is unmistakably clear
of the rule text above it.

`TopSpacer` reserves a fixed 34 rather than expanding. It used to expand, and removing that expand
(so the belt could have the room instead) let the column start right under the header, where the
game's status line collided with the app's level string.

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
single cute robot with six arms (the user's idea) -- a glass-dome head on a metal neck, a narrow tapered torso (a plain pill read as a bean) floating on a glowing hover base -- each arm holding a shape in `Sleek.PALETTE`, on a deep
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

`scripts/menu_world.gd` (`main.gd` `menu_backdrop()`), REAL 3-D on the shared `scripts/menu_poster3d.gd`: A ROBOT
SORTING STATION (2026-11-18, a new concept: the crane swinging one parcel over a pile was "a bit boring"). In a lit
depot -- pendant lamps, a tall corrugated wall with windows, pipes, BAY 3 painted on it, floor markings, a steel drain
grate -- parcels come out through a strip curtain on a running belt (its surface's texture slides; rollers and bolts
along its edge), each a taped cardboard box with a shipping label and two of the game's shapes on its lid in Sleek's
colors; they pass under a SCANNER ARCH (hazard-striped posts, a lit scan window, status lights) whose red laser sweeps
them; at the belt's end a ROBOT ARM picks each one up -- a turning base bolted to its plinth, two tapered links solved
to fixed lengths (`_reach`, a two-bone solve), motor housings with end caps and bolt rings at the joints, cable hoses,
an SR-7 plate, a wrist that keeps the suction gripper pointing down -- swings it round and sets it on one of two
chutes side by side at its right, the green or the red, by a rule (a red shape on it goes green); it slides away down
the chute (gathering speed, tilted with it) and through a HATCH in a low steel SORTING WALL -- hazard-striped frames, a
lamp over each -- pushing the hatch's STRIP CURTAIN aside, the strips swinging and settling after it, and that chute's
lamp flashes (2026-11-18: before, the parcels slid sideways off the chutes into the air). The chutes and the wall are
built into the live view too, so a parcel passes behind their rails and the wall. Baked, one picture per platform (`menu_depot.webp`, `menu_depot_d.webp`);
the belt surface, parcels, arm, laser and lamps are live. Made up, never the board.

## Audio (2026-11-19)

the MENU has its own loop (`art/sounds/sortingrobots_menu_ambient.ogg`, `devtools/make_ambient_sounds.py` `sortingrobots_menu`): the game's music with the poster's world in front -- servos, scanner beeps, air hisses, the conveyor; the GAME loop carries its world too, gentler (`GAME_WORLDS`): the conveyor, air hisses far off (no servos: the arm's "grab"); new action sounds (`devtools/make_game_sounds.py`): `stamp` on a parcel stamped wrong.

## The rule signs (2026-12-06)

The user: the rule boxes were "too plain" and should match the game's theme (they were flat navy enamel boxes,
`Sleek.header`). Each rule over a belt is now a DEPOT SIGN (`scripts/rule_sign.gdshader`, `level.gd` `_rule_sign`): a
scuffed, brushed gunmetal plate in a bevelled steel frame with cut corners, a domed rivet in each corner and a worn
yellow-and-black hazard band along its foot, lit from the top left; the lettering a stencil white with a dark outline.
One ColorRect behind each label (`show_behind_parent`), nothing animated; the label keeps its two-line height, so the
belts are sized as before (its padding: 24 at the sides, 20 at the foot, above the band).
The hazard band is decoration, not a sign of text overflowing. With it the screen had "quite a bit of yellow" (the
user), so the same day the BELT FRAMES went to steel -- the panel's edge (`Sleek.BELT_EDGE`), the rails
(`belt_tread.gd` `RAIL`), the housing lips and rivets (`belt_hood.gd` `LIP`) -- and the floor's lane lines to worn white
paint (`factory_floor.gd` `PAINT`). Yellow now means "look here": the station's hazard strips and amber light round the
parcel in question, and the signs' bands. (These shared files are also Apprentice's, hidden.)

**A play lost to the clock (2026-12-24)** is saved the moment it ends, once, as not passed. It was not saved until the player went back to
the menu, and then as a level they had left.

**The poster's draws (2026-12-24)**: its many small live solids are joined into one mesh per kind of material
(`scripts/mesh_gather.gd`): 364 -> 121 draws a frame; the first opening on an empty shader cache 491 -> 385 ms.
