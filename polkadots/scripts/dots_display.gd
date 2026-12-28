extends Control
# THE DOTS: fireflies hanging over the pond wherever the round puts them (2026-12-28; dabs of glaze on an enameled board before), and their light on the water under them.
# They light up within a tenth of a second and go out the same way; in their places they hang still. The letter they lie on shows behind them at the end.

signal reveal_finished

const COME_S: float = 0.12
const SHOW: float = 0.62                 # how strongly the letter shows

var dot_positions: Array = []
var dot_radius: float = 4.0
var dot_color: Color = Color.WHITE
var letter_color: Color = Color.WHITE
var shore: float = 400.0                 # how far down the water begins, in its own units

var _here: float = 0.0
var _tw: Tween = null
var _t: float = 0.0
var _dots_were: Color = Color.WHITE
var _shine: Control = null
var _reveal_texture: Texture2D = null
var _reveal_rect: Rect2 = Rect2()
var _reveal_alpha: float = 0.0
var _reveal_tween: Tween = null


func _ready() -> void:
	# their light on the water, under the pads
	_shine = Control.new()
	_shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shine.show_behind_parent = true
	var m: CanvasItemMaterial = CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_shine.material = m
	_shine.draw.connect(_draw_shine)
	add_child(_shine)


func _process(delta: float) -> void:
	if _here > 0.0 and is_visible_in_tree():
		_t += delta
		_shine.queue_redraw()


func _draw() -> void:
	if _reveal_texture != null and _reveal_alpha > 0.0:
		draw_texture_rect(_reveal_texture, _reveal_rect, false, Color(letter_color, _reveal_alpha))
	if _here <= 0.0:
		return
	var r: float = dot_radius * (0.55 + 0.45 * _here) / CORE
	for pos: Vector2 in dot_positions:
		draw_texture_rect(_halo(), Rect2(pos - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(dot_color, _here))
	for pos: Vector2 in dot_positions:
		draw_texture_rect(_heart(), Rect2(pos - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(1.0, 1.0, 1.0, _here))


# what the ripples leave of them: broken streaks, sliding, never the letter once more
func _draw_shine() -> void:
	var d: Control = _shine
	if _here <= 0.0:
		return
	for i in dot_positions.size():
		var pos: Vector2 = dot_positions[i]
		var y: float = shore + 26.0 + maxf(shore - pos.y, 0.0) * 0.42
		for k in 3:
			var u: float = _t * 1.9 + y * 0.035 - float(k) * 1.3 + float(i) * 0.7
			var wide: float = dot_radius * (1.9 + 0.7 * sin(u * 1.3))
			var at: Vector2 = Vector2(pos.x + dot_radius * 0.8 * sin(u), y + (float(k) - 1.0) * dot_radius * 1.25)
			d.draw_texture_rect(_halo(), Rect2(at - Vector2(wide, dot_radius * 0.75), Vector2(wide * 2.0, dot_radius * 1.5)), false, Color(dot_color, 0.34 * _here * (1.0 if k == 1 else 0.6)))


# a firefly: a round body of light with a clean edge -- the dot, `dot_radius` wide -- in a soft glow of its own (both as wide as 1 / CORE of the dot)
const CORE: float = 0.36
static var _halo_tex: GradientTexture2D = null
static var _heart_tex: GradientTexture2D = null

static func _round(stops: PackedFloat32Array, cols: PackedColorArray) -> GradientTexture2D:
	var g: GradientTexture2D = GradientTexture2D.new()
	g.width = 192
	g.height = 192
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	g.gradient = Gradient.new()
	g.gradient.offsets = stops
	g.gradient.colors = cols
	return g

static func _halo() -> Texture2D:
	if _halo_tex == null:
		_halo_tex = _round(PackedFloat32Array([0.0, 0.335, 0.365, 0.52, 0.74, 1.0]), PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0.46), Color(1, 1, 1, 0.17), Color(1, 1, 1, 0.045), Color(1, 1, 1, 0)]))
	return _halo_tex

static func _heart() -> Texture2D:
	if _heart_tex == null:
		_heart_tex = _round(PackedFloat32Array([0.0, 0.14, 0.33]), PackedColorArray([Color(1, 1, 0.96, 0.95), Color(1, 1, 0.92, 0.72), Color(1, 1, 0.90, 0)]))
	return _heart_tex


func _come(to: float) -> void:
	if _tw != null:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_method(func(v: float) -> void:
		_here = v
		queue_redraw()
	, _here, to, COME_S)


func clear_dots() -> void:
	_come(0.0)


# gone, and at once: the letter's picture is live, and the next round is about to put another letter in it
func clear_reveal() -> void:
	if _reveal_tween != null:
		_reveal_tween.kill()
		_reveal_tween = null
	_reveal_alpha = 0.0
	queue_redraw()


func set_dots(positions: Array, radius: float, tex: Texture2D, dot_rect: Rect2, color: Color) -> void:
	dot_color = color
	if _reveal_tween != null:
		_reveal_tween.kill()
		_reveal_tween = null
		reveal_finished.emit()
	dot_positions = positions
	dot_radius = radius
	_reveal_texture = tex
	_reveal_rect = dot_rect
	_reveal_alpha = 0.0
	_here = 0.0
	_come(1.0)


# the letter comes up behind its dots, stays, and fades again: GREEN for a right answer, RED for a wrong one, its fireflies with it (2026-12-28; it was pale moonlight either way: "i can't
# see now when i'm right or wrong", the author)
func reveal_letter(tone: Color, stays: float) -> void:
	letter_color = tone
	_dots_were = dot_color
	if _reveal_tween != null:
		_reveal_tween.kill()
	_reveal_tween = create_tween()
	var fade: Callable = func(a: float) -> void:
		_reveal_alpha = a
		dot_color = _dots_were.lerp(tone.lightened(0.35), minf(a / SHOW, 1.0))
		queue_redraw()
	_reveal_tween.tween_method(fade, 0.0, SHOW, 0.18)
	_reveal_tween.tween_interval(stays)
	_reveal_tween.tween_method(fade, SHOW, 0.0, 0.25)
	_reveal_tween.tween_callback(func() -> void:
		_reveal_tween = null
		reveal_finished.emit()
	)
