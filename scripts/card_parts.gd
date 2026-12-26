extends RefCounted
# THE PARTS ROUND A CARD (2026-12-25), for the games that show one in front of the painted wall (Dino, Dino N-Back, Couples).
# Load it by path. They had the question in a thin outlined display face straight on the picture, two flat buttons, the word
# "Correct" 130 units tall across the board, and a card with nothing under it.
#   Sign          a walnut board screwed to the wall: the question, and how to swipe under it, in the reading face
#   Rail          the ledge a card stands on, its lip in front of the card's foot
#   AnswerButton  a lit button with an arrow the way its swipe goes
#   Verdict       a round seal -- a check or a cross -- that pops in, with the word under it

const PLANK: Shader = preload("res://scripts/plank.gdshader")
const CREAM: Color = Color(1.0, 0.95, 0.85)
const GOOD: Color = Color(0.33, 0.80, 0.42)
const BAD: Color = Color(0.93, 0.36, 0.30)

# A soft light round a card's edge, behind it, faded in (or out: a color with no alpha). `sz` is the card's size; a card is a
# Node2D anchored at its top center (shared/scripts/card.gd).
static func halo(card: Node2D, sz: Vector2, col: Color) -> void:
	var glow: Panel = card.get_node_or_null("Halo") as Panel
	if glow == null:
		if col.a <= 0.0:
			return
		glow = Panel.new()
		glow.name = "Halo"
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.draw_center = false                      # a ring: nothing under the card to show through it as it fades
		sb.border_color = Color.WHITE
		sb.set_border_width_all(4 + int(sz.x * 0.03))
		sb.set_corner_radius_all(6)
		sb.shadow_color = Color(1, 1, 1, 0.55)
		sb.shadow_size = int(maxf(8.0, sz.x * 0.10))
		glow.add_theme_stylebox_override("panel", sb)
		glow.position = Vector2(-sz.x * 0.5 - 4.0, -4.0)
		glow.size = sz + Vector2(8.0, 8.0)
		glow.modulate = Color(col, 0.0)
		card.add_child(glow)
		card.move_child(glow, 0)
	var tw: Tween = glow.create_tween()
	tw.tween_property(glow, "modulate", col, 0.14)

static func fade_away(node: CanvasItem, secs: float = 0.14) -> void:
	node.z_index = 0
	var tw: Tween = node.create_tween()
	tw.tween_property(node, "modulate:a", 0.0, secs)
	tw.tween_callback(node.queue_free)

class Plank extends Control:
	var corner: float = 14.0
	var edge: float = 7.0
	var _mat: ShaderMaterial = null

	func _init(seed_at: float = 0.0) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_mat = ShaderMaterial.new()
		_mat.shader = PLANK
		_mat.set_shader_parameter("seed", seed_at)
		material = _mat

	func _draw() -> void:
		_mat.set_shader_parameter("full", size)
		_mat.set_shader_parameter("corner", corner)
		_mat.set_shader_parameter("edge", edge)
		draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE, true)

