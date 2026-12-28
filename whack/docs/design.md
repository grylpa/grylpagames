# Whack — Game Design & Implementation Document

## Overview

**Game name:** Whack
**Folder:** `whack/`
**Singleton:** `WhackG`
**Save key (short name):** `whack`
**Initial time:** 10 minutes
**Background:** drawn — `whack/scripts/board_backdrop.gd` (see "The board, from above")
**Initial score:** 100, `game_over_on_zero_score = true`

Whack is a reaction-speed and accuracy game. A circular target appears at a random position on the screen. The player must tap it as fast as possible before it disappears. Only taps whose center lands inside the target count as hits. Two metrics are tracked: reaction time (ms from appearance to tap) and accuracy (100 = center hit, 0 = edge hit).

---

## File Structure

```
whack/
├── docs/
│   └── design.md           ← this file
├── art/                    (empty — uses shared sounds only)
├── scripts/
│   ├── globals.gd            (WhackG autoload)
│   ├── level_config.gd       (WhackLevelConfig — per-level params array)
│   ├── main.gd
│   ├── level.gd
│   └── draw_area.gd          (Control subclass, draws target via _draw())
└── scenes/
    ├── main.tscn
    └── level.tscn
```

---

## Registration

### `project.godot` autoloads
```
WhackG="*res://whack/scripts/globals.gd"
```

### `scripts/config.gd`
```gdscript
["whack", "Whack", "Tap the target as fast and accurately as you can"],
```

---

## Scene Structure

### `scenes/main.tscn`
Root node `Main` (Node, `main.gd`). Children:
- `Level` — instance of `level.tscn` (CanvasLayer)
- `HUD` — instance of `res://scenes/generic_game_hud.tscn`
- `GameTick` — Timer, wait=0.05s, autostart
- `Help` — instance of `res://scenes/help.tscn`, hidden

### `scenes/level.tscn`
Root node `Level` (CanvasLayer, `level.gd`). One child:
- `DrawArea` (Control, `draw_area.gd`) — `mouse_filter=STOP`, fills viewport, handles both drawing and tap input

---

## Globals (`WhackG`)

| Variable | Default | Description |
|----------|---------|-------------|
| `starting_difficulty` | 1 | Starting difficulty (1–6) |

Settings saved as `[starting_difficulty]`.

---

## Difficulty Levels

Defined in `scripts/level_config.gd` (`WhackLevelConfig.LEVELS` array). Number of levels = array size. Each entry:

| Field | Description |
|-------|-------------|
| `radius` | Target radius in pixels |
| `interval_min_ms` | Minimum ms between targets |
| `interval_max_ms` | Maximum ms between targets |
| `show_ms` | Ms before target auto-disappears |
| `num_targets_in_round`, `num_rounds` | 5 x 4 = 20 presentations a level |
| `pass_pct` | Share of them answered right to pass |
| `num_decoys`, `no_real_chance` | Decoys beside the target; the chance a presentation has only decoys |

| Level | Radius | Min (ms) | Max (ms) | Show (ms) | Decoys | Pass |
|-------|--------|----------|----------|-----------|--------|------|
| 1     | 38     | 700      | 1500     | 2000      | 0      | 60%  |
| 2     | 30     | 700      | 1200     | 1500      | 2      | 60%  |
| 3     | 25     | 700      | 1200     | 1000      | 4      | 70%  |
| 4     | 20     | 700      | 1500     | 1200      | 6      | 70%  |
| 5     | 19     | 600      | 1200     | 950       | 12     | 75%  |
| 6     | 17     | 500      | 1000     | 900       | 15     | 75%  |
| 7     | 15     | 500      | 1000     | 850       | 20     | 70%  |

**Levels 5-7 were eased on 2026-12-24** (radius 17 / 15 / 10, shown 800 / 700 / 500 ms, all at 80%): a bot that moves
like a hand with a mouse (`devtools/bot_players/whack.gd`) could not pass level 7 even at its quickest (a third hit). Now
an ordinary hand passes 5 two times in three, a quick one passes 6 every time and 7 one time in three.

**Level 4 was eased on 2026-12-25** (it had 8 decoys and 1000 ms): its decoys are the target's OWN color, told apart only by the dot,
one by one, so 8 of them were harder than level 5's 12 of other colors. An average player passed 1 of 11; now 9 of 10, then 4 of 10 on
level 5 and 1 of 10 on 6.

---

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`show_ms` x0.95 a step (to 320), `interval_min_ms` x0.95 a step (to 300), `interval_max_ms` x0.95 a step (to 600), `num_decoys` +1 a step (to 28). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
there says "This is the top level: the next one is a step harder." The top level is judged like every other (it was exempt and looped silently on a 999-hit quota).

## Gameplay Flow

1. Target appears at a random position (avoiding HUD top area and bottom button bar, plus `radius + 12px` edge padding)
2. Player taps within the target area (`distance_to_center <= radius`) → hit. **On a touchscreen the reach is
   max(radius, ~4.5 mm)** (`_tap_reach`, 2026-12-05): levels 5-7 draw circles of ~3.5 and ~2 mm, too small for a
   fingertip to land on at an 80% pass mark. The targets still shrink on screen; the tap goes to the NEAREST circle in
   reach, so the wider reach never lets a neighbor take it. The mouse keeps the drawn radius.
