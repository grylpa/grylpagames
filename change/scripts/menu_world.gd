extends "res://scripts/scene_poster.gd"

# THE OPENING POSTER (main.gd menu_backdrop()): THE CORNER SHOP, PAYING EXACTLY (2026-12-28; a shower of coins before a shop drawn in the engine until then). A price comes up in the window of an
# old brass register; coins roll in over the counter from both sides, lean, run round and spin down flat on the leather mat until they make just that much; the till rings, gold light in it, and
# they flip over into its drawer as the next price comes up.
# THE SHOP IS A RAY-MARCHED PICTURE with its lamps apart (devtools/scenes/change.glsl; scripts/scene_poster.gd). THE COINS ARE REAL DISCS seen by its camera (menu_coin.gdshader) with the game's own
# struck faces, and they roll by real sums: a coin leaning over turns that way, faster the slower it goes, and its rim lays down on the counter exactly the way it goes along.
# MADE UP, NEVER THE BOARD: the menu also opens mid-game.

const COIN: Shader = preload("res://change/scripts/menu_coin.gdshader")
const FACES: Texture2D = preload("res://change/art/coins.png")
const VALUES: Array = [1, 5, 10, 25, 50, 100]                    # cents, in the sheet's order
const RADII: Array = [0.285, 0.320, 0.270, 0.340, 0.385, 0.360]
const THICK: float = 0.040               # half a coin's thickness
const PRICES: Array = [[100, 50, 100, 25, 10], [25, 50, 5, 100], [100, 25, 50, 10, 1], [50, 100, 25, 100, 5]]
const MAT: Vector3 = Vector3(0.0, 0.055, 2.28)
const REGISTER: float = -1.15            # its middle (the scene's RZ), and how far its till is out
const OPEN: float = 1.25
const WINDOW: Vector3 = Vector3(0.0, 3.30, REGISTER - 0.30)
const BAYS: Array = [-1.76, -0.88, 0.0, 0.88, 1.76]
const FIRST: float = 0.30                # after a price comes up, the first coin; then one every so often
const EVERY: float = 0.78
const ROLL: float = 2.45                 # from its coming into sight until it lies still
const STEPS: int = 294                   # (120 a second)
const SPEED: float = 4.4
const RING: float = 0.10                 # after the last lies still
const LEAVE: float = 0.62                # after the ring
const HOP: float = 0.17
const FLY: float = 0.80
const NEXT: float = 0.35                 # the next price comes up this long before the last coin is in

var _coins: Array[Control] = []
var _mats: Array[ShaderMaterial] = []
var _pose: Array = []                    # each coin's [middle, face, up, radius, frame, how high over the counter] now, or []
var _runs: Dictionary = {}
var _round: int = 0
var _began: float = 0.0
var _rung: float = 0.0
var _glass: Control = null
var _tab: Control = null
var _shade: Control = null


func _scene() -> void:
	folder = "change"
	pic = Vector2(1240.0, 1240.0)
	eye = Vector3(0.0, 5.0, 9.4)
	pitch = 0.382
	focal = 1030.0
	near_by = 5.0
	colors = [Color(1.0, 0.76, 0.44), Color(1.0, 0.80, 0.50), Color(1.0, 0.74, 0.30)]
	horizon = 175.0
	foot = 915.0


func _more_setup() -> void:
	# the window: what is outside it is not drawn
	_glass = Control.new()
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glass.clip_contents = true
	add_child(_glass)
	_tab = Control.new()
	_tab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tab.draw.connect(_draw_prices)
	_glass.add_child(_tab)
	_keys = cached_layer(_draw_keys)
	_shade = _layer(_draw_shade, false)
	for k in 5:
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = COIN
		m.set_shader_parameter("near_pic", _near)
		m.set_shader_parameter("pic", pic)
		m.set_shader_parameter("eye", eye)
		m.set_shader_parameter("cam", Vector3(sin(pitch), cos(pitch), focal))
		m.set_shader_parameter("near_by", near_by)
		m.set_shader_parameter("thick", THICK)
		var c: Control = _layer(_draw_coin.bind(k), false)
		c.material = m
		c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_coins.append(c)
		_mats.append(m)
		_pose.append([])


var _keys: Control = null

func _laid_out() -> void:
	var a: Vector2 = at(WINDOW + Vector3(-1.40, 0.42, 0.0))
	var b: Vector2 = at(WINDOW + Vector3(1.40, -0.42, 0.0))
	_glass.position = a
	_glass.size = b - a
	_tab.size = b - a
	_keys.queue_redraw()


