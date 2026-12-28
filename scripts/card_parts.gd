extends RefCounted
# THE PARTS ROUND A CARD (2026-12-25), for the games that show one in front of the painted wall (Dino, Dino N-Back, Couples).
# Load it by path. They had the question in a thin outlined display face straight on the picture, two flat buttons, the word
# "Correct" 130 units tall across the board, and a card with nothing under it.
#   Sign          what the question is on, and how to swipe under it, in the reading face: a great leaf tied to two creepers (Dino), the hall's banner (Dino N-Back), a walnut board
#   Rail          the ledge a card stands on, the card's foot in front of a branch, behind a plank's lip
#   Case          a museum's case, which the card stands on
#   answer_button a plate of the game's world with its word, a thing that says it, and an arrow the way its swipe goes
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

# a picture of 700 units' length drawn as long as `r` is: its ends (`cap` units each) as they are, the middle stretched. `tall`: its own height in units
class Sliced extends RefCounted:
	static func put(d: Control, tex: Texture2D, r: Rect2, cap: float, tall: float) -> void:
		var px: float = float(tex.get_height()) / tall
		var end: float = minf(cap * r.size.y / tall, r.size.x * 0.5)
		var w: float = float(tex.get_width())
		var h: float = float(tex.get_height())
		d.draw_texture_rect_region(tex, Rect2(r.position, Vector2(end, r.size.y)), Rect2(0.0, 0.0, cap * px, h))
		d.draw_texture_rect_region(tex, Rect2(r.position + Vector2(end, 0.0), Vector2(r.size.x - end * 2.0, r.size.y)), Rect2(cap * px, 0.0, w - cap * px * 2.0, h))
		d.draw_texture_rect_region(tex, Rect2(r.position + Vector2(r.size.x - end, 0.0), Vector2(end, r.size.y)), Rect2(w - cap * px, 0.0, cap * px, h))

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
# `of`: "leaf", "banner" (pictures, devtools/make_answer_buttons.py: a walnut board was "foreign" by a lagoon and a slab of stone not "organic" enough, a brass label in the air of a hall "wrong", the author) or "" for the board.
class Sign extends Control:
	var _board: Plank = Plank.new(3.7)
	var _screws: Control = Control.new()
	var _pic: Texture2D = null
	var _creeper: Texture2D = null
	var roof: float = 0.0          # what its creepers hang from: this high on the screen

	var _of: String = ""

	func _init(of: String = "") -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_of = of
		if of != "":
			_pic = load(ANSWERS % ("sign_" + of))
			_creeper = load(ANSWERS % "creeper") if of == "leaf" else null
			texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			return
		add_child(_board)
		_screws.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_screws.draw.connect(_draw_screws)
		add_child(_screws)

	func hang(r: Rect2) -> void:
		position = r.position
		size = r.size
		queue_redraw()
		if _pic != null:
			return
		_board.size = r.size
		_board.corner = r.size.y * 0.17
		_board.edge = clampf(r.size.y * 0.09, 5.0, 11.0)
		_board.queue_redraw()
		_screws.queue_redraw()
		queue_redraw()

	func _draw() -> void:
		if _of == "banner":
			_draw_banner()
			return
		if _pic == null:
			_soft_shadow()
			return
		var one: float = size.y / 124.0
		if _creeper != null:          # (it hangs in them: they come down from above the screen)
			var tall: float = 320.0 * one
			for x: float in [size.x * 0.5 - 262.0 * size.x / 660.0, size.x * 0.5 + 256.0 * size.x / 660.0]:          # (where the leaf is tied)
				var y: float = 12.0 * one
				var long: float = y + position.y - roof
				var part: float = clampf(long / tall, 0.0, 1.0)
				var h: float = float(_creeper.get_height())
				draw_texture_rect_region(_creeper, Rect2(x - 28.0 * one, y - tall * part, 56.0 * one, tall * part), Rect2(0.0, h * (1.0 - part), float(_creeper.get_width()), h * part), Color(0.86, 0.86, 0.86))
		var r: Rect2 = Rect2(Vector2(size.x * 0.5 - 370.0 * size.x / 660.0, -28.0 * one), Vector2(740.0 * size.x / 660.0, 180.0 * one))
		draw_texture_rect(_pic, Rect2(r.position + Vector2(4.0, 10.0), r.size), false, Color(0, 0, 0, 0.30))
		draw_texture_rect(_pic, r, false)

	# it comes down from the hall's ceiling, behind the clock and the counters; the question is sewn on its foot
	func _draw_banner() -> void:
		var k: float = (size.x + 140.0) / 700.0          # (wider than the screen: its braided sides would lie under the clock and the score)
		var r: Rect2 = Rect2(-70.0, size.y + 52.0 * k - 330.0 * k, 700.0 * k, 330.0 * k)
		draw_texture_rect(_pic, Rect2(r.position + Vector2(7.0, 12.0), r.size), false, Color(0, 0, 0, 0.34))
		draw_texture_rect(_pic, r, false)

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