3. Tap outside the target area → miss (penalty, no target disappears)
4. Target times out if not tapped within `show_ms` → miss penalty, next target scheduled
5. After `corrects_for_next_level` hits: level advance popup, then next level (except at max level — see below)

**Last level (7):** judged and carded like every other level, then played again a step harder after each pass (endless the shared way, see "The top level is endless"); a failed one comes back at the same step. (It used to loop silently on a 999-hit quota with no card and no difficulty increase.)

**Sound effects:**
- Appear: `res://art/sounds/click-2.mp3`
- Hit: `res://art/sounds/tap-1.mp3`
- Miss (out-of-area tap): `res://art/sounds/bump-sound-7.mp3` (no sound played — penalty only, sound suppressed to avoid spam on rapid tapping)
- Wrong (decoy hit / target timeout): `res://art/sounds/swoosh.mp3` (once per mistake event)

**Visual feedback:**
- Green flash at tap position on hit
- Red flash at tap position on miss
- Urgency orange ring around target when >70% of show time elapsed

---

## Scoring

- Hit (in-target tap): `+max(1, 20 - reaction_ms/200)` score, `+10s` time
- Miss (out-of-target tap): `−3` score, `−3s` time
- Timeout (target disappears unhit): `−5` score, `−5s` time
- `game_over_on_zero_score = true`

**Distance metric:** raw pixel distance from tap center to target center, for successful hits only.
- 0 = perfect center hit
- Values up to `radius` (e.g. 0–48 px at level 1)
- Out-of-target taps do not affect the distance average

**Reaction time:** time from target appearance to valid (in-target) tap, in ms. Stored per hit. Mean over last 20 hits used for stats.

---

## Score Row Format

| Index | Field |
|-------|-------|
| 0 | unixtime |
| 1 | score |
| 2 | time_left_sec |
| 3 | times_run |
| 4 | didwin |
| 5 | wasaborted |
| 6 | last_level (POS_SCORE_DIFFICULTY = 6) |
| 7 | mean_reaction_ms (POS_SCORE_MEAN_REACTION_MS = 7) |
| 8 | mean_dist_px (POS_SCORE_MEAN_DIST_PX = 8) |

---

## Stats Screen

- **Scores tab**: Date | Score | Level
- **Speed tab**: grouped by level, shows avg reaction time and avg distance (px)
- **Chart tab**: Score, Avg Reaction Time, Off center (the LOWEST play is the best, `progress_pct_low_is_better`); x-axis toggle available

**Bottom bar in main menu:** help (`h`), mute (`t`), scores (`o`) buttons.

---

## Main Menu

One slider entry:
1. **Difficulty** (1–6) — starting level

---

## The main menu's poster