# --- a coin's way ----------------------------------------------------------------------------------------------------------------------

static func _way_of(r: float) -> Array:
	var mids: PackedVector3Array = PackedVector3Array()
	var turns: PackedVector3Array = PackedVector3Array()        # its heading, how far it leans, how far it has rolled
	var dt: float = ROLL / float(STEPS) / 2.0
	var t1: float = ROLL * 0.51
	var c: Vector2 = Vector2.ZERO
	var way_: float = 0.0
	var rolled: float = 0.0
	var om: float = 0.0
	var om1: float = 0.0
	for i in STEPS * 2 + 1:
		var u: float = float(i) * dt
		var lean: float
		var v: float = SPEED * (1.0 - 0.62 * smoothstep(0.0, t1, u))
		if u < t1:
			lean = 0.05 + 0.42 * pow(u / t1, 2.2)
			om = 7.0 * tan(lean) / maxf(v, 0.5)
			om1 = om
		else:
			var q: float = (u - t1) / (ROLL - t1)
			lean = 0.47 + (PI * 0.5 - 0.47) * (1.0 - pow(maxf(1.0 - q, 0.0), 1.55))
			om = om1 + (26.0 - om1) * pow(q, 1.6)
		v = lerpf(v, om * r * sin(lean), smoothstep(t1 * 0.75, t1 + 0.35, u))
		var head: Vector2 = Vector2(cos(way_), sin(way_))
		var in_: Vector2 = Vector2(head.y, -head.x)
		if i % 2 == 0:
			var m: Vector2 = c + in_ * r * sin(lean)
			mids.append(Vector3(m.x, r * cos(lean) + THICK * sin(lean), m.y))
			turns.append(Vector3(way_, lean, rolled))
		c += head * v * dt
		way_ -= om * dt
		rolled += v * dt / r
	# where it ends is where it is wanted, its number upright to us
	var last: Vector3 = mids[-1]
	for i in mids.size():
		mids[i] -= Vector3(last.x, 0.0, last.z)
	return [mids, turns]


# [middle, face, up], u seconds after it set out; `from` 1: from the left, -1 from the right
func _rolling(u: float, r: float, rest: Vector3, from: float, askew: float) -> Array:
	var key: int = roundi(r * 1000.0)
	if not _runs.has(key):
		_runs[key] = _way_of(r)
	var mids: PackedVector3Array = _runs[key][0]
	var turns: PackedVector3Array = _runs[key][1]
	var f: float = clampf(u / ROLL, 0.0, 1.0) * float(STEPS)
	var i: int = mini(int(f), STEPS - 1)
	var m: Vector3 = mids[i].lerp(mids[i + 1], f - float(i))
	var q: Vector3 = turns[i].lerp(turns[i + 1], f - float(i))
	if u < 0.0:
		m.x += SPEED * u
		q.z += SPEED * u / r
	var end: Vector3 = turns[STEPS]
	var last: Array = _axes(end, 0.0)
	var want: Vector3 = Vector3(sin(askew) * from, 0.0, -cos(askew))
	var axes: Array = _axes(q, atan2(want.dot(last[3]), want.dot(last[2])) - end.z)
	if from < 0.0:
		return [rest + Vector3(-m.x, m.y, m.z), Vector3(-axes[0].x, axes[0].y, axes[0].z), Vector3(-axes[1].x, axes[1].y, axes[1].z)]
	return [rest + m, axes[0], axes[1]]


# a coin heading q.x, leaning q.y, rolled q.z: [the way it faces, its top, its lean's own up, its heading]
static func _axes(q: Vector3, more: float) -> Array:
	var head: Vector3 = Vector3(cos(q.x), 0.0, sin(q.x))
	var in_: Vector3 = Vector3(sin(q.x), 0.0, -cos(q.x))
	var w: Vector3 = Vector3.UP * cos(q.y) + in_ * sin(q.y)
	var a: float = q.z + more
	return [w.cross(head) * -1.0, w * cos(a) + head * sin(a), w, head]


# --- one price after another -------------------------------------------------------------------------------------------------------------

func _set_of(n: int) -> Array:
	return PRICES[posmod(n, PRICES.size())]

func _still_at(n: int) -> float:
	return FIRST + EVERY * float(_set_of(n).size() - 1) + ROLL

