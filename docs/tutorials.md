# Tutorial mode

A tutorial plays the **real game**, with the real rules, while a coach bubble speaks over it —
freezing the board while it talks, spotlighting what it is talking about, and waiting for the
player to actually perform each action. Nothing done in a tutorial reaches the scores.

It exists because the written instructions were not working: every game teaches itself with one
wall of text (`game.set_instructions`), shown once, never demonstrated and never practiced. The
player's first action in a game was also their first scored action.

---

## The non-scoring guarantee

This is the load-bearing part. All of it lives in `scripts/generic_game_util.gd`.

`GenericGameUtil.tutorial_mode` guards **every** write in that file:

| Guarded | Why it needs guarding |
|---|---|
| `save_score` | the end-of-level write, and its `BE.upload_game_score` |
| `save_ongoing_score` | the 60 s autosave, polled by all 33 games' `_on_game_tick_timeout` |
| `clear_ongoing_score` | writes `[]` — would **erase** a real session still in progress |
| `convert_ongoing_score_to_permanent` | promotes a *pre-existing* ongoing row, so it would commit and upload the player's last unfinished real session |
| `_write_new_best_flag` | the "unviewed new best" marker |
| `save_settings` | carries `times_run` and `shown_instructions` |
| `times_run += 1` in `reset(true)` | stamped into every future score row |

Guarding at this single choke point is what makes the guarantee cheap: **no game's `main.gd` has
to know about it.** Backend uploads need no separate handling either — `BE.upload_game_score` is
only ever called from inside `save_score` and `convert_ongoing_score_to_permanent`, and the
login-time bulk upload only reads `scores_v5_*`, which is never written.

`begin_tutorial()` / `end_tutorial()` snapshot and restore the in-memory session state a tutorial
mutates (`_TUTORIAL_SAVED_VARS`), so a player who takes a tutorial half-way through a real session
gets that session back untouched. **Anything a game keeps outside the `GenericGameUtil` instance
is not covered** — e.g. `DinoG.starting_level_id` — and must be saved and restored by hand in the
game's `start_tutorial` / `_on_tutorial_done`.

`TutorialRunner` owns this lifecycle: `run()` calls `begin_tutorial()` if needed, and `_finish()`
*and* `_exit_tree()` call `end_tutorial()`. Tearing the overlay down some other way (scene change,
chooser back-out) therefore cannot leave `tutorial_mode` stuck true — which would silently
suppress the player's real scores from then on.

---

## The freeze

One line does the work:

```gdscript
MainGlobals.set_visible("tutorial", true)   # -> game.paused() == true
```

Every game's `_can_play()` already checks `game.paused()`, and so does the HUD countdown
(`scripts/generic_game_hud.gd`), so this freezes the board **and** the level clock in any of the
37 games without touching them. `paused()` accumulates `_total_paused_ms`, so `game_time`-based
deadlines resume without jumping.

The runner registers this only while the coach is **talking**, and clears it while the player is
**acting**.

---

## Step schema

`{game}/scripts/tutorial.gd` exposes:

```gdscript
static func tutorial_level_id() -> int
static func steps(level: Node, game) -> Array
```

Each step is a Dictionary:

| Key | Meaning |
|---|---|
| `text` | the caption (required). A String, **or a Callable returning one**, evaluated when the step opens |
| `title` | optional heading; also accepts a Callable. **On step 0 it is drawn larger** — see "The opening heading names the game" |
| `spot` | `Rect2`, `Vector2`, a `Control`, a `Node2D`, or a **`Callable` returning one**. Use a Callable for anything that moves or is recreated — it is re-evaluated every frame |
| `spot_radius` | radius used when `spot` resolves to a point (default 60) |
| `spot_pad` | how much to inflate the box (default 10) |
| `await` | omitted = **talking**: frozen, tap to continue. `"event"` = **doing**: the game runs until `game.tutorial_notify("event")`. `{"event": "x", "timeout": 12.0}` adds an escape hatch |
| `hint_after` | seconds of no progress before `hint` is appended to the caption |
| `hint` | the nudge line |
| `setup` | `Callable` run before the step, to stage the situation the step needs to teach. It may cause the very event the step waits for — that is recognized, not lost |
| `keep_clear` | zones this step's caption must try not to cover — same accepted types as `spot`, in a list. Overrides `runner.keep_clear` for the length of the step; omit to inherit it |
| `watch_only` | a DOING step where the player should watch, not act. The board keeps running — it has to, for the thing being watched to happen — but the step dims and swallows input like a talking step, and its spotlight drops the pulse for a steady frame, so it *looks* as inert as it behaves |
| `undimmed` | with `watch_only`: no dark veil. For a step where the whole scene is what has to be watched (Pickpocket: follow the ball) |
| `demo_path` | `Callable` returning screen points; the overlay traces them with a drawn pointing hand, then walks a dot along the same route, to *show* a gesture instead of describing it |
| `demo_hand` | a `Callable(elapsed_sec)` returning `{"pos", "lift", "path"}` (`lift` 0..1, so coming off the glass can be animated rather than snapped), plus optional `badge` / `badge_alpha` / `badge_good` for a short-lived announcement box opposite the caption — the step drives the finger itself every frame, including lifting it off the surface. For acting out a *timed* gesture with pauses of a specific length; `demo_path` only animates a fixed route on the runner's clock |
| `advance_when` | `Callable` returning bool, polled each frame: the step ends itself when it returns true. For a demonstration the player is meant to watch — requiring a tap to get past an animation, or chopping it into tap-gated pieces, destroys the timing it exists to convey. A tap still skips it |

Steps with no `await` freeze the game and dim everything but the spotlight. Steps with an `await`
let the player play: no dim, just a pulsing outline, and input passes straight through.

**A doing step that asks the player to watch needs `watch_only`.** A step with an `await` normally
lets the player play: no dim, input passes through. That is exactly wrong when the step is waiting
for something to happen *to* the board rather than for the player to act — the board looks live and
invites the tap that breaks it. Whack's countdown lesson is the case: hitting the target ends the
round, so the ring never reaches halfway and the awaited event never arrives, a dead end reached by
doing the very thing the tutorial just taught. Verified by measurement: a doing step normally leaves
the dim non-blocking, and `watch_only` puts it back to blocking exactly as on a talking step.

**A `watch_only` step should carry no `spot`.** A spotlight punches a bright hole in the dim and
frames it, and that framing is how the app says "act here" — wrong for a step asking the player to
watch. Whack's countdown lesson still read as an invitation to tap with the spotlight on, even
though the tap did nothing. Dim everything evenly, as a talking step does, and let the caption name
the subject; if the step needs a spotlight to be understood at all, it probably wants to be two
steps.

**It also needs a footer.** `_update_footer()` writes "tap to continue" only while `_blocking`, so
a watch-only step came out blank — a dimmed board, a caption, and no affordance anywhere, which
leaves the game itself as the only thing that looks actionable. That is the tap the step exists to
prevent. It says "watch" instead.

Guard the game side as well. The dim stops a finger; it does not stop anything already inside the
level, and a harness that calls the level's input handler directly bypasses the overlay entirely —
so the layer the tests can actually exercise is the game's own flag, not the overlay.

**A step waiting for the player to act on something that can disappear needs a way back.** If the
thing times out, the awaited event can never arrive and the step is a dead end — the `timeout`
escape hatch turns it into a long stall rather than a hang, which is not the same as working.
Whack's countdown lesson re-stages the same round when it expires, so there is always something to
act on; the miss becomes part of the lesson instead of the end of it.

**Always give a `timeout` to a doing step that waits on the game rather than the player** (e.g.
"a card appeared"). Without one, a missed notify strands the player forever.

**Quote the game's own state rather than paraphrasing it.** This is what the Callable form of
`text` is for. Aliens once announced "this one matches the pass" over a blue alien while the gate
plainly said GREEN: a NOT pass was in play, and `_gate_wants()` returns `matches != deny`, so the
gate *wanted* an alien that did not match. The captions now read the live pass out of the level
(`_pass_label`) and quote it in every line that talks about matching, so caption and screen cannot
disagree. If a caption asserts something about the game state, prefer reading that state.

**Demo timing lives in named constants** (`_DEMO_DRAW_SEC`, `_DEMO_GAP_SEC`, `_DEMO_WALK_SEC`,
`_DEMO_REST_SEC`). Every `demo_path` game therefore animates at one
identical speed by construction rather than by coincidence — which is the whole point, since wolves
and storm sit next to each other in the same category and a mismatch reads as a bug. Current cycle:
hand traces in 1.25 s, a 0.25 s beat, the character walks it in 1.25 s, 0.55 s rest — 3.30 s in
all, down from 4.60 s.

**A demo path must start when the STEP does.** `_pulse` is a free-running clock shared with the
spotlight pulse, so `fmod(_pulse, cycle)` put the hand wherever that clock happened to be when the
step opened — after a few seconds of reading earlier captions it opened at t≈1.6, past the hand
phase entirely, so the first thing the player saw was the dot already most of the way along the
route, and only the *second* cycle started from the character. `_demo_t0` is stamped in
`_update_demo_path()` (which runs once per step entry) and the phase is measured from it, so every
demo opens at the start of its path. The spotlight keeps the uninterrupted `_pulse` it needs.

