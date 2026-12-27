# Nudge — design

Display name **Nudge**; the folder, the autoloads (`PtbitsG`, `PtbitsLevelConfig`) and the
`file_names_prefix` stay `ptbits` — that prefix names every saved score and settings file.

Colored balls fall into a walled arena. Down each side sits a basket, one per color. You drag a
**tool** — a disc on a stick — and push each ball up and over into the basket of its own color,
dropping it in from the top. A tool only interacts with balls of ITS color; every other color passes
straight through it.

## Files

```
ptbits/scripts/
├── globals.gd        PtbitsG autoload: starting level, save/load settings
├── level_config.gd   per level: num_colors, gravity_scale, spawn_interval, rounds, ball_radius, time_sec
├── main.gd           orchestrator: menu, HUD, instructions
├── level.gd          the arena: walls, baskets, bumpers, tools, balls, dragging, scoring
├── ball.gd           a ball: speed cap
```

## How the color rule is implemented

Physics layers, not code checks. `_color_bit(color_id)` gives each color its own bit; a tool is put
on its color's layer and masks only that layer, so a mismatched ball genuinely passes through it —
there is nothing to "get wrong" at the collision level. `LAYER_OUTER` carries the walls, which every
ball collides with.

## Dragging

`_grab_at(pos)` does NOT grab the disc. Each tool has a **loop handle** `grab_offset` (44 px) below
its disc, with a grab radius of `loop_radius + 34`. Grabbing there keeps the finger off the disc and
off the ball being pushed, which matters on a phone. This is the single least discoverable thing in
the game: a player who presses the disc gets nothing and concludes the tool is not draggable.

The dragged tool is an `AnimatableBody2D` moved toward the finger at up to `TOOL_MAX_SPEED`, so it
sweeps balls rather than teleporting through them.

## A round

`_spawn_ball()` drops a ball of a random color from a band between the basket columns (so nothing
falls straight in). `_resolve_ball(ball, scored)` scores 15 plus a speed bonus, or costs up to 5 for
a ball lost out of the bottom. The level ends after `rounds` balls are resolved or `time_sec` runs
out. Levels add colors (2 → 4), raise gravity and shorten the spawn interval.

### The top level is endless (2026-12-05)

The last level is a normal-length level played again after every PASS, a step harder each time, until the player can no
longer keep up; a failed one comes back at the same step, and a new play starts at step 0. It is the shared mechanism
(`GenericGameUtil.endless_cfg` / `top_step`, every game): this game's `ENDLESS` in `level_config.gd` says what tightens --
`gravity_scale` x1.05 a step (to 0.8), `spawn_interval` x0.95 a step (to 1.3). A record played above the top carries `harder_by`, the level label reads "Level N, 2 steps harder", and a pass
there says "This is the top level: the next one is a step harder."

## Pause

`_update_pause_freeze()` sets `freeze` on every ball whenever `game.paused()`, so a tutorial caption
holds the arena still — balls included — rather than letting them fall while the player reads.

## Tutorial

`ptbits/scripts/tutorial.gd` (10 steps), entry `ptbits/scripts/main.gd::start_tutorial()`, level 1.

Three things need showing rather than telling:

- **Where to hold the tool.** The ring below the disc, not the disc itself — `_grab_at()` only
  accepts a press near the loop. The step spotlights the loop alone (`tutorial_tool_loop()`, a
  point, not the whole tool) and waits for a real `tool_grabbed`. Framing the whole tool here
  would point at the wrong half of it.
- **That a tool only touches its own color.** Taught by handing the player a blue ball and asking
  them to bucket it: the red tool they have been using passes straight through it.
- **The up-and-over motion.** A ball only scores if it comes in over the rim from above (the
  `armed` flag in `_process`), so the caption says so and the two doing-steps make the player
  perform it.

Specific to this game:

- Spawning is held for the whole tutorial (`tutorial_hold_spawn`) and every ball is placed by a
  step — `tutorial_spawn_ball(color)` from a `setup`, `tutorial_ensure_ball(color)` from the step's
  `tick` so a ball missed or wedged mid-lesson is quietly replaced instead of stalling the step.
- `_tutorial_setup()` also sets `rounds` to a million: `_resolve_ball` ends the level the moment
  `rounds` balls have resolved, which would drop a "Level 1 completed" popup on top of the coach.
- `new_game()` skips the pre-level popup in tutorial mode and emits `started_playing` directly.
- The pre-level popup holds the level's facts only -- `Balls`, `Colors`, `Time` (2026-11-12; it opened
  with "Sort N balls into their matching-color baskets", which is the instructions screen's).
