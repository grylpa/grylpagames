# The ray-marched pictures (2026-12-25)

What several games share and no single game's design document should repeat: the posters whose world is one picture, and the boards of
the route games. The tools are in `devtools/` (`devtools/README.md`, "Ray-marched pictures"); this says how the shipped game uses what they make.

A RAY-MARCHED picture is worked out point by point from the shapes themselves, with true soft shadows and lamps that light what stands
round them. It is slow to make (seconds to minutes on a big graphics card) and costs a phone one picture to show. Light is stored as SQUARE
ROOTS, so the dark parts keep their steps.

## Posters: `scripts/scene_poster.gd`

Taxi, Valet, Dispatch, Headlights, Wolves, Storm, Lighthouse, Air Tubes and Detour. A game's `scripts/menu_world.gd` extends it and says in `_scene()`
where the picture's camera stands.

- **The picture** is `art/scene_base.webp` (the scene by its sun or moon), `scene_light_<k>.webp` (every LAMP ALONE, so lamps truly come on and
  go out: `lamp(i, how bright)`) and `scene_near.webp` (how near each thing stands). One shader adds them up.
- **What moves is real 3-D** (`body(kind)`, `scripts/scene_body.gd`): cars, trucks and carts, the collie, sheep and wolves, a boat. Their camera is
  the picture's own. They go behind the houses and trees that stand nearer, are lit by the light that reaches where they stand, and
  throw their shade on the ground. A vehicle's headlamps light the picture live, trees throwing their shadows. Before, they were pictures
  taken from 36 directions: they turned in jerks and their light jumped.
- **Animals walk**: each foot stands still in the world until it is lifted. Detour's monsters walk on two (`Biped`), with arms, a gaze, a lid and brow to each eye, and a mouth that can sulk or grin (`how`: `brows`, `quizzical`, `smile`, `tilt`, `scratch`, `hop`).
- **`devtools/probe_motion.gd` must pass for every one of them.** It drives a poster for minutes and fails a turn that is too sharp, a body
  inside another or inside a tree, a stretch with nothing going on, and action hidden behind the menu's buttons.

## The boards of the route games

### The ground: `scripts/road_ground.gd` and its shader

Valet, Dispatch, Headlights and Detour. One rectangle works out the whole board from a small map of its cells: how far each point
is from a road's edge, rounded corners and all, and from that what lies there, how high it is and what shadow it throws. Each game is
its own world: a hotel's brick drive (Valet), a town (Dispatch), a country road (Headlights), an old courtyard or a dungeon (Detour).
Day, night and rain are looks of the same world. The roads used to be put together tile by tile with strips for curbs.

- **It is painted a few bands at a time**: all at once it froze a weak graphics chip for two seconds. The board is still there from its first frame
  (`_sketch`: the whole ground, a little soft), and sharpens over the next half second. Then it goes into the board's one still picture
  (`scripts/still_ground.gd`), so it costs nothing while the board is played.
- **What stands on it** (trees, bushes, lamps, benches, a fountain, crates) are pictures too (`art/actors/scenery.webp`), and only on the land
  ROUND the board, never between two roads, and never where a tree's crown would cover a road or a dock. Air Tubes has only
  its tanks, drums, crates and valves from here, on a concrete floor of its own.

### Senders and receivers: `scripts/dock_art.gd`

Each game's are a thing of its own world: striped tents (Valet), little shops with giant goods on the roof and the number on a big sign, and a post
office for the depot (Dispatch, Headlights), brass cages of light (Air Tubes), stone beasts' heads (Detour), glowing crystals or a glazed
basin (Lights Out), a map pin on a lit ring (Taxi).

- A dock's COLOR is on the canvas, the horns or the glass, and the light inside it is that color.
- Three ARROWS of lit glass in the ground before it point the way things flow. On a live dock they light up one after another; on an idle one they
  stand still and dim, so the live ones are the ones that move.
- They stand up the screen, over the road's end, and what drives in goes under them.
- The game's code still drives the old sprites (hidden); the picture is a sibling that copies place, visibility and tint.

### Doors: `scripts/door_art.gd`

A velvet rope between brass posts (Valet), a red and white barrier (Dispatch), an oak beam bound in iron (Detour), a steel flap on a brass hub (Air
Tubes). Open shows what the shut one hangs on, so it reads as the same thing with its bar taken away. Shut one way and shut the other are two pictures,
never one turned: they are lit from the screen's upper left and stand up the screen.

### Nothing unseen is drawn: `scripts/unseen.gd`

A sprite kept only because the game's code turns and tints it had its pixels made clear, and the engine still sent it to the screen. `mute(sprite)`
takes back what it drew. `devtools/probe_unseen.gd` finds such things.

## Importing them

A picture whose colors are stored apart from its transparency (premultiplied, or added light: `blast_fire.png`, `blast_puff.png`) is imported LOSSLESS
(`compress/mode=0`). Lossy, its clear parts come back as faint 8 x 8 blocks of color.
