extends RefCounted

# TREES, BUSHES AND STONES seen from above, sculpted leaf by leaf (2026-12-24, devtools/make_nature.py), for any lawn or wood.
# Meant for ground that is drawn once (StillGround, DrawnOnce). The CanvasItem drawing them wears RELIEF.skin(); whatever else it
# draws without a picture stays as it is. Load by path. Each is about 10 units in radius at size 1.

const RELIEF: GDScript = preload("res://scripts/relief.gd")
const PIC: Texture2D = preload("res://art/actors/nature.png")
const CROWN: Array = [Vector2(0, 0), 192.0, 4, 13.0]
const CONIFER: Array = [Vector2(768, 0), 192.0, 3, 13.0]
const BUSH: Array = [Vector2(0, 192), 112.0, 4, 12.0]
const STONE: Array = [Vector2(448, 192), 96.0, 6, 12.0]


# one of `sheet`'s (`which` counts round), `r` in radius, turned; its shadow `fall` of its radius away to the lower right.
# `part`: 0 both, 1 the shadow alone, 2 the thing alone (a wood lays every shadow first)
static func put(ci: CanvasItem, sheet: Array, which: int, at: Vector2, r: float, turn: float, col: Color = Color.WHITE, fall: float = 0.30, part: int = 0) -> void:
	var k: float = r / 10.0
	var frame: int = posmod(which, int(sheet[2]))
	ci.draw_set_transform(at, turn, Vector2.ONE)
	if part != 2:
		RELIEF.cast(ci, PIC, sheet, frame, (Vector2(0.7, 1.0) * r * fall).rotated(-turn), k * 1.04, 0.50 * col.a)
	if part != 1:
		RELIEF.stamp(ci, PIC, sheet, frame, Vector2.ZERO, k, col)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