- `tutorial_release_drag()` runs in the setups after the grab step. While the coach talks the game
  is paused and `_input` returns early, so the finger lift is never seen; without this the tool
  lurches to the last touch point when play resumes.
- Events reported to the coach: `tool_grabbed`, `ball_spawned`, `ball_scored`, `ball_missed` — all
  `game.tutorial_notify`, no-ops outside tutorial mode.
- Points for the coach, all in screen coordinates: `tutorial_tool_rect`, `tutorial_tool_loop`,
  `tutorial_basket_rect`, `tutorial_all_baskets_rect`, `tutorial_ball_pos`, `tutorial_floor_rect`.

## The look (`ptbits/scripts/arena_art.gd`)

**Inside the poster's cabinet** (2026-12-11; the author: "make the game as pretty as its poster"). The menu poster shows the
game played inside an old arcade cabinet; the arena is now that cabinet's own playfield, the same parts in the same
places. Before it was a cool machined chamber (perforated steel floor, neon wall strips, plastic tubs, gray wedges),
and before that four flat fills. One light, as before: the funnel at the top center, where the balls come from.

| Part | What it is |
|---|---|
| `field` (still) | the cabinet's varnished top rail behind the counters (wood grain, a brass strip); the deep violet board, lacquered (a fine mottle), printed with gold stars and faint cream guide arcs inside a CREAM PINSTRIPE with turned-in corners; the funnel's warm light falling on it; shade at its edges; the painted red band where a missed ball is lost |
| `fixtures` (still) | steel side rails with brass rivets; the BRASS FUNNEL (a hopper in the rail, panels converging on a spout as wide as the band the balls fall in, a rolled lip, a collar, rivets); the bumpers; the baskets' backs |
| `bumper` | a chamfered brushed-steel wedge (its collision triangle), a RED RUBBER band along its two sloped faces round three chrome posts (a pinball slingshot), an amber lamp in its middle that blazes when struck (`bumper_glow`, live) |
| `basket_back` / `basket_front` | a round CUP OF COLORED GLASS seen a little from above (2026-12-24; its front was cut away and it read as a flat U): the back is the far wall through the mouth, a thick glass foot and the round floor exactly where a ball rests (the interior's bottom), standing on the TOP of a wooden shelf; the front, over the balls, is the thin near wall, two bowed gold bands, the foot's near edge and the near half of the rolled rim. Mouth (`MOUTH`) and foot (`FOOT`) are both ellipses -- a straight foot under a round mouth looked wrong |
| `tool` | THE POSTER'S PADDLE: a thick glazed disc of its color (its edge showing below the face) with a lighter BOSS at its center and a brass rim, on a THIN brass rod through an all-brass loop and on below it -- every part centered on the rod's line; the disc TURNED ~30 degrees about the rod (`TOOL_YAW`) as the poster's are, its thickness a band on the right with the back face's brass rim at its edge, all inside the collision circle (a first version, a thick rod with its shine off to one side and a loop wrapped in color, looked off-center and "nothing like the bats in the poster", the author) |
| balls (`globals.gd`) | GLASS MARBLES: darker at the rim, a bright caustic inside the lower right, a twisted vane through the middle; the sheen a small curved window of light, a second faint glint and a thin rim |
| live (`level.gd` `_draw`, `_draw_basket_fronts`) | the lane chevrons' chase, each basket's breathing pool and halo, dust in the light, ball trails; over the balls a struck bumper's light and a basket's score flash |

**The still parts are drawn ONCE** (`level.gd` `_still_field` z -5, `_still_fixtures` z 0 before the tools and
balls, `_still_fronts` z 19: three `DrawnOnce` layers, redrawn only when a board is laid out, `_redraw_stills`). The
whole arena used to be redrawn every frame, some 1,400 perforations included; now ~6 ms of GPU time a frame on the
laptop's Intel graphics.

### Rules that must not be broken here

- **Every LIVE polygon is a convex quad or a triangle** (the still layers are drawn once, so they may have stars). `draw_polygon` triangulates its input EVERY
  frame, and a concave outline can triangulate differently frame to frame — that is what made
  mother's dune crests crawl. Convex input has exactly one triangulation, and per-vertex colors
  then give a real gradient in a single call instead of a stack of banded strips.
- **The white highlight on a ball cannot live in the ball texture.** The texture is white and
  tinted per ball with `modulate`, which MULTIPLIES: white times a saturated red is red, so a
  specular baked into it is just a paler patch of the ball's own color. Each ball is therefore
  three sprites — `glow_texture` halo behind, tinted `ball_texture` sphere, untinted
  `ball_sheen_texture` in front.
- **What is drawn is what the ball hits.** `tool_parts().disc_radius` IS the collision radius and
  `basket_parts()` is laid out from the same interior polygon and half-wall-thickness as the
  collision boxes. A disc drawn a few pixels off its shape makes pushes feel wrong for a reason the
  player cannot see. The probe asserts both.

### The grab hint

The loop handle is the least discoverable thing in this game — a player who presses the disc gets
nothing and concludes the tool is fixed. The loop now pulses (`_grab_hint`, two rings) until
`_begin_drag` fires for the first time, then fades over ~0.45s and never returns. A hint that stays
forever is decoration; one that retires the moment it is understood is instruction.

### Feedback

`_pop_at()` floats the score change where it happened (`+15`, `−5`), because the HUD number
ticking is not something a player can connect to the ball they just lost. A scored ball also
flashes its OWN basket only (`_basket_flash[color_id]`), and a ball passing a deflector glints it —
proximity to the face, not physics contacts, so no ball needs contact monitoring turned on.

`_update_art()` runs BEFORE the playing/paused guard in `_process`: the arena keeps breathing while
a tutorial caption holds the balls still, which is the difference between paused and switched off.

### Why the rim overhangs

The first version put a flat, near-white cap on top of each of the two walls, and every basket read
as a **horseshoe magnet** — a U of saturated color with a bright tip on each prong is exactly how a
magnet is drawn, and the red one was unmistakable. Three changes, all in `basket_parts` /
`basket`:

- the rim overhangs the wall **outward** by `COLLAR` (7px) and is bevelled underneath, which is
  what a bucket rim does and what a pole face never does;
- the highlight on it dropped from `lightened(0.72)` at full alpha to `lightened(0.34)` at 0.55 —
  bright enough to catch the light, not bright enough to be a pole;
- two **ribs** band the body, breaking the smooth silhouette the magnet reading depends on.

The probe asserts the overhang is outward and that neither rim reaches over the mouth the ball has
to drop through.

### Two passes, with the balls in between

A ball that lands in a basket is IN it, not in front of it. The level's own `_draw()` runs before
every one of its children, and the balls are children, so anything the basket drew there was behind
the ball unconditionally — a resting ball covered the near wall completely and read as sitting on
top of the cup.

So a basket is drawn twice: `basket_back` (halo, shadow, body, cavity, lip shadow) from the level
itself, and `basket_front` (ribs, rims, rim lights, score flash) from `_basket_front`, a Node2D at
**z_index 20**. It has to be a z_index and not tree order: balls are added as children as they
spawn, so they always come later in the tree than any node created in `_ready`.

Score pops (z 62) and the miss cross (z 60) stay above both.

## What this game measures

Session records are the v6 named-dictionary format (see `scripts/generic_game_util.gd`
and `scripts/session_stats.gd`). Metrics reset centrally in `reset(from_scratch)`.

Response times are handed to the shared session record as a whole distribution, not just a mean: `game.record_times()` in `main.gd::get_game_score()` stores spread, median, within-session slope and lapse count beside the mean. The spread is the point — it moves before the mean does.

**Every ball (2026-12-03).** Each ball resolved files a trial `{color, scored, ms}` and counts `balls_scored` / `balls_lost`; the record derives `balls_lost_pct`. Lost balls by color say whether one tool is the trouble.

## The chooser tile

`art/game_screen_200.png` (200 x 200) is **drawn** (`devtools/make_thumbs.py`, `nudge()`): two coiled baskets, red
and blue, and above each a ball of its color with a paddle of that color pushing it up, on a plain blue gradient.
**The chooser tile** (2026-12-11, installed): a CONCEPT ICON, not the game's look (the author: "concept. try to not think
about what we have from the game"). Turned down on the way: the game's cups, paddles and cabinet (drawn in 2-D, built in
3-D, cut from the poster), a fingertip nudging a marble on a board, a marble run with a switch ("so bad"), a feather
nudging the marble ("a knife edge", then "a banana" when small). THE FLICK: `devtools/probe_nudge_tile.gd` renders in
real 3-D a red glass marble balanced on the lip of a red ceramic cup (TURNED from a curved profile -- a foot, a round
belly, a rolled lip; a straight taper read as a bucket) on a walnut table, with a tight contact shadow under the foot
(without it the cup floated), and a hand about to flick it: the index finger curled round onto the thumb, the back of
the curl a hair from the marble. The hand is a real rigged model (`devtools/models/`, MIT), posed joint by joint, the
thumb's pose found by search, skinned and smoothed in the probe (three Loop subdivisions), with SKIN DETAIL in vertex
colors (redder knuckles, pinker fingertips, fine creases across the back of each joint and a deeper fold on its palm
side) and FINGERNAILS fitted to each finger's measured thickness (a pale half-moon, a pink bed, an ivory free edge; the
index's left out -- it lies under the thumb and only glinted). The thumb's nail is on the side AWAY from its pad (its bone's own axis put it on the side,
where it sank into the skin), runs to the real fingertip (the model's last joint stops short of it), and faces down:
from the camera it shows only as its edge, as in a real flick. The colors are sRGB vertex colors (`vertex_color_is_srgb`;
read as linear they were washed out) -- hands built from tubes or a distance field looked like
clay. Rendered into `devtools/thumb_preview/nudge.png` and installed as `art/game_screen_200.png`; the hand is credited in
the About screen and the README.

## Sounds

The physical sounds (`devtools/make_action_sounds.py`, wired in `level.gd`): `grab` a tool picked up (a soft click), `nudge` a tool pushing a ball (a soft bonk; balls report contacts, `_on_ball_touched`, at most once per 150 ms per ball so a resting ball does not buzz), `bump` a ball off a side bumper (a springy twang, on the bumper glow's rising edge), `spawn` a new ball (a bubble pop). An ambient pad (`ptbits_ambient.ogg`, `devtools/make_ambient_sounds.py`) plays while the board is up (`main.gd` `show_level`) and stops at the menu (`show_main_menu`). Before, the game had only a right and a wrong.

Made for this game by `devtools/make_answer_sounds.py` (synthesized, seeded; one timbre per family of
games): a wooden chime for a ball in the right basket, a low wooden note for wrong. They replaced an arcade coin and a swoosh shared by nearly every game in the app.

## The basket's mouth (2026-11-12)

The dark cup interior (`arena_art.gd` `basket_parts` "cavity") starts AT the mouth. It was carried 30 px
above it "so the cup is open at the top", which stood a black upside-down trapezoid up out of every
basket into the arena; the dark interior and the shade under the rim already read as an open cup.

## The main menu's poster

`scripts/menu_world.gd` (`main.gd` `menu_backdrop()`), REAL 3-D on the shared `scripts/menu_poster3d.gd`: AN OLD
ARCADE CABINET in an arcade at night -- a varnished wooden case on turned legs, a brass coin plate and slot -- among
its NEIGHBORS (2026-11-18; the scene "occupies too little of the screen ... empty"): a CLAW MACHINE at the left (red
lacquer, a lit glass box full of plush toys, the gantry and claw, chasing bulbs, PRIZES) and an upright at the right
with its glowing backglass of rays and stars (its emission texture MULTIPLIES: added, it washed white); an arcade
CARPET of neon shapes on navy, a plum damask wall, NEON SIGNS on brackets (ARCADE, PLAY; on a desktop only -- on a
phone they ran into the title, their glow stays). The phone's camera stands closer. Behind its glass
(soft streaks of light), the game in the cabinet's own world: the game's deep violet field with faint seams and
guide arcs, steel side walls, a BUMPER in each lower corner as in the game (`_bumper`: a chamfered brushed-steel wedge, a red rubber ring round two chrome posts along its slope, an amber lamp; it was a flat red box, "what are those flat red things?"), a brass funnel at the top dropping glass
marbles one at a time -- each starts INSIDE it, hidden by its walls, and drops out of its open spout's foot (the spout
is wider than a marble: narrower, the marble showed through it, in front of it and too early, the author) -- four glazed cups in the game's colors on brackets on the side walls, and at the foot the
four TOOLS -- a colored disc (turned a little so it reads as a disc, with a brass ring) on a neck to its loop and a
rod into the slot. As each marble falls, the tool of its color rises to meet it, lofts it up and over into its
cup (the marble goes INTO the cup, which is open at the top), the cup's rim lights, and the tool sinks back
(`PERIOD` 2.7 s). The case, room and field are baked (`ptbits/art/menu_cabinet.webp`); the marbles, tools, cups,
funnel, glass and the panel under the glass (the rods vanish into it) are live. Made up, never the board: a
physical cabinet, not the arena.

**2026-11-18:** the whole glass fits above the menu card; the paddles' brass rims on BOTH faces (the back had none); each cup stands on a wooden SHELF with a rounded lip on brass gusset brackets screwed to the wall (plain brass slabs before); brass rivets down the steel walls; the field printed with gold stars and a cream pinstripe border.

## Audio (2026-11-19)

the MENU has its own loop (`art/sounds/ptbits_menu_ambient.ogg`, `devtools/make_ambient_sounds.py` `ptbits_menu`): the game's music with the poster's world in front -- balls bouncing, a basket's catch.

**A play lost to the clock (2026-12-24)** is saved the moment it ends, once, as not passed. It was not saved until the player went back to
the menu, and then as a level they had left.
