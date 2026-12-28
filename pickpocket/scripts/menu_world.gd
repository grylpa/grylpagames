extends "res://scripts/scene_poster.gd"

# THE OPENING POSTER (main.gd menu_backdrop()): A NIGHT'S HAUL AT A GARRET WINDOW (2026-12-28; the same things on a dark table before). A leather purse, coins, pearls, a
# wallet, a ring and the evening paper lie by a candle, the watch swings on its stand -- and outside, on the long roof under the moon, THE THIEF tiptoes
# home with the sack, stops, looks round, and goes on faster, for THE CONSTABLE comes after them with a lantern.
# THE ROOM IS A RAY-MARCHED PICTURE with its lamps apart (devtools/scenes/pickpocket.glsl; scripts/scene_poster.gd): the candle, the moon, the street. The watch is
# a picture of its own (`make_scene.py pickpocket parts`); the flame and the two on the roof are drawn here, the two as cutouts against the night: every foot
# stands still on the ridge while the body passes over it.
# MADE UP, NEVER THE BOARD: the menu also opens mid-game.

const BATCH: Script = preload("res://scripts/soft_batch.gd")
const WATCH: Rect2 = Rect2(696.0, 424.0, 128.67, 188.0)          # (make_scene.py prints it)
const HOOK: Vector3 = Vector3(1.48, 2.20, -1.35)                 # what the watch hangs from
const FACE: Vector3 = Vector3(1.48, 0.92, -1.20)                 # the middle of its face
const WICK: Vector3 = Vector3(-2.33, 2.10, -1.55)
const ROOF: Array = [Vector2(446.0, 366.5), Vector2(545.0, 364.0), Vector2(640.0, 363.0), Vector2(740.0, 364.0), Vector2(836.0, 366.5)]          # the ridge, in the picture's units
const TALL: float = 58.0                 # the thief, standing straight
const ROUND: float = 23.0                # one chase, and the roof empty for a breath
const NIGHT: Color = Color(0.045, 0.050, 0.110)
const EDGE: Color = Color(0.34, 0.40, 0.62)

var _watch: Texture2D = null
var _hang: Control = null
var _roof: Control = null
var _shade: Control = null


func _scene() -> void:
	folder = "pickpocket"
	pic = Vector2(1240.0, 1240.0)
	eye = Vector3(0.0, 4.7, 8.2)
	pitch = 0.45
	focal = 960.0
	near_by = 4.0
	colors = [Color(1.0, 0.66, 0.30), Color(0.50, 0.66, 1.0), Color(1.0, 0.72, 0.36)]
	horizon = 210.0
	foot = 890.0


func _more_setup() -> void:
	_watch = load("res://pickpocket/art/part_watch.webp")
	_roof = veiled(_draw_roof, load("res://pickpocket/scripts/menu_veil.gdshader"))
	_shade = _layer(_draw_shade, false)
	_hang = _layer(_draw_watch, false)


func _live(_delta: float) -> void:
	lamp(0, _burn())
	lamp(1, 1.0 - 0.18 * (0.5 + 0.5 * sin(t * 0.23)))
	_roof.queue_redraw()
	_shade.queue_redraw()
	_hang.queue_redraw()


# --- the candle ----------------------------------------------------------------------------------------------------------------------------

func _burn() -> float:
	return 1.0 + 0.07 * sin(t * 5.3) * sin(t * 1.9) + 0.045 * sin(t * 11.7 + 0.7) + 0.03 * sin(t * 17.3)

func _lean(at_t: float) -> float:
	return 0.55 * sin(at_t * 1.7) * sin(at_t * 0.63) + 0.20 * sin(at_t * 4.9) + 0.10 * sin(at_t * 9.3 + 1.0)