Note that `_update_demo_path()` runs **only** on step entry, so a `demo_path` Callable that needs
live board state must be able to answer then — if it returns empty at that moment there is no hand
for the whole step, and nothing re-asks.

**Do not tap-gate a lesson about timing.** Crack's practice half was four doing steps — inhale,
freeze and talk, exhale, freeze and talk. The game judges four durations *in a row*, so freezing
the board between them destroys the rhythm being asked for: the player rehearses beats they can
never join up. It is now one doing step for the whole pattern. Where a game measures timing, the
practice has to run unbroken, and the talking belongs before it.

**Put the caption where it can be read WITHOUT looking away from the thing it describes.** A side
caption solves the "panel sits on the board" problem, but a column on the far side of the screen
just replaces it with a worse one when the step needs reading and watching at once. Crack's demo
docks the caption left and puts the animated line ~29 px to its right.

**`MainGlobals.screen_size` must be initialized in any probe that asserts caption geometry.**
Without `init_globals()`, `_layout_panel()` clamps the panel to a 1x0 rect, and every
"caption does not overlap X" assertion passes against a panel that is not there. Two runs of a
placement probe reported clean before this was spotted.

**Do not tap-gate a lesson about timing.** Crack's practice half was four doing steps — inhale,
freeze and talk, exhale, freeze and talk. The game judges four durations *in a row*, so freezing
the board between them destroys the rhythm being asked for: the player rehearses beats they can
never join up. It is now one doing step for the whole pattern. Where a game measures timing, the
practice has to run unbroken, and the talking belongs before it.

**Put the caption where it can be read WITHOUT looking away from the thing it describes.** A side
caption solves the "panel sits on the board" problem, but a column on the far side of the screen
replaces it with a worse one when the step needs reading and watching at once. Crack's demo docks
the caption left and puts the animated line about 29 px to its right.

**`MainGlobals.screen_size` must be initialized in any probe that asserts caption geometry.**
Without `init_globals()`, `_layout_panel()` clamps the panel to a 1x0 rect and every "the caption
does not overlap X" assertion passes against a panel that is not there. Two runs of a placement
probe reported clean before this was spotted.

**A demonstration must not be tap-gated.** Crack's pattern was first built as five steps, one per
beat, each waiting for a tap. That destroys the thing an animated demo exists to convey: the
pattern is a rhythm, and its timing is the only lesson. It is now one step that plays the whole
4-1-4-1-and-start sequence three times, with a live Callable `text` naming each beat as it happens
and `advance_when` ending the step by itself. Anything the player is meant to WATCH should play,
not be clicked through.

**An overlay only repaints when something tells it to.** `_dim.queue_redraw()` is gated on having a
spotlight or a `demo_path`; a step that animates via `demo_hand` has neither, so its hand was
computed every frame and drawn on none of them — an invisible demo that looked like a broken
Callable. Any new per-frame overlay drawing has to be added to that condition.

**Tilt the hand, not the path.** The pointing hand is drawn upright with its wrist below the
fingertip, so on a *vertical* demo path its body lies along the line and hides the very thing being
traced. The fix is `_HAND_TILT_DEG` (-45°), which rotates the hand about its contact point: the
body swings clear to the lower right, the line stays visible, and the fingertip is still exactly on
the path. Angling the PATH instead is the wrong fix -- it makes the drawn gesture disagree with the
gesture being taught, which for crack is straight up and down. Applies to every `demo_path` game.

**Show a gesture you cannot name.** `demo_path` animates a pointing hand over the board, then a dot
walking the same route — the gesture, then its effect, in that order. The hand is drawn as a
polygon (`_HAND_SHAPE`), not typeset from an emoji, so it does not depend on a font being installed
and cannot be rendered as a blank box. It was two stacked rectangles once, which at that size read
as a featureless blob — indistinguishable from the dot that follows it, so the sequence did not
come across at all. Drawn-path
movement (`wolves`, `storm`) exists nowhere else in the app, so "trace a route" is an instruction
players have never had to act on; the trail demonstrates it while the caption explains it. Words
like "flick" are worth expanding too — gorilla says "swipe quickly in the direction you want to
go", not "flick".

**Teach an alternative input as its own doing step, not as a parenthetical.** Dino has both
buttons and a swipe; mentioning the swipe in passing meant players never discovered it. The step
now waits on `answered_without_buttons`, so tapping a button does not satisfy it — which requires
the game to report *how* the answer was given, not just that it was.

### Caption placement — side captions

`caption_side` picks where the caption lives: `"auto"` (default, the full-width panel described
below), or `"right"` / `"left"` for a narrow column pinned to that edge and vertically centered. Set
it on the runner before `run()`, or per step with a `caption_side` key.

Use a side caption when the game's action runs down the **center** of the screen. udbr's lane is
vertical and centered and the ball travels its whole height, so a full-width caption docked at the
bottom sits on exactly what the player is meant to be watching. The column is `0.32` of screen
width (min 150 px) — 218 px on a 680 px screen, against udbr's 180 px centered lane, so it clears
it — and it keeps below the Skip button in the top-right corner.

A narrow column wraps text much taller, so **side captions need short, imperative copy**. If a
caption needs a paragraph, it probably wants `auto`.

### Caption placement — auto

The caption goes wherever there is actually room around the spotlight: below it if the gap fits,
otherwise above it, otherwise flush against it in whichever gap is roomier. Flipping bottom→top
was not enough — a target near the center of the screen (a gorilla held mid-lane on a vertical
run) clips *both* ends, and the old fallback then chose the bottom regardless and sat on the very
thing it was pointing at. Keep step text short for spotlighted steps: on a 748px screen a
230px caption leaves almost no gap to place it in.

### Caption sizing (two traps, both about container minimums)

The caption is a plain `Panel` and the three labels are positioned **by hand**, not by a
`VBoxContainer` — a Container clamps itself to its children's combined minimum, and an
auto-wrapping `Label` computes that minimum from whatever width it currently has. Early versions
hit this twice: once putting the caption at y = −1952 with height 2644, and once inflating the
label stack to 2223 px on the opening step.

**The caption and the hint are set in the text face** (`MainGlobals.get_text_font()`, Open Sans
SemiBold, 2026-11-15), as is the announcement badge: they are read as sentences, and the player's
display font (Orbitron by default) is slow to read across one. The title and the Skip button keep
the display font.

Height comes from `_label_height()`, which rebuilds it from **whole font lines**
(`f.get_height(fs) + line_spacing` per line) rather than from
`Font.get_multiline_string_size().y`. That call returns the *text's* extent, while a Label reserves
a full line box per row — a couple of px per line, invisible in a wide caption, but it stacked up
in udbr's narrow column until "tap to continue" hung below the balloon.

One thing to know when checking this: labels are **top-aligned**, so `Control.size` on a label is
not where the text ends. Godot's minimum-size cache updates a frame late, so a label's rect is
often far taller than its text; the panel clips it and nothing shows. Measure
`position.y + _label_height(...)`, which is what the probe now asserts for every step of every
game.

### Caption sizing (historical)

The caption is a plain `Panel` whose height is computed with
`Font.get_multiline_string_size()` — deliberately **not** a `PanelContainer` sized by
`get_combined_minimum_size()`. A Container clamps its size to its combined minimum, and an
auto-wrapping `Label` reports a nonsense minimum height until it has been given a width: the first
version put the caption at y = −1952 with height 2644, entirely off-screen, so all the player saw
was the dim layer and a tap that seemed to do nothing. Measuring from the font also means the
caption is correctly placed on the very first frame, with no layout pass to wait for.

---

## Games covered

**lighthouse** (11 steps). Everything that matters is in the dark, so the order is what can be
seen first: the beam, then the green light that marks the pier, then the drawn route
(shown by a `demo_path`, `level.tutorial_demo_route()`, then done), a tap on the boat to stop, a tap
on the sea to go straight somewhere, the lifebuoys (spotlit in the HUD), and a real crossing to the
pier (`round_won`, with a 240 s escape). The level's clock does not run in tutorial_mode, and a lost
round simply starts again, so a slow learner is never pushed out. The last card says what the game is
really about: on many levels the sea is the same every round, so what the light showed is worth
remembering. `starting_level_id` lives on LighthouseG and is stashed and restored around it.

**taxi** (8 steps). The longest instruction text in the app — eight numbered rules, almost none of
them observable. Teaches money-as-score first, then select-then-send on a real fare, then fuel with
a tank staged low by `level.tutorial_drain_taxi()`.

Three things are specific to taxi and worth copying when a game keeps state of its own:

- **Its saved game is outside `GenericGameUtil`.** `main.gd::save_game_state()` writes a whole
  board through `SaveManager` every 30 s, so none of the tutorial write-guards cover it; it now
  returns early in `tutorial_mode`. Verified by planting a saved game and running a tutorial with
  the save interval forced to 100 ms: without the guard the player's level-5 board is replaced by
  the tutorial's level-1 city, with it the file is byte-identical afterwards.
