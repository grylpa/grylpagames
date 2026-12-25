class_name StormRoomArt
extends RefCounted

# Storm's FURNITURE (pipe.gd calls this from the draw callback it adds): a potted plant (flower), a television on its
# console (screen) and a fringed rug (rug), seen from above. Sculpted since 2026-12-24 (devtools/make_storm_things.py):
# one lit picture each. Ruined furniture is dark and dull with a water stain on it. (The floors: room_floor.gdshader.)

const RELIEF: GDScript = preload("res://scripts/relief.gd")
const PIC: Texture2D = preload("res://storm/art/things.png")
const SHEETS: Dictionary = {
	"flower": [Vector2(0, 224), 224.0, 1, 21],
	"screen": [Vector2(224, 224), 224.0, 1, 21],
	"rug": [Vector2(448, 224), 224.0, 1, 21],
}
const SIZE: float = 0.77            # (pipe.gd draws furniture at 1.3: a piece then fills its tile)


# once, on the node that will draw
static func dress(ci: CanvasItem) -> void:
	RELIEF.skin(ci)


static func draw_furniture(ci: CanvasItem, kind: String, ruined: bool) -> void:
	var sheet: Array = SHEETS.get(kind, SHEETS["rug"])
	var high: float = 0.8 if kind == "rug" or not SHEETS.has(kind) else 2.4
	RELIEF.cast(ci, PIC, sheet, 0, Vector2(high * 0.7, high), SIZE, 0.45)
	RELIEF.stamp(ci, PIC, sheet, 0, Vector2.ZERO, SIZE)
	if ruined:
		RELIEF.cast(ci, PIC, sheet, 0, Vector2.ZERO, SIZE, 0.55)                    # soaked: dark all over
		ci.draw_circle(Vector2(2.0, 1.0), 9.0, Color(0.20, 0.35, 0.55, 0.30), true, -1.0, true)