# one skin of the flame: `wide` and `high` in world units, its colors from its foot to its tip
func _tongue(d: Control, wide: float, high: float, foot_: Color, tip: Color) -> void:
	var u: float = unit_at(WICK)
	var c: Vector2 = at(WICK)
	var left: PackedVector2Array = PackedVector2Array()
	var right: PackedVector2Array = PackedVector2Array()
	var cl: PackedColorArray = PackedColorArray()
	var cr: PackedColorArray = PackedColorArray()
	for k in 15:
		var q: float = float(k) / 14.0
		var w: float = wide * pow(sin(PI * pow(q, 0.62)), 0.85) * (1.0 - 0.25 * q)
		# (the tip lags behind the foot)
		var x: float = 0.10 * q * q * _lean(t - 0.10 * q)
		var y: float = (-0.05 + q * high * (1.0 + 0.10 * (_burn() - 1.0) / 0.1 * q))
		left.append(c + Vector2(x - w, -y) * u)
		right.insert(0, c + Vector2(x + w, -y) * u)
		cl.append(foot_.lerp(tip, q))
		cr.insert(0, foot_.lerp(tip, q))
	left.append_array(right)
	cl.append_array(cr)
	# (its two ends are single points: a polygon may not have a point twice)
	left.remove_at(15)
	cl.remove_at(15)
	left.remove_at(left.size() - 1)
	cl.remove_at(cl.size() - 1)
	d.draw_polygon(left, cl)


# --- the watch -----------------------------------------------------------------------------------------------------------------------------

func _swing(at_t: float) -> float:
	return 0.062 * sin(at_t * 2.05) * (0.80 + 0.20 * sin(at_t * 0.31))


func _draw_watch(d: Control) -> void:
	var hook: Vector2 = at(HOOK)
	var turn: Transform2D = Transform2D(-_swing(t), hook) * Transform2D(0.0, -hook)
	d.draw_set_transform_matrix(turn)
	d.draw_texture_rect(_watch, Rect2(_o + WATCH.position * _s, WATCH.size * _s), false)
	# its second hand goes round its own small dial: a quick step and a rest
	var c: Vector2 = at(FACE - Vector3(0.0, 0.24, 0.0))
	var sec: float = floorf(t) + smoothstep(0.0, 0.14, fposmod(t, 1.0))
	var a: float = TAU * sec / 60.0 - PI * 0.5
	var u: float = unit_at(FACE)
	d.draw_line(c - Vector2.from_angle(a) * 0.03 * u, c + Vector2.from_angle(a) * 0.085 * u, Color(0.50, 0.05, 0.04), 1.7 * _s, true)
	d.draw_circle(c, 0.016 * u, Color(0.10, 0.08, 0.10), true, -1.0, true)
	# the candle runs along its glass as it swings
	var g: Vector2 = at(FACE) + Vector2(-0.30 + 2.4 * _swing(t), -0.33) * u
	d.draw_set_transform_matrix(turn * Transform2D(-0.75, Vector2(1.0, 0.30), 0.0, g))
	d.draw_texture_rect(_soft, Rect2(-Vector2(0.26, 0.26) * u, Vector2(0.52, 0.52) * u), false, Color(1.0, 0.93, 0.80, 0.50))
	d.draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw_shade(d: Control) -> void:
	# the watch's shade on the foot of its stand and the table, going to and fro with it
	var c: Vector2 = at(Vector3(1.75 + 1.1 * _swing(t), 0.02, -1.15))
	var r: Vector2 = Vector2(0.95, 0.24) * unit_at(Vector3(1.75, 0.0, -1.15))
	d.draw_texture_rect(_soft, Rect2(c - r, r * 2.0), false, Color(0.02, 0.01, 0.01, 0.62))


# --- the roof ------------------------------------------------------------------------------------------------------------------------------

# the ridge's height at x
func _ridge(x: float) -> float:
	for k in ROOF.size() - 1:
		if x < ROOF[k + 1].x or k == ROOF.size() - 2:
			return lerpf(ROOF[k].y, ROOF[k + 1].y, smoothstep(0.0, 1.0, clampf((x - ROOF[k].x) / (ROOF[k + 1].x - ROOF[k].x), 0.0, 1.0)))
	return ROOF[0].y


