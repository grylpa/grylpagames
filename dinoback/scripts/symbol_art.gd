extends Node2D

# The drawn face of a card for the LETTERS / DIGITS / SHAPES categories, in place of a photograph.
#
# It is added as a CHILD OF THE CARD (shared/scripts/card.gd is a Node2D), so it inherits the
# card's transform, modulate and rotation for free — the deal/swipe-out tweens animate it without
# knowing it exists. It draws in its own local space from (0,0) to `box`, which the level sets to
# the card's inner rect (inside the zig frame).
#
# The symbol is drawn LARGE on purpose: ~80% of the box. These cards have to be readable at a
# glance at "small" size while the player is holding an n-back chain in their head, so the face is
# one big high-contrast mark on dark slate and nothing else. Since 2026-12-25 the mark is a SOLID piece
# (they were flat fills with an outline on black): the shapes by a shader, the letters and digits cut thick.

const FACE: Shader = preload("res://dinoback/scripts/piece.gdshader")      # the slate, and a shape as a solid glazed piece on it
const FORMS: Array = ["circle", "square", "triangle", "star", "plus", "hexagon", "pentagon"]
const GLYPH_FRAC: float = 0.76           # glyphs: of the box height, measured on the INK
const GLYPH_MAX_W_FRAC: float = 0.82     # a wide glyph shrinks rather than touching the frame

static var _glyph_font: Font = null

var kind: String = "shapes"      # "letters" | "digits" | "shapes"
var glyph: String = ""           # the character, for letters/digits
var shape_name: String = "circle"
var col: Color = Color(1, 1, 1, 1)
var box: Vector2 = Vector2(100.0, 100.0)
var _mark: Node2D = null         # the letter or digit, over the slate (the slate is drawn by the shader)

static func _font() -> Font:
	if _glyph_font == null:
		var sf: SystemFont = SystemFont.new()
		sf.font_names = PackedStringArray(["Open Sans Bold", "Open Sans SemiBold", "DejaVu Sans", "sans-serif"])
		sf.font_weight = 800
		_glyph_font = sf
	return _glyph_font

func setup(category: String, value: String, color: Color, inner: Vector2) -> void:
	kind = category
	col = color
	box = inner
	if category == "shapes":
		shape_name = value
	else:
		glyph = value
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = FACE
	mat.set_shader_parameter("form", FORMS.find(value) if category == "shapes" else -1)
	mat.set_shader_parameter("tone", color)
	mat.set_shader_parameter("full", inner)
	material = mat
	if category != "shapes" and _mark == null:
		_mark = Node2D.new()
		_mark.draw.connect(_draw_glyph)
		add_child(_mark)
	if _mark != null:
		_mark.queue_redraw()
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, box), Color.WHITE, true)

# The mark cut out of something thick: a soft shadow on the slate, its side going down and to the right, a lit upper-left rim,
# and its face in EXACTLY its color.
func _solid(f: Font, at: Vector2, fs: int) -> void:
	var u: float = box.y / 100.0
	for k in 5:
		_mark.draw_string_outline(f, at + Vector2(3.4, 5.0) * u, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int((1.0 + 1.6 * float(k)) * u), Color(0, 0, 0, 0.13))
	for k in range(6, 0, -1):
		_mark.draw_string(f, at + Vector2(0.30, 0.52) * u * float(k), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col.darkened(0.62 - 0.03 * float(6 - k)))
	_mark.draw_string(f, at - Vector2(0.45, 0.62) * u, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col.lightened(0.55))
	_mark.draw_string(f, at, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

# --- glyphs -------------------------------------------------------------------------------------

# The glyph is sized and placed by its ACTUAL INK BOX, queried from the text server, not by font
# metrics. (ascent - descent) is only an approximation of cap height and it is wrong in different
# directions per face: on the face this resolves to here it measured 0.69 em against a real cap ink
# of 0.74 em, so glyphs came out 7% oversized AND sat ~2% of the card high. The ink box is exact,
# per glyph, and needs no per-font constant — which matters because this is a SystemFont and
# resolves to a different face on desktop and on a phone.
func _draw_glyph() -> void:
	if glyph == "":
		return
	var f: Font = _font()
	var c: Vector2 = box * 0.5
	var target_h: float = box.y * GLYPH_FRAC
	var max_w: float = box.x * GLYPH_MAX_W_FRAC

	var fs: int = maxi(8, int(target_h / 0.72))     # 0.72 em is a rough cap height, refined below
	var ink: Rect2 = _ink_rect(f, fs)
	if ink.size.y <= 0.0:
		_draw_glyph_by_metrics(f, c, target_h, max_w)
		return
	# Ink does not scale perfectly linearly with size (hinting), so converge instead of computing.
	for _pass in 4:
		var k: float = minf(target_h / ink.size.y, max_w / maxf(ink.size.x, 1.0))
		if absf(k - 1.0) < 0.02:
			break
		fs = clampi(int(round(float(fs) * k)), 8, 400)
		ink = _ink_rect(f, fs)
		if ink.size.y <= 0.0:
			_draw_glyph_by_metrics(f, c, target_h, max_w)
			return
	# The loop stops within 2% of the target, which can leave a glyph a hair OVER a cap. Step down
	# until it is inside both — a card must never have a symbol touching its frame.
	while fs > 8 and (ink.size.y > target_h or ink.size.x > max_w):
		fs -= 1
		var probe: Rect2 = _ink_rect(f, fs)
		if probe.size.y <= 0.0:
			break
		ink = probe
	# draw_string takes the PEN origin (baseline, left edge); place it so the ink box centers on c
	_solid(f, c - ink.position - ink.size * 0.5, fs)

# The glyph's ink box relative to the pen origin, or an empty Rect2 if the text server cannot say.
func _ink_rect(f: Font, fs: int) -> Rect2:
	var rids: Array = f.get_rids()
	if rids.is_empty() or glyph.is_empty():
		return Rect2()
	var srv: TextServer = TextServerManager.get_primary_interface()
	var rid: RID = rids[0]
	var gi: int = srv.font_get_glyph_index(rid, fs, glyph.unicode_at(0), 0)
	if gi == 0:
		return Rect2()
	return Rect2(srv.font_get_glyph_offset(rid, Vector2i(fs, 0), gi),
		srv.font_get_glyph_size(rid, Vector2i(fs, 0), gi))

# Fallback for a face whose ink box cannot be queried: the old metric estimate. Slightly off in
# both size and vertical placement, but never blank.
func _draw_glyph_by_metrics(f: Font, c: Vector2, target_h: float, max_w: float) -> void:
	var unit: float = float(f.get_ascent(100) - f.get_descent(100)) / 100.0
	var fs: int = maxi(8, int(target_h / maxf(unit, 0.1)))
	while fs > 8 and f.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_w:
		fs -= 1
	var baseline: float = c.y + float(f.get_ascent(fs) - f.get_descent(fs)) * 0.5
	_solid(f, Vector2(c.x - f.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5, baseline), fs)
