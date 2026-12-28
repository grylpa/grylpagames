# Pockets — Design Doc

(Shown as **Pockets** since 2026-11-02; it was Bucket Madness. The folder, the autoloads and the
save/upload key all keep `bucketmadness`, so saved scores and settings carry over. **In the code a
"bucket" is a pocket and the "dumpster" is the middle pocket with the net** -- `correct_bucket`,
`_bucket_images`, `tutorial_dumpster()` kept their names.)

## Overview

Two balls roll down a pool table side by side, each carrying one object. Three pockets wait at the near end: the left corner pocket (matches the left rule), the middle pocket with its net (neither rule), the right corner pocket (matches the right rule). The player sends the balls into the right pocket before they reach the end. Rules are shown as text labels at first, then hidden after `rounds_before_hide` rounds.

## File Structure

```
bucketmadness/
├── scripts/
│   ├── globals.gd        # Autoloaded as BucketMadnessG
│   ├── main.gd           # Orchestrator
│   ├── level.gd          # Core gameplay
│   └── level_config.gd     # Autoloaded as BucketMadnessLevelConfig
└── scenes/
    ├── main.tscn
    └── level.tscn
```

Independent game: it has its own `bucketmadness/art/` folder (the chooser tile, the poster's pictures, and the room: `room_m.webp`, `room_d.webp`) and otherwise uses shared assets and scripts: `scripts/ball_art.gd`, `chute_view.gd` (the felt), `bucket_stage.gd` and `table_end_art.gd` (the near rail and pockets), `bucket_view.gd` (the target markers), `factory_backdrop.gd` (the room), `bottle_art.gd`. No files reference or depend on rlmadness. Sounds from `res://art/sounds/`.

## Autoloads

- `BucketMadnessG` — `globals.gd`; owns `GenericGameUtil.new("Pockets", "bucketmadness", 0, 10, 0, 0)`; manages level queue, settings (`starting_level_id`, `use_uppercase`)
- `BucketMadnessLevelConfig` — `level_config.gd`; provides `LEVELS`, `LEVEL_PROGRESSION_ORDER`, `get_level(id)`, `level_names()`, `id_to_index(id)`

## Gameplay Design

### Two-object items

Each falling item contains **two objects** side by side (like rlmadness), one from each modality. Display order is shuffled each round so the matching object isn't always on the same side.

Cross-rule constraint: only one object can match one rule — the other is explicitly generated to fail:
- Category 0 (left): `obj_a = left.gen(true)`, `obj_b = right.gen(false)`
- Category 1 (right): `obj_a = right.gen(true)`, `obj_b = left.gen(false)`
- Category 2 (dumpster): `obj_a = left.gen(false)`, `obj_b = right.gen(false)`

Display order is randomized each round. The pair is TWO BALLS (`BallArt`, `item_w` 176 x `item_h` 86; 230 x 112 on a phone), one object on each ball's label.

### Item categories

Each round, `active_category` is chosen randomly (0, 1, or 2):
- 0 = matches left rule → `correct_bucket = 0` (left)
- 1 = matches right rule → `correct_bucket = 2` (right)
- 2 = neither (dumpster) → `correct_bucket = 1` (center)

### Preview phase

At the start of each level, the rules are shown for `preview_time` seconds (level-defined, 2–4s) before any items drop. A countdown ("Starting in 3...") runs in the AvgTimeLabel so the player can study the rules.

### Fall mechanic

Item starts at `y = -(ITEM_H + 10)` and tweens to `y = h - ITEM_H - 30` over `fall_duration` seconds. If the player doesn't respond, `_on_fall_reached_bottom()` calls `_evaluate_answer(1)` (dumpster default).

After the player answers, each ball rolls to the chosen pocket and drops in, the second a beat behind the first (`BallArt.sink_into`, `SINK_TIME` 0.6 s), and the pocket sparkles (`BucketStage.thump`).

### Input

- Swipe left (if `abs(delta.x) >= abs(delta.y) * 1.2`) → left bucket (0)
- Swipe right → right bucket (2)
- Swipe down or any other direction → dumpster (1)
- Keyboard: `left`/`ui_left` → 0, `right`/`ui_right` → 2, `ui_down`/`ui_accept` → 1
- Swipe threshold: 60px

### Scoring

- Correct: +10 + speed_bonus (max 20, 1 point per 100ms under 2s)
- Wrong: −min(3, score)
- Timeout (fall reaches bottom) → dumpster answer, scored as wrong unless dumpster was correct
- Level end popup shows accuracy % and mean response time

### Label hiding

After `rounds_before_hide` rounds, the LETTERING of all three plaques, "Neither" included, fades out (`_letter`, half a second); the brass plaques stay, since a ball that leaves a
corner's net goes down behind its plaque. All three are always the same size (`_even_plaques`), or a blank one would tell which rule was longer.

## Levels

7 levels, played in the order `LEVEL_PROGRESSION_ORDER = [1, 2, 3, 4, 5, 3, 4, 5, 6, 7, -1]` (7 added 2026-12-05: it was missing, so the menu's level 7 started at level 1 and the endless top never came round) (the `-1` holds on the last one reached):

Each level defines a **`rules` pool**, not a fixed left/right pair. On every level load, `_pick_pair_from_pool()` shuffles the pool and takes the first two **distinct, non-confusable** keys, so which rules appear — and which bucket each one lands on — varies from play to play. `_are_confusable()` (via `_CONFUSABLE_WITH`) keeps overlapping rules apart (see below).

An **empty** `rules` list means "use every rule". Overlapping rules may safely share a pool — `_find_rule_pair` only ever returns a legal combination. The pair used last time is also avoided whenever the pool offers an alternative, so replaying a level (or wrapping around the progression order) doesn't serve up the same two rules again.

**Stroop sizing.** The two objects of an item do **not** split the width 50/50 — a stroop word ("YELLOW") is many times wider than a glyph and used to spill over its half and collide with the other object. `_share_pair_widths` gives each object a share proportional to its natural text width (clamped to 18–82% so neither is starved), then `_fit_label_width` shrinks each font until its text fits the share it got. On a 220px belt the word keeps its full size; only narrower items shrink it.

**Rule overlap (`_CONFUSABLE_WITH`).** Two rules may only be shown together if **no single object can satisfy both**, otherwise an item legitimately belongs to both sides and the "correct" answer is arbitrary. Overlapping sets: `digit`/`even_odd`/`prime` ("4" is a digit and even; "3" is a digit, prime and odd), `vowel`/`lines` (A, E, I are vowels and straight-line letters), and `square`/`filled`/`color_shape` (a ■ is a square and filled; colored shapes are all filled glyphs). `hollow` is deliberately unconstrained — hollow glyphs are disjoint from square, filled and color_shape. `_pick_pair_from_pool` searches **all** pairs in the shuffled pool for a legal combination, so a pool may safely list overlapping rules as long as some legal pair exists.

| ID | Rules pool | Hide after | Rounds | Roll time | Preview | Pass |
|----|-----------|-----------|--------|-----------|---------|------|
| 1 | digit, square | 11 | 10 | 5.5 s | 4 s | 60% |
| 2 | color_shape, digit | 6 | 10 | 4.2 s | 4 s | 65% |
| 3 | even_odd, vowel, hollow | 5 | 12 | 3.8 s | 4 s | 70% |
| 4 | hollow, even_odd, vowel, square | 4 | 12 | 3.8 s | 3 s | 70% |
| 5 | prime, filled, vowel, lines, color_shape | 3 | 15 | 4.2 s | 3 s | 75% |
| 6 | lines, hollow, prime, color_shape, stroop, vowel | 2 | 15 | 3.7 s | 2 s | 75% |
| 7 | every rule | 2 | 15 | 3.0 s | 2 s | 75% |

**The roll time is where a player STARTS; it adapts** (2026-12-28, `level.gd` `_adapt_pace`, as in Dino but gentler): four right in a row make the next ball 5% quicker (down to 0.75 of the
level's time), a miss 12% slower (up to 1.35). Not in the tutorial. The times themselves were too short from level 5 on (2.8, 2.5 and 2.0 s): two rules to ask of a ball from memory, "is it prime?" among
them, take a person 2-3 s, and a simulated average player passed levels 5-7 56%, 38% and 19% of the time, now about 80% (`devtools/bots/people_sim.py`). Plays from before are not
compared with the new ones (`StatsBaseline.NEW_RULE_SETTINGS`, "pace" in the task signature).

**Repeating the last level.** `LEVEL_PROGRESSION_ORDER` normally cycles back to its first entry once exhausted. Ending it with `-1` (`REPEAT_LAST`) instead makes the run **hold on the last level forever** — e.g. `[1, 2, 3, 4, 5, -1]` plays 1..5 then stays on 5. With the sentinel present `reset_queue_from` does **not** wrap the tail around, so picking a mid-list starting level still ends on the final level rather than making an earlier one repeat. `-1` is only a sentinel and is never handed out as a level id. Since the rules are re-picked on every level load (and the previous pair is avoided), a repeated level still plays different rules each time.

Below the level's pass mark the level is played again.

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`fall_duration` x0.95 a step (to 1.8). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
there says "This is the top level: the next one is a step harder."

## Modalities

Same 9 modalities as rlmadness/sorting robots: `digit`, `square`, `even_odd`, `vowel`, `prime`, `filled`, `hollow`, `stroop`, `color_shape`, `lines`. Item font size is 90 (larger than sorting robots' 65).

## The targets

The three targets (`scripts/bucket_view.gd`, `BucketView`) are INVISIBLE markers in the layout now,
keeping their place (the rule plaques stand under them, `NET_ROOM` down, so each plaque sits right under
its pocket's net) and the game's API (`open_amount`, `is_dumpster`, `mouth_global()`). The
pockets themselves are drawn by the stage at the table's real corners (see Visual style), and the
level feeds each marker its pocket's center (`mouth_at`) every frame in `_position_stage`.

## The felt area

`FallArea` is the cloth's rect: the table in perspective, narrow far end at the top (`top_inset`), wide near end at the
bottom. The cloth itself is in the room's picture (see Visual style), which is laid by this rect; there is nothing drawn under it.

**The table stands in the same place on every level** (`_hold_table`, 2026-12-25): the row under it always has room for a rule of three
lines. It was as tall as the longest rule, so the whole room stood higher or lower from level to level.

## Scene Layout (`level.tscn`)

```
Level (CanvasLayer, script=level.gd)
├── Background (TextureRect, fullscreen)
├── MainLayout (MarginContainer, fullscreen, margins 12/0/12/0)
│   └── VBox (VBoxContainer)
│       ├── TopSpacer (expands)
│       ├── ContentVBox (VBoxContainer, sep=10)
│       │   ├── AvgTimeLabel (Label, unique, centered, font=24)
│       │   ├── FallArea (Control, unique, clip_contents=true, min-h=320)
│       │   ├── BucketsRow (HBoxContainer, sep=8)
│       │   │   ├── LeftBucketSide (VBoxContainer, expand)
│       │   │   │   ├── (BucketView target marker, inserted at index 0 at runtime)
│       │   │   │   └── LeftRuleLabel (Label, unique, min-h=52, font=18, autowrap)
│       │   │   ├── CenterBucketSide (same structure)
│       │   │   │   ├── (BucketView target marker, the middle pocket)
│       │   │   │   └── DumpsterLabel (Label, unique; set to "Neither" at runtime)
│       │   │   └── RightBucketSide (same structure)
│       │   │       ├── (BucketView target marker, inserted at index 0 at runtime)
│       │   │       └── RightRuleLabel (Label, unique, min-h=52, font=18, autowrap)
│       └── BottomSpacer (expands)
└── FeedbackLabel (Label, unique; hidden since 2026-12-25, see below)
```

### The verdict

A round SEAL, a check or a cross, pops in on the cloth's far half (`_verdict`, `scripts/card_parts.gd` `Verdict`, 2026-12-25), clear of the balls
on their way to a pocket. It replaced the green and red sign of `FeedbackLabel`, which is still in the scene, hidden. What follows is why
that label hangs where it does, and holds for anything flashed over this board.

### Why FeedbackLabel hangs off the Level root

It is a transient ✓/✗ flash, and it must cost the layout **nothing**. Inside `ContentVBox` it
claimed ~124 px of permanent height — it takes `get_system_sans_font()`, whose Noto Symbols
fallbacks make a single 60 px line ~2.1x as tall as the font size. That pushed `ContentVBox`'s
minimum height to 732 px against the 583 px `MainLayout` actually has, so both spacers collapsed
to zero and Godot grew the oversized `MainLayout` **upward past its own `offset_top`**, dropping
`AvgTimeLabel` on top of the shared HUD's level number (a measured 28.5 px overlap).

The parent must be a **non-container** so anchors cost no space. `FallArea` looks like the natural
home but is wrong: `_clear_fall_area()` frees every child of it, so the label
is deleted on the first round. The `Level` CanvasLayer root is the correct host, and being the
**last** sibling it draws over the board.

`FeedbackLabel` keeps the symbol font because it genuinely renders `✓`/`✗`. Do not "fix" its
height with a negative `line_spacing` — keep it out of the container flow instead.

## Tutorial

`bucketmadness/scripts/tutorial.gd` (13 steps), entry `bucketmadness/scripts/main.gd::start_tutorial()`,
forced to **level 1** (`starting_level_id`, restored in `_on_tutorial_done` and `_exit_tree`) because
level 1's pool is exactly `[digit, square]` — a fixed, readable pair rather than whichever two the
player's own starting level would shuffle up.

It teaches the two things the instruction text leaves out: that an item is **two objects, only one
of which can ever match a rule** (the other is generated to fail), and that **the rule labels fade
away after a few rounds** — met cold, that reads as the game breaking.

Specific to this game:

- **The fall is a Tween, and landing is an ANSWER.** `_on_fall_reached_bottom` evaluates "dumpster"
  on the player's behalf and scores it, so a caption that outlasts the fall costs them the round it
  is talking about. `tutorial_hold_fall` holds each item in mid-air for the whole tutorial — but
  only once it has dropped `TUT_HOLD_FRAC` (52%) of the way. Pausing it where it spawns would
  freeze it *above* the trapezoid, where `FallArea.clip_contents` hides it entirely, and the
  caption would be framing nothing. The last caption says plainly that items fall from here on.
- **Every clock in this level had to be made pause-aware, not just the fall.** Three were not:
  - `_run_preview()` counted down on a `SceneTreeTimer` and **abandoned itself** the moment it saw
    `game.paused()`. `new_game()` then reached `_next_round()` while still paused, and that returned
    early too — so no item dropped and *nothing would ever call it again*. A player who read the
    opening caption for more than a second got a tutorial waiting forever for an item that was not
    coming. Both now wait the pause out (`_wait_ms`, measured in `game_time`, which excludes paused
    time; `_next_round` loops until unpaused).
  - The ✓/✗ flash and the gap before the next round ran on a real-time 0.7 s timer, so the feedback
    a caption might be describing vanished while it was being read.
  - The slide into the chosen bucket is a second Tween (`_slide_tween`), and a Tween ignores
    `game.paused()` unless something stops it. It is paused alongside the fall now.
- **`_input` now returns early on `game.paused()`.** The item hangs mid-fall behind a help screen,
  a "return to menu?" dialog or a caption; without the guard an arrow key pressed over any of them
  lands in a bucket. This is a real-play fix, not only a tutorial one.
- **The buckets have no scene names.** `_setup_bucket_images()` builds the three `TextureRect`s at
  runtime, so they are kept in `_bucket_images` (board order `[left, dumpster, right]`) for the
  coach to point at. The `LeftBucketBox` / `CenterBucketBox` names this document used to describe
  do not exist in `level.tscn`.
- **The caption is kept off the buckets and the rule labels** by per-step `keep_clear` zones (the
  two rule labels, the three bucket pictures, and the item). Docked at the bottom by default it sat
  squarely on all of them, so once the step that read a rule out had passed, the rule was no longer
  on screen to check against — in a game whose whole point is holding those rules in your head.
  With the zones declared, every caption places itself above the fall area instead. The harness
  asserts the outcome directly: no caption may overlap the rules row or the buckets row.
- **`item_ready`, not `item_dropped`, is what a caption waits for.** `item_dropped` fires as the
  round starts, with the item still a full item-height ABOVE the fall area where `clip_contents`
  hides it; a step opening on it framed empty space above the trapezoid. `item_ready` fires from
  `_process` when the item reaches the hold line, once per round.
- **Three pockets, each with its net** — the captions say "left pocket",
  "right pocket", "the middle pocket"; the spotlights go on the stage's marker over each pocket
  (`BucketStage.pocket_spot`), since the target controls are invisible.
- **Captions read the live rule text** (`tutorial_rule_text`, `tutorial_matching_rule`,
  `tutorial_bucket_name`) rather than naming "digits" and "squares", since a pool is a pool.
- Events: `item_dropped`, `item_ready`, `answered_right`, `answered_wrong`. Both asks wait on `answered_right`,
  so a wrong swipe keeps the step and the next item is another chance — the caption turns into
  "Here comes another one" while the board is empty.
- Points for the coach: `tutorial_item_rect`, `tutorial_left_bucket` / `tutorial_dumpster` /
  `tutorial_right_bucket`, `tutorial_left_rule_label` / `tutorial_right_rule_label`,
  `tutorial_rules_row`, `tutorial_avg_label`.

## Key Pitfalls

- `item_answered` flag prevents double-evaluation if fall tween and input fire close together.
- `fall_tween.kill()` is called at start of `_evaluate_answer()` to stop fall animation immediately.
- The dumpster (`correct_bucket = 1`) is bucket index 1 (center), not the right bucket.
- Category 2 (dumpster) uses `current_pair[0]["gen"].call(false)` — a "wrong" example from the left modality's generator.

---

## Visual style: a billiard room (2026-11-02)

The items were tiles falling down a chute into buckets, in a factory and then a "workshop at night";
the author found the tiles ugly and, once the items were billiard balls, the buckets and chute did not
fit at all. Everything is now a pool table in a billiard room:

- **The balls** (`scripts/ball_art.gd`, `BallArt`): glossy ivory, one object on a dark round label in
  its EXACT palette color (the rules compare colors). The ivory is a picture (`art/actors/ball_ivory.png`, `ball_gloss.png`,
  `devtools/make_room.py ball`, 2026-12-25): lit like the room, the cloth's green thrown up into its underside, the three lamps mirrored in it, over
  the label too. Label and roll are 2-D. A label is a cap on the sphere, projected correctly as it turns.
  In play the balls only ROCK (always readable); they turn over as they drop into the pocket.
- **The room and the table are ONE PICTURE** (`scripts/factory_backdrop.gd` shows it; `devtools/make_room.py` makes it from
  `devtools/scenes/pockets_room.glsl`, ray-marched, 2026-12-25): a snug at night with a wainscot and damask walls, a window on the
  town, a cue rack, the app's picture in a carved gilt frame under its own small lamp (`carving` in the scene: beads, a border of slanting leaves, shells at the corners, a crest with two scrolls, dark in its hollows; 2026-12-27, a plain square one before), the balls' triangle under it, stools, a patterned carpet with a fringe, running under the whole table since 2026-12-26 (`RUG_Z`, `RUG_H` from make_room.py: it ended a third of the way along) (the border across its ends is woven shorter, `END_BAND`: seen from this height round
  flowers came out round on the screen and the strip stood up like a wall, 2026-12-26), three green-shaded lamps -- and the table under them: cloth,
  cushions, rails with pearl dots, turned legs. All of it was drawn shape by shape before, and the table and the room never quite
  shared one light. `RAIL`, cloth and floor take the lamps' light in their OWN colors (`make_room.py` patches the shared tail for that: the
  lamps bleached the green to khaki).
  There are TWO, a phone's and a desktop's: the table stands higher on a desktop, so its far end is narrower and the eye with it. THE CAMERA IS
  WORKED OUT FROM THE FELT'S RECT (`FELT` in both files), and the game lays the picture so that the two felts are one (`place`).
  **Move the table (`%FallArea`, `top_inset`) and both pictures must be made again.**
- **On the table** (`scripts/chute_view.gd`, `ChuteView`): the far rail again, a strip of the same picture OVER the balls (`_mouth`), so they roll out
  from under it; beer bottles on the side rails (real 3-D, four designs, none green: `scripts/bottle_art.gd`); blue chalk.
- **The near rail and pockets** are REAL 3-D rendered once (`scripts/table_end_art.gd` + `table_end.gdshader`, 2026-12-24; the
  author: "they look like frontal holes where they should actually be horizontal holes (but seen from an angle)" -- they were
  ellipses on a flat band with their far half hidden under the felt, so half a disc cut into the front of a board). The rail
  has a flat TOP (diamonds, a chalk cube) and a front board under it; three round holes go down through the top (cloth, slate,
  leather, then black) with a raised rim: stitched leather at the corners (the two rules), brass in the middle (neither
  rule), whose string NET hangs behind the board and shows below it. The camera is worked out from the felt's trapezoid
  (`fit`), `FLAT` (0.55) being how flat a circle lying on the table looks; `project()` is the same view in numbers. A corner
  hole is slid a little with its depth (`lean`), or the wide view made it look tilted.
  `BucketStage` shows the picture under the felt's edge, `ChuteView.end_picture` the part that lies on the felt, and
  `BucketStage._front` the holes' near side again OVER the balls, so a ball stops with its foot over the hole and goes down
  behind the rim, darkening (`BallArt.sink_into(..., rim)`; without `rim` it shrinks into the dark, as the menu's does). The
  picture is made per size and screen sharpness; headless it is never made (a plain board stands in). The pocket a ball is
  heading for lights up. A separate row of containers under the table read as
  buckets; a net hanging free read as a basketball hoop.
- **Every pocket has its net** (2026-12-26, the author: "why dont the other two pockets have baskets?"): the corners' plaques hung where their nets
  would; all three plaques now hang in a row under the nets. Each net is a layer of its own (`_draw_net`); a corner's is redrawn only while it
  moves (`busy()`). Words for the player say "the middle pocket", never "the net".
- **The net lives** (`scripts/pocket_net.gd`, shared with the poster since 2026-12-26; `bucket_stage.gd` `net_catch`; 2026-12-24; the author: "too static when the
  balls are thrown there"): each ball shows in its pocket's net once it is under the rim (`BallArt.gone_in`), the
  cords bulge round it, its weight pulls the net down and swings it, it squeezes out behind the plaque and the net
  swings itself still. Springs throughout; one ball rests on the other, never in it. A ball comes into the net only when the one before it has
  made room (let in early it was pushed up over the table for a frame, 2026-12-26), and is gone once it is BEHIND THE PLAQUE
  (`net_ends_behind`, fed the plaque's middle: it used to come out below it and vanish in the air).
- **The balls are as big as they are near** (2026-12-26, the author: "according to geometry"): `level.gd` `_roll_to` sets `BallArt.near` from the
  cloth's width where they stand (38% at the far end on a phone, 30% on a desktop, whole at the near end). Their feet cross the screen at the
  same speed as before, so the time to answer is unchanged. The pockets are as wide as a ball that arrives (0.067 of the felt's width on a
  phone, 0.058 on a desktop): smaller, the balls shrank while coming nearer. Labels are typeset at a few fixed sizes and scaled.
- **Sent balls roll in `BucketStage.ball_lane()`**, clipped at the far rail's lower edge (`ChuteView.far_rail`): answered very
  early, the balls are still up behind that rail, and on the bare stage they stood in the air above the table.
- **Labels**: the rules on BRASS PLAQUES (`_brass_plaque`); the middle one reads "Neither".

### Driving a tween from `_process`

Both of this game's animations are paused/resumed every frame from `_process` so they follow the
game's own paused state. That spammed the log once a round's animation finished:

```
Can't play finished Tween, use stop() first to reset its state.
```

**Godot has no `is_dead()`.** A tween that has run to the end still reports `is_valid() == true`,
and `is_running() == false` is indistinguishable from "paused" — so neither guard is enough, and
`_process` keeps calling `play()` on a corpse every frame for the rest of the round. Guarding with
`is_instance_valid()` alone (the original code) or with `is_valid()` (the first fix) both still
error.

The reliable answer is not to hold a reference to a finished tween: `_forget_when_done()` connects
each tween's `finished` signal to clear its own variable, so the plain `!= null` check is finally
telling the truth. `_drive_tween()` then keeps the pause/resume logic in one place.

### Rule labels use the prose font

Rule labels wrap ("Shape is / blue or red?"), and they used `get_system_sans_font()`, whose line box
is **2.09x** the font size because a Font's line height is the MAX over its fallbacks and the Noto
Symbols fallback is very tall. That nearly doubled the gap between the wrapped lines.

They now take `MainGlobals.get_text_font()` (1.41x); only the ✓/✗ keeps the symbol face.
The same trap applies to every wrapped label in the app.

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

### History

The containers were drawn buckets and a dumpster (2026-10), each opening and reacting to a landing; the
item was a tile pair that fell down a drawn chute. All of it was replaced by the pool table on
2026-11-02 (see Visual style); the "♻ Dumpster" label had already become plain text when the
recycling glyph turned out to be missing from the prose font -- worth knowing for any label that mixes
prose and symbols.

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

## What this game measures

Session records are the v6 named-dictionary format (see `scripts/generic_game_util.gd`
and `scripts/session_stats.gd`). Metrics reset centrally in `reset(from_scratch)`.

**The Answers tab is a 3x3, not a 2x2.** Three destinations means "wrong" splits three ways —
a matching item sent to the dumpster, a non-matching item sent to a bucket, and one bucket taken
for the other — and which way it split is the only thing a grid adds to a percentage.
`_evaluate_answer()` calls `game.record_choice(correct_bucket, bucket)`, which stores nine counts
`c00`..`c22`; `GameInstrument.THREE_WAY_GAMES` names the axes. Letting an item land is not a
missing answer: it *is* choosing the dumpster, so it goes through the same call as any other
choice and there is nothing here for `record_no_answer()` to count.

**Why the axis is the bucket POSITION and not the rule.** `_pick_pair_from_pool()` draws the two
rules at random *and in random order*, so a given rule is on the left in one session and the
right in the next. That is what makes a positional reading honest: pooling a level's sessions
averages the rule identity out, so a left/right lean that survives is about the side rather than
about one rule being harder. The confound would be a FIXED layout, not a shuffled one — and it
does mean a single session's grid confounds the two, since within one session the sides hold
still.

Response times are handed to the shared session record as a whole distribution, not just a mean: `game.record_times()` in `main.gd::get_game_score()` stores spread, median, within-session slope and lapse count beside the mean. The spread is the point — it moves before the mean does.

**Which RULE each item was against, alongside the 3x3.** `_evaluate_answer()` also calls
`game.record_trial({rule, rule_name, right, hidden, ms})`. The two rules are drawn from a pool
at random, so the grid says which KIND of mistake was made and the rule rows under it say ON
WHICH RULES — neither answers the other's question. An item matching NEITHER rule belongs to no
rule, so it is filed under "Matched neither" rather than credited to one of them.

`RULE_NAMES` is this game's own short noun per key, for the same reason as sortingrobots': the
rule labels are questions, and the name has to travel with the trial so the shared stats code
stays ignorant of this game's vocabulary.

`hidden` is recorded but nothing draws it yet — "accuracy before the rules are hidden, against
after" is one panel away.

**Before the rules are hidden, against after.** That is the difficulty curve of a level: up to then the rule is on
screen to read, after it the same judgement has to come from memory, and one accuracy for the
session averages the two together. `hidden` travels with every trial and
`GameInstrument._memory_split()` draws the two as accuracy bars under the grid. Generic over the
flag rather than reusing Polka Dots' `_visibility_split`, which reads a shown/chose pair this
game does not keep; both halves need `MIN_PER_BUCKET` rounds or the comparison is not one.

## The chooser tile

`art/game_screen_200.png` is a ray-marched picture (`devtools/scenes/tiles/bucketmadness_d.glsl`, `devtools/make_tiles.py`; the author chose it 2026-12-26): six ivory balls in their wooden TRIANGLE on
the green cloth, a colored shape on each. Before it: two balls on a table from straight above (`devtools/probe_sort_tiles.gd`).
The published copies: the games-doc build (`--site`) and the site's front-page `thumbnails/`.

## The colored-shape item's key is "shape"

`_gen_colored_shape` returns `{"shape": ..., "color": ...}`, and everything that reads it
(`_make_colored_shape`, MonkeyC's rule test) reads `"shape"`. A rename of a local `shape` -> `shp`
(it shadows a base-class member) also caught the dictionary KEY in all three sorting games, so the
"Shape is blue or red?" rule crashed building its first item ("Invalid access to property or key
'shape'"); fixed 2026-11-02. Rename the variable, never the key.

## Sounds

A POOL HALL ambient, as MUSIC (`bucketmadness_ambient.ogg`, `devtools/make_ambient_sounds.py` `pockets`, 2026-11-09: a slow blues -- walking bass, electric-piano comping, a light ride, a sax-like tune, the click of balls now and then; it was the sorting games' factory groove, with an air hiss on every off-beat, in what is now a billiard room) plays while the board is up (`main.gd` `show_level`, -6 dB) and stops at the menu. Its right/wrong sounds were inaudible until the shared registry stopped using positional players (see `scripts/generic_game_util.gd` `add_sound`).

Made for this game by `devtools/make_answer_sounds.py` (synthesized, seeded; one timbre per family of
games): a soft latch and machine chime for an item sorted right, a low note for wrong. They replaced an arcade coin and a swoosh shared by nearly every game in the app.

## The main menu's poster

`scripts/menu_world.gd` (`main.gd` `menu_backdrop()`), REAL 3-D on the shared `scripts/menu_poster3d.gd` (the
shared `main_menu.gd` keeps only a slim panel at the foot): A BILLIARD ROOM AT NIGHT, seen down the length of the
table (2026-11-18; the drawn table and bare room were "flat"). The camera stands back and above the near end so the WHOLE table shows -- both rails, the near pocket, the body under
them (2026-11-18; the author could not see the pocket, the table's foot or its sides). The felt (a nap texture) on its
slate bed, rubber wedge cushions along the rails, clear-coated rails inlaid with pearl diamond sights, a deep
mahogany apron with carved panels and a brass bead, the table at a true table's height (`TABLE_Y` 165; at 80 it sat on
the floor on stubs, the author) on long turned legs -- a block under the apron, a collar, a bulb, a taper to a brass shoe
-- on a hand-knotted PERSIAN RUG (`_rug` / `_rug_motif`, on a plane, 2026-11-18 round 3: the lattice before it "looked
like floor tiles"): an IVORY field (pale, so the dark mahogany stands out -- a deep red rug and dark floor had swallowed
it, the author) under an all-over HERATI pattern -- diamonds outlined in madder, a navy rosette with a gold eye in each,
sky-blue lancet leaves curling round it, small palmettes at the crossings -- a lobed navy medallion, a navy border with a
gold vine and its flowers between trefoil guards. It is drawn KNOT BY KNOT (the design sampled at each 2-texel knot's
center, with a little wool fuzz, so edges step as a rug's do), every knot its own shade, ABRASH bands of dye lots, the
middle worn pale with the warp showing; the PILE is a normal map (`_rug_nrm`: each knot a dome) so the light catches
it; its edges and fringes in 3-D. The floor and wall panels a lighter honey oak, and a low light from the front so the
carving, the beads and the turned legs catch highlights. THE POCKET is a REAL HOLE (2026-11-18, round 3: "the balls
STILL do not fall into the pocket" -- the old mouth was a disc under solid felt and rail): the slate and the
felt are built as slabs with a round bite out of their edge (`_notched_slab`, its outline triangulated, its walls and the
bite's curved wall). Since 2026-12-26 (the author: "we have a very nice drop into the net effect in the game. maybe we can have it
in the poster, too?") the hole (`POCKET`, `HOLE_R` 45) goes RIGHT THROUGH the near rail, which is two halves (`_rail_half`), and the
apron has a gap under it: a studded saddle-leather collar, THE GAME'S OWN STRING NET hanging from it (`scripts/pocket_net.gd`, live) and
an OAK PAIL on the rug (`_pail`) that the balls drop into. The net is hemp, the collar leather: white cord on a bare ring is a
basketball hoop. The pocket is
bound in a brass POCKET IRON (a crescent plate and its bead); THREE GREEN GLASS SHADES on a brass bar over it (`_shades`, 2026-12-24; one long box lamp before) -- wide spot lights pour
light down the WHOLE table (unlit, its far end vanished and the balls there seemed to float); paneled walls, and
on the far wall, lit by picture lights, a rack of cues, a DARTBOARD (`_dartboard`), a bead scoreboard and a framed print, and a WINDOW
on the street at night (`_night_street`); TURNED bottles of beer (`_turned`: true lathe shapes; glass, labels, caps) on the far rail; TWO CUES lying on the felt along the left cushion, one a little across the other,
with their wraps, butt caps, ferrules and chalked tips, and a cube of chalk on the rail (one cue lay half off the table at
a slant that read as the table standing on the floor, the author).
THE HALL round it (more going on, the author): a BAR along the back wall at the right -- counter, brass foot rail,
backlit shelves of bottles, stools, a BILLIARDS / cold beer neon over it -- a second table under its own lamp at the
back left, a window with a red neon outside, a jukebox in the corner, a high round table with stools and beer, a cue
stand, framed prints and sconces down the side walls. The balls are sized by the camera (`ref_px`). The lamp hangs
higher on a desktop, whose short band put it behind the title. The room is baked, one picture per
platform (`art/menu_room.webp`, `art/menu_room_d.webp`).

Live: the game's own ball pair (`scripts/ball_art.gd`) ROLLING up the felt from the far end, placed by the 3-D
camera (`screen_of`: its size is the screen length of 100 units where it is, against the same at the near end),
losing speed but never stopping (s = p (1.55 - 0.55 p): it reaches the lip still rolling; decelerating to a stop there,
it paused before the pocket -- the author), its labels turned by the distance rolled over the radius
(`ball_art.gd` `roll_angle`, unused in the game; the first version glided) -- and dropping into the pocket
(`sink_into`, which now starts at full speed and eases only into the hole -- also in the game; the pocket's near side,
the iron and the collar, is drawn again from the baked picture OVER the balls (`_covers`), so a ball goes down behind it), then showing
in the net, which bulges, swings and lets it through into the pail (the pail's front is drawn again over it, and it goes into shade
inside: `into_shade`), then the next pair
(4.2 s). Nothing is made before the screen has a size (zero-sized labels).
Made up, never the board: the menu also opens mid-game.

## Audio (2026-11-19)

the MENU has its own loop (`art/sounds/bucketmadness_menu_ambient.ogg`, `devtools/make_ambient_sounds.py` `bucketmadness_menu`): the game's music with the poster's world in front -- cue strikes, ball clacks, a pocket, a break, chalk, glasses; the GAME loop carries its world too, gentler (`GAME_WORLDS`): other tables far off, chalk, glasses; new action sounds (`devtools/make_game_sounds.py`): `roll` as a ball sets off down the felt, `drop` into the pocket's leather.

## The rule plaques (2026-12-06)

The author: the rule boxes were "too plain" and should match the game's theme (a flat brass-colored box). Each rule --
both pockets' and the net's "Neither" -- is now a BRASS PLAQUE ON A MAHOGANY BOARD, as on a billiard table
(`scripts/rule_plaque.gdshader`, `level.gd` `_brass_plaque`): varnished wood grain with a rolled, lit edge round a
brushed brass plate with a sheen across it, a little tarnish, an engraved border line and a slotted screw in each corner;
each board its own grain (`seed`). The lettering is ENGRAVED and filled with black enamel, a light lower lip under it (a 1-unit shadow). One ColorRect behind each label, nothing animated; it fades with the label. Then (the author: "too narrow vertically and very hard to read") the lettering went from 16 (26 on a
phone) to 22 through `MainGlobals.set_font_size`, with 15 / 17 above and below it and 14 at the sides: a short rule fits one line, a long one three.
**Easier to read (2026-12-26**, the author: "very nice but its harder to read the rules"): the brass is PALE AND EVEN where the words are (sheen, brushing
and tarnish keep to its edges), the letters near black and a little heavier, and a rule is a SENTENCE, not capitals (`_rule_text`; the
balls' letters are still capitals).

**A play lost to the clock (2026-12-24)** is saved the moment it ends, once, as not passed. It was not saved until the player went back to
the menu, and then as a level they had left.

## Balls that rock, then really roll (2026-12-26)

While a pair comes down the table its labels only ROCK, facing the player (`BallArt._rock`); once it is sent, each ball really rolls into its
pocket, turned by the cloth it covers and about the line across its way (`_roll_on`). Each label is printed on two opposite sides of its ball
(`scripts/ball_roll.gdshader`; the two labels are drawn once a round into one small picture). `level.gd` `_roll_to` gives `lens`, the table's depth
for a step down the screen, from the room camera (`EYE_FAR`). The poster's balls, which nobody has to read, roll all the way (`roll_to`).

Tried and turned down: rolling truly all the way down (4.6 turns on a phone, 8 on a desktop; "it looks really nice but its impossible to really
see what's on the ball"). Turning at a quarter of that hid the labels for longer at a time and looked like sliding. The ball nearer the
pocket goes first (sent to the right pocket, the left ball used to run through the right one).

**The two never go into each other (2026-12-27**, the author, of a round left unanswered: "they seem like they enter each other"). Both go to the MIDDLE
pocket then, from both sides, and the second came 0.11 s behind the first: their middles passed 0.2 of a radius apart (2 is touching); in every
pocket it ran into the first, still standing over the hole. Now it sets off 0.29 s later (`BallArt.BEAT`; the pair takes 0.78 s in all, `SINK_TIME`, each ball
as fast as before), and wherever it would still come closer than touching ON THE CLOTH it waits against the first until that one has sunk
far enough to be rolled over (`_behind`). The poster's pair does the same.