func _leaves(n: int, k: int) -> float:
	return _still_at(n) + RING + LEAVE + HOP * float(k)

func _over_at(n: int) -> float:
	return _leaves(n, _set_of(n).size() - 1) + FLY

# where coin k of round n comes to lie: the first in the middle, the next beside it, left and right by turns
func _rest(n: int, k: int) -> Array:
	var of: Array = _set_of(n)
	var lo: float = 0.0
	var hi: float = 0.0
	var xs: PackedFloat32Array = PackedFloat32Array()
	for j in of.size():
		var r: float = RADII[VALUES.find(of[j])]
		if j == 0:
			xs.append(0.0)
			lo = -r
			hi = r
		elif j % 2 == 1:
			xs.append(lo - 0.10 - r)
			lo = xs[j] - r
		else:
			xs.append(hi + 0.10 + r)
			hi = xs[j] + r
	return [Vector3(xs[k] - (lo + hi) * 0.5, MAT.y, MAT.z + 0.10 + 0.14 * sin(float(k * 3 + n) * 1.9)), 1.0 if k % 2 == 1 or k == 0 else -1.0]


# coin k of round n, `u` seconds after its price came up
func _coin(n: int, k: int, u: float) -> Array:
	var cents: int = _set_of(n)[k]
	var frame: int = VALUES.find(cents)
	var r: float = RADII[frame]
	var home: Array = _rest(n, k)
	var askew: float = 0.32 * sin(float(k * 7 + n * 3))
	var off: float = _leaves(n, k)
	if u < off:
		var p: Array = _rolling(u - FIRST - EVERY * float(k), r, home[0], home[1], askew)
		return [p[0], p[1], p[2], r, frame, 0.0]
	# flipped up and over into its bay
	var q: float = (u - off) / FLY
	if q >= 1.0:
		return []
	var lying: Array = _rolling(ROLL, r, home[0], home[1], askew)
	# (a bay each, in the order they lie: no two ever cross on the way)
	var before: int = 0
	var many: int = _set_of(n).size()
	for j in many:
		if (_rest(n, j)[0] as Vector3).x < (home[0] as Vector3).x:
			before += 1
	var to: Vector3 = Vector3(float(BAYS[before if many == 5 or before < 2 else before + 1]), 0.34, REGISTER + OPEN + 0.02)
	var from_: Vector3 = lying[0]
	var at_: Vector3 = from_.lerp(to, q) + Vector3(0.0, 4.0 * 1.35 * q * (1.0 - q), 0.0)
	var turn: Basis = Basis(Vector3(1.0, 0.0, 0.12 * sin(float(k) * 2.0)).normalized(), -TAU * 2.0 * q - 0.25 * q)
	return [at_, turn * (lying[1] as Vector3), turn * (lying[2] as Vector3), r, frame, at_.y - MAT.y]


func _live(_delta: float) -> void:
	while t - _began > _over_at(_round) - NEXT:
		_began += _over_at(_round) - NEXT
		_round += 1
	var u: float = t - _began
	for k in 5:
		# its own round's coin, or the last round's still in the air
		var p: Array = []
		if _round > 0:
			var was: float = u + _over_at(_round - 1) - NEXT
			if k < _set_of(_round - 1).size() and was < _over_at(_round - 1):
				p = _coin(_round - 1, k, was)
		if p.is_empty() and k < _set_of(_round).size() and u > FIRST + EVERY * float(k) - 0.6:
			p = _coin(_round, k, u)
		_pose[k] = p
		_coins[k].visible = not p.is_empty()
		if not p.is_empty():
			var m: ShaderMaterial = _mats[k]
			m.set_shader_parameter("view", Vector4(_o.x, _o.y, _s, 0.0))
			m.set_shader_parameter("mid", p[0])
			m.set_shader_parameter("face", p[1])
			m.set_shader_parameter("up", p[2])
			m.set_shader_parameter("big", p[3])
			m.set_shader_parameter("which", float(p[4]))
			m.set_shader_parameter("lod", maxf(0.0, log(105.0 / maxf(float(p[3]) * unit_at(p[0]) * _sharp(), 1.0)) / log(2.0) - 0.3))
			m.set_shader_parameter("rung", _rung)
			_coins[k].queue_redraw()
	var since: float = u - _still_at(_round) - RING
	_rung = smoothstep(0.0, 0.05, since) * exp(-maxf(since, 0.0) * 2.0)
	lamp(0, 1.0 + 0.015 * sin(t * 1.7))
	lamp(1, 1.0 + 1.6 * _rung)
	lamp(2, 0.30 + 0.03 * sin(t * 2.3) + 3.2 * _rung)
	_tab.queue_redraw()
	_shade.queue_redraw()


