# The ray-marched pictures (2026-12-25)

What several games share and no single game's design document should repeat: the posters whose world is one picture, and the boards of
the route games. The tools are in `devtools/` (`devtools/README.md`, "Ray-marched pictures"); this says how the shipped game uses what they make.

A RAY-MARCHED picture is worked out point by point from the shapes themselves, with true soft shadows and lamps that light what stands
round them. It is slow to make (seconds to minutes on a big graphics card) and costs a phone one picture to show. Light is stored as SQUARE
ROOTS, so the dark parts keep their steps.

## Posters: `scripts/scene_poster.gd`

Taxi, Valet, Dispatch, Headlights, Wolves, Storm, Lighthouse, Air Tubes, Detour, Aliens, Sorting Robots, Ants, Tip the Scales, Night Wire, Mosaic, Nudge, Pickpocket, Dino, Dino N-Back, Polka Dots, Lights Out, Weris, Friends and Change. A game's `scripts/menu_world.gd` extends it and says in `_scene()`
where the picture's camera stands. A game with two such scenes calls the poster's pictures by another name (`stem`: Friends' `park`).

- **The picture** is `art/scene_base.webp` (the scene by its sun or moon), `scene_light_<k>.webp` (every LAMP ALONE, so lamps truly come on and
  go out: `lamp(i, how bright)`) and `scene_near.webp` (how near each thing stands). One shader adds them up.
- **What moves is real 3-D** (`body(kind)`, `scripts/scene_body.gd`): cars, trucks and carts, the collie, sheep and wolves, a boat. Their camera is
  the picture's own. They go behind the houses and trees that stand nearer, are lit by the light that reaches where they stand, and
  throw their shade on the ground. A vehicle's headlamps light the picture live, trees throwing their shadows. Before, they were pictures
  taken from 36 directions: they turned in jerks and their light jumped.
- **Animals walk**: each foot stands still in the world until it is lifted. Detour's monsters walk on two (`Biped`), with arms, a gaze, a lid and brow to each eye, and a mouth that can sulk or grin (`how`: `brows`, `quizzical`, `smile`, `tilt`, `scratch`, `hop`).
- **Or a picture of its own** (Tip the Scales' balance, Night Wire's typewriter, 2026-12-28): each moving part of a machine, ray-marched alone by the same camera and lamps
  (`art/part_<name>.webp`; `PARTS` in the poster says where it lies in the scene), and slid or turned as a picture. Right for things that keep facing us.
- **A thing can turn though it is a flat picture** (Aliens' saucer): one picture says where on the hull each pixel lies, another holds the plates laid out flat, and a shader reads the second through the first.
- **Many small things that fly** (Mosaic's stones) are one mesh of many instances, each working out its own way in the shader; where they lie they are cells of a second picture.
- **Water moves** (`water` in `_scene()`; `scripts/moving_water.gdshaderinc`, 2026-12-28): the picture is read a little beside itself where a ripple bends it, the ripples running on the plane y 0 as the picture's camera sees it, and only where nothing stands (`scene_near` is 0). So in a
  scene with water ONLY THE WATER may be `is_ground`. Dino, Polka Dots, Friends; Polka Dots' game too, with a mask of its own (`art/dry_<m|d>.webp`).
- **What is drawn over the scene can go behind parts of it**: `veil` hides a layer wherever something stands nearer. How near counts is the veil's `from` (`scripts/scene_veil.gdshader`); Dino's pterosaurs pass behind
  the volcano by it, not behind the water.
- **A coin is worked out by its own shader** (Change, 2026-12-28, `menu_coin.gdshader`): each pixel of a small square looks for the disc with the picture's camera, so it can roll, lean and flip with no mesh and no second view, hidden by `scene_near` where the shop stands nearer.
- **A game may bring bodies of its own** (Aliens, Ants): `new_body(kind, tint, {"mesh", "form", "rig"})`, everything in the game's folder. Things high over the ground
  (Sorting Robots' arms) are added to the bodies' view with a shader of their own, lit by the lamps themselves.
- **`devtools/probe_motion.gd` must pass for every one of them.** It drives a poster for minutes and fails a turn that is too sharp, a body
  inside another or inside a tree, a stretch with nothing going on, and action hidden behind the menu's buttons.

## Boards and walls that are pictures

- **Nudge's whole board** (2026-12-28): the stage, what lies over the balls, and every bucket, paddle and ball. Made from the level's own numbers, so what is seen is what a ball hits (`main/ptbits/docs/design.md`).
- **Change's counter and tray** (2026-12-28, `devtools/make_change_board.py`), made from the layout's own numbers (`main/change/docs/design.md`).
- **Whack's board** (2026-12-28): the fairground box from above and the mallet's frames (`main/whack/docs/design.md`).
- **What a game's cards stand before is its poster's own world from another place** (2026-12-28, `devtools/make_behind.py`): Dino's lagoon, Dino N-Back's museum, Couples' worktable, Polka Dots' pond, Weris' gallery wall, one finished picture for a phone and
  one for a computer (`art/wall_<m|d>.webp`), darker where the card and the words are. The room round Pinpoint's poster window is made by `make_card_walls.py` (`didi/art/room_<m|d>.webp`).
- **A poster on `scripts/menu_poster3d.gd` can have a ray-marched picture too** (Couples, Moving Cards; `make_behind.py` again), made for that poster's camera; what is live is placed by the engine's camera (`screen_of`).

## The answer buttons are things: `scripts/card_parts.gd`

Dino, Dino N-Back, Friends and Change (2026-12-28; Pickpocket's "No one" is the app's own gold pill on the question's lit card, slates and hanging boards having been tried; the author: "all those yes no match etc buttons in all relevant games are boring"). A button is a PLATE of its game's world with a THING on it: an egg and an eye on slabs of stone, lamps on brass, a paper
and a glove on finger posts, walking shoes on a park sign, a shop's great green key to press (`art/answers/`, `devtools/make_answer_buttons.py`). `dress(button, plate, thing, toward)` dresses one, `answer_button(...)` makes one; the thing hops when it is pressed,
and `kick(button)` does the same when the answer came by a swipe or a key. `toward` is the way its swipe goes.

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
An ordinary picture that is already compressed (a board) is imported LOSSY at 0.95: the default stores it losslessly, six times as large.
