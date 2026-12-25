extends RefCounted

# GORILLA'S SCULPTED THINGS (2026-12-24, devtools/make_gorilla_things.py): the temple's blocks, the food, the baby, the
# mother and her sword, one relief picture for all of them (scripts/relief.gd draws it). Sizes are the sculptures' own:
# a body is 20 units high, a block 11.35 long on a cell of 40.

const RELIEF: GDScript = preload("res://scripts/relief.gd")
const PIC: Texture2D = preload("res://gorilla/art/things.png")
const BABY: Array = [Vector2(0, 0), 104.0, 8, 13.0]            # three rows of a stride: toward us, to the right, away
const MOTHER: Array = [Vector2(0, 312), 192.0, 1, 13.0]
const SWORD: Array = [Vector2(192, 312), 160.0, 1, 15.0]
const BANANAS: Array = [Vector2(352, 312), 128.0, 1, 13.0]
const APPLE: Array = [Vector2(480, 312), 112.0, 1, 11.0]
const ACROSS: Array = [Vector2(0, 504), 56.0, 8, 8.0]
const DOWN: Array = [Vector2(0, 560), 56.0, 8, 8.0]
const POST: Array = [Vector2(448, 560), 56.0, 4, 8.0]
const SWORD_GRIP: float = 8.2          # the grip's middle below the sword picture's own
const SWORD_REACH: float = 21.7        # from there to the point


static func stamp(ci: CanvasItem, sheet: Array, frame: int, at: Vector2, k: float, col: Color = Color.WHITE) -> void:
	RELIEF.stamp(ci, PIC, sheet, frame, at, k, col)


static func cast(ci: CanvasItem, sheet: Array, frame: int, at: Vector2, k: float, strength: float) -> void:
	RELIEF.cast(ci, PIC, sheet, frame, at, k, strength)


# the sword held at `grip`, pointing along `up`, `length` from the grip to the point; a glint runs up the blade
static func sword(ci: CanvasItem, grip: Vector2, up: Vector2, length: float, age: float) -> void:
	var k: float = length / SWORD_REACH
	ci.draw_set_transform(grip, up.angle() + PI * 0.5, Vector2.ONE)
	cast(ci, SWORD, 0, Vector2(1.6, -SWORD_GRIP * k + 2.4), k, 0.40)
	stamp(ci, SWORD, 0, Vector2(0.0, -SWORD_GRIP * k), k)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var run: float = fmod(age * 0.6, 1.0)
	var at: Vector2 = grip + up * length * (0.22 + 0.66 * run)
	ci.draw_circle(at, length * 0.10, Color(0.80, 0.90, 1.0, 0.22 * sin(run * PI)))
	ci.draw_circle(at, length * 0.04, Color(1, 1, 1, 0.90 * sin(run * PI)))