# how many of the screen's pixels a unit of the canvas is
func _sharp() -> float:
	return maxf(get_viewport_transform().get_scale().x, 0.5)


func _draw_coin(d: Control, k: int) -> void:
	var p: Array = _pose[k]
	if p.is_empty():
		return
	var r: float = (float(p[3]) + THICK) * unit_at(p[0]) * 1.10 + 2.0
	d.draw_texture_rect(FACES, Rect2(at(p[0]) - Vector2(r, r), Vector2(r, r) * 2.0), false)


# --- the shade a coin throws: its own outline laid on the counter, away from the lamp ------------------------------------------------------

func _draw_shade(d: Control) -> void:
	for p: Array in _pose:
		if p.is_empty():
			continue
		var m: Vector3 = p[0]
		var n: Vector3 = p[1]
		var r: float = p[3]
		var high: float = p[5]
		if m.z < 1.15:
			continue          # (over the till: no counter under it)
		var g: Vector3 = Vector3(m.x - 0.10 * m.y, 0.05, m.z - 0.16 * m.y + 0.03)
		var flat: Vector2 = Vector2(n.x, n.z)
		var side: Vector3 = Vector3(flat.x, 0.0, flat.y).normalized() if flat.length() > 0.02 else Vector3.RIGHT
		var along_: Vector3 = Vector3(-side.z, 0.0, side.x)
		var thin: float = r * absf(n.y) + THICK * 1.6
		var soft: float = 1.0 + 0.7 * high
		var c: Vector2 = at(g)
		var ax: Vector2 = at(g + along_ * r * 1.42 * soft) - c
		var ay: Vector2 = at(g + side * thin * 1.42 * soft) - c
		d.draw_set_transform_matrix(Transform2D(ax, ay, c))
		var dark: float = 0.80 / (soft * soft) * smoothstep(1.15, 1.6, m.z)
		d.draw_texture_rect(_soft, Rect2(-1.0, -1.0, 2.0, 2.0), false, Color(0.02, 0.0, 0.0, dark))
		d.draw_texture_rect(_soft, Rect2(-0.8, -0.8, 1.6, 1.6), false, Color(0.02, 0.0, 0.0, dark))
	d.draw_set_transform_matrix(Transform2D.IDENTITY)


# --- the price in its window, on an enameled plate that comes up as the last one goes ----------------------------------------------------------

func _draw_prices() -> void:
	var u: float = t - _began
	if _round > 0 and u < 0.3:
		_plate(_round - 1, -smoothstep(0.0, 0.28, u) * 1.15)
	_plate(_round, 1.15 * (1.0 - smoothstep(0.02, 0.32, u)) - 0.06 * sin(clampf((u - 0.30) / 0.22, 0.0, 1.0) * PI))


func _plate(n: int, low: float) -> void:
	var sum: int = 0
	for c: int in _set_of(n):
		sum += c
	var one: float = unit_at(WINDOW)
	var w: Vector2 = _tab.size
	var r: Rect2 = Rect2(w.x * 0.5 - 0.98 * one, w.y * 0.5 - 0.335 * one + low * w.y, 1.96 * one, 0.67 * one)
	var glow: float = 0.86 + 0.14 * _rung
	_tab.draw_rect(r.grow(0.030 * one), Color(0.02, 0.012, 0.008))
	_tab.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([Color(1.0, 0.95, 0.82) * glow, Color(1.0, 0.95, 0.82) * glow, Color(0.70, 0.60, 0.46) * glow, Color(0.70, 0.60, 0.46) * glow]))
	_tab.draw_rect(r.grow(-0.035 * one), Color(0.45, 0.10, 0.06, 0.75), false, 0.016 * one, true)
	var f: Font = MainGlobals.get_text_font()
	var words: String = "$%d.%02d" % [sum / 100, sum % 100]
	var fs: int = 64
	var k: float = 0.56 * one / 64.0
	var tw: float = f.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_tab.draw_set_transform(Vector2(w.x * 0.5, r.position.y + 0.335 * one), 0.0, Vector2(k, k))
	_tab.draw_string(f, Vector2(-tw * 0.5, 23.0), words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.11, 0.03, 0.02))
	_tab.draw_set_transform(Vector2.ZERO)
	# the glass over it, and the shade of its frame
	_tab.draw_rect(Rect2(0.0, 0.0, w.x, 0.10 * one), Color(0.0, 0.0, 0.0, 0.42))
	_tab.draw_colored_polygon(PackedVector2Array([Vector2(w.x * 0.10, 0.0), Vector2(w.x * 0.20, 0.0), Vector2(w.x * 0.12, w.y), Vector2(w.x * 0.02, w.y)]), Color(1.0, 0.92, 0.75, 0.10))


