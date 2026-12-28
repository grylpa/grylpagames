# Change — design

## Overview
Change is a **make-exact-payment** game. Each board shows a **target amount** to pay and a
**pile of overlapping coins**. The player **drags** coins from the pile into a **tray**, then
presses **Pay**; the sum of the coins in the tray is checked against the target. There is no
running total shown for the tray — the player must judge it themselves. A board **always has at
least one exact solution** (the target is generated as the sum of a subset of the coins on the
board). Modeled on Couples/Dino: top timeout bar, per-board and per-level time budgets, phase
machine, scoring and level flow.

## File structure
```
change/
├── scripts/
│   ├── globals.gd       # ChangeG autoload: game util + settings
│   ├── level_config.gd  # ChangeLevelConfig autoload: LEVELS array
│   ├── coin.gd          # a single struck coin (one relief picture for all, art/coins.png)
│   ├── level.gd         # gameplay: pile build, drag, tray, pay check, phases, scoring
│   ├── round_card.gd    # the round's verdict card (drawn)
│   ├── menu_world.gd    # the menu's poster; menu_coin.gdshader: one of its coins
│   └── main.gd          # orchestrator: menu, HUD, help, scores (mirrors couples/main.gd)
├── scenes/
│   ├── level.tscn       # CanvasLayer + level.gd (UI built in code)
│   └── main.tscn        # Main + Level + HUD + GameTick + Help
└── art/
    ├── coins.png             # the coins' relief pictures
    ├── board_<m|d>.webp      # the counter and its tray, a phone's and a computer's
    ├── scene_*.webp          # the poster's shop, its lamps, how near things stand
    └── game_screen_200.png   # chooser tile (a ray-marched cash register)
```
**The coins are STRUCK** (`coin.gd`, 2026-12-24, `devtools/make_coins.py`; they were shaded circles with embossed text): each has a
real height -- a raised beaded rim, a branch of leaves, the value cut into the metal -- kept as a relief picture
(`art/coins.png`) that `scripts/relief.gd` lights from the upper left, even as the poster turns them; copper, silver and gold.
A coin is positioned at its **center**; the level moves it by setting `position`.

**Each has its own metal** (2026-12-28; four silver ones looked alike in a pile): 1¢ copper, 5¢ a warm nickel, 10¢ bright silver, 25¢ silver, 50¢ silver in a brass ring, $1 gold.

**The board** is the poster's SHOP COUNTER from straight above, one ray-marched picture a platform (`art/board_m.webp`, `board_d.webp`; 2026-12-28, `devtools/make_change_board.py`, `devtools/scenes/change_board.glsl`): deep blue MARBLE with gold and pale veins
and a brass line let into it, a glass case of sweets in wooden boxes along the top behind a brass bar (kept dim: the clock and the score stand over it), the tray (a honey walnut frame with a strip of BRASS round its outer and its inner edge,
so its straight sides are clear, a sunk bed of red-brown leather with a waxed seam, its name on a brass plate), and at the edges, where no coin goes, a ball of string that the price tag hangs from,
a jar of sweets, two wrapped sweets, a bill and a pencil. **It is made for the layout's own numbers**: change the tray or the Pay button in `_layout` and it must be made again (`LAY` in the tool). Before: for a day brown boards, on
which a walnut tray's edges were lost ("the whole background is lacking", the author); two shaders, a plain
counter and a tray (from 2026-12-24), and a green cloth before that, which had a card table's look.

**Sounds** (`devtools/make_change_sounds.py`, synthesized): `pick` (a light metallic tick, -8 dB)
when a coin is picked up, `felt` (a soft tap, -6 dB) when it is set down outside the tray, `tray` (a
clink and a smaller one as it settles, -4 dB) when it lands in the tray, `correct` (a run of coins and
a register bell) and `wrong` (a soft low wooden knock). They replaced an arcade coin and a swoosh.
**Ambient** (2026-10-30; it had none): `change_ambient.ogg` (`devtools/make_ambient_sounds.py`
`change`), a corner cafe -- relaxed electric-piano comping in F, a plucked upright bass, a brushed
shaker, a vibraphone tune now and then -- at -6 dB while the board is up (`main.gd` `show_level`),
stopped at the menu. Nothing in it falls on the beat in a way that could pass for a coin.

