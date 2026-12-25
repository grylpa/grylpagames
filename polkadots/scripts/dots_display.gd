extends Control

signal reveal_finished

var dot_positions: Array = []
var dot_radius: float = 4.0
# var dot_color: Color = Color(0.08, 0.08, 0.38, 1.0)
var dot_color: Color = Color(1, 1, 1, 1.0)

var _reveal_texture: Texture2D = null
var _reveal_rect: Rect2 = Rect2()
var _reveal_alpha: float = 0.0
var _reveal_tween: Tween = null

func _draw() -> void:
	if _reveal_texture != null and _reveal_alpha > 0.0:
		draw_texture_rect(_reveal_texture, _reveal_rect, false, Color(0.78, 0.78, 0.78, _reveal_alpha))
	for pos in dot_positions:
		draw_texture_rect(_bead(), Rect2(pos - Vector2.ONE * dot_radius * 1.6, Vector2.ONE * dot_radius * 3.2), false, dot_color)
	var glint: Color = Color(1, 1, 1, lerpf(0.42, 0.0, clampf(dot_color.get_luminance() * 1.6, 0.0, 1.0)))
	if glint.a > 0.02:
		for pos in dot_positions:
			draw_texture_rect(MainGlobals.menu_glow_texture(), Rect2(pos - Vector2.ONE * dot_radius * 0.95, Vector2.ONE * dot_radius * 1.3), false, glint)


# EACH DOT IS A BEAD SEWN ON (2026-12-24): one small picture, its radius 1/1.6 of its half side, tinted in the dot's own color --
# full color nearly to its edge, so its size and color read as before -- with a thin shadow on the cloth, down and to the right.
static var _bead_tex: ImageTexture = null
static func _bead() -> Texture2D:
	if _bead_tex != null:
		return _bead_tex
	var n: int = 96
	var img: Image = Image.create(n, n, false, Image.FORMAT_RGBA8)
	var r: float = float(n) / 3.2
	for y in n:
		for x in n:
			var q: Vector2 = Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5)
			var on: float = clampf(r - q.length() + 0.5, 0.0, 1.0)
			var nn: Vector2 = q / r
			var shade: float = 1.0 - 0.30 * smoothstep(0.45, 1.05, nn.length()) * clampf(0.55 + 0.75 * nn.dot(Vector2(0.56, 0.83)), 0.0, 1.0)
			var under: float = 0.34 * smoothstep(1.34, 0.86, (q - Vector2(0.14, 0.22) * r).length() / r)
			var a: float = on + under * (1.0 - on)
			var v: float = shade * on / maxf(a, 0.001)
			img.set_pixel(x, y, Color(v, v, v, a))
	img.generate_mipmaps()
	_bead_tex = ImageTexture.create_from_image(img)
	return _bead_tex

func clear_dots() -> void:
	dot_positions = []
	queue_redraw()

func clear_reveal() -> void:
	if _reveal_tween:
		_reveal_tween.kill()
		_reveal_tween = null
	_reveal_alpha = 0.0
	queue_redraw()

func set_dots(positions: Array, radius: float, tex: Texture2D, dot_rect: Rect2, _color: Color) -> void:
	dot_color = _color
	if _reveal_tween:
		_reveal_tween.kill()
		_reveal_tween = null
		reveal_finished.emit()
	dot_positions = positions
	dot_radius = radius
	_reveal_texture = tex
	_reveal_rect = dot_rect
	_reveal_alpha = 0.0
	queue_redraw()

func reveal_letter() -> void:
	_reveal_alpha = 0.0
	if _reveal_tween:
		_reveal_tween.kill()
	_reveal_tween = create_tween()
	_reveal_tween.tween_method(func(a: float) -> void:
		_reveal_alpha = a
		queue_redraw()
	, 0.0, 0.45, 1.2)
	_reveal_tween.tween_callback(func() -> void:
		_reveal_tween = null
		reveal_finished.emit()
	)
