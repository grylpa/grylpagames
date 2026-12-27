extends Control

# THE ROUND'S VERDICT (2026-12-09; the author: "improve the round message (correct or wrong)"). It was a bare label on a
# half-black box -- "Correct!" over the amount, or "You paid 40¢ / needed 35¢" in red. Now a card: a lit disc with a
# check, a cross or a clock, the verdict in the display face, a line in plain words saying what happened ("You paid
# 40¢: 5¢ too much"), and the points. It pops in with a small overshoot and fades out; everything is drawn once per
# showing (no per-frame drawing).

enum Kind { RIGHT, WRONG, SLOW }

const GREEN: Color = Color(0.30, 0.80, 0.40)
const RED: Color = Color(0.93, 0.38, 0.30)
const AMBER: Color = Color(0.96, 0.70, 0.25)
const INK: Color = Color(0.95, 0.96, 0.98)
const MUTED: Color = Color(0.86, 0.88, 0.92, 0.82)
const BODY_TOP: Color = Color(0.11, 0.13, 0.19, 0.96)
const BODY_FOOT: Color = Color(0.06, 0.07, 0.11, 0.96)

var _kind: int = Kind.RIGHT
var _title: String = ""
var _detail: String = ""
var _points: String = ""
var _title_fs: int = 40
var _detail_fs: int = 20
var _pad: float = 20.0
var _r: float = 30.0
var _tw: Tween = null
var _seed: int = 1

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()

func accent() -> Color:
	return GREEN if _kind == Kind.RIGHT else (AMBER if _kind == Kind.SLOW else RED)

# Show the verdict centered on (cx, cy).
func show_result(kind: int, title_text: String, detail_text: String, points_text: String, cx: float, cy: float) -> void:
	_kind = kind
	_title = title_text
	_detail = detail_text
	_points = points_text
	_seed = randi()
	_title_fs = MainGlobals.ui_font_size(38)
	_detail_fs = MainGlobals.ui_font_size(19)
	_pad = float(_detail_fs) * 1.0
	_r = float(_title_fs) * 0.78
	var tf: Font = get_theme_default_font()
	var df: Font = MainGlobals.get_text_font()
	var text_w: float = maxf(tf.get_string_size(_title, HORIZONTAL_ALIGNMENT_LEFT, -1, _title_fs).x,
		df.get_string_size(_detail, HORIZONTAL_ALIGNMENT_LEFT, -1, _detail_fs).x)
	if _points != "":
		text_w = maxf(text_w, df.get_string_size(_points, HORIZONTAL_ALIGNMENT_LEFT, -1, _detail_fs).x)
	var lines: int = 2 if _points == "" else 3
	var text_h: float = tf.get_height(_title_fs) + df.get_height(_detail_fs) * float(lines - 1)
	var w: float = _pad * 2.0 + _r * 2.0 + _pad * 0.9 + text_w + _pad * 0.4
	var h: float = _pad * 2.0 + maxf(_r * 2.0, text_h)
	size = Vector2(w, h)
	position = Vector2(cx - w * 0.5, cy - h * 0.5)
	pivot_offset = size * 0.5
	queue_redraw()
	show()
	if _tw != null and _tw.is_valid():
		_tw.kill()
	modulate.a = 0.0
	scale = Vector2(0.86, 0.86)
	_tw = create_tween().set_parallel(true)
	_tw.tween_property(self, "modulate:a", 1.0, 0.16)
	_tw.tween_property(self, "scale", Vector2.ONE, 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# The layout changed: the same card, moved (no new pop)
func move_center(cx: float, cy: float) -> void:
	position = Vector2(cx - size.x * 0.5, cy - size.y * 0.5)

# Fade away (the round is over); hide() is for an instant reset.
func dismiss() -> void:
	if not visible:
		return
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = create_tween().set_parallel(true)
	_tw.tween_property(self, "modulate:a", 0.0, 0.18)
	_tw.tween_property(self, "scale", Vector2(0.96, 0.96), 0.18)
	_tw.chain().tween_callback(hide)

func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	var ac: Color = accent()
	var rad: float = minf(18.0, h * 0.3)
	# a soft shadow under the card, and the accent's glow round it
	for k in 6:
		var g: float = float(k + 1) * 3.0
		_rounded(Rect2(Vector2(-g, -g + 4.0), Vector2(w + 2.0 * g, h + 2.0 * g)), rad + g, Color(0, 0, 0, 0.07))
	for k in 4:
		var g2: float = float(k + 1) * 2.0
		_rounded(Rect2(Vector2(-g2, -g2), Vector2(w + 2.0 * g2, h + 2.0 * g2)), rad + g2, Color(ac.r, ac.g, ac.b, 0.05))
	# the body: a vertical sheen, top lighter
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.set_corner_radius_all(int(rad))
	sb.bg_color = BODY_FOOT
	sb.border_color = Color(ac.r, ac.g, ac.b, 0.75)
	sb.set_border_width_all(2)
	sb.anti_aliasing = true
	draw_style_box(sb, Rect2(Vector2.ZERO, size))
	var bands: int = 10
	for i in bands:
		var f: float = float(i) / float(bands)
		var y0: float = 3.0 + (h * 0.55 - 3.0) * f
		var band: Color = BODY_TOP.lerp(BODY_FOOT, f)
		band.a = 0.55 * (1.0 - f)
		draw_rect(Rect2(Vector2(rad * 0.5, y0), Vector2(w - rad, (h * 0.55) / float(bands) + 0.5)), band)
	# a fine grain over the body
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _seed
	for i in 140:
		var p: Vector2 = Vector2(rng.randf_range(6.0, w - 6.0), rng.randf_range(5.0, h - 5.0))
		draw_rect(Rect2(p, Vector2(1.2, 1.2)), Color(1, 1, 1, rng.randf_range(0.015, 0.05)))
	# a thin top highlight on the rim
	draw_line(Vector2(rad, 2.5), Vector2(w - rad, 2.5), Color(1, 1, 1, 0.10), 1.0, true)
	# the disc
	var c: Vector2 = Vector2(_pad + _r, h * 0.5)
	_disc(c, _r, ac)
	match _kind:
		Kind.RIGHT:
			_stroke_path([c + Vector2(-0.42, 0.02) * _r, c + Vector2(-0.12, 0.32) * _r, c + Vector2(0.46, -0.30) * _r], _r * 0.20)
		Kind.WRONG:
			_stroke_path([c + Vector2(-0.34, -0.34) * _r, c + Vector2(0.34, 0.34) * _r], _r * 0.19)
			_stroke_path([c + Vector2(0.34, -0.34) * _r, c + Vector2(-0.34, 0.34) * _r], _r * 0.19)
		_:
			_clock(c, _r)
	# the words
	var tf: Font = get_theme_default_font()
	var df: Font = MainGlobals.get_text_font()
	var x: float = _pad + _r * 2.0 + _pad * 0.9
	var lines: int = 2 if _points == "" else 3
	var text_h: float = tf.get_height(_title_fs) + df.get_height(_detail_fs) * float(lines - 1)
	var y: float = (h - text_h) * 0.5
	var title_col: Color = ac.lerp(Color.WHITE, 0.25)
	draw_string_outline(tf, Vector2(x, y + tf.get_ascent(_title_fs)), _title, HORIZONTAL_ALIGNMENT_LEFT, -1, _title_fs,
		4, Color(0, 0, 0, 0.55))
	draw_string(tf, Vector2(x, y + tf.get_ascent(_title_fs)), _title, HORIZONTAL_ALIGNMENT_LEFT, -1, _title_fs, title_col)
	y += tf.get_height(_title_fs)
	draw_string(df, Vector2(x, y + df.get_ascent(_detail_fs)), _detail, HORIZONTAL_ALIGNMENT_LEFT, -1, _detail_fs, INK)
	if _points != "":
		y += df.get_height(_detail_fs)
		draw_string(df, Vector2(x, y + df.get_ascent(_detail_fs)), _points, HORIZONTAL_ALIGNMENT_LEFT, -1, _detail_fs, MUTED)

func _rounded(r: Rect2, rad: float, col: Color) -> void:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(rad))
	sb.anti_aliasing = true
	draw_style_box(sb, r)