# Two labels sit on it: the game keeps its own (their texts change), `hang` places the board.
class Sign extends Control:
	var _board: Plank = Plank.new(3.7)
	var _screws: Control = Control.new()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_board)
		_screws.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_screws.draw.connect(_draw_screws)
		add_child(_screws)

	func hang(r: Rect2) -> void:
		position = r.position
		size = r.size
		_board.size = r.size
		_board.corner = r.size.y * 0.17
		_board.edge = clampf(r.size.y * 0.09, 5.0, 11.0)
		_board.queue_redraw()
		_screws.queue_redraw()
		queue_redraw()

	func _draw() -> void:
		_soft_shadow()

	# a brass screw in each corner, each with its slot turned its own way
	func _draw_screws() -> void:
		var m: float = size.y * 0.17
		var k: int = 0
		for at: Vector2 in [Vector2(m, m), Vector2(size.x - m, m), Vector2(m, size.y - m), size - Vector2(m, m)]:
			var rr: float = clampf(size.y * 0.052, 4.0, 6.5)
			_screws.draw_circle(at + Vector2(0.8, 1.4), rr + 1.2, Color(0, 0, 0, 0.45), true, -1.0, true)
			_screws.draw_circle(at, rr, Color(0.52, 0.36, 0.13), true, -1.0, true)
			_screws.draw_circle(at - Vector2(0.18, 0.22) * rr, rr * 0.80, Color(0.86, 0.66, 0.31), true, -1.0, true)
			_screws.draw_circle(at - Vector2(0.32, 0.36) * rr, rr * 0.36, Color(1.0, 0.90, 0.64), true, -1.0, true)
			var d: Vector2 = Vector2.from_angle(0.5 + 1.9 * float(k)) * rr * 0.78
			_screws.draw_line(at - d, at + d, Color(0.22, 0.13, 0.04, 0.9), 1.6, true)
			k += 1

	func _soft_shadow() -> void:
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = Color(0, 0, 0, 0.22)
		sb.set_corner_radius_all(int(size.y * 0.17))
		sb.shadow_color = Color(0, 0, 0, 0.30)
		sb.shadow_size = 12
		sb.shadow_offset = Vector2(4, 8)
		draw_style_box(sb, Rect2(Vector2(2, 5), size))

# The front lip of the ledge: added AFTER the card, so the card's foot goes behind it.
class Rail extends Control:
	var _lip: Plank = Plank.new(11.3)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = 5
		_lip.corner = 7.0
		_lip.edge = 7.0
		add_child(_lip)

	func lay(at: Vector2, wide: float, thick: float) -> void:
		position = at
		size = Vector2(wide, thick)
		_lip.size = size
		_lip.queue_redraw()
		queue_redraw()

	func _draw() -> void:
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = Color(0, 0, 0, 0.30)
		sb.set_corner_radius_all(7)
		sb.shadow_color = Color(0, 0, 0, 0.34)
		sb.shadow_size = 12
		sb.shadow_offset = Vector2(3, 11)
		draw_style_box(sb, Rect2(Vector2(3, 5), size - Vector2(6, 0)))

class AnswerButton extends Button:
	var tone: Color = Color.WHITE
	var way: int = 0                    # -1: its swipe goes left, 1: right

	func _init(words: String, col: Color, toward: int) -> void:
		text = words
		tone = col
		way = toward
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for st: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		for nm: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			add_theme_color_override(nm, Color(1, 1, 1, 0))       # (the face and the words are drawn together below)
		add_theme_font_override("font", MainGlobals.get_text_font())

	func _draw() -> void:
		var dm: int = get_draw_mode()
		var down: bool = dm == DRAW_PRESSED or dm == DRAW_HOVER_PRESSED
		var r: Rect2 = Rect2(Vector2(0, 2.0 if down else 0.0), size)
		ResultCard.draw_lit_pill(self, r, tone, false, dm == DRAW_HOVER, down, false)
		var font: Font = get_theme_font("font")
		var fs: int = get_theme_font_size("font_size")
		var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var a: float = float(fs) * 0.62                             # the arrow's length
		var gap: float = float(fs) * 0.42
		var x: float = r.get_center().x - (tw + a + gap) * 0.5
		var base: Vector2 = Vector2(x + (a + gap if way < 0 else 0.0), r.get_center().y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5)
		var ac: Vector2 = Vector2(x + (a * 0.5 if way < 0 else tw + gap + a * 0.5), r.get_center().y + 1.0)
		draw_string(font, base + Vector2(0, 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.38))
		draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		for pass_at: Array in [[Vector2(0, 2), Color(0, 0, 0, 0.38)], [Vector2.ZERO, Color.WHITE]]:
			var c: Vector2 = ac + (pass_at[0] as Vector2)
			var f: float = float(way)
			var w: float = maxf(3.0, float(fs) * 0.13)
			var tip: Vector2 = c + Vector2(a * 0.5 * f, 0)
			draw_line(c - Vector2(a * 0.5 * f, 0), tip, pass_at[1] as Color, w, true)
			draw_polyline(PackedVector2Array([tip + Vector2(-a * 0.40 * f, -a * 0.40), tip, tip + Vector2(-a * 0.40 * f, a * 0.40)]), pass_at[1] as Color, w, true)