# how far along each is at `u` seconds into the chase, in the picture's units: the thief creeps, stands still under the moon, then hurries
static func _thief_x(u: float) -> float:
	# (it stops with both feet on the ridge)
	var w: float = clampf(u - 5.0, 0.0, 0.6)
	var x: float = 424.0 + 42.63 * (minf(u, 5.0) + w - w * w / 1.2)
	if u > 8.4:
		var v: float = u - 8.4
		x += 46.0 * (v - 0.5 * (1.0 - exp(-v / 0.5)))
	return x

static func _law_x(u: float) -> float:
	return 414.0 + 41.0 * maxf(u - 9.6, 0.0)


func _draw_roof(d: Control) -> void:
	# smoke from the two chimneys
	for k in 2:
		var top: Vector2 = Vector2(462.0 if k == 0 else 763.0, 322.0)
		for i in 7:
			var q: float = fposmod(t * 0.085 + float(i) / 7.0 + 0.4 * float(k), 1.0)
			var p: Vector2 = top + Vector2(46.0 * q * q + 5.0 * sin(q * 7.0 + t * 0.4 + float(k)), -74.0 * q)
			var r: float = (5.0 + 19.0 * q) * _s
			d.draw_texture_rect(_soft, Rect2(_o + p * _s - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(0.62, 0.66, 0.84, 0.55 * smoothstep(0.0, 0.12, q) * (1.0 - q)))
	var u: float = fposmod(t + 2.5, ROUND)
	var x: float = _thief_x(u)
	if x < 860.0:
		_someone(d, x, 0, smoothstep(5.0, 5.9, u) * (1.0 - smoothstep(7.9, 8.6, u)), u)
	x = _law_x(u)
	if u > 9.6 and x < 880.0:
		_someone(d, x, 1, 0.0, u)


# a limb of two parts from a to b, bending to the side `toward`: where its joint is
static func _bend(a: Vector2, b: Vector2, l1: float, l2: float, toward: float) -> Vector2:
	var v: Vector2 = b - a
	var far_: float = clampf(v.length(), 0.001, l1 + l2 - 0.001)
	var along_: float = (l1 * l1 - l2 * l2 + far_ * far_) / (2.0 * far_)
	var off: float = sqrt(maxf(l1 * l1 - along_ * along_, 0.0))
	var n: Vector2 = v / maxf(v.length(), 0.001)
	return a + n * along_ + Vector2(-n.y, n.x) * off * toward


# ONE OF THE TWO, walking to the right: who 0 the thief, 1 the constable. `still` 1: standing, looking round. All in parts of their own height, up is -y.
func _someone(d: Control, x: float, who: int, still: float, u: float) -> void:
	var tall: float = TALL if who == 0 else TALL * 1.06
	var step_: float = 0.36 if who == 0 else 0.44            # from one footfall to the next
	var s: float = x / tall / (2.0 * step_)                       # steps by the way made: so a foot that stands, stands
	var body_x: float = x / tall
	var feet: Array = []
	for k in 2:
		var q: float = s + 0.5 * float(k)
		var n: float = floorf(q)
		var f: float = q - n
		# a foot stands for the first 0.62 of its round, then is brought forward
		var swing: float = clampf((f - 0.62) / 0.38, 0.0, 1.0)
		var e: float = smoothstep(0.0, 1.0, swing)
		var fx: float = (n - 0.5 * float(k) + 0.31 + e) * 2.0 * step_
		var up: float = sin(PI * swing) * (0.17 if who == 0 else 0.09)
		feet.append(Vector2(fx - body_x, -up))
	var crouch: float = 0.085 if who == 0 else 0.02
	crouch = lerpf(crouch, 0.05, still)
	var bob: float = 0.012 * cos(s * TAU * 2.0) * (1.0 - still)
	var lean: float = lerpf(0.17 if who == 0 else 0.06, 0.02, still)
	var hip: Vector2 = Vector2(-0.01, -0.47 + crouch + bob)
	var neck: Vector2 = hip + Vector2(sin(lean), -cos(lean)) * 0.33
	var g: float = _ridge(x)
	var o: Transform2D = Transform2D(0.0, Vector2(tall, tall) * _s, 0.0, _o + Vector2(x, g + 0.5) * _s)
	_m = o
	_cutout = BATCH.new()
	# (the constable's lantern: held up ahead, swinging; its light lies behind them)
	var hold: Vector2 = neck + Vector2(0.25, 0.0 + 0.02 * sin(s * TAU * 2.0))
	var hang: Vector2 = hold + Vector2(0.10 * sin(s * TAU * 2.0 - 0.8), 0.13)
	if who == 1:
		d.draw_texture_rect(_soft, _m * Rect2(hang - Vector2(1.0, 1.0), Vector2(2.0, 2.0)), false, Color(1.0, 0.72, 0.30, 0.42))
		d.draw_texture_rect(_soft, _m * Rect2(Vector2(hang.x - 0.9, -0.09), Vector2(1.8, 0.24)), false, Color(1.0, 0.72, 0.32, 0.50))
	# legs, the far one first
	for k: int in [1, 0]:
		var foot_: Vector2 = feet[k] + Vector2(0.0, -0.035)
		var knee: Vector2 = _bend(hip, foot_, 0.235, 0.235, -1.0)
		_limb(d, hip, knee, 0.060, 0.046)
		_limb(d, knee, foot_, 0.046, 0.032)
		_limb(d, foot_ + Vector2(-0.025, 0.012), foot_ + Vector2(0.085, 0.018), 0.026, 0.020)
	# the coat, over the hips
	var side: Vector2 = Vector2(cos(lean), sin(lean))
	var sway: float = 0.018 * sin(s * TAU * 2.0 + 0.8) * (1.0 - still)
	_cut(d, PackedVector2Array([neck - side * 0.085 + Vector2(0, 0.02), neck + side * 0.085 + Vector2(0, 0.03), hip + side * 0.105 + Vector2(0.0, -0.05), hip + Vector2(0.115 - sway, 0.115), hip + Vector2(-0.135 - sway, 0.125), hip - side * 0.105 + Vector2(0.0, -0.05)]))
	_limb(d, neck + Vector2(0, 0.035), neck + Vector2(0, 0.035) + side * 0.001, 0.088, 0.088)
	var look: float = 1.0
	if who == 0:
		# looking back over the shoulder while standing: the peak of the cap goes round
		look = lerpf(1.0, cos(PI * (smoothstep(5.6, 6.2, u) - smoothstep(7.4, 7.9, u))), still)
	var head: Vector2 = neck + Vector2(0.035 + 0.02 * look, -0.085)
	_dot(d, head, 0.074)
	_limb(d, head + Vector2(0.055 * look, 0.012), head + Vector2(0.088 * look, 0.016), 0.018, 0.010)
	if who == 0:
		# a flat cap; the sack over the shoulder, held by its neck
		_limb(d, head + Vector2(-0.055, -0.045), head + Vector2(0.050, -0.050), 0.040, 0.034)
		_limb(d, head + Vector2(0.03 * look, -0.036), head + Vector2(0.125 * look, -0.026), 0.016, 0.010)
		var hand: Vector2 = neck + Vector2(0.10, 0.045 + 0.008 * sin(s * TAU * 2.0))
		var sack: Vector2 = neck + Vector2(-0.225, 0.085 + 0.018 * sin(s * TAU * 2.0 + 0.6) * (1.0 - still))
		_limb(d, neck + Vector2(0.0, 0.05), neck + Vector2(0.10, 0.15), 0.044, 0.036)
		_limb(d, neck + Vector2(0.10, 0.15), hand, 0.034, 0.028)
		_limb(d, hand, sack + Vector2(0.09, -0.12), 0.030, 0.055)
		_limb(d, sack + Vector2(0.06, -0.08), sack + Vector2(0.0, 0.02), 0.075, 0.150)
		_limb(d, sack, sack + Vector2(-0.015, 0.045), 0.150, 0.145)
		# the moon on their edges
		_cutout.send(d)
		d.draw_arc(_m * (sack + Vector2(-0.005, 0.02)), 0.143 * _m.x.x, PI * 1.05, PI * 1.65, 12, Color(EDGE, 0.75), 0.018 * _m.x.x, true)
		d.draw_arc(_m * (head), 0.078 * _m.x.x, PI * 1.15, PI * 1.6, 8, Color(EDGE, 0.6), 0.014 * _m.x.x, true)
		# the free arm out before them, feeling the way; up to the brow as they look round
		var reach: Vector2 = neck + Vector2(0.23, 0.10 + 0.03 * sin(s * TAU)).lerp(Vector2(0.115 * look + 0.02, -0.105), still)
		var elbow: Vector2 = _bend(neck + Vector2(0.02, 0.05), reach, 0.15, 0.15, 1.0)
		_limb(d, neck + Vector2(0.02, 0.05), elbow, 0.042, 0.034)
		_limb(d, elbow, reach, 0.034, 0.024)
	else:
		# a tall helmet with its knob; a lantern held up ahead, swinging
		_cut(d, PackedVector2Array([head + Vector2(-0.092, -0.022), head + Vector2(-0.078, -0.085), head + Vector2(-0.045, -0.140), head + Vector2(0.0, -0.160), head + Vector2(0.045, -0.140), head + Vector2(0.074, -0.085), head + Vector2(0.105, -0.018)]))
		_dot(d, head + Vector2(0.0, -0.166), 0.018)
		_cutout.send(d)
		d.draw_arc(_m * (head + Vector2(0.0, -0.055)), 0.098 * _m.x.x, PI * 1.1, PI * 1.5, 8, Color(EDGE, 0.7), 0.014 * _m.x.x, true)
		var back: Vector2 = neck + Vector2(-0.15 + 0.10 * sin(s * TAU), 0.27)
		var elb: Vector2 = _bend(neck + Vector2(-0.02, 0.05), back, 0.15, 0.15, 1.0)
		_limb(d, neck + Vector2(-0.02, 0.05), elb, 0.044, 0.036)
		_limb(d, elb, back, 0.034, 0.026)
		var el2: Vector2 = _bend(neck + Vector2(0.02, 0.05), hold, 0.15, 0.15, 1.0)
		_limb(d, neck + Vector2(0.02, 0.05), el2, 0.044, 0.036)
		_limb(d, el2, hold, 0.034, 0.026)
		d.draw_line(_m * hold, _m * (hang - Vector2(0.0, 0.05)), NIGHT, 0.014 * _m.x.x, true)
		d.draw_rect(_m * Rect2(hang - Vector2(0.040, 0.052), Vector2(0.080, 0.104)), NIGHT)
		d.draw_rect(_m * Rect2(hang - Vector2(0.025, 0.034), Vector2(0.050, 0.068)), Color(1.0, 0.88, 0.56))
	_cutout.send(d)


var _m: Transform2D = Transform2D.IDENTITY          # from their own measure to the screen (not the canvas's: its soft edges are a pixel wide there)
var _cutout: RefCounted = null                        # their limbs, gathered: a hundred smooth shapes were a hundred draws a frame (scripts/soft_batch.gd)

func _cut(d: Control, pts: PackedVector2Array) -> void:
	var out: PackedVector2Array = _m * pts
	d.draw_colored_polygon(out, NIGHT)
	out.append(out[0])
	d.draw_polyline(out, NIGHT, 1.0, true)

func _dot(_d: Control, p: Vector2, r: float) -> void:
	_cutout.dot(_m * p, r * _m.x.x, NIGHT)

# a limb: thick at a, thinner at b, round at both ends
func _limb(d: Control, a: Vector2, b: Vector2, ra: float, rb: float) -> void:
	if a.distance_to(b) > 0.004:
		_cutout.bar(_m * a, _m * b, ra * _m.x.x, rb * _m.x.x, NIGHT)
	_dot(d, a, ra)
	_dot(d, b, rb)


# --- over it all ---------------------------------------------------------------------------------------------------------------------------

func _draw_over(d: Control) -> void:
	var u: float = unit_at(WICK)
	var f: Vector2 = at(WICK + Vector3(0.0, 0.18, 0.0))
	soft_at(d, f, u * 1.25 * _burn(), Color(1.0, 0.58, 0.20, 0.34))
	_tongue(d, 0.110, 0.52, Color(1.0, 0.50, 0.10, 0.75), Color(1.0, 0.42, 0.06, 0.15))
	_tongue(d, 0.080, 0.42, Color(1.0, 0.80, 0.36, 1.0), Color(1.0, 0.74, 0.26, 0.70))
	_tongue(d, 0.050, 0.27, Color(1.0, 0.95, 0.78, 1.0), Color(1.0, 0.95, 0.74, 0.85))
	soft_at(d, at(WICK + Vector3(0.0, -0.01, 0.0)), u * 0.085, Color(0.25, 0.42, 1.0, 0.75))
	soft_at(d, f, u * 0.30, Color(1.0, 0.86, 0.52, 0.55))
	# gold, silver and the red stone catch the flame now and then
	for k in GLINTS.size():
		var how: float = pow(maxf(sin(t * (0.55 + 0.25 * h01(k + 5)) + float(k) * 2.3), 0.0), 26.0)
		if how > 0.02:
			var p: Vector2 = at(GLINTS[k])
			var r: float = (9.0 + 7.0 * h01(k + 31)) * _s
			soft_at(d, p, r, Color(1.0, 0.92, 0.70, 0.8 * how))
			for i in 2:
				d.draw_set_transform(p, PI * 0.25 + PI * 0.5 * float(i), Vector2(1.0, 0.09))
				d.draw_texture_rect(_soft, Rect2(-Vector2(r, r) * 1.9, Vector2(r, r) * 3.8), false, Color(1.0, 0.96, 0.84, how))
			d.draw_set_transform(Vector2.ZERO)


const GLINTS: Array = [Vector3(-2.40, 0.53, 0.45), Vector3(-1.30, 0.26, 0.10), Vector3(-1.75, 0.24, 0.35), Vector3(-0.95, 0.12, 0.30), Vector3(-2.20, 0.30, 0.95), Vector3(2.52, 0.45, 0.98), Vector3(2.20, 1.42, -1.30), Vector3(-2.95, 0.30, -1.40)]


# (for devtools/probe_motion.gd) what moves, as boxes, and what stands in its way: [what, where, half its size, what it may touch]
func solids() -> Array:
	var a: float = _swing(t)
	return [["post", Transform3D(Basis.IDENTITY, Vector3(2.20, 1.2, -1.35)), Vector3(0.05, 1.2, 0.05), "stand"], ["purse", Transform3D(Basis.IDENTITY, Vector3(-0.35, 0.7, -1.35)), Vector3(0.95, 0.7, 0.9), "purse"],
		["watch", Transform3D(Basis(Vector3.BACK, -a), HOOK + Vector3(-sin(a), -cos(a), 0.0) * 1.28), Vector3(0.45, 0.45, 0.11), ""]]


func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Pickpocket", "Follow the ball and catch the pickpocket", Color(1.0, 0.86, 0.55), Color(0.10, 0.06, 0.12), Color(1.0, 0.70, 0.35, 0.22))