`scripts/menu_world.gd` (`main.gd` `menu_backdrop()`), REAL 3-D on the shared `scripts/menu_poster3d.gd`: a
WHACK-A-MOLE STALL at a fair at night -- the game's own board is a fairground whack-a-mole box, so the poster is
the stall it stands in (a shooting gallery came first: "why display a shooting range when whack is actually a
whack-a-mole?", the author). A booth with red-and-white striped sides and posts, a HEADER (2026-11-18; the bulbs had
hung in the air in front of the stall, "what is that string of circles"): a lacquered fascia across the posts' tops
in gilt beading, its bulbs chasing in brass sockets set into it; an arched CREST over its middle painted with a
sunburst, bulbs round its arch; a pitched striped roof behind; a cloth VALANCE cut in scallops, red and cream, a gold
braid along their edges and a tassel at each join (`_build_header`, built into the live view too, in front of the
live sides); a back
wall of navy VELVET with painted gold-leaf stars (a weave, darker toward the foot, the leaf worn at the edges) and a
shelf of plush prizes. No header board (the author: "remove the win a prize area to make all else bigger"). In it
THE TABLE: a turf top inside a striped rail, six burrows ringed with soil, its CABINET a piece of furniture standing on
the boards (2026-11-18, round 3: "what does that scoreboard stand on? ... it has the exact same color as the floor" --
the red lacquer front read as more boardwalk): CREAM ENAMEL over grained wood, clear-coated, a black plinth set back
under it (a dark line at the floor), on ONE BOARDWALK (`_deck_tex`, 2026-11-19: weathered silver-brown planks running
away from us, dark gaps, staggered butt joints, nail heads over the joists, a normal map from its height, on a single
`PlaneMesh` -- it had been two overlapping dark boxes with differently scaled grain, which the author saw as "two brown
surfaces ... at orthogonal angles"). The STRIPED SIDES are live only ABOVE THE TABLE (`SIDE_CUT`: they hide the live turf
and mallet there) and baked below it: whole in the live view, their inner faces -- hidden by the cabinet, but live meshes
draw over the picture -- lay over the cabinet front as two maroon wedges connected to nothing (the author's "brown stuff
below the table", 2026-11-19). For the same reason the BUTTONS (dome, rim, target dot) are drawn through `_button_mat` (the
`BUTTON` shader: lit plastic with clearcoat and a faint glow, DISCARDED below the turf's top): a button rising in a front
hole showed through the cabinet front, red lacquered fielded panels in gilt beading either side, gilt rails along its top
and foot, washed by its own spot from the front -- with the SCOREBOARD set in it between the panels -- black glass
recessed in a steel bezel with brass screws, its amber figures live,
counting up ten a hit (2026-11-18; the striped panels read as an empty basket, the lit strip on bare wood as "a brown
rect with a yellow line", the author). The game's own DOMED BUTTONS (their plastic glowing a little in its color, a low key light on the table: they read
dark) pop out of the burrows throwing clods of soil -- the real
ones red with the white center dot, the decoys blue without it -- and a big wooden MALLET (brass-banded head, dark
grip) swings down on each real one (a burst of stars, the button knocked down), lifts and travels to the next --
raised no higher than `LIFT_MAX` (22 degrees), its head kept under the valance's scallops: at 38 it rose into the
fabric over the front row and passed through it (2026-11-20) -- never touching a decoy, which sinks back on its own (`HIT_EVERY` 1.35 s).

THE FAIR BEHIND fills the sky over the stall (2026-11-18; it was an empty black band): a night sky (deep blue to a
warm violet glow over the rides) with its stars as real points (stars in the stretched sky texture swam as smears),
a big FERRIS WHEEL at the left -- steel rims, spokes, a hub, A-frame legs, gondolas hanging plumb, bulbs, and a neon
tube along its rim (the inner neon rings read as flat circles) -- TURNING slowly (2026-11-18, "can the big wheel
turn?"), its gondolas kept plumb as they go round (`_wheel`, `_gondolas`) -- a CAROUSEL at the right with a peaked striped roof, a
scalloped skirt, a crown of bulbs and a lit drum, far stalls with lit windows and striped tops, and the neighbor
stalls with their strings of bulbs at the sides. (Strings of bulbs across the sky were tried: near the camera they
swam as big blurs behind the title.)
The booth and the table's body are baked WITH A CLEAR SKY (`_bake_alpha`); THE FAIR IS ITS OWN LIVE 3-D VIEW BEHIND
THE PICTURE (`_fair_vp`, the same camera, stopped while the menu is hidden), so the wheel turns behind everything that
stands in front of it; the turf top (the buttons come up THROUGH it), burrows, buttons, soil, mallet, stars and the
scoreboard's figures are live. ONE PICTURE PER PLATFORM (`menu_booth.webp` for a phone,
`menu_booth_d.webp` for a desktop; `devtools/make_menu_bake.gd ... mobile|desktop`): a desktop's menu leaves the
poster a short band, so its camera stands further back and sees the whole stall -- with the phone's camera the
panel hid the table. Made up, never the board.

**The Ferris wheel stands clear of the words** (2026-12-28): it turned right behind the name; it is lower, at the left (`WHEEL_C`), and a soft dark lies behind the name and the line under it.

## The chooser tile

**The tile is drawn in real 3-D since 2026-12-11** (the author: the old one was "unimaginative ... one ball and a hammer both
big enough so visible in small"; approved that day): `devtools/probe_whack_tile.gd` renders it in real 3-D, SEEN FROM THE SIDE (a view from above was "wrong ... the hammer
looks like its not going to hit"): TWO domed buttons with white dots risen from their burrows -- the red one under the mallet, a blue one at the right -- well forward on
turf that runs back to a soft horizon, fading into the night sky there (depth fog; the striped rail that ended it looked
bad small, the author); the big wooden mallet with brass bands (1.8x: "make the hammer bigger", twice) RAISED and on its way down -- the
hand low at the right, the handle rising to the head at the top, its face toward the button along the arc it will come
down, tapered trails over the top where it came from; behind, against open sky, the fair at night (2-D under the 3-D: a
BIG Ferris wheel of bulbs, faint and partly off the left edge (small, it was lost behind the mallet, then beside it
read as what the mallet would hit), bunting, soft
lights) into `devtools/thumb_preview/whack.png`, copied over `art/game_screen_200.png`.

## Shared System Notes

See `docs/scores_and_charts.md` for details on:
- Chart tab design and x-axis toggle
- `score_was_changed` save gate
- Per-level saves: `save_score` is called at each level completion so the speed table shows all levels played within a session, not just the final one
- Monotonic mode, % Correct column

---

## Score feedback

Every scoring event puts a floating number where it happened: green `+n` for a hit, red `-n` for a
mistake. The flash that was already there says *something* happened; the number says what it cost,
which is the part the player is trying to learn.

| event | shown | why |
|---|---|---|
| hit | `+max(1, 20 - reaction_ms / 200)` | at the tap, so it also reads as accuracy feedback |
| decoy tapped | `-5` | at the tap |
| tap on empty space during a live round | `-3` | at the tap |
| real target left to expire | `-5` | at the target's last position, captured before it is cleared |
| empty round survived without a tap | `+NO_TARGET_REWARD` (5) | at the centroid of the decoys the player left alone |
| empty round in which the player tapped anything | nothing | see below |

Waiting out a round with no real target is the one correct decision the game used to pay nothing
for: letting a real target expire costs 5 and tapping a decoy costs 5, but tapping nothing when
there was nothing to tap scored zero either way, so patience was never worth anything.

The reward is gated on `_round_was_tapped`, set by **any** tap in the round, not just a penalized
one:

- Gating it on the *penalty* instead would make a tapped decoy net out to zero — pay 5, get 5 back
  — silently refunding a wrong tap. That was the first version of this and it was wrong.
- Tapping bare grass in an empty round is free by design (`_on_draw_area_input` deliberately
  charges nothing when there is no real target), but it is still not *waiting*, so it must not earn
  the reward either. Score change for that round: zero.

### No round is ever empty

A round with no real target *and* no decoys puts nothing on the screen at all. Level 1 shipped able
to produce one — `no_real_chance: 0.1` against `num_decoys: 0`, measured at **9.8% of level-1
rounds** — and nobody ever noticed, because a contentless round is indistinguishable from the gap
between rounds: 2000 ms of nothing, against an inter-round gap that is already 700–1500 ms. It had
no consequence, so it read as a slightly slow round. The wait-it-out reward would have given it
one, paying 5 points for sitting through a blank screen with no decision in it.

Two changes, because either alone is insufficient:

- level 1's `no_real_chance` is `0.0`, which is what a level with no decoys has to be;
- `_spawn_round()` forces `_round_has_real` back on for an **organic** round that would otherwise
  contain nothing.

The guard has to sit **before** the `if _round_has_real:` block that places the target. Putting it
lower down, beside the decoy count, is too late to bring a target back — the flag flips and nothing
reads it again. That version looked right, passed the plain run, and was pure dead code; a config
seeded to 50% empty still produced 982 blank rounds out of 2000. It only counts as a guard if it
holds with the config broken.

It skips staged rounds (`forced != null`) so the tutorial keeps full control of what it shows —
its empty-round lesson deliberately stages `real: false` with two decoys.

Because every level that can produce an empty round has decoys, the reward's anchor is always the
decoy centroid in practice; the playfield-center fallback is defensive only.

`_round_was_tapped` is set in `_on_draw_area_input` just after the `_round_active` check, so it
covers every tap through one line. It sits **below** the `tutorial_ignore_taps` guard, which is
what you want: a tap swallowed during a watch-only tutorial step never happened as far as the game
is concerned, and so does not cost the player the reward.

`_pops` holds `{pos, text, color, age}`; the level ages them and `draw_area.gd` draws them rising
`POP_RISE_PX` over `POP_LIFE_SEC` and fading on `1 - t²` so the number holds long enough to read
before it goes.

Two details that matter:

- They are aged **above** the `game.paused()` guard, like the tap flash, so a caption freezing the
  game does not leave a number stuck on screen.
- They are drawn **last**, over the targets, with a dark backing stroke. These land on the
  playfield — as often as not on top of a saturated circle — and a thin colored glyph on a
  saturated circle is unreadable.

---

## Passing a level

Finishing a level's rounds is not the same as passing it. `Level._level_done()` measures the accuracy of
the level just played — `game.session_pct_correct()` over that level's own `corrects`/`mistakes` —
against a bar that rises with the level:

```
need = mini(55 + 5 * (level - 1), 75)
```

Below it the SAME level comes round again; at or above it, the next one. The gate's result is
`game.need_to_increase_level`, which `new_game()` feeds to its own `level = min(level + 1, max_difficulty)`.

Before this, `need_to_increase_level` was set to `true` unconditionally — finishing the rounds WAS
passing, so a player could get every single answer wrong and still be moved up, which made the
accuracy on the summary card decorative.

The bar is stated to the player as "at least NN%", so the test is `>=`. The last level is judged the same way
(it was exempt until 2026-12-05 and went straight on with no card): it is endless, a step harder after every pass, so a
poor run must not count as one. Its card ends "This is the top level: the next one is a step harder." The level card
says "Typical reaction: 0.45 s" and the accuracy (it said "Avg reaction: N ms" and "Avg distance: N px").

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
`new_game()` clears `game.corrects`, `game.mistakes` and `_reaction_times` and `_accuracies` on **every** level start, not
just `if from_scratch`.

The counters matter twice over. The visible half is the HUD still showing the failed attempt's
tally. The half that decides the game is that the GATE reads them — a replay which inherited the
misses that failed the level could not pass it even played perfectly. The two measurement lists are the same argument applied to the card's "Avg reaction" and "Avg distance" rows, and to the score row `main.gd` saves.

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
  of `Level._level_done()`, before anything is emitted.
- The VISIBLE score keeps showing what the player played with while the summary card is up:
  watching the number drop out from under a summary you are still reading is alarming. The visible
  rollback lands in `new_game()`, behind `_rollback_score_on_next_level`, when Continue is pressed.

Only the failed level's points go back; everything earned in levels already passed is untouched.

## Tutorial

`whack/scripts/tutorial.gd`, registered in `MainCfg.tutorials`, level 1. Thirteen steps.

It exists because "avoid the decoys" does not tell a player what a decoy looks like, and one kind
is genuinely indistinguishable by color. The order is chosen by how much each mistake costs:

1. **A decoy can share the target's color.** `_spawn_round()` gives decoys
   `"draw_dot": not round_same_color`, while the real target is always `"draw_dot": true`. In a
   same-color round the white center dot is the *only* difference. Taught last of the decoy kinds,
   after color has been established, so the dot lands as the rule that always works.
2. **Not every round has a target.** `no_real_chance` is 0.1 at level 1 and 0.2 at level 2. Tapping
   a decoy costs 5 points and a mistake; waiting costs nothing.
3. **Differently-colored decoys** — the default blue, and the five-color palette — come first,
   because they are the easy case and set up the harder one.
4. **The dot is an aiming guide**, not decoration: accuracy is scored as distance from the center.

### The countdown ring

The ring is the thing nobody notices until it has cost them: a target that expires is scored
exactly like tapping the wrong thing (`_on_round_timeout()` takes the same -5 and mistake as
`_on_decoy_hit()`), and nothing on screen says so.

Teaching it needs the countdown **stopped part-way**, which is what `half_gone` is for. `_process()`
fires it once per round as the window passes its midpoint; the step that follows is a *talking*
step, so the game freezes with the ring visibly half closed and the coach can point at it. Measured
across runs, that step opens with the ring at exactly 50%.

The round is given `"show_ms": 7000.0` so the ring depletes at a readable pace rather than the
level's two seconds, and so half a window is still a comfortable amount of time to take the target
afterwards. `_round_window()` is what both the timeout and the drawn arc read, so an overridden
window cannot make the arc disagree with when the round actually ends.

### Two steps, not one, for anything that ends by itself

The empty-round lesson was first written as a single doing step: explain and wait for
`round_gone`. The caption disappeared the moment the round expired, which was before it could be
read. Anything the game ends on its own now gets a frozen step to explain it and a short doing step
to watch it happen. The same shape is used for the ring.

### Caption and circles arrive together

`tutorial_stage_now()` spawns the round inside the step's `setup`, which the runner calls *before*
the step opens. Queueing it instead left the circles to appear on the level's normal 700-1500 ms
gap, so the caption described things that were not on screen yet — and then jumped, because
`keep_clear` only had something to avoid once they arrived. Both faults were the same fault.

That also made the two `await round_shown` steps pointless: with the round already up the event
fires during setup, and the step would flash past unseen. They were folded into the steps that
follow, taking the tutorial from 16 steps to 15.

**`tutorial_stage_now()` replaces whatever is on screen** rather than queueing behind it, and
**`tutorial_only_staged` stops the level scheduling its own rounds.** Together they are what keep a
step talking about the round it is actually showing. `new_game()` queues one
immediately and so does every hit, and one of those could land in the gap between two steps: an
unstaged round, with no band, which then blocked the staged one because a round was already active.
The visible symptoms were worse than they first looked. At level 1 `num_decoys` is 0, so an
unstaged round has **no decoys and a fresh random position** — during the "decoys are not always
blue" step the decoys would vanish and the target reappear somewhere else, and the countdown step's
target would jump part way through. In the harness it had shown up only as an occasional caption
reposition, one run in four, which badly understated it: the harness was watching the caption, not
asking whether the round stayed put.

### Taps are ignored while the coach says "watch"

`level.tutorial_ignore_taps` swallows taps for the length of the "watch the ring" step, and the
next step's setup clears it.

The step also carries `"watch_only": true`, and deliberately **no `spot`**. A doing step normally
leaves the board undimmed and live, so it invited the very tap that breaks it. Dimming alone was
not enough: a spotlight punches a bright hole in the dim and frames it, which is how the app says
"act here". The round has a single circle on a dimmed board, so nothing needs pointing at — the
same treatment as the "SAME orange" step.

Measured mid-step against that step, which is the one it should resemble:

| | step 6 "SAME orange" | step 8 "watch the ring" |
|---|---|---|
| spotlight | none | none |
| holes punched in the dim | 0 | 0 |
| dim blocks input | yes | yes |
| a tap does anything | no | no |
| footer | "tap to continue" | "watch" |

The only remaining difference is that the board keeps running, which is the entire point of the
step.

The two guards cover different layers, deliberately. The dim stops a real finger reaching the
board; `tutorial_ignore_taps` stops anything that gets past it — and the flag is the one the
harness can exercise, since a probe calling `_on_draw_area_input()` directly never touches the
overlay.

This makes that step behave like every talking step, where the board already ignores taps because
`_on_draw_area_input()` returns early on `game.paused()` — measured: `tap_registers=false` on a
talking step with a target plainly on screen. The watch step is the only *doing* step that asks the
player not to act, which is why it is the only one needing the flag. Since a tap there now does
nothing, exactly as on a frozen step, the caption does not tell the player not to tap.

Without it the step is a dead end reachable by doing the one thing the tutorial has just spent four
steps training the player to do. Hitting that target ends the round, so the ring never reaches its
halfway mark and `half_gone` never arrives. Seeded and measured with a harness that taps on every
frame of every step: **60 s** stuck on that step (the runner's escape hatch firing), against 4.0 s
for the longest step with the guard in place — and that 4.0 s is the empty round's own window, not
an escape.

### A missed target is not a dead end

`level.tutorial_retry_spec` holds a round the coach wants back if it expires; `_on_round_timeout()`
re-stages it instead of scheduling a normal one.

The countdown lesson is the only `hit_target` step whose round can expire — every other one is
staged with `tutorial_no_timeout`, so it waits indefinitely. This one has to let the ring actually
run out, which means the player can miss it, and the step is waiting for a hit: a miss left nothing
to hit and nothing to satisfy the step. Re-staging turns the miss into part of the lesson, which is
the right answer anyway — the point of the step is that a target you let expire is gone.

The spec is armed by that step's setup and cleared by the next one, so the empty-round lesson,
which depends on a round expiring and staying gone, is not affected. Measured: armed on step 10,
clear on 11, 12 and 13, and clear after teardown along with `tutorial_ignore_taps` and
`tutorial_only_staged`. Waiting 11.7 s without tapping — well past the 7 s window — leaves
`round_active=true` with a target present.

### The tutorial must not finish the level

`_on_hit()` skips `_level_done()` while `game.tutorial_mode` is set. Level 1 needs 5 hits and the
coach asks for exactly 5, so the last lesson landed on the level-done popup — and that popup is a
visible screen, which means `game.paused()`, which means the empty round the coach was waiting on
could never reach its window. The step hung until its 30 s escape and the player saw two decoys
sitting there doing nothing.

Worth noting how it presented: nothing about the symptom pointed at hit counting. The runner's
own diagnostic is what named it, reporting `screens:level_done` on a step that had no business
being frozen.

### The tap ring

`_flash_at()` marks where a tap landed. Its fade runs **above** the `game.paused()` guard in
`_process()`: below it, a caption freezing the game froze the ring too, so it sat at full strength
into the next step. It is an acknowledgement of a tap that has already been scored and has no
reason to wait for the game. `FLASH_FADE_PER_SEC` is 12 (was 2.5, which lasted 400 ms), and
`_spawn_round()` clears it outright so it can never overlap a new round. Measured at 60 fps
including across the frozen step: at most 33 ms.

### How the rounds are staged

The game would only produce "a real target beside two same-colored decoys" by luck, so the coach
queues them: `level.tutorial_rounds` holds specs of the form
`{"real": bool, "decoys": int, "mode": "blue" | "multi" | "same"}`, consumed one per `_spawn_round()`
and inert when empty.

A spec may also carry `"band": [min, max]`, a fraction of the playable height, which
`_try_random_pos()` uses to confine that round's circles. Every staged round uses `[0.68, 1.0]`.

This is not cosmetic. With circles free to spawn anywhere they can span the whole field, and the
caption then has nowhere to go — measured, a decoy ended up 59% buried. Lowering the band helps
only gradually, because a caption at the top of the screen is tall enough to reach a long way down:
49% at `0.42`, 46% at `0.55`, and 13% worst-of-ten at `0.68`, with nothing ever crossing the 50%
at which `_follow_keep_clear()` would re-place the caption. The real target is never covered at all
— `SPOT_COST_WEIGHT` already pushes the caption off whatever is spotlighted; it is the decoys that
need the band. The closing step tells the player real targets use the whole screen.

`level.tutorial_no_timeout` holds a round on screen while the coach talks about it. It is switched
**off** for the last lesson, which can only be taught by letting an empty round expire —
`_on_round_timeout()` is what emits `round_gone`.

Both are cleared by `main.gd::_restore_tutorial_globals()`, which also runs from `_exit_tree()`, so
leaving mid-tutorial cannot leave staged rounds or a frozen timeout in a real session.

### Notifications

`round_shown`, `hit_target`, `hit_decoy`, `round_gone`, `half_gone` — all fired where the level
already knew something had happened, and all no-ops outside tutorial mode.

### Verified

The headless harness walks all 13 steps in order and confirms the teardown: rounds queued 0,
`tutorial_no_timeout` false, `tutorial_mode` false, `starting_level` restored.

It also measures, every frame: the caption against every circle, the ring as each step opens, and
**whether the round changes under a step** — the target moving or a decoy disappearing while one
caption is up. Across runs: 13 steps, 0 target jumps mid-step, 0 decoys vanishing mid-step, 0
caption repositions, no circle outside the staged band, the ring frozen at 50%, the caption
overlapping nothing, no doing step ever frozen, and the empty round expiring on its own 4000 ms
window rather than on the step's 30 s escape.

A second harness plays an impatient player, tapping the target on every frame of every step
whatever the coach asked for: all 13 steps still complete, longest step 4.0 s.

## The board, from above

`whack/scripts/board_backdrop.gd` (`WhackBoardBackdrop`), attached to the level's `Background` node
in place of the tiled `res://art/grass.png` that every screen in the app used to wear.

It is a **fairground whack-a-mole box looked down into at night**, a RAY-MARCHED PICTURE since 2026-12-28 (`art/board_m.webp`, `board_d.webp`, `devtools/make_whack_board.py`, `devtools/scenes/whack_board.glsl`; the author: "can we improve
the game board?"; it was a shader's painted turf in a padded bolster): grass of real blades, mown in stripes, a barber's roll of red and cream round it with brass and bulbs, a star in each corner, and what a fair drops lying along
the edges only: daisies, popcorn, confetti, two torn tickets. The counters and the level's name stand on the stall's front board above the box (`TOP_M` / `TOP_D`). Live over it (`draw`): THE BULBS' LIGHT goes slowly round, and runs once
after a hit (`cheer`); the bulbs' places follow the picture's own rule (`_place`), so the rail's width, the bulbs' step and the top are the same numbers in both files.

**The mallet** (`draw_area.gd` `swing`, `art/mallet.webp`, 8 frames) comes down on whatever is tapped, stars fly off a right one, and targets that go SINK back into their burrows (`SINKS` 0.24 s) instead of vanishing. All of it is over
before the next round, and none of it changes when a target can be hit.

The targets' holes stay `SIDE_MARGIN` (36) clear of the rail (`level.gd`).

**No earth patches** (2026-11-12): scattered over the turf with nothing ever coming out of them, they read
as "strange unrelated rocks" and were removed. The soil is now THROWN UP BY EACH TARGET as it appears
(`draw_area.gd`): eight sculpted clods of fresh soil, at irregular angles and distances PAST the
countdown ring, scattering a little and fading within the first 35% of the target's life. Ragged
lumps, never discs (a filled circle here is a target); spaced evenly they made a spiky ring, like a
gear.

**Top-down, because that is how the game is seen.** The targets are circles lying on a surface with
a countdown ring around each; there is no horizon and no depth in this game, so a backdrop with a
horizon in it is a different picture from the one being played.

Two earlier attempts, both worth not repeating:

- **A shooting range** — concentric rings and crosshairs at 3% alpha. Technically on-topic, and
  wallpaper: a dark screen with some faint lines on it. Faintness is not what keeps scenery out of a
  game's way.
- **The same stall from the SIDE** — awning overhead, posts at the sides, earth along the bottom. It
  read well as a picture and it was the wrong projection: a booth seen side-on behind targets that
  are lying flat.

**Units, not pixels.** Every number in `board_backdrop.gd` is in the project's own units: the window
stretches `canvas_items` from a 680x788 viewport, so the board is 680 units wide on a desktop and on
a phone alike and none of the drawing needs to know what it is being displayed on.

**`_k()` is not correcting for a coordinate difference** — there isn't one. It corrects for APPARENT
size: 20 units of rail that frame the board in a desktop window are a hairline on a phone held at
arm's length. It is the same adjustment every font in this app makes (`36 if is_mobile() else 22`),
applied to scenery instead of type. It returns 1.75 on mobile, and the bolster and its stripes take it.

What keeps it clear of the game is placement and shape:

- **Nothing filled and circular.** A filled circle on this board is a target and the player is being
  timed against it. The clods are irregular; the lamp is a soft
  texture.
- **The middle is the quietest part.** The bolster is at the edges, and the
  center carries the lamp pool and the mown bands and nothing else.
- **Nothing moves fast.** The lamp breathes over five seconds and the pollen drifts. A sweep or a
  flash would pull the eye at exactly the moment the game is measuring where it went.

It lives whether or not the game is running — it is the room, not the round — so the tick sits above
the pause guard in `_process`, next to the tap flash.

The HUD's level label had to change with it: it was a 63%-alpha yellow, which is unreadable over a
drawn board. `generic_game_hud.show_level_label()` now sets it fully opaque, in the app's prose face
and accent, with a dark outline — a shared fix, since every game's board is getting drawn.

## The level briefing

Every level changes the target's size, how long it stays, the gap between targets, how many decoys
come with it and how many hits pass the level. **None of it was ever said.** The player met a
smaller, faster, more crowded board with no warning and had to work out what had changed from the
way it felt.

`new_game()` now ends with the shared briefing card (`show_game_popup`, the BRIEFING tone), and
`_begin_play()` — the schedule, `level_is_ready`, `started_playing` — waits for it to close. That
ordering matters: `started_playing` is what sets `game.playing` and restarts the session clock, so
starting play with the card up would run the clock while the player is reading.

```
Level 3
Target: Medium
On screen: 1.4 s
Decoys: 2
Rounds: 4 x 5
Pass mark: 70%
```

Two things it deliberately does NOT say. The **radius in pixels** is a number the player cannot act
on and cannot picture, and it told them nothing that looking at the first target would not; it is
`Big` / `Medium` / `Small`, cut against the actual table (38, 30, 25, 20, 17, 15, 10) two / two /
three. The **gap between targets** was a range of two decimals describing something the player
experiences as rhythm — it read as noise on a card meant to be taken in at a glance.

## Presentations, rounds, levels

Three things, and they are three different things:

| | |
|---|---|
| a **presentation** | one target shown — hit, missed, or correctly left alone |
| a **round** | `num_targets_in_round` presentations, closed by a short panel |
| a **level** | `num_rounds` rounds, judged as a whole by the accuracy gate |

`_end_of_target()` is the single door both endings of a presentation go through — `_on_hit` and
`_on_round_timeout` — so the level's length is counted in one place.

**The middle term used to be missing.** `rounds` in the config meant presentations, so `num_rounds`
did not exist and the value that was there was named for something it was not. Now 4 rounds of 5 is
20 presentations a level, with the "Round N of Level M completed" panel at each boundary — the one
place `num_rounds` is visible to a player, and without it the value would divide the level into
parts nobody could see.

Two cards close through `_on_game_popup_closed()`, because `sig_game_popup_closed` is global: the
level briefing before play starts, and the between-rounds panel during it. `_waiting_after_round`
is what tells them apart.

It used to end on a count of HITS (`hits_to_complete`), which is two problems. A level **always
ended on a hit** and so could not be failed however many were missed on the way — the same defect
polkadots had to be fixed for. And the levels were wildly uneven: 5 hits at level 1, 30 at level 4,
15 at level 5.

`pass_pct` now lives in the level table too, instead of the formula `mini(55 + 5 * (level - 1), 75)`
the gate was using. A level is 20 presentations, so the only scores that exist are multiples of 5,
and the table's values (60, 60, 70, 70, 75, 75, 70) land exactly on them; the formula's 55 and 65
did not.

**The speed average counts only hits.** `_reaction_times` is appended in `_on_hit` and nowhere else,
which is what keeps it honest: a round with no real target in it is one the player is *supposed* to
leave alone, and folding it in would enter the full show time — by definition the worst possible
reaction — for doing exactly the right thing. A missed real target is left out for the same reason.
The accuracy gate does count those rounds; correctly ignoring one IS a correct answer.

On the last level the briefing adds "The top level: each pass makes the next one a step harder."

The tutorial is exempt: its session is one continuous lesson whose rounds are staged by the coach,
so a briefing card in front of it would land on a caption.

## What this game measures

Session records are the v6 named-dictionary format (see `scripts/generic_game_util.gd`
and `scripts/session_stats.gd`). Metrics reset centrally in `reset(from_scratch)`.

Response times are handed to the shared session record as a whole distribution, not just a mean: `game.record_times()` in `main.gd::get_game_score()` stores spread, median, within-session slope and lapse count beside the mean. The spread is the point — it moves before the mean does.

Accuracy is stored as four counts, not a percentage: `game.record_answer(said_yes, was_yes)` at the decision point. A percentage cannot separate how well the player tells the cases apart from how willing they are to say yes, and someone compensating for a slip by guessing more holds the percentage steady while both hits and false alarms rise. Unanswered trials go to `record_no_answer()` and never into the four counts — no decision was made, so calling it a "no" would invent one.

All four outcomes map exactly: a real target tapped, a decoy tapped, a real target left to expire, and a decoy-only round survived by touching nothing. That makes the decoys a measure of holding back, which a mean reaction time cannot show.

**Its times are under the `react` prefix, not `rt`** — a reaction is not an answer — and for a
while nothing in the stats screens knew those names, so the one game in the app that is purely
about reaction time had NO Summary rows at all and its category could never hear from it.
`StatsOverview.METRICS` and `GameInstrument.SUMMARY_ROWS` carry `react_cv` and `react_mean` now.

**Accuracy is DERIVED here.** This game keeps the four counts and no `pct_correct`, so
`GameInstrument._derive_pct_correct()` fills it in from tp/tn/fp/fn with `no_answer` in the
denominator. Without that it showed Answer time and Unevenness (then called Speed and Steadiness)
and no Accuracy, which is the number it is most about.

Note the one case where not answering is CORRECT: a round with no real target where the player
held back is `record_answer(false, false)` — a true negative — not a missing answer. The two
falses mean different things, and this game never calls `record_no_answer()`.

## Sounds

A FESTIVAL ambient (`whack_ambient.ogg`, `devtools/make_ambient_sounds.py`: a crowd talking, a calliope waltz from a stand nearby, now and then a cheer, the bell of a high striker, a balloon; it was a slow pad of drifting chords) plays while the board is up (`main.gd` `show_level`, -6 dB) and stops at the menu (`show_main_menu`). The game had no ambient before.

Made for this game by `devtools/make_action_sounds.py` (synthesized, seeded; names in code kept): `hit` a bonk, `miss` a whiff, `appear` a pop as a target comes up, `wrong` a soft low note for a target left to expire. They replaced a tap, a bump, a click and a swoosh.

## Look (2026-10)

- Targets are PADDED BUTTONS rising out of a burrow, sculpted (2026-12-24, `draw_area.gd`, `devtools/make_whack_things.py`): torn
  earth and turf round a hole, the button in its color, the white stud. The button is FLAT ON TOP with a rounded shoulder, so its
  shine is a CRESCENT along the upper left -- never a pale round spot, which looked like the white stud that marks the real target.

**The poster's speed (2026-12-24)**: the fair behind the stall is a second live view of little solids; they are joined into one mesh
per kind of material (`scripts/mesh_gather.gd`) and that view is smoothed 2x, not 4x: 632 -> 171 draws a frame, 15 -> 13 ms.

**A play lost to the clock (2026-12-24)** is saved the moment it ends, once, as not passed. It was not saved until the player went back to
the menu, and then as a level they had left. A level where nothing was right is kept as THAT level; it was filed under the one below.