# A lit disc: darker rim, a light from the upper left, a small bright highlight.
func _disc(c: Vector2, r: float, col: Color) -> void:
	draw_circle(c + Vector2(0, r * 0.08), r * 1.02, Color(0, 0, 0, 0.35))
	draw_circle(c, r, col.darkened(0.45))
	var steps: int = 14
	for i in steps:
		var f: float = float(i) / float(steps)
		var rr: float = r * (0.94 - 0.60 * f)
		var off: Vector2 = Vector2(-0.22, -0.26) * r * f
		draw_circle(c + off, rr, col.darkened(0.30).lerp(col.lightened(0.30), f))
	draw_arc(c, r * 0.97, 0.0, TAU, 48, Color(1, 1, 1, 0.18), maxf(1.0, r * 0.05), true)
	draw_circle(c + Vector2(-0.38, -0.44) * r, r * 0.16, Color(1, 1, 1, 0.32))
	draw_circle(c + Vector2(-0.42, -0.48) * r, r * 0.07, Color(1, 1, 1, 0.55))

# A white stroke with round ends and a soft shadow under it.
func _stroke_path(pts: Array, wid: float) -> void:
	for pass_i in 2:
		var off: Vector2 = Vector2(0, wid * 0.30) if pass_i == 0 else Vector2.ZERO
		var col: Color = Color(0, 0, 0, 0.28) if pass_i == 0 else Color(1, 1, 1, 0.97)
		for i in pts.size() - 1:
			draw_line(pts[i] + off, pts[i + 1] + off, col, wid, true)
		for p in pts:
			draw_circle(p + off, wid * 0.5, col)

func _clock(c: Vector2, r: float) -> void:
	draw_arc(c, r * 0.52, 0.0, TAU, 40, Color(0, 0, 0, 0.25), r * 0.13, true)
	draw_arc(c + Vector2(0, -r * 0.03), r * 0.52, 0.0, TAU, 40, Color(1, 1, 1, 0.97), r * 0.12, true)
	_stroke_path([c + Vector2(0, -r * 0.03), c + Vector2(0, -0.34 * r)], r * 0.11)
	_stroke_path([c + Vector2(0, -r * 0.03), c + Vector2(0.24, 0.10) * r], r * 0.11)
