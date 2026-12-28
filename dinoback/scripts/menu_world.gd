extends "res://scripts/scene_poster.gd"

# DINO N-BACK'S POSTER (main.gd menu_backdrop(); 2026-12-28): THE GREAT HALL OF A MUSEUM AT NIGHT, the moon looking in through its glass roof on a tyrant's skeleton
# (devtools/scenes/dinoback.glsl; an old map on a desk before it). The game's own pictures come down the hall in gilded frames, one behind the other, a new one every beat;
# when the new one is the same as the one two before it, THE ROW STANDS STILL (2026-12-28: the light between them was "mostly too brief" and ran to a card already out of sight), light runs
# from one to the other and stays, both frames shine, and the lights at the skeleton's feet come up. They hang on a brass rail that comes down from the roof on long rods (their wires
# "connect to nothing", the author). Made up, never the board.

const N_BACK: int = 2
const GO: float = 0.72                    # seconds a card moves on
const STAY: float = 0.42                  # and hangs still before the next (waits of 2.6 and then 1.6 were "too long", the author)
const PAIR: float = 2.75                  # but so long when it is the same as the one two before it
const SHOWN: int = 8
const STREAM: Array = [3, 14, 3, 21, 8, 21, 11, 27, 11, 19, 5, 19]
# where the frames hang, one place after another: x, z, and how far each is turned from facing us. ALL IN FRONT of the skeleton's rail, for they are drawn over the picture
const PLACES: Array = [Vector3(3.10, 4.30, -0.30), Vector3(0.88, 3.70, -0.16), Vector3(-0.34, 2.55, 0.10), Vector3(-1.62, 0.95, 0.34), Vector3(0.50, -0.30, 0.05), Vector3(2.55, -0.90, -0.30), Vector3(3.45, -3.4, -0.40), Vector3(3.60, -6.5, -0.42), Vector3(3.75, -9.5, -0.46), Vector3(3.85, -15.0, -0.5)]
const HIGH: float = 1.44                  # their middles over the floor
const RAIL: float = 2.585                  # the rail over the floor: where the frames' wires end
const HALF: Vector2 = Vector2(0.35, 0.525)
const FRAME: Rect2 = Rect2(-0.505, -0.69, 1.01, 1.862)          # what the frame's picture covers, from the middle of the print, y up

var _frame: Texture2D = null
var _pics: Dictionary = {}
var _cards: Control = null
var _shine: Control = null
var _rail: Control = null
var _wheel: Texture2D = null
var _time: Vector3 = Vector3.ZERO          # _now(), worked out once a frame


func _scene() -> void:
	folder = "dinoback"
	pic = Vector2(1240.0, 1240.0)
	eye = Vector3(0.0, 1.75, 7.6)
	pitch = -0.075
	focal = 900.0
	near_by = 2.5
	colors = [Color(1.0, 0.72, 0.40), Color(1.0, 0.66, 0.32), Color(0.52, 0.68, 1.0)]
	haze = Color(0.05, 0.068, 0.13)
	horizon = 240.0
	foot = 900.0


func _more_setup() -> void:
	_frame = load("res://dinoback/art/scene_part.webp")
	for n: int in STREAM:
		_pics[n] = load("res://art/dinos/dino%d.jpg" % n)
	_wheel = _make_wheel()
	# (the rail and its rods never move: drawn once)
	_rail = cached_layer(func(d: Control) -> void:
		_draw_rods(d)
		_draw_rail(d, 0.0, float(PLACES.size()) - 1.6))
	_cards = _layer(_draw_cards, false)
	_cards.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_shine = _layer(_draw_shine, true)


func _laid_out() -> void:
	_rail.queue_redraw()


# the wheels a card runs on: a dark rim, brass, a glint -- one small picture (drawn as three smooth discs each they were 48 draws a frame)
func _make_wheel() -> Texture2D:
	var im: Image = Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	for y in 48:
		for x in 48:
			var p: Vector2 = Vector2(float(x) - 23.5, float(y) - 23.5) / 22.0 * 0.040
			var px: float = 0.040 / 22.0
			var c: Color = Color(0.12, 0.07, 0.03).lerp(Color(0.62, 0.41, 0.18), clampf((0.031 - (p + Vector2(0.004, 0.006)).length()) / px + 0.5, 0.0, 1.0))
			c = c.lerp(Color(1.0, 0.86, 0.55), clampf((0.012 - (p + Vector2(0.010, 0.013)).length()) / px + 0.5, 0.0, 1.0))
			c.a = clampf((0.040 - p.length()) / px + 0.5, 0.0, 1.0)
			im.set_pixel(x, y, c)
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


