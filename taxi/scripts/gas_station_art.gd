extends Node2D

# TAXI'S FUEL STATION (the refuel dock): a lit canopy whose whole roof is the old icon's sign, which read at a glance -- a bold black pump
# on yellow -- standing over two pumps, its light on the ground in front (devtools/make_taxi_things.py, 2026-12-25; a flat sign before. A
# small drawn pump on a slab was tried and was much less readable, the author, 2026-10-29). A child of the GasStation sprite (whose
# pixels are hidden), at the size the old icon was shown at.

const UNSEEN: GDScript = preload("res://scripts/unseen.gd")
const PIC: Texture2D = preload("res://taxi/art/board_station.webp")
const SKIN: Shader = preload("res://taxi/scripts/board_art.gdshader")
const VIEW: float = 80.0

static var _mat: ShaderMaterial = null


func _ready() -> void:
	var spr: Sprite2D = get_parent() as Sprite2D
	if spr != null:
		spr.self_modulate = Color(1, 1, 1, 0)
		UNSEEN.mute(spr)
		scale = Vector2.ONE / spr.scale
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SKIN
	material = _mat
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func _draw() -> void:
	draw_texture_rect(PIC, Rect2(Vector2.ONE * -VIEW * 0.5, Vector2.ONE * VIEW), false)