- **Rules that would bite a slow reader are suspended, not hidden.** A parked taxi empties its tank
  in 60 s and a customer gives up after 30 s; both are stashed and restored around the tutorial, so
  a player reading at their own pace does not have the fleet strand itself or the fare walk off
  mid-lesson. The final step still tells them both rules exist.
- **Customers arrive on demand** (`tutorial_hold_dispatch` + `tutorial_request_customer()`), rather
  than every 5 s on the level-1 timer.

`_restore_tutorial_globals()` is called from `_on_tutorial_done` AND `_exit_tree`, and it puts the
player's own saved state back into the level so Continue still resumes their game.

| Game | Input family | The thing it exists to fix |
|---|---|---|
| `dino` | discrete swipe / two buttons | "seen" means *this round*; the drain bar is a deadline |
| `change` | drag into a container | no running total is shown; coins hide under each other |
| `tipscales` | tap a crate, tap / long-press a weight, tap a paper | the chalk is what a crate MAY weigh; a weight it can still have is refused (a mistake); Hint does one step and says why |
| `aliens` | drag within a simulation | outer ring vs inner ring; evicting is a correct call too |
| `gorilla` | flick to set a direction | you eat AND watch the whole maze; a lost baby appears far away and must be rescued before a monster gets it |
| `pickpocket` | tap a cup, then tap a person | two jobs at once: the cups up close and the street out of the corner of the eye; the questions come in order, the cup then the person |
| `wolves` | **drawn path** | you can draw a route; you startle sheep, never push them |
| `storm` | drawn path + tap-tile | you must be standing NEXT to a leak; what each belonging is worth; the "Worst" room and its line |
| `guidem` | tap junction doors | the walkers never stop, so you set the road up ahead of them |
| `udbr` | held drag (breathing) | it is not a swipe — the finger stays down; there is no fail state |
| `mother` | held drag (breathing, guided) | your finger never touches the snake; a hold is performed by doing nothing |
| `bucketmadness` | swipe to one of three targets | an item is two objects, only one can match; the rules fade out and still apply |
| `whack` | tap a target | which circle is the real one, and that the ring is a deadline |
| `breathe` | one tap per breath | *where in the breath* the tap goes — the score is the gap between taps |
| `crack` | held drag (breathing, 4-beat) | the swipe is not a flick; a hold is a beat, and it ends when the next breath starts |

Between them these cover every input family in the app, so a new tutorial almost always has a
worked example to copy. Two things worth knowing before writing the next one:

**Check what the movement actually is.** `MainGlobals.draw_path_mode` is set in exactly two games,
`wolves` and `storm` — there only, a finger drag traces a route the character walks. Everywhere
else a drag is a flick that sets a direction (`gorilla`), a swipe answer (`dino`), or a drag of an
object (`change`, `aliens`). Telling a player to "draw a path" in a game that has no drawn paths is
the same class of error the tutorials exist to fix. Grep before you write the sentence.

**Run per-game setup before the level is built, not after.** Aliens' `_tutorial_setup()` (two
gates, no NOT passes, no compound passes) originally ran at the end of `new_game`, long after
`_load_level()` and `_pick_rules()` had already baked those choices in — so it silently did
nothing and the tutorial ran on a level it thought it had simplified. It now runs immediately
after `_load_level()`.

**"This one" means one.** If a caption names a specific thing, capture it at step entry — do not
re-read "the most recent X" every frame. Aliens' spotlight followed `_tutorial_last_parked`, which
every later arrival overwrote, so the box hopped between aliens while the caption still described
the first, landing on ones that plainly did match during a "this one does not match" step. Lock
the reference, and where the game can keep changing the board underneath, hold that too (aliens
sets `tutorial_hold_arrivals`, which stops new gate entries until the player has acted).

**A `setup` may satisfy its own step.** The runner works out what a step waits for *before*
running its setup, and parks any event that arrives during setup (`_entering` / `_pending_event`)
rather than dropping it. Gorilla's setup spawns the gorilla the step then waits to be told about;
with setup running first, that notification landed while `_await_event` was still empty and the
step sat out its full 30s timeout while the gorilla it had just created ran past and off screen.

**An event that fires on a state CHANGE cannot be awaited by a step that asks the player to hold
still.** Crack's holds are the case. Its `_on_action_completed` is reached only from
`_on_gesture_changed`, so the bottom hold is not "completed" when the player lifts their finger —
it is completed when they *start the next inhale*, which is also the moment `_try_score` judges the
sequence. A step reading "lift off and hold" that awaited `held_bottom` would therefore sit there
after the player had done exactly what it asked, waiting for a move no caption had mentioned yet.
Two of crack's steps were written that way and both were restructured to name the move that ends
the hold. Before awaiting an event, find the line that emits it and check what has to happen for
control to reach it — not what the event is called.

**Don't number the steps.** The footer used to show "3/12" and the numbers skipped. Several steps
exist only to unfreeze the game and wait for it to produce something ("here comes the first card",
"here comes another pile"); they are satisfied within a frame or two and are never really seen, so
the sequence ran 1, 3, 4, 6 … Counting frames-per-step cannot tell those apart from a genuine bug
either. A numbering that skips is worse than none; if position ever needs showing, use a continuous
progress bar.

**A `setup` that satisfies its own `await` makes the step invisible.** It advances from inside
`_enter_step`, so it is never current at a frame boundary. Gorilla had one: its setup spawned the
gorilla and the step waited for `gorilla_appeared`. Fold such a step into the one that talks about
the result — the wait is pointless when the setup is synchronous.

**But do not just delete such a step — check what its await was guaranteeing.** Witness had one
between "you got the shape" and the caption pointing at a direction button, and removing it moved
the caption onto `shape_right`, which the level fires *before* it builds those buttons. The step
then opened with nothing to frame and placed itself over the dots it was describing. The fix is to
wait on an event that means the thing exists, not to drop the wait. A caption is laid out ONCE, at
entry, from the spotlight it can resolve at that instant — a target that only appears a frame later
is a target the placer never saw.

The obvious replacement was wrong too, and in a way no spotlight check would ever catch: the
"buttons are up" event fires for a **wrong** answer as well, because Witness asks the direction
question either way. Waiting on it let a player through without ever matching a shape, and lost the
"that was not the shape" caption. When no existing event carries everything the step needs, add one
that does — `dirs_after_right` / `dirs_after_wrong`, split on the flag the level already keeps —
rather than settling for the event that is merely close. And check the wrong-answer path in the
harness: the probe now taps a deliberately wrong shape and fails if the step advances or the
caption says nothing about it.

**Wait on the event that means what the caption says.** udbr's tutorial asked for an inhale but
waited on the direction *latch*, which trips a frame or two into the drag. The step therefore ended
before the ball had moved, and the next talking step froze the board — 24 of 25 frames paused
during a swipe, against 0 in normal play, which reads to the player as "the swipe does nothing".
If the game only reports the *start* of an action, add a hook for its completion rather than
pretending the start is the whole thing.

**Teach the control before the rhythm — send the guide away to do it.** Mother Snake introduces the
mother, then hides her (`tutorial_set_mother_visible(false)`) while the player learns the three
movements on an empty screen, then brings her back for the matching ask. With her on screen those
steps ask for two things at once, and every fumbled movement is also a failure to match her. The
events for the solo section have to be judged on the player's own movement against a baseline the
step stamps — anything measured against the guide stops working the moment the guide is hidden.

**`keep_clear` is per step as well as per runner.** It began as a runner-wide property set in a
game's main.gd (`runner.keep_clear = [...]`), and a step-level `"keep_clear": [...]` was silently
ignored for as long as that was the only form — the zones read as documented, did nothing, and the
caption went on covering the board. A step's own list now replaces the runner's for as long as that
step is up; a step without one inherits it.

**Zones are how a caption learns where NOT to go, and the default is the bottom.** Bucket Madness's
captions docked at the bottom, directly on the two rule labels and the three buckets — in a game
whose whole point is holding those rules in your head. Declaring them pushed every caption above
the fall area. If a game has something the player must be able to re-read at any moment, name it.

**The Skip button is a live control, and a full-width caption reaches under it.** `top_y` is the
header (60) plus the margin (12) = 72; the Skip button occupies 66-97. Every top-placed caption in
the app therefore overlapped it — sixteen steps across eight tutorials — and since a talking step is
dismissed by tapping ANYWHERE, a tap on the top-right of the bubble quit the tutorial instead of
advancing it. `_layout_panel` now pushes any caption that spans those columns below the button. The
harness asserts it for every step of every game.

**Pushing a caption down can land it on its own spotlight.** Fixing the above moved dinoback's card
caption 33 px down, onto the card it was framing. That game's card is 427 px of a 748 px screen,
which leaves about 119 px of clear space above it — so the caption there has to be one short line,
and the text was cut to fit rather than the check relaxed. Captions are sized by their content;
where the board is big, that is a budget, not a preference.

