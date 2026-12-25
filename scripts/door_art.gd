class_name DoorArt
extends Node2D

# The drawn look of the route games' DOORS (Valet, Dispatch, Headlights, pneumo, Lights Out, taxi,
# Storm, Mind Palace, Detour): any Sprite2D showing a door_diag.png or door_open.png. They were flat
# green bars and brackets. The language is kept -- green means door, a diagonal bar is shut, corner
# marks (or, in Detour and taxi, a small ring) mean open -- but drawn with form:
#  - SHUT: a swing gate across the junction -- a rounded bar with a light stripe along it and a dark
#    edge, a steel bolt at each end and the pivot hub in the middle it swings on, over a soft shadow
#  - OPEN: the corner brackets with rounded ends, a lit edge and a shadow; or the pivot ring alone
# Hooked like DockArt: `MainGlobals` hands every Sprite2D entering the tree to `dress()`; the art is
# the sprite's CHILD, so the door's own rotation and visibility drive it, and the sprite's pixels
# are hidden. Drawn in the sprite's pixels; the light and shadow stay fixed on screen.

#
# SCULPTED since 2026-12-24 (devtools/make_doors.py, scripts/relief.gd): one picture for every door on the board, lit from the
# screen's top left whatever way it is turned, two quads a door and all of them drawn together. (It was ~30 shapes, then a
# picture per look kept off screen: neither is needed now, and a door that turns costs the same as one that stands.)

const GREEN: Color = Color(0.60, 0.96, 0.64)          # (lit and shaded, small, it comes out near the old flat 0.49, 0.77, 0.52)
const SHADOW_OFS: Vector2 = Vector2(1.2, 1.8)          # on the screen
const RELIEF: GDScript = preload("res://scripts/relief.gd")
const PIC: Texture2D = preload("res://art/actors/doors.png")
const GATE: Array = [Vector2(0, 0), 224.0, 1, 29]      # made for a half extent of 19
const STUBS: Array = [Vector2(224, 0), 224.0, 1, 29]
const RING: Array = [Vector2(448, 0), 80.0, 1, 9]

# file name ending -> [kind, half extent in the picture's pixels]
const KINDS: Dictionary = {
	"res://art/door_diag.png": ["gate", 19.0],
	"res://art/door_open.png": ["brackets", 19.0],
	"res://parkem/art/door_diag.png": ["gate", 12.5],
	"res://parkem/art/door_open.png": ["ring", 12.5],
	"res://taxi/art/door_diag.png": ["gate", 12.5],
	"res://taxi/art/door_open.png": ["ring", 12.5],
}

var kind: String = "gate"
var half: float = 19.0
var _last_rot: float = INF

static func dress(spr: Sprite2D) -> void:
	if spr.texture == null or spr.has_node("DoorArt"):
		return
	var spec: Array = KINDS.get(spr.texture.resource_path, [])
	if spec.is_empty():
		return
	var art: DoorArt = DoorArt.new()
	art.name = "DoorArt"
	art.kind = spec[0]
	art.half = spec[1]
	spr.self_modulate = Color(1, 1, 1, 0)
	spr.add_child(art)


func _ready() -> void:
	RELIEF.skin(self)


func _process(_delta: float) -> void:
	var gr: float = global_rotation          # only the shadow's way depends on it
	if gr != _last_rot:
		_last_rot = gr
		queue_redraw()


# OPEN: four stubs, one where each end of a shut gate's bar would be, exactly like the gate's own ends, so the door reads as
# the same part with its bar taken away. (Corner brackets were tried: long ones read as a closed cage, and at the bar's width
# they turned into blobs.)
func _draw() -> void:
	var ofs: Vector2 = get_global_transform().affine_inverse().basis_xform(SHADOW_OFS)
	var sheet: Array = STUBS
	var k: float = half / 19.0
	match kind:
		"gate":
			sheet = GATE
		"ring":
			sheet = RING
			k = half * 0.057
	RELIEF.cast(self, PIC, sheet, 0, ofs, k, 0.42)
	RELIEF.stamp(self, PIC, sheet, 0, Vector2.ZERO, k, GREEN)