# WHAT THE CARDS OF A MUSEUM STAND ON: a case across the whole hall, a marble top on a paneled front that goes on down to the screen's foot; the two answers are its brass plates (2026-12-28: a brass
# ledge hung in the air there, "what is that bar under the shapes? doesn't belong to anything", the author). Added BEFORE the card, which stands in the middle of the marble.
class Case extends Control:
	var _pic: Texture2D = null
	var _tall: float = 1.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_pic = load(ANSWERS % "case_museum")

	# `foot`: how far down the cards stand; `tall`: how high its front is drawn (1: as made, for buttons 88 tall)
	func lay(foot: float, wide: float, tall: float) -> void:
		_tall = tall
		position = Vector2(0.0, foot)
		size = Vector2(wide, 380.0 * tall)
		queue_redraw()

	func _draw() -> void:
		draw_texture_rect(_pic, Rect2(-10.0, -28.0 * _tall, size.x + 20.0, 400.0 * _tall), false)

# The front lip of the ledge: added AFTER the card, so the card's foot goes behind it.
class Rail extends Control:
	var _lip: Plank = Plank.new(11.3)
	var _pic: Texture2D = null

	func _init(of: String = "") -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = 5
		if of != "":
			_pic = load(ANSWERS % ("rail_" + of))
			z_index = 0          # (added BEFORE the card: it stands on it in front, all of it seen -- 2026-12-28, the author could not see the cards' bottoms)
			texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			return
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
		if _pic != null:
			var one: float = size.y / 30.0
			Sliced.put(self, _pic, Rect2(Vector2(-10.0 * one, -10.0 * one), size + Vector2(20.0, 20.0) * one), 60.0, 50.0)

# --- the answer buttons -----------------------------------------------------------------------------------------------------------
# A BUTTON IS A THING OF ITS GAME'S WORLD (2026-12-28; two flat pills, a red and a green, in every game were "boring", the author): a plate its word is written on -- mossy wood, a
# museum's brass, a park's finger post -- and beside the word a thing that says it: an egg nobody has opened and one with somebody in it, lamps under glass, a newspaper to hide behind and
# a waving glove. All ray-marched (devtools/make_answer_buttons.py). `dress` gives any Button that look; `kick` makes the thing hop (a press does it by itself; call it for a swipe).
const ANSWERS: String = "res://art/answers/%s.webp"
const PLATE_SIZE: Vector2 = Vector2(300.0, 108.0)          # the plate's picture, in units, for a button 88 tall: 10 of room all round
const THING_SIZE: Vector2 = Vector2(128.0, 136.0)
const CAP: float = 64.0                                    # so much of each end keeps its shape

# `toward`: -1 its swipe goes left, 1 right, 0 it has none (no arrow)
static func dress(b: Button, plate: String, thing: String, toward: int = 0) -> void:
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for st: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	for nm: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(nm, Color(1, 1, 1, 0))       # (the plate and the word are drawn together below)
	b.add_theme_font_override("font", MainGlobals.get_text_font())
	b.set_meta("plate", load(ANSWERS % ("plate_" + plate)))
	b.set_meta("post", plate == "left" or plate == "right")
	b.set_meta("deep", 6.0 if plate == "key" else 0.0)          # (how far it stands up out of the counter, to be pressed down)
	if thing != "":
		b.set_meta("thing", load(ANSWERS % thing))
	b.set_meta("toward", toward)
	b.set_meta("hop", 1.0)
	b.draw.connect(_draw_dressed.bind(b))
	b.button_down.connect(kick.bind(b))

static func kick(b: Button) -> void:
	if b == null or not b.is_inside_tree():
		return
	var tw: Tween = b.create_tween()
	tw.tween_method(func(u: float) -> void:
		b.set_meta("hop", u)
		b.queue_redraw(), 0.0, 1.0, 0.55)

# the two ends as they are, the middle as long as it has to be
static func _draw_plate(b: Button, one: float, low: float, tone: Color) -> void:
	var tex: Texture2D = b.get_meta("plate")
	var px: float = float(tex.get_width()) / PLATE_SIZE.x
	var top: float = -10.0 * one + low
	var tall: float = PLATE_SIZE.y * one
	var x0: float = -10.0 * one
	var x1: float = b.size.x + 10.0 * one
	var cap: float = minf(CAP * one, (x1 - x0) * 0.5)
	var th: float = float(tex.get_height())
	var tw: float = float(tex.get_width())
	b.draw_texture_rect_region(tex, Rect2(x0, top, cap, tall), Rect2(0.0, 0.0, CAP * px, th), tone)
	b.draw_texture_rect_region(tex, Rect2(x0 + cap, top, x1 - x0 - cap * 2.0, tall), Rect2(CAP * px, 0.0, tw - CAP * px * 2.0, th), tone)
	b.draw_texture_rect_region(tex, Rect2(x1 - cap, top, cap, tall), Rect2(tw - CAP * px, 0.0, CAP * px, th), tone)

