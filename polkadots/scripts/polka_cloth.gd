class_name PolkaCloth
extends Control

# CLOTH (2026-11-12, the dressmaker's table; woven by cloth.gdshader since 2026-12-24): laid under the dot panel and under each
# option tile, over their own fill, so they read as a square of fabric and as cloth labels: threads, a hem with its row of
# stitches and -- on the dot panel -- a pin through each corner. The panel's COLOR is the level's and part of the stimulus: it is
# never changed; what is laid over it is light and shade, a few percent either way. Never takes input.

const WOVEN: Shader = preload("res://polkadots/scripts/cloth.gdshader")

var cloth: Color = Color.WHITE        # the panel's color (level.gd sets it)
var pins: bool = false                # the dot panel is pinned to the table
var inset: float = 7.0                # how far in from the edge the seam runs
var _weave: DrawnOnce = null
var _mat: ShaderMaterial = null
var _pins: Control = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# drawn once, when it is laid out: the threads cost too much for every frame on a phone
	_mat = ShaderMaterial.new()
	_mat.shader = WOVEN
	_mat.set_shader_parameter("inset", inset)
	_mat.set_shader_parameter("pinned", 1.0 if pins else 0.0)
	_mat.set_shader_parameter("seed", fposmod(float(get_parent().get_index()) * 3.7, 10.0))
	_weave = DrawnOnce.make(func(d: Control) -> void: d.draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE))
	_weave.inner_material = _mat
	add_child(_weave)
	_pins = Control.new()
	_pins.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pins.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pins.draw.connect(_draw_pins)
	add_child(_pins)
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	if size.x < 8.0 or size.y < 8.0:
		return
	_mat.set_shader_parameter("size", size)
	_weave.area = Rect2(Vector2.ZERO, size)
	_weave.queue_redraw()
	_pins.queue_redraw()


func set_cloth(c: Color) -> void:
	cloth = c
	if _pins != null:
		_pins.queue_redraw()


func _draw_pins() -> void:
	var r: Rect2 = Rect2(Vector2.ZERO, size)
	if not pins or r.size.x < 20.0 or r.size.y < 20.0:
		return
	for c: Vector2 in [r.position + Vector2(inset, inset) * 1.4, Vector2(r.end.x, r.position.y) + Vector2(-inset, inset) * 1.4,
			r.end - Vector2(inset, inset) * 1.4, Vector2(r.position.x, r.end.y) + Vector2(inset, -inset) * 1.4]:
		# a dressmaker's pin as it holds cloth (2026-12-24: the whole needle lay on top): its shaft goes in, runs
		# under a little fold it lifts, and its point comes out again
		var along: Vector2 = (r.get_center() - c).normalized()
		var across: Vector2 = Vector2(-along.y, along.x)
		var goes_in: Vector2 = c + along * 13.0
		var comes_out: Vector2 = c + along * 23.0
		for part: Array in [[c, goes_in], [comes_out, c + along * 31.0]]:
			_pins.draw_line(Vector2(part[0]) + Vector2(1.2, 1.8), Vector2(part[1]) + Vector2(1.2, 1.8), Color(0, 0, 0, 0.30), 1.6, true)
			_pins.draw_line(part[0], part[1], Color(0.80, 0.82, 0.86), 1.7, true)
			_pins.draw_line(Vector2(part[0]) + Vector2(-0.4, -0.5), Vector2(part[1]) + Vector2(-0.4, -0.5), Color(1, 1, 1, 0.7), 0.6, true)
		var fold: PackedVector2Array = PackedVector2Array()
		for k2 in 13:
			var a: float = TAU * float(k2) / 13.0
			fold.append((goes_in + comes_out) * 0.5 + along * cos(a) * 5.4 + across * sin(a) * 2.6)
		var shade: PackedVector2Array = PackedVector2Array()
		for q: Vector2 in fold:
			shade.append(q + Vector2(1.0, 1.4))
		_pins.draw_colored_polygon(shade, Color(0, 0, 0, 0.28))
		_pins.draw_colored_polygon(fold, cloth.lightened(0.10))
		_pins.draw_line(goes_in + along + Vector2(-0.5, -0.8), comes_out - along + Vector2(-0.5, -0.8), cloth.lightened(0.38), 1.2, true)
		for hole: Vector2 in [goes_in, comes_out]:
			_pins.draw_circle(hole, 1.3, cloth.darkened(0.75), true, -1.0, true)
		# its glass head
		_pins.draw_circle(c + Vector2(2.6, 3.6), 7.2, Color(0, 0, 0, 0.16), true, -1.0, true)
		_pins.draw_circle(c + Vector2(1.9, 2.6), 6.5, Color(0, 0, 0, 0.24), true, -1.0, true)
		for k3 in 7:
			var u: float = float(k3) / 6.0
			_pins.draw_circle(c - Vector2(1.5, 1.9) * u, 6.6 * (1.0 - 0.62 * u), Color(0.66, 0.42, 0.05).lerp(Color(1.0, 0.90, 0.48), u), true, -1.0, true)
		_pins.draw_circle(c + Vector2(-2.3, -2.7), 1.5, Color(1, 1, 1, 0.92), true, -1.0, true)
		_pins.draw_arc(c, 4.8, 0.25, 1.35, 10, Color(1.0, 0.88, 0.45, 0.55), 1.1, true)