func _seq(i: int) -> int:
	return STREAM[posmod(i + 1, STREAM.size())]


func _pair(i: int) -> bool:
	return _seq(i) == _seq(i - N_BACK)


# which card is the newest, how many seconds ago it set off, and how many it has
func _now() -> Vector3:
	var all: float = 0.0
	for i in STREAM.size():
		all += GO + (PAIR if _pair(i) else STAY)
	var turns: float = floorf(t / all)
	var u: float = t - turns * all
	var k: int = 0
	while true:
		var has: float = GO + (PAIR if _pair(k) else STAY)
		if u < has or k >= STREAM.size() - 1:
			return Vector3(turns * float(STREAM.size()) + float(k), u, has)
		u -= has
		k += 1
	return Vector3.ZERO


# how strongly the newest is joined with the one two before it now: only while the row stands still, both in full view
func _joined() -> float:
	var w: Vector3 = _time
	return smoothstep(GO + 0.02, GO + 0.42, w.y) * (1.0 - smoothstep(w.z - 0.40, w.z - 0.04, w.y)) if _pair(int(w.x)) else 0.0


func _live(_delta: float) -> void:
	_time = _now()
	var j: float = _joined()
	lamp(0, 0.92 + 0.42 * j + 0.03 * sin(t * 0.7))
	lamp(1, 1.0 + 0.03 * sin(t * 1.9) * sin(t * 0.83))
	lamp(2, 0.95 + 0.20 * sin(t * 0.21))
	_cards.queue_redraw()
	_shine.queue_redraw()


# a place in the row, any part of a step along it
func _place(q: float) -> Vector3:
	var k: int = clampi(floori(q), 0, PLACES.size() - 2)
	var f: float = clampf(q - float(k), 0.0, 1.0)
	var a: Vector3 = PLACES[maxi(k - 1, 0)]
	var d: Vector3 = PLACES[mini(k + 2, PLACES.size() - 1)]
	return (PLACES[k] as Vector3).cubic_interpolate(PLACES[k + 1], a, d, f)


# how far down the row the card that came `n` before the newest is
func _row(n: int) -> float:
	return float(n) + smoothstep(0.0, 1.0, _time.y / GO)


# a point of a hanging card: u aside, v up from its middle
func _hung(c: Vector3, u: float, v: float, swing: float) -> Vector3:
	var x: float = u + swing * (v - 1.6)
	return Vector3(c.x + x * cos(c.z), HIGH + v, c.y - x * sin(c.z))


# a picture on it, in five strips so that it lies in the hall's own perspective: one draw, its points worked out in place (it was five draws, and at() for
# every corner of every strip: 18 ms of a phone's frame)
const PANEL_IDX: PackedInt32Array = [0, 1, 7, 0, 7, 6, 1, 2, 8, 1, 8, 7, 2, 3, 9, 2, 9, 8, 3, 4, 10, 3, 10, 9, 4, 5, 11, 4, 11, 10]
const PANEL_UV: PackedVector2Array = [Vector2(0.0, 0.0), Vector2(0.2, 0.0), Vector2(0.4, 0.0), Vector2(0.6, 0.0), Vector2(0.8, 0.0), Vector2(1.0, 0.0),
	Vector2(0.0, 1.0), Vector2(0.2, 1.0), Vector2(0.4, 1.0), Vector2(0.6, 1.0), Vector2(0.8, 1.0), Vector2(1.0, 1.0)]

func _panel(d: Control, tex: Texture2D, c: Vector3, r: Rect2, swing: float, tint: Color, mirrored: bool = false) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	var cols: PackedColorArray = PackedColorArray()
	var sp: float = sin(pitch)
	var cp: float = cos(pitch)
	var cz: float = cos(c.z)
	var sz: float = sin(c.z)
	var mid: Vector2 = _o + pic * 0.5 * _s
	var f: float = focal * _s
	var left: float = INF
	var right: float = -INF
	for row in 2:
		var v: float = r.position.y + r.size.y * (1.0 - float(row))
		var high: float = HIGH + v
		var how: float = tint.a
		if mirrored:
			high = -high
			how *= clampf(1.0 + high / 1.5, 0.0, 1.0)
		var col: Color = Color(tint, how)
		var dy: float = high - eye.y
		var u0: float = r.position.x + swing * (v - 1.6)
		for k in 6:
			var x: float = u0 + r.size.x * 0.2 * float(k)
			var dz: float = c.y - x * sz - eye.z
			var by: float = f / maxf(-dy * sp - dz * cp, 0.2)
			var sx: float = mid.x + (c.x + x * cz - eye.x) * by
			left = minf(left, sx)
			right = maxf(right, sx)
			pts.append(Vector2(sx, mid.y - (dy * cp - dz * sp) * by))
			cols.append(col)
	# (a phone shows the middle of the hall alone)
	if right < 0.0 or left > float(MainGlobals.full_screen_size.x):
		return
	RenderingServer.canvas_item_add_triangle_array(d.get_canvas_item(), PANEL_IDX, pts, cols, PANEL_UV, PackedInt32Array(), PackedFloat32Array(), tex.get_rid())