**Audit every clock, not just the obvious one.** "Does the board freeze?" is really "does each of
the things that can move or expire freeze?", and they are rarely all in one place. Bucket Madness
paused its falling item and still had three: a preview countdown on a `SceneTreeTimer` that
*abandoned itself* when it noticed the pause (leaving no item and nothing that would ever spawn
one), a 0.7 s real-time feedback flash, and a second Tween for the slide into the bucket. Grep the
level for `create_timer`, `create_tween`, `Time.` and `timems()` and account for every hit. A wait
written as `while game.game_time < until: await process_frame` is pause-aware for free, because
`game_time` already excludes paused time.

**A harness that dismisses captions instantly cannot see any of this.** The probe taps a talking
step within a frame or two — no player does. It now sits on Bucket Madness's opening caption for
three seconds, the way a reader would, and then requires that an item actually arrives; that is the
check that caught the abandoned countdown, and the run passed without it.

**Force the tutorial's own level/mode, and check the override actually took.** A tutorial must not
inherit whatever the player left the menu on. Every game overrides its starting level in
`start_tutorial` and restores it in `_on_tutorial_done` — but udbr's override was
`UdbrG.guided_mode = false`, and `guided_mode` is a **getter-only** computed property
(`return selected_mode != 0`). The assignment silently did nothing and the tutorial ran in whatever
Mode was selected. Set the underlying field (`selected_mode`), and assert the result rather than
the assignment. Watch for anything else the menu controls that the tutorial can outlast, too:
udbr's default session is 1 minute, short enough for the results panel to appear over the coach
mid-lesson, so the tutorial raises `duration_min` and puts it back.

**Trust the game's own instructions screen over a model you derive.** udbr took three wrong
tutorials because I read `scripts/main.gd`'s hysteresis block but not `_process_vertical_steps`,
which wraps `swipe_accum` every 50 px — so I invented an "anchor" model that does not exist, while
the game's own "I" text ("swipe UP while inhaling") was correct all along. Read the input code to
*understand* the text, not to replace it; where they disagree, find out why before writing a word.
**Do not describe something the player cannot touch.** The coach FREEZES the board while it
talks, so a talking step that says "drag the top coins aside to find the rest" is asking for
something that is impossible until it stops talking. If a step tells the player to do something,
it needs an `await` so the game is actually running. Change showed a piled board across two frozen
steps and then moved on; it now hands that board over as a real exercise.

**Check the facts a caption asserts about the level.** Where a caption states an amount, a count or
a relationship ("pay 60 cents", "there are more coins than you can see"), the probe checks it
against the board: that the target is a reachable subset of the coins present, and that the pile
really does bury one. Prose is where tutorials go stale.

**Do not describe a thing before the player can see it.** A step that waits for something should
say only that it is waiting; the description belongs on the step where the thing is on screen and
marked. Aliens announced "now one the pass does not accept" and then left that sentence up for
however long it took such an alien to walk in.

**A promised arrival has to be guaranteed, not likely.** If a step says "this one matches, drag it
in", something must actually be there. Aliens reserves the slot, holds off other arrivals, makes
room if the ring is full, and reports the arrival itself if one of the required kind is already
parked — otherwise the event fired before the step opened and the step waits out its timeout.

**Validate the thing you name — do not just remember it.** Locking a reference is not enough if
the game can change what that reference *is*. Aliens locked the alien that had just parked, but by
the time the player acted it could have wandered off on park patience, or been reused by `_recycle`
with fresh traits, or the wait step could simply have timed out and locked whatever was lying
around. The coach then marked a non-matching alien out in the field and asked for a drag the rules
refuse. The lock now goes through `tutorial_parked_alien(want, prefer)`, which re-checks both the
state and the claim. Where the game reports an event, make sure the state it implies is already
true: aliens reported "parked" at the *start* of the snap animation, when the alien was still
`SNAPPING` and no drag was legal yet.

**Check that the thing you point at survives the caption.** A player reads for several seconds.
Anything animating on its own `_process` without consulting `game.paused()` keeps moving through
the freeze: gorilla's peripheral figures walked off screen mid-caption and deleted themselves. The
freeze only stops what checks it — if a tutorial points at something, make sure that something is
actually paused.

**A frozen game produces nothing.** The coach freezes the board while it talks, so at the moment a
step opens, anything the game had not already created does not exist — no walker has been
dispatched, no card dealt, no gorilla spawned. A step that spotlights such a thing points at bare
ground. Wait for it with an `await` first, then spotlight it on the *next* step, where the freeze
holds it still while the coach talks about it.

## Adding a tutorial to a game

1. **Hook the game's existing decision points.** Add `game.tutorial_notify("...")` where the level
   already knows something happened — no new state machine. It is a no-op outside tutorial mode,
   so it is safe in the normal gameplay path. Dino does this in `_show_next_card` (`card_shown`)
   and `_register_answer` (`answered`, `answered_correct`, `answered_wrong`).
2. **Stage what the lesson needs.** A tutorial usually needs a specific situation the game would
   only reach by luck. Prefer a small, additive, normally-empty override: dino's `_forced_picks`
   scripts the opening cards as new, new, repeat, and does nothing in normal play.
3. **Skip the level's own intro popup** when `game.tutorial_mode` — the tutorial *is* the intro,
   and showing both makes the player dismiss a wall of text before being taught it.
4. **Write `{game}/scripts/tutorial.gd`.** Lead with a comment listing what first-timers actually
   get wrong, in order of damage, and teach in that order.
5. **Wire `main.gd`:**
   ```gdscript
   if MainGlobals.take_pending_tutorial("<folder>"):
       call_deferred("start_tutorial")
   ```
   In `start_tutorial`, call `game.begin_tutorial()` **before** `new_game()` — `new_game()` runs
   `game.reset(true)`, which calls `convert_ongoing_score_to_permanent()` and would commit the
   player's pending real session. Save any state that lives outside the `GenericGameUtil`
   instance, and restore it in `_on_tutorial_done`.
6. **Register it** in `MainCfg.tutorials` (`scripts/config.gd`). That single list drives the
   chooser's "How to play" picker and the `?` badges on the game rows.
7. **Document it** in `{game}/docs/design.md`.

---

## Entry points

- **A first run no longer starts it** (2026-11-22: the player never saw the game's poster). While a
  game's tutorial is new to the player (`MainGlobals.tutorial_unseen`: it has one, they have never
  played the game, and they have neither started it nor chosen to play without it) the menu's "How to
  play" CALLS WITH LIGHT (`GameButton.beckon`: a glow, a sweeping shine, sparkles; never motion) and PLAY asks "First time?" first
  (`main_menu.gd` `_ask_first_time`: "Show me how" / "Just play"). Either answer ends it for good
  (`mark_tutorial_offered`, kept in `tutorials_auto_shown`, the name from the old auto-start).
- **"Show me how" goes on into the game** (2026-12-24): the player pressed PLAY, so a tutorial finished or skipped starts
  the game at the menu's level (its last step says "tap to play"), and so does the text closed by its button -- "Play"
  there, not "Got it" -- or its X. Esc and M go to the menu. `GenericGameUtil.after_learning` holds what starts the game;
  "How to play" never sets it, so that way in still ends at the menu. No game's own code takes part.
  `devtools/probe_learn_play.gd` checks every game.
- **"How to play" on the game's own main menu** (`main_menu.gd::_maybe_add_tutorial_button`).
- **"Interactive tutorial" on the instructions screen** (`instructions_popup.gd::offer_tutorial`), under the
  game's own text — where a player goes when they have forgotten how something works.

Both of those read whether a game HAS a tutorial off the scene: if its `main.gd` defines
`start_tutorial()`, it has one. No game opts in, and a game that gains a tutorial later gets both
buttons for free.

**Retired: the chooser's "How to play" picker** (`scripts/tutorial_picker.gd`, its pill beside
About, and `main.gd::_offer_tutorials_when_idle`). It existed so a player could see at a glance
which games would teach them without entering each one — worth a screen when a handful of games had
tutorials, worth nothing at 26 of 34, where the answer is "almost all of them". It was also a
second copy of the chooser's game list, kept in visual sync by hand, and a new player never reached
it because each game's own menu calls for its tutorial. `MainGlobals.pending_tutorial` and
`take_pending_tutorial()` remain as the way to request a tutorial when ENTERING a game from
outside; nothing sets the flag today, and every game still consumes it harmlessly.
`MainGlobals.shown_tutorial_offer` is likewise vestigial — settings are a positional array, so slot
14 cannot be dropped.
- **The level clock is held at 30 minutes** for the duration of a tutorial
  (`TutorialRunner.TUTORIAL_MINUTES`). A tutorial runs on the real level, so it inherits that
  level's clock — 40-120 s in most games — and reading the captions easily outlasts it, dropping a
  "level complete" popup over the coach. It is re-applied each frame rather than set once: wolves'
  and storm's `new_game()` await a frame, so the level applies its own level time *after* `run()`
  has already set ours, and they were left on 120 s.

  It cannot leak into real play. `time_left_sec` and `_reset_time_left_sec` are both in the
  `begin_tutorial()` snapshot, and a real game re-derives its clock from its level config on the
  next `new_game()` anyway. Verified per game by comparing a normal `new_game()` clock against one
  started right after a tutorial in the same session — identical for all eight.