static func _draw_dressed(b: Button) -> void:
	var dm: int = b.get_draw_mode()
	var down: bool = dm == BaseButton.DRAW_PRESSED or dm == BaseButton.DRAW_HOVER_PRESSED
	var one: float = b.size.y / 88.0
	var deep: float = float(b.get_meta("deep")) * one
	var low: float = 2.0 * one if down else 0.0
	if deep > 0.0:
		low = deep * 0.55 if down else -deep
	var lit: float = 0.90 if down else (1.10 if dm == BaseButton.DRAW_HOVER else 1.0)
	var tone: Color = Color(lit, lit, lit)
	# its shadow, then the plate
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.0)
	sb.draw_center = false
	sb.set_corner_radius_all(int(14.0 * one))
	sb.shadow_color = Color(0, 0, 0, 0.34)
	sb.shadow_size = int((5.0 if down else 11.0) * one)
	sb.shadow_offset = Vector2(2.0, 5.0) * one
	b.draw_style_box(sb, Rect2(Vector2(8.0, 6.0) * one, b.size - Vector2(16.0, 10.0) * one))
	if deep > 0.0:
		_draw_plate(b, one, deep, Color(0.30, 0.34, 0.34))          # its side, in its own shade, under the cap that comes down on it
		_draw_plate(b, one, lerpf(deep, low, 0.5), Color(0.42, 0.46, 0.46))
	_draw_plate(b, one, low, tone)
	# the thing stands at the end its swipe goes to (on a finger post at the other: its point is there), taller than the plate
	var toward: int = b.get_meta("toward")
	var post: bool = b.get_meta("post")
	var left: bool = (toward <= 0) != (post and toward != 0)
	var arrow: float = 22.0 * one if toward != 0 and not post else 0.0
	var ts: Vector2 = THING_SIZE * one * 0.92
	var bare: bool = not b.has_meta("thing")
	var tx: float = 10.0 * one + arrow + ts.x * 0.5
	if bare:
		tx = 20.0 * one - ts.x * 0.5
	var foot: Vector2 = Vector2(tx if left else b.size.x - tx, b.size.y + 1.0 * one + low)
	var u: float = b.get_meta("hop")
	var calm: float = (1.0 - u) * (1.0 - u)
	var up: float = absf(sin(u * PI * 2.0)) * calm * 15.0 * one
	b.draw_set_transform(foot - Vector2(0.0, up), sin(u * 19.0) * 0.17 * calm, Vector2.ONE)
	if not bare:
		b.draw_texture_rect(b.get_meta("thing"), Rect2(Vector2(-ts.x * 0.5, -ts.y), ts), false, tone)
	b.draw_set_transform(Vector2.ZERO)
	# the word, in the room that is left
	var from: float = (tx + ts.x * 0.5) if left else 20.0 * one
	var to: float = b.size.x - ((tx + ts.x * 0.5) if not left else 20.0 * one)
	if post:
		from += 26.0 * one if toward < 0 else 0.0
		to -= 26.0 * one if toward > 0 else 0.0
	var font: Font = b.get_theme_font("font")
	var fs: int = b.get_theme_font_size("font_size")
	var wide: float = font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if wide > to - from:
		fs = int(float(fs) * (to - from) / wide)
		wide = font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var base: Vector2 = Vector2((from + to - wide) * 0.5, b.size.y * 0.5 + low + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5)
	b.draw_string_outline(font, base + Vector2(0.0, 2.0 * one), b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(7.0 * one) + 1, Color(0.05, 0.03, 0.02, 0.62))
	b.draw_string(font, base, b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.97, 0.90))
	if arrow > 0.0:
		var f: float = float(toward)
		var tip: Vector2 = Vector2(18.0 * one if toward < 0 else b.size.x - 18.0 * one, b.size.y * 0.5 + low)
		var a: float = 11.0 * one
		for lay: Array in [[Vector2(0.0, 2.0 * one), Color(0.05, 0.03, 0.02, 0.6), 7.0], [Vector2.ZERO, Color(1.0, 0.97, 0.90), 4.6]]:
			var c: Vector2 = tip + (lay[0] as Vector2)
			b.draw_polyline(PackedVector2Array([c + Vector2(-a * f, -a), c, c + Vector2(-a * f, a)]), lay[1] as Color, float(lay[2]) * one, true)

static func answer_button(words: String, plate: String, thing: String, toward: int) -> Button:
	var b: Button = Button.new()
	b.text = words
	dress(b, plate, thing, toward)
	return b

class Verdict extends Control:
	var word: String = ""
	var good: bool = true
	var r: float = 62.0
	var beside: bool = false          # the word at the seal's right, both on one dark plate (Polka Dots: it stands over the board, never on it)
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
		if beside:
			fs = int(r * 0.98)
			var wide: float = font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + r * 3.35
			c = Vector2((size.x - wide) * 0.5 + r, size.y * 0.5)
			var back: StyleBoxFlat = StyleBoxFlat.new()
			back.bg_color = Color(0.03, 0.05, 0.09, 0.80)
			back.set_corner_radius_all(int(r * 0.82))
			draw_style_box(back, Rect2(c.x - r * 0.82, c.y - r * 0.82, wide - r * 0.18, r * 1.64))
			draw_string(font, Vector2(c.x + r * 1.45, c.y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5), word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tone.lightened(0.30))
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
		if word == "" or beside:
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
