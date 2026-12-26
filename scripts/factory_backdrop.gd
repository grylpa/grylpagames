extends Control
class_name FactoryBackdrop

# POCKETS' ROOM (2026-12-25): a snug at night -- wainscot and damask, a window on the town, cues in their rack, the green-shaded lamp over
# the table, the carpet -- AND THE TABLE ITSELF (cloth, cushions, rails, legs), ray-marched in one world under one set of lamps
# (devtools/make_room.py, scenes/pockets_room.glsl) and shown as a picture. The balls, the pockets' end of the table, the bottles and the chalk
# are the game's own, over it. It was all drawn shape by shape.
#
# There are two, one per shape of screen, because the table stands higher on a desktop: its far end is narrower and the eye with it. Each was made
# for the place its game's felt has (FELT) and is laid so that the two felts are one.

const ROOMS: Array = [preload("res://bucketmadness/art/room_m.webp"), preload("res://bucketmadness/art/room_d.webp")]
# of each: the felt it was made for, and what the picture covers, in the game's units (make_room.py FELT, AREA)
const FELT: Array = [Rect2(12, 396, 656, 320), Rect2(12, 209, 656, 320)]
const AREA: Array = [Rect2(-60, -240, 800, 1660), Rect2(-60, -80, 800, 980)]
const DARK: Color = Color(0.075, 0.045, 0.025)

# The felt's place, this control's space (from the game, each frame).
var table_rect: Rect2 = Rect2():
	set(v):
		if v != table_rect:
			table_rect = v
			queue_redraw()

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	resized.connect(queue_redraw)

static func which() -> int:
	return 0 if MainGlobals.is_mobile() else 1

static func room() -> Texture2D:
	return ROOMS[which()]

# Where the whole picture lies for a felt at `felt`.
static func place(felt: Rect2) -> Rect2:
	var i: int = which()
	var made: Rect2 = FELT[i]
	var area: Rect2 = AREA[i]
	var k: float = felt.size.x / made.size.x
	return Rect2(felt.position + (area.position - made.position) * k, area.size * k)

func _draw() -> void:
	if size.x < 8.0 or size.y < 8.0:
		return
	draw_rect(Rect2(Vector2.ZERO, size), DARK)
	# (until the game has told us where the table is, where it will be)
	draw_texture_rect(room(), place(table_rect if table_rect.size.y > 1.0 else FELT[which()]), false)