- **A step may carry a `tick` Callable**, run every frame while it is current. It exists so a game
  can repair a situation the player has broken out from under a step. The player can always do the
  opposite of what they are told: aliens says "this one matches — drag it into the inner circle",
  and they drag it OUT. The step then waits on a `promoted` that can never come, its mark follows
  the alien as it wanders the field, and because arrivals are held for the duration of the step
  nothing can reach the ring either — a dead tutorial with a marker chasing an alien around.

  aliens' two drag steps tick a `relock`: if the alien the step is about is no longer waiting at
  the gate, lock onto another of the same kind, and if there is none, send one. Its two wait steps
  tick a `nudge` that re-requests an arrival that never turned up (rate-limited to one request per
  4 s, since requesting spawns or re-routes an alien).
- **`take_pending_tutorial()` belongs at the END of `_ready`, after `show_instructions`.** The
  suppression guard in `show_instructions()` asks "is a tutorial pending for me?", so consuming the
  flag earlier empties it and the text wall appears anyway — the player asked for the tutorial and
  got the instructions screen. dino had the call inside `show_main_menu()`, which `_ready` invokes
  early, so it broke exactly this way. Checking line numbers is not enough; check the enclosing
  FUNCTION.
- **A delayed call outlives the tutorial.** Anything scheduled with `do_after`, a Timer or a tween
  fires on its own clock, and a second later the player may have finished the tutorial — so a guard
  that reads `tutorial_mode` at fire time sees false and lets the thing through. Decide at SCHEDULE
  time and capture the answer. mmm's "Round 1 of Level 1 completed" reached the player twice this
  way. The harness now waits after every tutorial and fails if any panel (a visible node with
  `set_title`/`set_text`) has appeared.
- **Never let the game free-run when it matters to the step.** If a caption is talking about
  something, that something must not be moving, expiring, or about to be replaced while it is read.
  Every game needs its own version of this: taxi freezes fuel and the customer's patience, didi
  holds the round until the player taps, Sorting Robots stops both belts once the framed item is in
  view, Mind Palace halts the player before talking about the floor they are standing on. Timeouts
  and clocks get pushed out of reach and restored afterwards.

  A related trap: an object that ENTERS from off-screen is usually behind something else for its
  first moments. Sorting Robots frames an item while it is still above the belt, so the frame sat
  on the rule label and read as though the RULE were being framed. Wait for the thing to reach its
  place before pointing at it — the level runs the belts on until the item clears the label, then
  stops them and reports `window_settled`.
- **A step with no title and no text shows no caption.** Some steps exist only to wait for the game
  to reach a state — didi holds its round until the player taps, then needs a step that simply waits
  for the flash — and a filler line ("here it comes") appears for a moment and reads as a glitch.
  Give such a step no words and the panel stays hidden.
- **The step that has just opened ignores taps for `STEP_SETTLE_MS`.** The tap that completes a
  doing step arrives twice (touch plus the synthesized mouse event): the first goes to the game and
  satisfies the step, the second lands on the dim of the step that just opened and dismisses it.
  `TAP_DEBOUNCE_MS` cannot catch that pair, because the first half never went through the overlay.
  In Mind Palace this took the player from answering a color straight to the main menu, on mobile
  only — where the synthesized event actually reaches the overlay.
- **A step that asks for an action must BE a doing step.** A talking step freezes the board and
  swallows the next press, so an instruction in its text cannot be obeyed — and the press that
  begins the attempt dismisses the step instead. Obeying the coach is what skips it. change's
  "look underneath" step said "drag the top ones aside" while frozen; it now waits on `coin_moved`
  (fired by `_drop_coin` wherever the coin lands, so shifting the heap counts as much as dropping
  into the tray). storm's bucket step was teaching a rule about a situation not on screen, so it
  describes the action rather than commanding it.

  The harness fails any talking step whose text opens a clause with a board verb (drag, tap, press,
  swipe, draw, trace, walk, put, pay). Two things that check has to get right, both learned by
  seeding the bug back in: it splits on em-dashes and semicolons, not just sentence ends (the
  original instruction hung off an em-dash and a first-word-of-sentence test sailed past it), and
  it exempts steps with a `demo_path` (those show a gesture rather than ask for one) and the
  opening step (no board exists yet, so "Pay it exactly" is the goal, not an instruction). "Lift"
  is deliberately not a board verb — releasing a finger works fine while the board is frozen.
- **A `tick` must keep its hands off while the player is mid-gesture.** An alien being dragged is
  in `DRAGGED` state, not `PARKED_OUTER`, which reads exactly like "it left the gate" — so aliens'
  `relock` handed the frame to a different alien while the player was still carrying the one it
  had marked. `relock` now returns immediately while `level._drag_alien` is set, and `locked_spot`
  keeps resolving to an alien that is in the player's hand (only a *wandering* one is refused).
  Whatever they do with it resolves the moment they let go, and the tick runs again then.
- **The spotlight pulses.** A caption naming something ("this is your money") is usually at the
  other end of the screen from the thing it names, and a steady outline does not read as "look
  here" — players read the words without ever finding the target. The frame breathes between 0.30
  and 1.00 opacity over `SPOT_PULSE_SEC` (1.6 s), thickening 3→5 px as it brightens, and throws a
  second ring that expands `SPOT_HALO_PX` and fades. Slow on purpose: a fast blink beside text you
  are trying to read is worse than none.
- **A spotlight that stops resolving must erase its frame.** The per-frame redraw was requested
  only while there WAS a spotlight, so when one resolved to nothing the last frame drawn stayed on
  the canvas — dragging the marked alien out of the ring left its marker hanging in empty space.
  The redraw is now also requested on the has-spot transition.
- **The caption does not chase a moving spotlight.** It is repositioned only when the spotlight has
  actually come to sit under it, and then not again for `SPOT_FOLLOW_COOLDOWN_MS` (700 ms).
  Re-laying out on every change made the bubble jump across the screen frame by frame behind a
  moving target. `locked_spot` in aliens also refuses to resolve to an alien that is not parked at
  the gate, so the mark is never left on something walking away.
- **A step must wait for the outcome it names, not for the button press.** change's payment steps
  waited on `paid`, which `_resolve` fires for a wrong payment as well — so pressing PAY with any
  coins in the tray completed the step, and the coach moved on to the next pile having never had
  the amount it just named paid. They now wait on `paid_correct`, and `change/level.gd` re-queues a
  missed board while `tutorial_mode` is on, so the same pile comes back and the lesson can actually
  be completed rather than the caption being left naming an amount nothing on screen is asking for.
- **State a lesson leaves behind must not break the next one.** change's step 4 says "drag *a* coin
  into the tray". A player who dragged the 5c still had it there when step 6 said "put in exactly
  35 cents" — they added 25+10, the tray held 40c, and they were marked wrong for following the
  instruction exactly. The tray is now emptied by step 6's `setup`, and step 5 teaches dragging a
  coin back out — a mechanic the tutorial never mentioned, without which a player who mis-adds has
  no way to correct it.
- **The board must not lag the caption.** A tutorial announces the next card or pile the instant
  the previous answer lands, while the board is still showing its feedback banner and then waiting
  out the inter-round gap — so the thing the caption is talking about turns up a second later and
  the tutorial reads as hung. dino's tutorial cuts `gap_ms` 800 -> 150 and `feedback_ms` 700 ->
  250 (measured 1.57 s -> 0.58 s from caption to card); change cuts 1000 -> 200 and 1200 -> 500.
  `feedback_ms` is a var only for this, and `_load_level` restores `FEEDBACK_DEFAULT_MS`, so real
  play never inherits the tutorial's pacing — verified per game by comparing a normal `new_game()`
  against one started right after a tutorial in the same session.
- **The caption must not cover the controls the step tells you to use.** `TutorialRunner.keep_clear`
  is a per-game list of Callables returning a Rect2, a Control, or null; set it before `run()`.
  Those rects are treated as obstacles when the caption is placed — together with the spotlight,
  which always counts, because pointing at something and then covering it is the one thing a coach
  must never do.

  Honored on **player-action steps only**. On a talking step the game is frozen, nothing underneath
  can be used, and the caption reads better docked low.

  Placement (`_best_y`) tries the natural bottom dock plus flush-above and flush-below each
  obstacle, and takes whichever overlaps least, ties going to the lowest. The panel is never shrunk
  to fit: a clipped instruction is worse than an overlapping one. This replaced a spotlight-only
  rule that could only flip bottom->top, and so could not express "clear of the spotlight AND clear
  of the tray" — change's caption sat on 94%% of the tray on the step telling the player to put
  coins in it, and dino's sat on the New/Seen buttons on every step telling them to press one.

  Currently set by change (pile, tray, PAY) and dino (both answer buttons). Measured clear on both
  desktop and mobile metrics; the harness fails any player-action step whose caption overlaps a
  keep-clear zone.