# what is on the register's keys, each lying on its slope
func _draw_keys(d: Control) -> void:
	var f: Font = MainGlobals.get_text_font()
	for row in 4:
		var a: float = 0.30 + 0.27 * float(row)
		var n: Vector2 = Vector2(sin(a) / 2.05, cos(a) / 1.50).normalized()
		for i in 9:
			var words: String = ["%d¢" % (i + 1), "%d¢" % ((i + 1) * 10), "$%d" % (i + 1), "$%d" % ((i + 1) * 10)][row]
			var c: Vector3 = Vector3(float(i - 4) * 0.415, 0.88 + 2.05 * sin(a) + n.x * 0.25, REGISTER - 0.35 + 1.50 * cos(a) + n.y * 0.25)
			var ax: Vector2 = (at(c + Vector3(0.1, 0.0, 0.0)) - at(c)) * 10.0
			var ay: Vector2 = (at(c + Vector3(0.0, -n.y, n.x) * 0.1) - at(c)) * 10.0
			var k: float = (0.150 if words.length() < 3 else 0.115) / 46.0
			d.draw_set_transform_matrix(Transform2D(ax * k, ay * k * 1.2, at(c)))
			var tw: float = f.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
			d.draw_string(f, Vector2(-tw * 0.5, 23.0), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 64, Color(0.13, 0.05, 0.03, 0.92))
	d.draw_set_transform_matrix(Transform2D.IDENTITY)


# --- the ring --------------------------------------------------------------------------------------------------------------------------

func _draw_over(d: Control) -> void:
	var since: float = t - _began - _still_at(_round) - RING
	if since <= 0.0 or since > 1.0:
		return
	var top: Vector3 = Vector3(0.0, 4.92, REGISTER - 0.62)
	soft_at(d, at(top), unit_at(top) * (0.4 + 0.9 * since), Color(1.0, 0.88, 0.55, 0.8 * exp(-since * 5.0)))
	for i in 14:
		var a: float = lerpf(0.10, PI - 0.10, (float(i) + 0.5) / 14.0)
		var way_: Vector3 = Vector3(cos(a) * 1.62, sin(a) * 0.74, 0.0)
		var p: Vector3 = Vector3(0.0, 4.12, REGISTER - 0.5) + way_ * (1.0 + (0.35 + 0.35 * h01(i)) * (1.0 - pow(1.0 - since, 2.5)))
		_star(d, at(p), unit_at(p) * (0.06 + 0.06 * h01(i + 30)), t * 1.5 + float(i), Color(1.0, 0.86, 0.45, smoothstep(0.0, 0.08, since) * (1.0 - smoothstep(0.35, 0.95, since))))


func _star(d: Control, p: Vector2, r: float, turn: float, col: Color) -> void:
	soft_at(d, p, r * 2.6, Color(col, col.a * 0.45))
	var pts: PackedVector2Array = PackedVector2Array()
	for i in 8:
		pts.append(p + Vector2.from_angle(turn + PI * 0.25 * float(i)) * (r if i % 2 == 0 else r * 0.36))
	d.draw_colored_polygon(pts, col)


# (for devtools/probe_motion.gd) what moves, as boxes: [what, where, half its size, what it may touch]
func solids() -> Array:
	var out: Array = []
	for k in 5:
		var p: Array = _pose[k]
		if not p.is_empty():
			var y: Vector3 = p[1]
			var z: Vector3 = p[2]
			out.append(["coin %d" % k, Transform3D(Basis(y.cross(z), y, z), p[0]), Vector3(float(p[3]) * 0.72, THICK, float(p[3]) * 0.72), "coin %d" % k])
	return out


func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Change", "Pay the exact amount", Color(1.0, 0.86, 0.56), Color(0.13, 0.05, 0.02), Color(1.0, 0.70, 0.35, 0.25))
