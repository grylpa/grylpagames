extends Control
# THE DOTS, painted in glaze on the tray's floor wherever the round puts them (2026-12-25: a board of discs in rows, tried for a day, had lost the polka
# dots; the author wants them free). They come in within a tenth of a second and go the same way; the letter they lie on shows under them at the end.

signal reveal_finished

const COME_S: float = 0.12
const SHOW: float = 0.42                 # how strongly the letter shows

var dot_positions: Array = []
var dot_radius: float = 4.0
var dot_color: Color = Color.WHITE
var letter_color: Color = Color.WHITE

var _here: float = 0.0
var _tw: Tween = null
var _reveal_texture: Texture2D = null
var _reveal_rect: Rect2 = Rect2()
var _reveal_alpha: float = 0.0
var _reveal_tween: Tween = null


func _draw() -> void:
	if _reveal_texture != null and _reveal_alpha > 0.0:
		draw_texture_rect(_reveal_texture, _reveal_rect, false, Color(letter_color, _reveal_alpha))
	if _here <= 0.0:
		return
	var r: float = dot_radius * (0.55 + 0.45 * _here) * 1.25
	for pos: Vector2 in dot_positions:
		draw_texture_rect(_dab(), Rect2(pos - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(dot_color, _here))


# one dab of glaze, white (tinted as it is drawn), its radius 1/1.25 of the picture's half side: flat and even, a hair thicker at its edge -- a thread
# of light on the side toward the window, a thread of shade on the other and on the floor beside it
static var _dab_tex: ImageTexture = null
static func _dab() -> Texture2D:
	if _dab_tex != null:
		return _dab_tex
	var n: int = 128
	var img: Image = Image.create(n, n, false, Image.FORMAT_RGBA8)
	var r: float = float(n) * 0.5 / 1.25
	for y in n:
		for x in n:
			var q: Vector2 = Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5)
			var on: float = clampf((r - q.length()) / 1.6 + 0.5, 0.0, 1.0)
			var away: float = q.normalized().dot(Vector2(0.63, 0.78))
			var brink: float = smoothstep(0.84, 0.97, q.length() / r)
			var tone: float = 0.955 - 0.16 * brink * maxf(away, 0.0) + 0.045 * brink * maxf(-away, 0.0)
			var under: float = 0.42 * smoothstep(1.16, 0.96, (q - Vector2(0.045, 0.06) * r).length() / r)
			var a: float = on + under * (1.0 - on)
			var v: float = tone * on / maxf(a, 0.001)
			img.set_pixel(x, y, Color(v, v, v, a))
	img.generate_mipmaps()
	_dab_tex = ImageTexture.create_from_image(img)
	return _dab_tex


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


# the letter comes up under its dots, stays, and fades again
func reveal_letter() -> void:
	if _reveal_tween != null:
		_reveal_tween.kill()
	_reveal_tween = create_tween()
	var fade: Callable = func(a: float) -> void:
		_reveal_alpha = a
		queue_redraw()
	_reveal_tween.tween_method(fade, 0.0, SHOW, 0.30)
	_reveal_tween.tween_interval(0.65)
	_reveal_tween.tween_method(fade, SHOW, 0.0, 0.25)
	_reveal_tween.tween_callback(func() -> void:
		_reveal_tween = null
		reveal_finished.emit()
	)