- **One tap must advance exactly one step.** Godot delivers a single tap as *two* events: the
  Input layer synthesizes a mouse button from a screen touch
  (`input_devices/pointing/emulate_mouse_from_touch`, on by default) and a screen touch from a
  mouse button (`pointing/emulate_touch_from_mouse=true` in `project.godot`). `_on_dim_input`
  accepts both, so every tap fired it twice, and `accept_event()` does not help — it ends
  propagation of the event it is called on, not of the twin that follows.

  The cost was a lost step wherever two talking steps sat next to each other: the tap dismissing
  the first also dismissed the second. gorilla showed 4 of its 7 steps and never reached its
  ending; wolves showed 5 of 8. Steps followed by a player-action step were spared, because
  `_blocking` goes false and the twin is dropped — which is why the loss looked random rather than
  systematic, and why it surfaced as "the last step isn't shown".

  Fixed by `_tap_advance()`, which debounces input-driven advances by `TAP_DEBOUNCE_MS` (350 ms).
  Debounced rather than filtered by event type: dropping `InputEventScreenTouch` outright would
  leave the tutorial undismissable wherever mouse emulation is off.
- **Returning to the game's own menu ends the tutorial.** `main_menu._on_visibility_changed()`
  calls `game.abort_tutorial()` when the menu becomes visible — the one place every game passes
  through on its way back, so no game has to remember it. The coach lives on a `CanvasLayer` owned
  by the game's main scene and does **not** hide with the level, so without this, pressing M
  mid-tutorial left the balloon sitting on top of the menu.

  The call is **deferred** on purpose: a game's back-to-menu handler usually calls
  `show_main_menu()` and *then* runs its save path (dino: `_save_ongoing_score()` +
  `convert_ongoing_score_to_permanent()`). Ending the tutorial synchronously would clear
  `tutorial_mode` first and let those writes through, so quitting a tutorial could commit the
  player's pending real session. Deferring keeps every write suppressed for the rest of that
  handler.
- **A way OUT, on every step.** The overlay carries a "Skip tutorial" button (top right) and ESC
  does the same. Without one, a tutorial opened by accident could only be escaped by backing out
  to the game chooser. Skipping goes through the ordinary abort path, so the player's session is
  restored exactly as a completed tutorial restores it — and a skipped tutorial is *not* recorded
  as done. The button is parented to the CanvasLayer rather than to the dim layer, because on a
  doing step the dim ignores input entirely and a button inside it would be dead exactly when it
  is most wanted.
- **The first-run instructions popup is suppressed** while a tutorial is pending or running
  (`GenericGameUtil.show_instructions`). Every game shows that text wall from `_ready`, which runs
  *before* the deferred `start_tutorial` — so a first-time player got the wall and the coach at
  once, with the tutorial advancing underneath the popup. The `shown_instructions` flag is
  deliberately left alone, so a player who skips the tutorial is still shown the text next time.
- **"How to play" on the game's own main menu**, for a player who is already inside the game. It
  is safe to use mid-session: `begin_tutorial()` snapshots the score, level and ongoing row, every
  write is suppressed while it runs, and `end_tutorial()` puts it all back — the player lands back
  on the menu with their game exactly as they left it.

  No game opts in. `main_menu._maybe_add_tutorial_button()` shows the button when the host scene
  defines `start_tutorial()`, so a game that gains a tutorial later gets the button for free.

The picker orders games the **reverse** of the chooser: tutorials you have not done come first,
and ones you have finished sink to the bottom (most recently finished last), since the point of
that list is what you have yet to learn. Completion is recorded by `TutorialRunner` through
`MainGlobals.tutorials_done`, and works from either entry point — the chooser sets the folder via
`take_pending_tutorial`, the in-game button via `note_tutorial_started`.

The picker lists only games in `MainCfg.tutorials`, so a player can see which games will teach
them without entering each one to find out. The chooser hands the request over through
`MainGlobals.pending_tutorial`, because it instantiates game scenes generically and has nowhere to
pass arguments.

---



## The opening balloon says which game you are in

Every tutorial's first step titles itself with the game's display name — "Witness", "Buoy",
"Bucket Madness" — and at the ordinary heading size that was indistinguishable from "Counting",
"The gate" or any other step heading further in. The one line telling you which of thirty-seven
games you had just opened read as chrome.

Enlarging the heading was the first attempt and it is **not enough on its own**: size distinguishes
this heading from the next one, but nothing about a bigger heading says *game*. The opening balloon
now carries three things, applied together by `_show_game_badge()`:

| | |
|---|---|
| the game's **icon** | its own `art/game_screen_200.png` — the picture the player just tapped in the chooser, which cannot be mistaken for chrome. All 29 games with a tutorial have one, wrapped exactly as the chooser's list rows wrap it (see below) |
| the **name**, larger | `FIRST_TITLE_SIZE` 32 on step 0, `TITLE_SIZE` 22 on every other (51 / 35 on mobile) |
| an accent **rule** | a short centered dash between them, `RULE_FRAC` of the inner width — not a full-width bar, which reads as a divider between two sections when there is only one thing above it |

All three are cleared on every other step. `_place_labels()` centers the icon the same way it
centers the rule — a frame stretched to the balloon's width would be a box round the caption rather
than round the picture.

### The icon frame is the chooser's, reproduced node for node

`scenes/game_select_button.tscn` does NOT put one bordered frame around a picture. It stacks three
nodes, and each one is load-bearing:

| | |
|---|---|
| `PanelClipper` | rounded, **borderless**, `clip_children = CLIP_CHILDREN_ONLY`. Its drawn shape is the mask — this is what rounds the picture's corners |
| `Texture` | fills the clipper, scaled without regard to aspect (`ignore_texture_size` + `STRETCH_SCALE`), so the tile reaches the frame on every side |
| `PanelFrame` | the bordered panel, drawn **on top**, so the border sits over the image edge |

The runner builds the same three (`_icon_clip` / `_icon_tex` / `_icon_frame`) rather than
approximating them. Approximating it — a single frame with the texture inset and
`KEEP_ASPECT_CENTERED` — was the first attempt, and it failed in precisely the two ways those nodes
exist to prevent: the tile floated inside the frame instead of filling it, and its square corners
cut across the rounding.

The border values (`ICON_FRAME_*`: 2px, `Color8(155, 100, 0)`) are the ones
`game_chooser.gd::add_game()` applies over that stylebox in `list_mode`. The radius is deliberately
**not** scaled for mobile, because the chooser does not scale it either.

`probe_title.gd` asserts all of this against the chooser's own scene — it instantiates
`game_select_button.tscn` and reads the radius, clip mode, fill and stacking order off it — so a
restyle of the chooser fails the check instead of silently leaving the two out of step.

**The folder comes from the host's script path** (`res://<folder>/scripts/main.gd`), not from the
game's save prefix or `MainCfg`. Those equal the folder today but are independent strings, and the
icon must not be the thing that breaks if a folder is ever renamed.

The size and badge are applied on **every** step entry rather than once in `_build()`, because a run
can arrive at step 0 more than once — N restarts the lesson — and a badge left up for the rest of
the tutorial would undo the distinction entirely.

### Adding a row to the balloon

The caption is laid out by hand, and it has bitten before: an auto-wrapping Label reports a minimum
computed from whatever width it currently has, which once grew this panel to 2223 px. So the rows
now live in ONE place, `_rows()`, and everything that measures or positions the caption walks it —
`_measured_height()` and `_place_labels()` both call `_row_height()`, which measures Labels (they
wrap) and reads `custom_minimum_size.y` for fixed rows like the icon and the rule. Append to
`_rows()` and both follow; there is no second list to forget.

Two things to check when you do, because `_panel.clip_contents` is true and a balloon that reserves
more than it gets simply loses the bottom of its text: that `_measured_height()` still equals the
panel's actual height, and that it stays under `MAX_PANEL_FRAC` / `SIDE_MAX_FRAC`. Verified for the
badge across all 29 tutorials at both canvas sizes — the tallest case is Buoy's side column at 648
of a 960 cap on mobile.

## Keys and the bottom bar, while a tutorial is running

Every action a player can fire mid-lesson has to land in one of exactly two states:

- **still coaching** — the runner alive and `tutorial_mode` true, and not wedged;
- **cleanly ended** — the runner gone *and* `tutorial_mode` false.

The state that must never happen is `tutorial_mode` true with no runner: every guard in
`generic_game_util.gd` would go on suppressing the player's REAL scores for the rest of the session.
`probe_tutkeys.gd` fires all fourteen actions in every game that has a tutorial and asserts this.

| action | what happens |
|---|---|
| **ESC** | the runner's own `_input()` claims it on any step and calls `abort()` — the keyboard equivalent of Skip. Cleanly ended — **unless a screen is open on top of the lesson**, in which case that press closes the screen and only the next one reaches the tutorial (see below) |
| **M** (main menu) | confirm dialog; Yes ends the lesson cleanly |
| **N** (new board) | **restarts the lesson from its first step**, with no dialog — see below |
| help, scores, instructions, pause, mute, zoom, clue, faster, slower, stop, reminder | pass through; the lesson keeps coaching |

