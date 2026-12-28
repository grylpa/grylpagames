extends "res://scripts/scene_poster.gd"

# NIGHT WIRE'S OPENING POSTER (main.gd menu_backdrop()): THE NIGHT TELEGRAPH OFFICE, A TELEGRAM BEING TYPED (2026-12-28; a typewriter of simple solids before).
# The machine types by itself: each key goes down, a typebar swings up, the letter stands on the paper, the carriage steps along; at a line's end it glides
# home as the paper feeds up a line; the finished form goes up and out with the next one behind it -- no pause anywhere. Outside, the last train under steam.
# THE OFFICE IS A RAY-MARCHED PICTURE with its lamps apart (devtools/scenes/typit.glsl; scripts/scene_poster.gd), AND SO IS ALL THAT MOVES, each thing a picture of its own
# (`make_scene.py typit parts`): the carriage, the form blank and typed on (a letter shows when it is struck), the bail before it, the keys all down (shown
# round the one being struck), the typebar on its way up. The steam is a shader (menu_steam.gdshader). One clock (`t`). Made up, never the board.

const STEAM: Shader = preload("res://typit/scripts/menu_steam.gdshader")
const LINES: Array = ["ARRIVE TUESDAY", "LATE TRAIN STOP", "MEET ME THERE"]          # as the form's picture has them (typit.glsl WORDS)
const CPS: float = 9.0                   # letters a second
const RETURN_S: float = 0.5              # the carriage's way home and the line feed
const PAGE_S: float = 1.1                # a finished form out, the next one in
const ROWS: Array = ["1234567890", "QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]
# the machine's measures, as in typit.glsl: the letters' places on the form, and the point where they are struck
const COL0: float = -1.06
const COL: float = 0.136
const LINE_Y: Array = [1.10, 0.76, 0.42]
const STRIKE_Y: float = 0.165
const KEY: float = 0.315
const CHIMNEY: Vector3 = Vector3(2.98, 6.12, -9.2)
const CLOCK: Vector3 = Vector3(2.70, 0.98, -1.55)
# where each part lies in the picture (make_scene.py prints it)
const PARTS: Dictionary = {
	"carriage": Rect2(336.00, 530.67, 510.00, 71.33),
	"sheet": Rect2(488.00, 362.67, 263.33, 220.00),
	"typed": Rect2(488.00, 362.67, 263.33, 220.00),
	"bail": Rect2(456.00, 528.00, 328.00, 54.67),
	"keys": Rect2(424.00, 672.00, 393.33, 169.33),
	"bar_1": Rect2(613.33, 578.67, 14.67, 56.67),
	"bar_2": Rect2(613.33, 552.00, 14.00, 83.33),
	"bar_3": Rect2(613.33, 552.00, 14.00, 83.33),
}

var _tex: Dictionary = {}
var _steam: Control = null
var _machine: Control = null


func _scene() -> void:
	folder = "typit"
	pic = Vector2(1240.0, 1240.0)
	eye = Vector3(0.0, 3.55, 8.9)
	pitch = 0.215
	focal = 960.0
	near_by = 4.5
	colors = [Color(1.0, 0.74, 0.40), Color(1.0, 0.62, 0.26), Color(1.0, 0.84, 0.58)]
	horizon = 330.0
	foot = 885.0


func _more_setup() -> void:
	for n: String in PARTS:
		_tex[n] = load("res://typit/art/part_%s.webp" % n)
	_steam = veiled(_draw_steam, STEAM)
	(_steam.material as ShaderMaterial).set_shader_parameter("grain", load("res://typit/art/steam.webp"))
	_machine = _layer(_draw_machine, false)


func _live(_delta: float) -> void:
	lamp(0, 1.0 + 0.012 * sin(t * 5.1) + 0.010 * sin(t * 11.0 + 1.0))
	lamp(1, 1.0 + 0.10 * sin(t * 1.3) + 0.06 * sin(t * 3.7 + 0.6))
	lamp(2, 1.0 + 0.05 * sin(t * 0.9 + 2.0))
	(_steam.material as ShaderMaterial).set_shader_parameter("now", t)
	_steam.queue_redraw()
	_machine.queue_redraw()


# --- the typing -------------------------------------------------------------------------------------------------------------------------

static func _ease(x: float) -> float:
	var c: float = clampf(x, 0.0, 1.0)
	return c * c * c * (c * (c * 6.0 - 15.0) + 10.0)


# where the typing is: {line, col (letters of the line on the paper), since (seconds since the last strike, before the next one: negative), at (the carriage's
# column, moving), feed (lines fed up, moving), page (0 .. 1: this form going out)}
func _now() -> Dictionary:
	var whole: float = PAGE_S
	for l in LINES.size():
		whole += float(str(LINES[l]).length()) / CPS + (RETURN_S if l > 0 else 0.0)
	var x: float = fposmod(t, whole)
	for l in LINES.size():
		var many: int = str(LINES[l]).length()
		var long: float = float(many) / CPS
		if x < long:
			var k: int = floori(x * CPS)
			var since: float = x - float(k) / CPS
			return {"line": l, "col": k + 1, "since": since, "at": float(k) + _ease(since / 0.070), "feed": float(l), "page": 0.0, "typing": true}
		x -= long
		var last: bool = l == LINES.size() - 1
		var way_: float = x / (PAGE_S if last else RETURN_S)
		if way_ < 1.0:
			return {"line": l, "col": many, "since": 9.0, "at": float(many) * (1.0 - _ease(x / RETURN_S)), "feed": float(l) + (0.0 if last else _ease(way_)), "page": _ease(way_) if last else 0.0,
				"typing": false}
		x -= PAGE_S if last else RETURN_S
	return {"line": 0, "col": 0, "since": 9.0, "at": 0.0, "feed": 0.0, "page": 0.0, "typing": false}


# the letter struck `off` letters after the last one ("" where the line ends)
func _letter(n: Dictionary, off: int) -> String:
	var line: String = LINES[n["line"]]
	var i: int = int(n["col"]) - 1 + off
	return line[i] if n["typing"] and i >= 0 and i < line.length() else ""


# a spot of the form, up its front and leaning back
func _on_form(x: float, y: float) -> Vector3:
	var u: float = y - 0.09
	var z: float = -0.62 + sqrt(maxf(0.262 * 0.262 - y * y, 0.0)) if u < 0.0 else -0.62 + 0.246 - 0.32 * u - 0.05 * u * u
	return Vector3(x, 2.02 + y, z)


func _part(d: Control, part: String, off: Vector2 = Vector2.ZERO, tint: Color = Color.WHITE) -> void:
	var r: Rect2 = PARTS[part]
	d.draw_texture_rect(_tex[part], Rect2(_o + r.position * _s + off, r.size * _s), false, tint)


# a piece of a part: `r` on the screen where the part would lie unmoved, moved by `off`, and nothing below `foot_y`
func _piece(d: Control, part: String, r: Rect2, off: Vector2, foot_y: float, tint: Color) -> void:
	var whole: Rect2 = PARTS[part]
	whole = Rect2(_o + whole.position * _s, whole.size * _s)
	var q: Rect2 = r.intersection(whole)
	q.size.y = minf(q.size.y, foot_y - off.y - q.position.y)
	if q.size.x <= 0.5 or q.size.y <= 0.5:
		return
	var k: Vector2 = (_tex[part] as Texture2D).get_size() / whole.size
	d.draw_texture_rect_region(_tex[part], Rect2(q.position + off, q.size), Rect2((q.position - whole.position) * k, q.size * k), tint)


func _draw_machine(d: Control) -> void:
	var n: Dictionary = _now()
	_draw_clock(d)
	var strike: Vector3 = _on_form(0.0, STRIKE_Y)
	var go: Vector2 = Vector2(-(COL0 + COL * (float(n["at"]) + 0.5)) * unit_at(strike), 0.0)
	_part(d, "carriage", go)
	# the form: fed up until its line stands at the striking point
	var l0: int = floori(float(n["feed"]))
	var up0: float = at(_on_form(0.0, LINE_Y[l0])).y
	var up1: float = at(_on_form(0.0, LINE_Y[mini(l0 + 1, 2)])).y
	var fed: float = at(strike).y - lerpf(up0, up1, float(n["feed"]) - float(l0))
	var foot_y: float = at(Vector3(0.0, 1.99, -0.32)).y
	var page: float = n["page"]
	var tall: float = 2.10 * unit_at(strike)
	var next: float = at(strike).y - at(_on_form(0.0, LINE_Y[0])).y
	if page > 0.0:
		_draw_form(d, go + Vector2(0.0, next + tall * (1.0 - page)), foot_y, -1, 0, 1.0)
		_draw_form(d, go + Vector2(0.0, fed - tall * page), foot_y, 2, 99, 1.0 - smoothstep(0.35, 0.95, page))
	else:
		_draw_form(d, go + Vector2(0.0, fed), foot_y, n["line"], n["col"], 1.0)
	_part(d, "bail", go)
	_draw_keys(d, n)


# one form at `off`, typed on as far as line `line`, letter `col`
func _draw_form(d: Control, off: Vector2, foot_y: float, line: int, col: int, there: float) -> void:
	var tint: Color = Color(1.0, 1.0, 1.0, there)
	var all: Rect2 = Rect2(-9999.0, -9999.0, 99999.0, 99999.0)
	if line == 2 and col > 90:
		_piece(d, "typed", all, off, foot_y, tint)          # (the finished form as one picture: it goes out fading, and pieces over one another would show)
		return
	_piece(d, "sheet", all, off, foot_y, tint)
	for l in range(0, line + 1):
		var many: float = float(mini(col, 16)) if l == line else 16.0
		var a: Vector2 = at(_on_form(COL0 - 0.05, float(LINE_Y[l]) + 0.155))
		var b: Vector2 = at(_on_form(COL0 + COL * many, float(LINE_Y[l]) - 0.155))
		_piece(d, "typed", Rect2(a, b - a), off, foot_y, tint)


# how far down a key is, `s` seconds after its letter was struck (it goes down before that)
func _down(s: float) -> float:
	return smoothstep(-0.055, -0.005, s) * (1.0 - smoothstep(0.030, 0.105, s))


func _draw_keys(d: Control, n: Dictionary) -> void:
	for off in [0, 1]:
		var ch: String = _letter(n, off)
		var s: float = float(n["since"]) - float(off) / CPS
		var how: float = _down(s)
		if ch == "" or how <= 0.004:
			continue
		if ch == " ":
			_key_down(d, at(Vector3(0.0, 0.43, 2.02)), Vector2(1.00, 0.10) * unit_at(Vector3(0.0, 0.43, 2.02)), how, true)
			continue
		for row in range(1, 4):
			var i: int = str(ROWS[row]).find(ch)
			if i >= 0:
				var many: float = float(str(ROWS[row]).length())
				var p: Vector3 = Vector3((float(i) - (many - 1.0) * 0.5) * KEY + (-0.02 if row == 3 else 0.0), 1.075 - 0.165 * float(row), 0.78 + 0.335 * float(row))
				_key_down(d, at(p), Vector2(0.150, 0.150) * unit_at(p), how, false)
				# its typebar swings up to the paper, from its own side of the basket
				_draw_bar(d, s, (float(i) - 4.5) / 4.5)


# the picture of the keys all down, shown over one key only, fading out round it
func _key_down(d: Control, c: Vector2, r: Vector2, how: float, square: bool) -> void:
	var where_: Rect2 = PARTS["keys"]
	where_ = Rect2(_o + where_.position * _s, where_.size * _s)
	var pts: PackedVector2Array = PackedVector2Array([c])
	var cols: PackedColorArray = PackedColorArray([Color(1.0, 1.0, 1.0, how)])
	var idx: PackedInt32Array = PackedInt32Array()
	var many: int = 20
	for k in many:
		var a: float = TAU * float(k) / float(many)
		var e: Vector2 = Vector2(cos(a), sin(a))
		if square:
			e = e / maxf(absf(e.x), absf(e.y))
		pts.append(c + e * r * 0.88)
		cols.append(Color(1.0, 1.0, 1.0, how))
		pts.append(c + e * (r + Vector2(3.0, 3.0) * _s))
		cols.append(Color(1.0, 1.0, 1.0, 0.0))
		var i: int = 1 + 2 * k
		var j: int = 1 + 2 * ((k + 1) % many)
		idx.append_array(PackedInt32Array([0, i, j, i, i + 1, j + 1, i, j + 1, j]))
	var uvs: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in pts:
		uvs.append((p - where_.position) / where_.size)
	RenderingServer.canvas_item_add_triangle_array(d.get_canvas_item(), idx, pts, cols, uvs, PackedInt32Array(), PackedFloat32Array(), (_tex["keys"] as Texture2D).get_rid())


func _draw_bar(d: Control, s: float, side: float) -> void:
	# (its way up in 50 thousandths of a second, back in 60)
	var up: float = smoothstep(-0.060, -0.002, s) * (1.0 - smoothstep(0.012, 0.075, s))
	if up <= 0.0:
		return
	var foot_: Vector2 = at(Vector3(0.0, 1.50, 0.0))
	d.draw_set_transform_matrix(Transform2D(side * 0.55 * (1.0 - up), foot_) * Transform2D(0.0, -foot_))
	var on: float = up * 3.0
	for k in 3:
		var how: float = clampf(1.0 - absf(on - float(k + 1)), 0.0, 1.0)
		if how > 0.0:
			_part(d, "bar_%d" % (k + 1), Vector2.ZERO, Color(1.0, 1.0, 1.0, how))
	d.draw_set_transform_matrix(Transform2D.IDENTITY)


# --- the clock, the steam -----------------------------------------------------------------------------------------------------------------

# its second hand goes round, without a stop
func _draw_clock(d: Control) -> void:
	var a: float = t * TAU / 60.0 + 2.2
	var flat: Basis = Basis(Vector3.UP, 0.24)
	var tip: Vector2 = at(CLOCK + flat * Vector3(sin(a) * 0.50, cos(a) * 0.50, 0.225))
	var tail: Vector2 = at(CLOCK + flat * Vector3(-sin(a) * 0.13, -cos(a) * 0.13, 0.225))
	var mid: Vector2 = at(CLOCK + flat * Vector3(0.0, 0.0, 0.225))
	d.draw_line(tail + Vector2(1.5, 2.0), tip + Vector2(1.5, 2.0), Color(0.0, 0.0, 0.0, 0.25), 1.6 * _s, true)
	d.draw_line(tail, tip, Color(0.62, 0.10, 0.07), 1.7 * _s, true)
	d.draw_circle(mid, 3.2 * _s, Color(0.40, 0.26, 0.10), true, -1.0, true)


func _steam_quad(d: Control, from: Vector3, a: Vector2, b: Vector2, what: Color) -> void:
	var u: float = unit_at(from)
	var c: Vector2 = at(from)
	var pts: PackedVector2Array = PackedVector2Array()
	var uvs: PackedVector2Array = PackedVector2Array([Vector2(a.x, b.y), Vector2(b.x, b.y), Vector2(b.x, a.y), Vector2(a.x, a.y)])
	for q: Vector2 in uvs:
		pts.append(c + Vector2(q.x, -q.y) * u)
	d.draw_polygon(pts, PackedColorArray([what, what, what, what]), uvs)


func _draw_steam(d: Control) -> void:
	_steam_quad(d, CHIMNEY, Vector2(-7.6, -0.1), Vector2(0.6, 3.4), Color(0.10, 0.0, 0.0, 1.0))
	_steam_quad(d, Vector3(2.9, 3.35, -7.85), Vector2(-2.0, -1.0), Vector2(2.0, 1.1), Color(0.32, 1.0, 0.0, 1.0))


# (for devtools/probe_motion.gd) what moves, as boxes, and what stands in its way: [what, where, half its size, what it may touch]
func solids() -> Array:
	var x: float = -(COL0 + COL * (float(_now()["at"]) + 0.5))
	return [["carriage", Transform3D(Basis.IDENTITY, Vector3(x, 2.02, -0.65)), Vector3(2.22, 0.24, 0.33), "form"], ["form", Transform3D(Basis(Vector3.RIGHT, -0.36), Vector3(x, 3.00, -0.78)), Vector3(1.26, 1.0, 0.02), "carriage"],
		["shade of the lamp", Transform3D(Basis.IDENTITY, Vector3(-2.88, 2.94, -1.46)), Vector3(0.80, 0.22, 0.44), "stem"], ["stem", Transform3D(Basis.IDENTITY, Vector3(-2.98, 1.45, -1.80)), Vector3(0.10, 1.45, 0.10), "shade"],
		["clock", Transform3D(Basis(Vector3.UP, 0.24), Vector3(2.70, 1.10, -1.55)), Vector3(0.62, 0.95, 0.20), "clock"]]


# --- over it all ---------------------------------------------------------------------------------------------------------------------------

func _paint_top(full: Vector2, _bottom: float) -> void:
	cv.draw_texture_rect(_shade_pic(), Rect2(0.0, 0.0, full.x, 250.0 if mobile else 170.0), false)
	title("Night Wire", "Type the telegrams before the last train leaves", Color(1.0, 0.88, 0.60), Color(0.10, 0.06, 0.04), Color(1.0, 0.8, 0.5, 0.22))


# a soft dark behind the title: it stands on the window's bright sky
var _dim: GradientTexture2D = null
func _shade_pic() -> GradientTexture2D:
	if _dim == null:
		_dim = GradientTexture2D.new()
		_dim.width = 4
		_dim.height = 128
		_dim.fill_from = Vector2(0.0, 0.0)
		_dim.fill_to = Vector2(0.0, 1.0)
		_dim.gradient = Gradient.new()
		_dim.gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		_dim.gradient.colors = PackedColorArray([Color(0.02, 0.015, 0.03, 0.72), Color(0.02, 0.015, 0.03, 0.50), Color(0.02, 0.015, 0.03, 0.0)])
	return _dim
