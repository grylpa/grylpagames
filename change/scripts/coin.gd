extends Node2D

# A STRUCK COIN (2026-12-24, devtools/make_coins.py: a raised beaded rim, a branch of leaves, the value cut into the metal; the
# relief shader lights it from the upper left even as the poster turns it), positioned at its CENTER. Used by the Change game. The level moves the coin by setting its `position`; this
# node only draws and reports its `radius`/`value`.

var value: float = 0.05      # money value (e.g. 0.05 = five cents)
var radius: float = 40.0     # drawn radius in px

var _in_tray: bool = false # draws a green halo when the coin currently counts as paid

const RELIEF: GDScript = preload("res://scripts/relief.gd")
const PIC: Texture2D = preload("res://change/art/coins.png")
const SHEET: Array = [Vector2.ZERO, 224.0, 6, 1.06]      # (a coin's radius is 1 there)
const VALUES: Array = [1, 5, 10, 25, 50, 100]            # cents, in the sheet's order
var _which: int = 1


func _ready() -> void:
	RELIEF.skin(self)


func setup(v: float, r: float) -> void:
	value = v
	radius = r
	_apply_denom()
	queue_redraw()

func set_radius(r: float) -> void:
	radius = r
	queue_redraw()

func set_in_tray(v: bool) -> void:
	if _in_tray != v:
		_in_tray = v
		queue_redraw()

func _apply_denom() -> void:
	_which = maxi(0, VALUES.find(int(round(value * 100.0))))


func _draw() -> void:
	var r: float = radius
	if _in_tray:
		for k in 5:
			draw_circle(Vector2.ZERO, r * (1.20 - 0.035 * float(k)), Color(0.35, 1.0, 0.55, 0.20))
	RELIEF.cast(self, PIC, SHEET, _which, Vector2(r * 0.07, r * 0.12), r * 1.03, 0.62)
	RELIEF.stamp(self, PIC, SHEET, _which, Vector2.ZERO, r)