### An open screen owns the first ESC

`TutorialRunner.OVERLAYS_OWNING_ESC` lists the screens that can sit on top of a lesson — help,
instructions, scores, `game_popup`, `gpa_conf_dlg`, `level_done`. While any of them is registered
visible, `_input()` lets the ESC through untouched, so the screen closes exactly as it would
outside a tutorial and the lesson carries on. The next ESC, with nothing on top, ends the lesson.

Before this, opening help from the hamburger and pressing ESC ended the entire tutorial and dropped
you to the main menu **with the help screen still floating over it** — one press did two things,
neither of them the one you asked for.

`"tutorial"` is deliberately NOT in the list: that name is the runner's own freeze marker, set by
`_set_frozen()`, so counting it as an overlay would disable ESC completely.

The probe reports which overlays were actually up in each case, because an action that opened
nothing proves nothing about who owns ESC — gorilla's `instructions` action opens no screen during a
lesson, so ESC there correctly ends the tutorial.

### N restarts the lesson

`GenericGameUtil.restart_tutorial()` aborts the running coach and calls the host's
`start_tutorial()` again, deferred so the next run is not built on top of a teardown still in
progress. `handle_new_board()` tries it before showing the ordinary dialog.

It used to fall through to that dialog, and confirming called the game's `new_game()` **underneath
the running coach**: the overlay and spotlight stayed up and the step the runner was waiting on
could never fire again, because the board it was watching had been rebuilt. Measured, the coach sat
on step 0 indefinitely with nothing on screen to say it was dead.

Restarting is also the only reading that leaves consistent state, because `start_tutorial()` does
strictly more than `new_game()` — it snapshots the real session (`begin_tutorial()`) and forces the
tutorial's own starting level. Calling `new_game()` alone leaves that setup half-applied.

**`handle_new_board()` is not the only path.** Six games call `new_game()` straight off N with no
dialog at all (`breathe`, `crack`, `mother`, `udbr`, plus `typit`, which has no
tutorial), so each of those tests `game.restart_tutorial()` first. And four games
(`lightsout`, `storm`, `wolves`, `mmm`) additionally dock a point for N in their `level.gd`; that is
now skipped under `tutorial_mode`, since it would be penalising the coach's own board. Any new
`is_action_pressed("new_board")` needs the same guard.

## Running long

**The level clock cannot run out.** `_hold_clock()` re-applies `TUTORIAL_MINUTES` every frame it
falls more than 5s short, so the clock sits pinned at 30:00 rather than counting down from it —
"30 minutes" is a floor, not a budget. Verified by forcing `time_left_sec` to 3 and then to 0
mid-tutorial: both were back at 1800 within a frame, the tutorial ran on, and `level_is_done`
stayed false.