class Verdict extends Control:
	var word: String = ""
	var good: bool = true
	var r: float = 62.0
	var _tw: Tween = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = 30
		hide()

	func say(what: String, right: bool) -> void:
		word = what
		good = right
		pivot_offset = size * 0.5
		queue_redraw()
		show()
		if _tw != null:
			_tw.kill()
		modulate.a = 0.0
		scale = Vector2(0.6, 0.6)
		_tw = create_tween()
		_tw.tween_property(self, "modulate:a", 1.0, 0.10)
		_tw.parallel().tween_property(self, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func leave() -> void:
		if not visible:
			return
		if _tw != null:
			_tw.kill()
		_tw = create_tween()
		_tw.tween_property(self, "modulate:a", 0.0, 0.12)
		_tw.tween_callback(hide)

	func _draw() -> void:
		var tone: Color = GOOD if good else BAD
		var font: Font = MainGlobals.get_text_font()
		var fs: int = int(r * 0.60)
		var c: Vector2 = Vector2(size.x * 0.5, size.y * 0.5 - r * 0.45)
		for k in 8:
			draw_circle(c + Vector2(2, 7), r + 2.0 + 3.0 * float(k), Color(0, 0, 0, 0.055), true, -1.0, true)
		draw_circle(c, r + 4.0, tone.darkened(0.55), true, -1.0, true)
		draw_circle(c, r + 2.0, Color(1.0, 0.95, 0.85), true, -1.0, true)
		draw_circle(c, r - 4.0, tone.darkened(0.42), true, -1.0, true)
		for k in 16:                                               # a domed face, its light from the upper left
			var u: float = float(k) / 15.0
			draw_circle(c - Vector2(0.20, 0.26) * r * u, (r - 6.0) * (1.0 - 0.62 * u), tone.darkened(0.30).lerp(tone.lightened(0.24), u), true, -1.0, true)
		draw_arc(c, r - 9.0, PI * 1.08, PI * 1.62, 24, Color(1, 1, 1, 0.45), 3.0, true)
		var w: float = r * 0.19
		var lines: Array = [[Vector2(-0.38, 0.03), Vector2(-0.10, 0.31), Vector2(0.42, -0.30)]] if good \
				else [[Vector2(-0.30, -0.30), Vector2(0.30, 0.30)], [Vector2(0.30, -0.30), Vector2(-0.30, 0.30)]]
		for pass_at: Array in [[Vector2(1.5, 3.5), Color(0, 0, 0, 0.35)], [Vector2.ZERO, Color.WHITE]]:
			for ln: Array in lines:
				for k in ln.size():
					var p: Vector2 = c + (ln[k] as Vector2) * r + (pass_at[0] as Vector2)
					draw_circle(p, w * 0.5, pass_at[1] as Color, true, -1.0, true)
					if k > 0:
						draw_line(c + (ln[k - 1] as Vector2) * r + (pass_at[0] as Vector2), p, pass_at[1] as Color, w, true)
		if word == "":
			return
		var ww: float = font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var plate: Rect2 = Rect2(Vector2(c.x - ww * 0.5 - r * 0.40, c.y + r * 1.22), Vector2(ww + r * 0.80, float(fs) * 1.42))
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = Color(0.07, 0.06, 0.055, 0.90)
		sb.set_corner_radius_all(int(plate.size.y * 0.5))
		sb.shadow_color = Color(0, 0, 0, 0.30)
		sb.shadow_size = 7
		sb.shadow_offset = Vector2(2, 4)
		draw_style_box(sb, plate)
		draw_string(font, Vector2(c.x - ww * 0.5, plate.get_center().y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5), word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tone.lightened(0.30))