**The chooser tile** is a ray-marched picture (`devtools/scenes/tiles/change_c.glsl`, `devtools/make_tiles.py`; the author chose it 2026-12-26): an old red and brass CASH REGISTER, its drawer open on
copper, silver and gold coins. They wear a STAR instead of a value: a tile carries no numbers. Before it: a drawn pile of coins.

## Autoloads
- `ChangeG` — `game := GenericGameUtil.new("Change","change",0,2,0)`, settings save/load.
- `ChangeLevelConfig` — `LEVELS` + helpers (mirrors couples' config helpers).

## Coin denominations
`DENOMS = [0.01, 0.05, 0.10, 0.25, 0.50, 1.00]` (money value). Each has a **relative physical
size** `DENOM_REL` (a dime is smaller than a quarter, etc.) and a picking weight `DENOM_WEIGHT`
(fewer pennies/dollars). Color by kind: see "Each has its own metal". The
denomination is drawn **stacked** — big numeral with the unit symbol on its own line below it
(coin convention, like Euro coins): `5` over `¢`, `1` over `$`. Written amounts (the Pay target)
stay inline: `$1.35`. Actual drawn diameter = `coin_base * DENOM_REL[i]`, where `coin_base`
comes from the level's `coin_size` key.

## Level config params (per LEVELS entry)
| field | meaning |
|-------|---------|
| `id` / `name` | level id (monotonic) / display name |
| `coin_size` | `"big"` / `"med"` / `"small"` — base coin size (fraction of screen width: 0.20 / 0.155 / 0.122). Each denomination keeps its own relative size on top of this. |
| `board_time_sec` | seconds a board stays up before a non-answer = miss |
| `gap_sec` | blank pause between boards |
| `duration_sec` | level length; the level completes when it elapses |
| `num_coins` | total coins in the pile |
| `overlap` | `"none"` / `"med"` / `"max"` — how much piled coins cover each other |

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`board_time_sec` x0.95 a step (to 18), `num_coins` +1 every 2 steps (to 18). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
there says "This is the top level: the next one is a step harder." 

**Levels 7 and 8 get 28 and 32 s a board** (2026-12-24; they had 24 and 26, and 8 had 22 before 2026-12-05): a careful player
(`devtools/bot_players/change.gd`, timed as `measure_change.gd` does) needs about 25 s and 27-31 s on their boards of 12
and 14 small, heavily overlapping coins, and failed both levels every time; now it passes both, 3 of 3.

**Levels 5 to 8 get 31, 34, 41 and 43 s a board** (2026-12-25; were 26, 26, 28 and 32): an AVERAGE player (`BOT_SPEED=1.4`) needs a median of
23-28, up to 34, 34-38 and 36-42 s on them and never passed any of the four; a slow one (2.2) still does not.

## Gameplay flow
- **Pre-level popup** (`game.show_game_popup`, the shared briefing card — see "The level intro" below): coins, board time, total time -- facts only; "drag coins into the tray, then press Pay" is the instructions screen's (it opened every card until 2026-11-12).
  Play starts when it closes (`closed` → `_on_game_popup_closed`).
- **Board build** (`_build_board`): pick a denomination per coin (weighted). Choose a **solution
  subset** (proper, non-trivial when `num_coins ≥ 3`: `2..num_coins-1` coins) and set the target
  = sum of that subset — so an exact answer always exists. Coins are created and placed.
- **Placement** (`_place_coins`): coins are dropped into the pile rect. `overlap` sets a
  min-center-distance as a fraction of summed radii — `none` ≈ 1.04 (rejection-sampled to avoid
  overlap, roomiest fallback), `med` ≈ 0.55, `max` ≈ 0.16 (heavy overlap, some coins fully
  hidden). Later coins get a higher `z_index` so they draw on top.
- **Dragging** (`_on_catcher_gui_input`): an invisible full-screen `Control` catches drags
  (coins are Node2D and take no GUI input). On press, the **topmost** coin under the point
  (highest `z_index`) is picked up and raised to the top; motion moves it (clamped to the
  play area); release drops it. **Mouse events only** (both touch↔mouse emulations are on).
- **"In the tray" clarity**: a coin counts as in the tray when its **center** is inside the tray
  rect. While dragging, such a coin shows a live **green halo** (`coin.set_in_tray`), and on
  release `_drop_coin` **snaps it fully inside** the tray (`_snap_into_tray` — clamped so the
  whole coin sits within the panel; centered on an axis if the tray is smaller than the coin).
  So there's no straddling-the-edge ambiguity.
- **Pay** (`_on_pay_pressed`): sum the values of coins whose **center is inside the tray rect**;
  correct if `abs(paid − target) < PAY_EPSILON` (0.005 — never plain `==`, avoids float error).
- **Phases** (`_process`, driven by `game.game_time`): IDLE → SHOW (pile up, timeout bar counts
  `board_time`) → FEEDBACK (the verdict card) → GAP → next board. Board timeout = miss.
  **The verdict is a drawn card** (`round_card.gd`, 2026-12-09; the author: "improve the round message"; it was a
  bare label on a half-black box), centered in the play area: a lit disc with a check (green), a cross (red) or a
  clock (amber), "Correct!" / "Not quite" / "Too slow" in the display face, a line in plain words in the text face
  ("You paid exactly 35¢", "You paid 40¢: 5¢ too much", "... 5¢ short", "Time ran out. It was 35¢"), and the points
  ("+25 points (speed bonus 10)", "-4 points"). It pops in with a small overshoot and fades out (`dismiss`); a miss
  stays 1.6x `feedback_ms`, its line has more to say. Loaded by path (no class_name).

## Layout (`_layout`, all platforms — no per-platform sizes)
Header → timeout bar → target amount + instruction → **pile** (top) → **tray** (bottom) → **Pay**
button → app bottom bar. The app bottom bar is anchored to the full-canvas bottom and is taller
on mobile (~70px) than `MainGlobals.footer_height` (40), so `bottom_reserve = max(20, bar_h −
footer + 10)` is subtracted; the Pay button sits just above it and the tray/pile fill the rest.
The Pay button is a KEY (2026-12-28, `scripts/card_parts.gd` `dress(b, "key", "")`): a high, round-edged, polished green cap standing 6 units up out of the counter on its own dark side (the button's `deep`), which goes down under the
finger. A flat plate with a bell on it "doesn't look like a button" (the author).
Coin base diameter is a fraction of screen width, so sizes scale with the screen; off mobile
(wider/shorter screens) all coins are scaled by an extra ×0.70 so they don't dominate.

## Scoring & progression
- Correct: `+15 + speed bonus`, `add_correct_or_mistake(1,0)`, coin sound.
- Wrong / timeout: small `-penalty` (capped at current score), `add_correct_or_mistake(0,1)`.
- **Level completes on `duration` elapsing** — `game.game_over_on_time_out = false`, so the
  clock running out fires `sig_time_over` → `_level_done(true)` (advance). Max level loops with
  no popup; otherwise a level-done popup with accuracy + mean time.
- Score row: `[didwin, wasaborted, level_id, mean_response_time_ms, pct_correct]`.

## Key pitfalls
- **Always solvable**: the target is derived FROM the coins present (sum of a subset), never
  chosen independently — do not change that or a board could become impossible.
- **Epsilon compare** for Pay: `abs(paid − target) < 0.005`, never `==` (float rounding).
- `game_over_on_time_out` stays **false**: `duration` is a per-level budget, not game-over.
- Layout is re-applied on popup close + a deferred `_layout()` in `new_game` (menu→level
  transition can run before the viewport settles — same fix as couples/dino). Coins are built
  only after the popup closes, so `_layout` never has to reposition an existing pile.
- **Drag uses mouse events only** (both mouse↔touch emulations are on); the invisible catcher
  Control keeps the drag through release (Godot mouse-focus capture) even over the Pay button.

## Tutorial

Coached tutorial in `change/scripts/tutorial.gd`; see `docs/tutorials.md` for the framework.

- **Entry**: `main.gd::_ready` consumes `MainGlobals.pending_tutorial` via `take_pending_tutorial("change")`
  and defers `start_tutorial`, which calls `game.begin_tutorial()` **before** `new_game()` (that runs
  `game.reset(true)` -> `convert_ongoing_score_to_permanent()`, which would commit the player's
  unfinished real session). `ChangeG.starting_level_id` is saved/restored by hand — it lives on the
  autoload, not on the `GenericGameUtil` instance, so the tutorial snapshot does not cover it.
- **Hooks in `level.gd`** (all no-ops outside tutorial mode): `_show_board` emits `board_shown`;
  `_drop_coin` emits `coin_in_tray` / `coin_out_of_tray`; `_resolve` emits `paid`, `paid_correct`,
  `paid_wrong`.
- **`_forced_boards`**: a normally-empty queue of fixed boards consumed one per round, taken from
  `tutorial.gd::tutorial_boards()`. The coach names an exact amount ("put 35 cents in the tray"),
  and only a fixed board can promise that amount is actually payable with the coins on screen. The
  boards live in `tutorial.gd` next to the text that names them so the two cannot drift apart.
- Board 1 is `overlap: none` so the coins are readable while the drag/tray/Pay loop is learned;
  board 2 is `overlap: max` specifically to teach that coins hide underneath each other, and the
  player **pays it unaided** — the piled board was previously only described across two frozen
  talking steps, so they were shown a heap, told to dig through it, and never given a chance to
  touch it. The tutorial now hands that board over as a real exercise.
- The probe checks both factual claims the captions make about these boards: that each stated
  target is reachable as a subset of the coins on the board, and that `overlap: max` genuinely
  buries at least one coin (otherwise "there are more coins here than you can see" is false).
- The level's intro popup is skipped in tutorial mode, and `board_time_ms` is stretched to 180 s
  because the timeout bar is being explained rather than raced.

### Tutorial: caption placement

The board fills the screen top to bottom — pile, tray, PAY — so a caption docked at the bottom sat
on 94% of the tray on the very step that says to put coins in it, and the player could neither see
the tray nor drag into it. `main.gd` passes all three rects as the runner's `keep_clear`, which
pushes the caption into the band above the pile on player-action steps. Talking steps still dock
low: the board is frozen there and nothing under the caption can be reached.

### Tutorial: the "look underneath" step

It says "drag the top ones aside", so it has to be a doing step. As a talking step the board was
frozen: the drag could not happen, and the press that began it dismissed the caption — so trying to
do what the coach asked skipped straight to the payment step. It now waits on `coin_moved`, which
`_drop_coin` fires wherever the coin ends up.

### Tutorial: paying the named amount

Three things stopped the coach's stated amount from being payable:

- Step 4 says "drag **a** coin into the tray", and whatever the player dragged was still there when
  step 6 said "put in exactly 35 cents". With the 5c in the tray, paying 25+10 came to 40c and was
  rejected — the player followed the instruction exactly and was marked wrong. Step 6's `setup`
  now calls `tutorial_clear_tray()`, and step 5 teaches dragging a coin back *out*.
- The payment steps waited on `paid`, which `_resolve` fires for a wrong payment too, so pressing
  PAY with anything in the tray advanced the coach to the next pile. They now wait on
  `paid_correct`.
- That could have hung, since a missed board is normally replaced. In `tutorial_mode` `_resolve`
  pushes the board's spec back onto `_forced_boards`, so the same pile returns and the player
  retries against the amount the caption still names.

`_tutorial_setup()` also cuts `gap_ms` (1000 -> 200) and `feedback_ms` (1200 -> 500) so "Another
pile." is not followed by a second of nothing. `_load_level` restores both.

## The level intro

The briefing is the shared card (`GenericGameUtil.show_game_popup` -> `scripts/result_card.gd`),
the same one every other game uses, on its BRIEFING tone (cool header, "Start" on the button). It
replaced `show_text_popup` / `PopupText`, a fixed-size yellow panel that sized itself to its text
and so needed every line hand-wrapped with `\n`.

Two things follow from that and both matter when editing the text:

- **Prose is written as sentences.** The card wraps it. Hand-broken lines now come out as separate
  centered fragments.
- **A fact is written `Label: value`** and is set as a table row, label left and value right, with
  a hairline between adjacent facts. So the facts are grouped together, not scattered between the
  prose lines, or they end up as separate one-row tables.

Play still starts when the card closes, now via `MainGlobals.sig_game_popup_closed` (connected
once, guarded with `is_connected`) instead of the popup instance's own `closed` signal.

## What this game measures

Session records are the v6 named-dictionary format (see `scripts/generic_game_util.gd`
and `scripts/session_stats.gd`). Metrics reset centrally in `reset(from_scratch)`.

Response times are handed to the shared session record as a whole distribution, not just a mean: `game.record_times()` in `main.gd::get_game_score()` stores spread, median, within-session slope and lapse count beside the mean. The spread is the point — it moves before the mean does.

**How each board went (2026-12-03).** Every board files a trial `{outcome, coins, fewest, on_board}` and counts `boards_exact` / `boards_over` / `boards_under` / `boards_timeout`: overpaying, underpaying and running out of time are different slips. For a board paid exactly, `coins_used` and `coins_fewest` (the fewest coins on that board that make the amount, `_fewest_coins_for`, a table over cents) give `extra_coins` -- extra coins per exact payment, the efficiency that slips before success does. The Progress tab shows it as the game's own reading.

## To the screen's foot (2026-11-11)

The counter is sized to `full_screen_size`, not `screen_size`: it runs on down behind the app's button
bar (it stopped 40 units short, at the footer, and the clear color showed there).

## The main menu's poster

`scripts/menu_world.gd` (`main.gd` `menu_backdrop()`), one of the RAY-MARCHED posters on `scripts/scene_poster.gd` (`main/docs/pictures.md`; 2026-12-28): THE CORNER SHOP, PAYING EXACTLY (`devtools/scenes/change.glsl`). An old brass
register, its till open, on a counter of deep blue marble (the board's own stone; on brown boards its wooden drawer was lost), its drawer's front framed in brass, its top a stepped cornice with a crest as wide as the
machine (it had a small half disc with loose balls beside it), jars of sweets at both sides, shelves of tins behind, the late sun through the shop's window.

A price comes up on an enameled plate in the register's window. Coins ROLL in over the counter from both sides, one every `EVERY` 0.78 s, lean, run round and spin down flat on the leather mat until they make just that much; the till rings
(gold light in it, stars off its crest), and they flip over into its drawer, a bay each in the order they lie so no two cross, while the next price comes up. Never a pause.

- **They roll by real sums** (`_way_of`, worked out once a size): a leaning coin turns the way it leans, faster the slower it goes, and its rim lays down on the counter exactly the way it goes along. The way is worked out from its start
  and then moved so that it ends where the coin is wanted. The first lies in the middle and the others beside it by turns, left ones from the left, so none ever rolls through one that lies there.
- **Each is a real disc** seen by the picture's own camera (`menu_coin.gdshader`): every pixel looks for the coin, reads the game's own struck face or its reeded edge, and is lit by the shop's lamps. The till's front hides it as it falls in.
- `solids()` is for `devtools/probe_motion.gd`, which must pass.

Before: a slow shower of coins and a big price tag before a shop drawn in the engine (2026-11-18). Made up, never the board: the menu also opens mid-game.

## Audio (2026-11-19)

the MENU has its own loop (`art/sounds/change_menu_ambient.ogg`, `devtools/make_ambient_sounds.py` `change_menu`): the game's music with the poster's world in front -- coins set down and counted, one spun, the till.