**A step's own `await` timeout is the thing that actually fires.** When it expires the runner just
advances (verified: dino's 40s drag step moved on to the next step and the tutorial continued). A
step whose `await` omits `timeout` waits indefinitely — dino's three "tap New/Seen" steps are the
only ones like that, and they are safe because the game keeps dealing cards, so the player can
always satisfy them. Skip and ESC are the way out regardless.

**udbr is the exception, because its session length is its own.** The game clock is a 16-hour
dummy, and the session ends after `duration_min` — 30 real minutes during a tutorial. A player who
works through it slowly can genuinely reach the end of one, and `_on_level_session_done` writes
`UdbrG.learned_*` and `has_user_session`, which the "User" mode preset is built from. `save_score`
and `UdbrG.save_settings` are suppressed in tutorial mode, so nothing reached disk at that moment
— but those two are plain in-memory globals, and the next legitimate save persisted the tutorial's
breathing as the player's own pattern. Measured: `has_user_session false -> true`, learned pattern
`[4000, 4000] -> [3210, 4300]`. The handler now returns early in tutorial mode.

## A global flag that kills breathing games

Not a tutorial bug, but found while auditing one, and worth recording here because the audit is
what surfaced it. `MainGlobals.popup_open` is global and sticky, and while it is set
`scripts/main.gd::_process` blanks the digitized-swipe flags every frame — which silently kills
exactly the games driven by them (udbr, mother, crack)
and no others. Two owners set it: `ReauthPopup`, shown when the session expires after the app has
been sitting idle, and storm's action panel. `ReauthPopup` cleared it only from its two buttons, so
any other way of that popup going away left every breathing game dead until the app was restarted;
it now clears on `_exit_tree`.

storm's panel was NOT implicated and is deliberately left alone. It clears the flag via
`popup_hide` plus two explicit calls. A `tree_exiting` guard was tried there and reverted: the
replace-an-open-panel path calls `queue_free()` on the old popup and then sets the flag for the new
one, and since `queue_free` defers deletion to the end of the frame, the old node's `tree_exiting`
would fire afterwards and clear the flag while a panel was genuinely open.

Measured: with the popup up, a swipe gives 0/15 frames flagged and a frozen ball; after it is
freed, 15/15 and the ball moves.

## When the harness says "stuck", find out whose fault it is

The probe drives each game with a heuristic, and a heuristic that gives up looks exactly like a
tutorial that has stalled: the step never advances, the run times out, and the failure names the
step. Twice now the answer was the harness.

deliverem's delivery step "stalled" in two consecutive 26-game sweeps and passed on its own. The
capture that settled it printed the truck's position six times over two seconds:

```
DLV TRAIL ["(8,1)/3", "(8,1)/3", "(8,2)/1", "(8,2)/1", "(8,1)/3", "(8,1)/3"]
```

The truck was bouncing between two cells — it turns around at the top edge, and the door at (8,2)
sends it straight back. Ordinary game state, which a player breaks by turning that door. The probe
could not: it only ever turned the next door AHEAD of the truck, and while bouncing there is either
no door on that ray or the door it picks is one the truck never reaches. It now recognizes a
two-cell loop and turns the door the truck keeps hitting, rate-limited, because each tap cycles a
door and three taps put it back.

**Print the state before theorizing.** The first capture gave only `next_door=(-1,-1)`, which was
consistent with both "the truck is parked" (a real bug that would strand a player) and "my scan is
too naive". The trail is what distinguished them, and it cost one more reproduction to get.

## Verifying a tutorial

There is no CLI test pipeline; use throwaway headless probes and delete them afterwards. The three
that mattered while building this (all seeded with deliberate faults first, to prove they could
fail):

1. **Persistence** — snapshot the bytes of every `user://` file for the game, run the whole
   tutorial, assert every file is byte-identical and `times_run` did not move **during** the run.
   Checking `times_run` only afterwards proves nothing, because the restore papers over a missing
   guard. Run it three ways: no prior data, completed scores present, and a **dirty ongoing
   session** present.
2. **Freeze** — on a talking step, hold for ~40 frames and assert the phase, the card, and the
   per-card deadline are all unchanged.
3. **No timeout fallbacks** — assert no doing step ended by hitting its own `timeout`. Without
   this, a broken `tutorial_notify` looks like success: the tutorial still limps forward, just
   several seconds late on every step.
4. **Captions match reality** — where a caption asserts something checkable ("this one matches
   the pass"), assert it against the game's own judgment. This is the check that would have caught
   the aliens bug, and no amount of structural testing would have.
5. **Spotlights resolve** — assert that a step declaring `spot` actually produced one. This is
   what catches "the game was frozen so the thing does not exist yet"; it found a real bug in
   gorilla the first time it ran.
6. **Caption placement, every step** — assert the panel is fully on screen, clears the app bottom
   bar, is tall enough to hold its text, and never intersects its own spotlight. None of this is
   visible to a headless run any other way, and it is where the first real bug was.

Also count only the answers that actually *registered*. Dino ignores any answer within 150 ms of a
card appearing, so a probe that answers as fast as it can inflates its own counters with attempts
that never landed — 67 button presses reported where 3 had happened.

Use a throwaway `file_names_prefix` in any probe that writes, so it can never touch a real game's
save files.

**The caption weighs its own spotlight above everything else.** `_best_y` scores candidate
positions by how much they overlap; the spotlight's overlap is multiplied by `SPOT_COST_WEIGHT`
(8x) and `keep_clear` zones count 1x. Equal weighting is wrong because the spotlight is usually
*also* one of the keep-clear zones — the thing being pointed at is normally the thing to be used —
so the same pixels get counted twice and the placer will sit on the subject of its own caption to
spare some other zone. Headlights hit exactly that.

**`keep_clear` is for what the player must READ or PRESS, not for everything on screen.** Listing
scenery there just gives the placer contradictory demands, and it will satisfy them by covering
something that matters. If a thing is only meant to be *seen*, make it the step's `spot` instead.

**`keep_clear` applies on talking steps too, not only when the player has the controls.** It began
as "what must stay reachable", but a caption that buries the thing the coach is describing is just
as broken when the board is frozen — Headlights' caption sat squarely on the truck while telling the
player to work a route out from it. The spotlight weighting above is what stops this from pushing a
caption onto its own spotlight instead.

**Teach the state the game actually has.** Headlights' first tutorial taught steering on the open
board because it read better — but zoomed out the game freezes the truck by design, and its printed
instructions say "You cannot move while zoomed out". The lesson demonstrated a state that does not
exist. If a sequence feels awkward to teach, walk the real one more slowly; do not invent a
friendlier one.

**An unexplained freeze reads as a broken game.** Headlights' five-second countdown was originally
skipped, which left a gap between the map and the zoom with no reason given. Show the mechanism and
name it. A pause-aware countdown can even be frozen *on screen* while the coach points at it —
`game.paused()` stops the HUD timer — so the explanation and the thing explained are visible
together.

**When a frame "does not appear", check whether the thing it is looked up FROM is still alive.**
Detour's spot and hatch accessors both start from the creature, and the creature's give-up timer
ran on the WALL clock — so it expired while the player read a caption, vanished, and every frame
derived from it silently resolved to nothing. Three separate-looking complaints ("it disappears
while I read", "which door is open?", "no frame") were one bug. Fix the clock, not the accessors.

**A frame can be correctly placed and still show the player nothing.** Nearly every hatch in
parkem starts OPEN, and an open one is flat tube furniture — so the frame was right and the player
saw an empty rectangle. Where the thing being pointed at is not visually obvious, the caption has
to name what is inside the frame. (The door counts in the level data were enough to work this out;
no need to look at the art.)

**When picking "one of these" to point at, pick one that is wholly on screen.** Apprentice's item
spotlight took the item furthest down the belt, which is usually half off its end — the spotlight
landed at y=792 on a 788px overlay. Choose from the center of the region and require the candidate
to be fully inside it.

**Anything the player must read off the HUD needs `never_dim`.** A game's HUD sits on a low
CanvasLayer and the overlay dims from 120, so HUD text is unreadable on every talking step except
the one whose spotlight lands on it. Dispatch's dispatcher line ("Deliver to 2,3") was invisible
for the whole tutorial that way. Registering it in `runner.never_dim` keeps it at full brightness
throughout — which also teaches WHERE that information lives, part of learning the game.

**A zone can appear after the caption has been placed.** The opening caption is laid out before
the game has finished building its board, so at that instant there is nothing to avoid — and the
board then materializes underneath it. mmm's intro caption sat squarely on the coin this way while
sixteen clean positions were available. `_follow_keep_clear()` re-places the caption when a zone
comes to sit under it, using the same discipline as the spotlight follow: only when properly buried
(>50%, since a clipped corner is not worth a jump) and never more often than
`SPOT_FOLLOW_COOLDOWN_MS`, or the caption chases the board around the screen.

**The overlay must keep swallowing input for the settle window after a step change, not only
while a caption is up.** One physical tap is two events (a touch plus the mouse event synthesized
from it). The first half dismisses the caption; the step advances to a doing step; the overlay
drops to MOUSE_FILTER_IGNORE — and the second half lands on the board. In Couples, dismissing the
"Picked up" caption with a tap that happened to sit over a card registered as choosing that card.
`_apply_dim_filter()` keeps the overlay at STOP while `Time.get_ticks_msec() - _step_opened_ms <
STEP_SETTLE_MS`, and it must be called AFTER `_step_opened_ms` is updated — applying it first
measures the window against the step that just ended, which is always long past, so the guard
never engages.

**A game that has a tutorial never shows its instruction text automatically.** The tutorial IS
the instructions, delivered one beat at a time — so the wall of text is suppressed on the first run
(where the menu calls for the tutorial instead) and on every run after (where it would just be a repeat of what
the tutorial already taught). It stays reachable on demand: pressing I, or the help menu, calls
`show_instructions(parent, false)` and always gets the text. Games with no tutorial do the
same since 2026-12-24 (Weris, Friends, Mosaic, Moving Cards, Night Wire, Polka Dots): their text no longer opens over the
poster; "How to play" calls with light and PLAY's "First time?" offers the text.

**A step must never be a dead end, and a step that depends on a control outside the game's own
scene is the one most likely to become one.** The app's bottom bar belongs to the root scene, not
to the game, so a game's tutorial cannot fully account for it. Where a step waits on one of those,
give it a `tick` that performs the action itself after ~20s: the player still sees what the control
does, and a press that never lands cannot strand them. Steps that wait on the game's own board do
not need this — the harness covers those.

**An instruction must appear on a step where the game accepts it RIGHT NOW — not one step early.**
Three separate things can refuse an action: the caption's own freeze (a talking step), a
game-specific hold the tutorial itself applied, and a game state that forbids it by design. Headlights
hit all three: the steering instruction sat on the talking step that parked the truck, and later the
delivery step could open during zoom_unzoom()'s 4-second look, when movement is refused anyway. A
player who follows an instruction and gets nothing concludes the controls are broken — and keeps
trying, so they do not tap to continue either. Worth an explicit harness check per game: find the
captions that name a control, and assert the game would honor it at that moment.

**Never ask for an action the game will not accept yet.** Headlights told the player to "go — find
the way to dock 4" while the truck was still frozen for the countdown. If a step is a look-and-
remember beat, word it as one, and say plainly why they cannot move.

**A global signal may have more than one sender, and the other one may not be paused.** The app
root carries its own spare `GenericGameHUD` alongside the game's. Its `game` is null, so every
`if game and game.paused()` guard inside it is dead and it keeps running under a tutorial caption.
Headlights' countdown froze on screen while that hidden twin counted to zero in real time and fired
`sig_global_countdown_finished`, zooming the camera in with a 5 still showing. When a step depends
on something reaching a state, watch the thing the PLAYER can see, not a signal that anyone may
emit.

**A spotlight derived from a moving thing's position will chase it.** Dispatch framed "the next
door ahead of the truck", recomputed every frame — so as the truck drove, the frame hopped from
door to door while the player was trying to tap it. The fix is almost always to stop the moving
thing for that step rather than to chase it with the frame; pinning the target is a weaker
second-best, and is redundant once the motion is held.

**A tutorial has to survive the player getting it WRONG — that is when they most need it to keep
going.** Three separate dead ends in Lineup, Glimpse and Witness all came from protecting the
correct path and leaving the wrong one stranded: a wrong pick clears the board (so a static freeze
means no next round ever arrives), and a wrong direction dot ends the question and clears every
button (so a step waiting for "the right answer" waits on things that no longer exist). Wait on an
event that fires on ANY answer, and say what happened in a reactive caption.

**Hand the caption placer several small obstacles, not one merged box.** Glimpse's candidates ring
the board, so their bounding box is most of the screen: as one rect the constraint is unsatisfiable
and the caption lands straight on them. Listed individually, the empty center of the board becomes
obvious and the caption goes there. Measured: 2 of 2 candidates covered before, 0 of 2 after.

**"The timer runs on game_time, which excludes paused time" protects the TALKING steps only.**
An action step is unpaused by design — that is what makes it an action step — so anything with a
deadline still expires while the player decides. Lineup, Glimpse and Witness all needed an explicit
`tutorial_freeze_board()` on top of their game_time timers, and I skipped it on all three because
the game_time detail made the problem look solved.

**But do not freeze through a step that is WAITING for the board to advance.** Lineup's lineup only
appears once the model times out; freezing across that await deadlocked the tutorial until the
step's own 60s timeout fired, and then it carried on with an empty board. Freeze the talking steps
and the decision steps; release for the awaits that need the game to progress.

**A frame around SEVERAL things needs more clear space than one around a single thing.** Building a
multi-option rect from one bare tile per option, while every single-option frame is 1.5 tiles, made
it hug their outlines. Give each enclosed item ~1.4x the single-option box; measured, that moves an
option's center-to-frame-edge from 0.5 to 1.15 tiles.

**A per-round deadline has to be held for the whole tutorial, not just the talking steps.** A
caption freezes `game.game_time` and with it any deadline measured against it — but the doing
steps run unpaused, and that is exactly where a first-timer is slow, because they are being asked
to do something for the first time. Couples gives 6s per board; being told to find the pair and
then losing the board to the clock teaches nothing. Keep the timer bar visible but held, so the
step that explains it still has something to point at.

**Unpause means the whole game is running, including whatever moves by itself.** A step that waits
on a button press is not a talking step: the board is live. Headlights' truck drove off during the
Zoom and Clue lessons and could deliver a packet no step was waiting for — and since the runner
holds exactly one pending event, that spent delivery left the final step waiting forever. Park the
self-moving parts for any step that is not about them.

**Read counts from a source that has already settled.** A value mid-animation is not the value.
Headlights' packet list shrinks from a tween callback ~0.5s after delivery, so the coach read the
old count and said "one down, 2 to go" with two packets total.

**A game whose actor moves on a hand-rolled interpolation does not stop when the game pauses.**
Tweens and timers do; a `_process` that lerps between two points does not. Headlights' truck drove
on under captions until `agent._process` learned to push its move's start time forward by the
paused duration — which suspends it mid-tile and resumes it without a jump.

**Anything gated on `not game.paused()` will never fire during a talking step.** Headlights' truck
is dispatched by a timer with that guard, so it simply never arrived while the coach was talking
about it. If a tutorial needs something a paused-gated timer produces, produce it directly.