# the rail they hang on, down the hall as they go: a brass tube, round, on rods from the roof
func _draw_rail(d: Control, from: float, to: float) -> void:
	var n: int = maxi(2, int((to - from) * 9.0))
	var up: PackedVector2Array = PackedVector2Array()
	var wide: PackedFloat32Array = PackedFloat32Array()
	for k in n + 1:
		var c: Vector3 = _place(lerpf(from, to, float(k) / float(n)))
		var p: Vector3 = Vector3(c.x, RAIL, c.y)
		up.append(at(p))
		wide.append(unit_at(p))
	for lay: Array in [[0.0, 0.046, Color(0.13, 0.075, 0.03)], [-0.006, 0.036, Color(0.44, 0.27, 0.10)], [-0.013, 0.020, Color(0.80, 0.55, 0.24)], [-0.018, 0.007, Color(1.0, 0.90, 0.62)]]:
		for k in n:
			var far: float = clampf(wide[k] / (230.0 * _s), 0.35, 1.0)
			var tone: Color = Color(0.06, 0.08, 0.15).lerp(lay[2] as Color, far)
			var a: Vector2 = up[k] + Vector2(0.0, float(lay[0]) * wide[k])
			var b: Vector2 = up[k + 1] + Vector2(0.0, float(lay[0]) * wide[k + 1])
			var ha: Vector2 = Vector2(0.0, float(lay[1]) * wide[k] * 0.5)
			var hb: Vector2 = Vector2(0.0, float(lay[1]) * wide[k + 1] * 0.5)
			d.draw_colored_polygon(PackedVector2Array([a - ha, b - hb, b + hb, a + ha]), tone)


func _draw_rods(d: Control) -> void:
	for q: float in [0.55, 2.0, 3.35, 4.6, 5.6]:
		var c: Vector3 = _place(q)
		var foot_: Vector2 = at(Vector3(c.x, RAIL, c.y))
		var top: Vector2 = at(Vector3(c.x, 8.6, c.y))
		var w: float = unit_at(Vector3(c.x, RAIL, c.y))
		d.draw_line(top, foot_, Color(0.09, 0.075, 0.075), maxf(1.6, 0.017 * w), true)
		d.draw_line(top - Vector2(0.004 * w, 0.0), foot_ - Vector2(0.004 * w, 0.0), Color(0.50, 0.38, 0.24, 0.75), maxf(0.8, 0.005 * w), true)
		d.draw_circle(foot_, 0.034 * w, Color(0.30, 0.18, 0.07), true, -1.0, true)
		d.draw_circle(foot_ - Vector2(0.006, 0.008) * w, 0.022 * w, Color(0.86, 0.62, 0.30), true, -1.0, true)


func _draw_cards(d: Control) -> void:
	if _pics.is_empty():
		return
	var w: Vector3 = _time
	var k: int = int(w.x)
	var pace: float = sin(PI * clampf(w.y / GO, 0.0, 1.0))
	var after: float = w.y - GO
	for n in range(SHOWN - 1, -1, -1):
		var q: float = _row(n)
		var c: Vector3 = _place(q)
		var swing: float = 0.035 * pace * (1.0 if n % 5 < 2 else -1.0) + (0.02 * exp(-after * 5.0) * sin(after * 21.0) if after > 0.0 else 0.0)
		var far: float = clampf((8.0 - ahead(Vector3(c.x, HIGH, c.y)) * 0.42) / 8.0, 0.0, 1.0)
		var fade: float = 1.0 - smoothstep(float(SHOWN) - 1.2, float(SHOWN) - 0.1, q)
		var lit: Color = Color(0.16, 0.20, 0.34).lerp(Color(1.0, 0.97, 0.92), 0.25 + 0.75 * far)
		var tex: Texture2D = _pics[_seq(k - n)]
		# the polished floor gives it back
		_panel(d, tex, c, Rect2(-HALF, HALF * 2.0), swing, Color(lit * 0.62, 0.34 * fade), true)
		_panel(d, _frame, c, FRAME, swing, Color(lit * 0.60, 0.34 * fade), true)
		_panel(d, tex, c, Rect2(-HALF, HALF * 2.0), swing, Color(lit, fade))
		_panel(d, _frame, c, FRAME, swing, Color(lit, fade))
		# the two wheels it runs on, over the rail
		for s: float in [-0.33, 0.33]:
			var h: Vector2 = at(_hung(c, s, RAIL - HIGH, 0.0))
			var w2: float = unit_at(Vector3(c.x, RAIL, c.y))
			var rw: float = 0.040 * w2 * 24.0 / 22.0
			d.draw_texture_rect(_wheel, Rect2(h - Vector2(rw, rw), Vector2(rw, rw) * 2.0), false, Color(lit, fade))


# the light behind them, on the hall
func _draw_under(d: Control) -> void:
	# a lamp over the newest: its pool on the floor
	var c: Vector3 = _place(_row(0))
	pool_at(d, Vector3(c.x, 0.0, c.y + 0.1), 0.95, Color(1.0, 0.80, 0.52, 0.30))
	var j: float = _joined()
	if j < 0.01:
		return
	for e: Vector3 in [c, _place(_row(N_BACK))]:
		var m: Vector2 = at(Vector3(e.x, HIGH, e.y))
		var w: float = unit_at(Vector3(e.x, HIGH, e.y))
		for r: float in [1.5, 1.0]:
			d.draw_texture_rect(_soft, Rect2(m - Vector2(r * 0.86, r * 1.12) * w, Vector2(r * 0.86, r * 1.12) * w * 2.0), false, Color(1.0, 0.72, 0.34, 0.60 * j))


func _draw_shine(d: Control) -> void:
	var c: Vector3 = _place(_row(0))
	var j: float = _joined()
	if j < 0.01:
		return
	var from: Vector3 = _hung(c, 0.0, 0.62, 0.0)
	var o: Vector3 = _place(_row(N_BACK))
	var to: Vector3 = _hung(o, 0.0, 0.62, 0.0)
	var gold: Color = Color(1.0, 0.74, 0.34)
	for e: Vector3 in [c, o]:
		var w: float = unit_at(Vector3(e.x, HIGH, e.y))
		var ring: PackedVector2Array = PackedVector2Array()
		for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
			ring.append(at(_hung(e, q.x * 0.41, q.y * 0.585, 0.0)))
		d.draw_polyline(ring, Color(gold, 0.55 * j), 0.05 * w, true)
		d.draw_polyline(ring, Color(1.0, 0.95, 0.80, 0.75 * j), 0.014 * w, true)
	# the light between them, over the frames that hang between: it runs from the new one to the old one, and stays
	var a: Vector2 = at(from)
	var b: Vector2 = at(to)
	var top: Vector2 = (a + b) * 0.5 - Vector2(0.0, 0.44 * a.distance_to(b) + 40.0 * _s)
	var reach: float = smoothstep(0.0, 0.85, j)
	var bent: Callable = func(f: float) -> Vector2:
		return a.lerp(top, f).lerp(top.lerp(b, f), f)
	if reach > 0.03:
		var pts: PackedVector2Array = PackedVector2Array()
		for k in 41:
			pts.append(bent.call(float(k) / 40.0 * reach))
		for lay: Array in [[26.0, 0.10], [14.0, 0.22], [6.0, 0.55]]:
			d.draw_polyline(pts, Color(gold, float(lay[1]) * j), float(lay[0]) * _s, true)
		d.draw_polyline(pts, Color(1.0, 0.95, 0.80, j), 2.8 * _s, true)
	for k in 6:
		var f: float = fposmod(t * 0.55 + float(k) / 6.0, 1.0)
		if f < reach:
			soft_at(d, bent.call(f), 20.0 * _s * sin(f * PI), Color(1.0, 0.92, 0.70, 0.9 * j))
	for e: Vector2 in [a, b]:
		soft_at(d, e, 34.0 * _s, Color(1.0, 0.86, 0.55, 0.75 * j))


func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Dino N-Back", "Does this card match the one N cards back?", Color(0.96, 0.84, 0.52), Color(0.10, 0.08, 0.10),
		Color(1.0, 0.8, 0.4, 0.22))
