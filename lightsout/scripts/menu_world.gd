extends "res://scripts/scene_poster.gd"

# LIGHTS OUT'S OPENING POSTER (main.gd menu_backdrop()): THE GAME'S OWN STORY IN ITS OWN MINE (2026-12-28; an empty tunnel whose lanterns went out one by one before). A round blue fellow hops in along
# the rails, stops and looks at the bombs that lie about. THE LANTERNS GO OUT, from the far end of the gallery to the near ones -- and on it goes through the dark, by heart: its eyes, the
# fuses and the blue crystals are all there is to see, and every place it has touched glows for a moment. Among the crystals it is home, the lanterns come on again, and the next one is already on its way.
# THE MINE IS A RAY-MARCHED PICTURE with its lamps apart (devtools/scenes/lightsout.glsl; scripts/scene_poster.gd), so a lantern that goes out takes its own light and shadows with it.
# The fellow is real 3-D (devtools/make_bodies.py `make_hopper`, hopper_rig.gd). One clock (`t`). MADE UP, NEVER THE BOARD.

const RIG: Script = preload("res://lightsout/scripts/hopper_rig.gd")
const FORM: Vector4 = Vector4(0.36, 0.38, 0.0, 0.84)
const BIG: float = 1.34
const BOMBS: Array = [Vector3(-2.95, 0.0, 1.55), Vector3(0.10, 0.0, -0.35), Vector3(2.35, 0.0, 1.25), Vector3(-0.15, 0.0, -3.15), Vector3(3.05, 0.0, -1.55)]
const FUSE: Vector3 = Vector3(0.34, 1.10, 0.17)          # the end of a bomb's fuse, from the bomb
const HOME: Vector3 = Vector3(2.85, 0.0, -4.75)
const WAY: Array = [Vector2(-1.6, -16.0), Vector2(-1.6, -9.0), Vector2(-1.6, -5.0), Vector2(-1.45, -2.9), Vector2(-1.55, -0.7), Vector2(-1.05, 1.15), Vector2(0.35, 1.45), Vector2(1.35, 0.35), Vector2(1.45, -1.3), Vector2(1.95, -2.9), Vector2(2.85, -4.75)]
const HOP: float = 0.46                  # seconds a hop, and
const AIR: float = 0.31                  # so much of it in the air
const ONE: float = 0.86                  # how far one takes it, about
const LOOKS: float = 1.75                # how long it looks about before the lights go out
const PEEKS: float = 0.75                # and at the bomb it passes in the dark
const NEXT: float = 5.2                  # the next one sets off so long before this one is home

var _way: Array = []
var _hops: int = 0                       # how many it takes from end to end
var _first: int = 0                      # after so many it stops and looks
var _second: int = 0                     # and after so many, in the dark
var _long: float = 0.0                   # seconds from setting off to being home
var _every: float = 0.0
var _two: Array = []
var _dark: float = 0.0                   # how dark it is now


func _scene() -> void:
	folder = "lightsout"
	pic = Vector2(1240.0, 1240.0)
	eye = Vector3(0.0, 4.5, 8.3)
	pitch = 0.385
	focal = 860.0
	near_by = 3.0
	colors = [Color(1.0, 0.66, 0.30), Color(1.0, 0.66, 0.30), Color(1.0, 0.64, 0.28), Color(1.0, 0.62, 0.26), Color(0.22, 0.58, 1.0), Color(1.0, 0.62, 0.22)]
	haze = Color(0.03, 0.035, 0.05)
	haze_from = 15.0
	haze_far = 24.0
	sun = Vector3(0.35, 0.80, 0.48)
	sun_light = Vector3(0.020, 0.034, 0.070)
	sky_light = Vector3(0.030, 0.045, 0.095)
	fill = Vector3(0.10, 0.13, 0.19)
	plan = Rect2(-6.0, -20.0, 12.0, 26.0)
	horizon = 245.0
	foot = 860.0


func _more_setup() -> void:
	_way = eased(rounded(WAY, 3), 160)
	_hops = roundi(float(_way[1][-1]) / ONE)
	_first = _hop_at(Vector2(-1.45, -2.9))
	_second = _hop_at(Vector2(-0.35, 1.40))
	_long = float(_hops) * HOP + LOOKS + PEEKS
	_every = _long - NEXT
	t = NEXT + 1.2                          # (it opens on one coming out of the gallery)
	for k in 2:
		var rig: RefCounted = RIG.new()
		rig.setup("hopper")
		_two.append(new_body("hopper", Color.WHITE, {"mesh": "res://lightsout/art/hopper.res", "form": FORM, "rig": rig}))


func _hop_at(p: Vector2) -> int:
	return roundi(length_to(_way, p) / float(_way[1][-1]) * float(_hops))


# --- one on its way, `u` seconds after setting off --------------------------------------------------------------------------------------

# which hop it is in, how far through that hop, and how long it has been standing (below 0: on its way)
func _hop(u: float) -> Vector3:
	var a: float = float(_first) * HOP
	var b: float = float(_second) * HOP + LOOKS
	var v: float = u
	var stands: float = -1.0
	if u >= a and u < a + LOOKS:
		stands = u - a
		v = a
	elif u >= a + LOOKS:
		v = u - LOOKS
		if u >= b and u < b + PEEKS:
			stands = u - b
			v = b - LOOKS
		elif u >= b + PEEKS:
			v = u - LOOKS - PEEKS
	var n: float = clampf(floorf(v / HOP + 0.0001), 0.0, float(_hops))
	return Vector3(n, clampf(v / HOP - n, 0.0, 1.0), stands)

# where hop n comes down
func _down(n: float) -> Vector3:
	var a: Array = along(_way, float(_way[1][-1]) * n / float(_hops))
	var p: Vector3 = a[0]
	# (on the rails while it follows them, then on the floor)
	return Vector3(p.x, lerpf(0.235, 0.045, smoothstep(-3.9, -3.3, p.z)), p.z)

func _faces(n: float) -> float:
	return along(_way, float(_way[1][-1]) * clampf(n, 0.0, float(_hops)) / float(_hops))[1]

func _at_hop(u: float) -> Vector3:
	var h: Vector3 = _hop(u)
	var f: float = clampf((h.y * HOP - (HOP - AIR)) / AIR, 0.0, 1.0)         # (first it gathers itself on the ground, then it flies)
	var p: Vector3 = _down(h.x).lerp(_down(minf(h.x + 1.0, float(_hops))), f)
	return p + Vector3(0.0, (0.46 if h.x < float(_hops) - 1.0 else 0.80) * 4.0 * f * (1.0 - f), 0.0)


# how far the lanterns are lit, `u` seconds after the newest but one set off; `k`: 0 the farthest .. 3 the nearest
func _lit(k: int) -> float:
	var u: float = fposmod(t, _every)
	var best: float = 0.0
	# out: just before it goes on; on again: as it comes home
	for turn in 3:
		var set_off: float = -float(turn) * _every
		var out_at: float = set_off + float(_first) * HOP + LOOKS - 0.75 + 0.20 * float(k)
		var on_at: float = set_off + _long - 0.10 + 0.17 * float(3 - k)
		var before: float = on_at - _every
		if u >= before and u < on_at:
			var up: float = u - before
			var catches: float = smoothstep(0.0, 0.10, up) * (0.45 + 0.25 * sin(up * 46.0)) if up < 0.34 else lerpf(0.75, 1.0, smoothstep(0.34, 0.9, up))
			var left: float = out_at - u
			var fails: float = 1.0 if left > 0.30 else (0.55 + 0.35 * sin(left * 52.0)) * smoothstep(0.0, 0.10, left)
			best = maxf(best, catches * fails)
	return best


func _live(_delta: float) -> void:
	var all: float = 0.0
	for k in 4:
		var how: float = _lit(k)
		all += how * 0.25
		var waver: float = 1.0 + 0.035 * sin(t * (2.3 + 0.4 * float(k))) * sin(t * 5.1 + float(k) * 2.0) + 0.02 * sin(t * 13.0 + float(k))
		lamp([3, 2, 0, 1][k], 0.004 + 1.25 * how * waver)
	_dark = 1.0 - all
	var glad: float = 0.0
	for k in 2:
		var u: float = _since(k)
		glad = maxf(glad, smoothstep(_long - 0.25, _long, u) * exp(-maxf(u - _long, 0.0) * 1.6))
		_pose(k, u)
	lamp(4, 0.85 + 0.55 * _dark + 0.10 * sin(t * 1.1) + 1.5 * glad)
	lamp(5, (0.8 + 0.9 * _dark) * (1.0 + 0.18 * sin(t * 17.0) + 0.12 * sin(t * 29.0 + 1.0)))


# how long ago the one that body k is now set off
func _since(k: int) -> float:
	var n: int = floori(t / _every)
	if posmod(n, 2) != k:
		n -= 1
	return t - float(n) * _every


func _pose(k: int, u: float) -> void:
	var b: RefCounted = _two[k]
	var there: float = smoothstep(0.0, 0.3, u) * (1.0 - smoothstep(_long - 0.16, _long + 0.10, u))
	if there <= 0.004:
		b.place(Vector3.ZERO, 0.0, BIG, 0.0)
		return
	var h: Vector3 = _hop(u)
	var p: Vector3 = _at_hop(u)
	var g: float = h.y * HOP
	var yaw: float = lerp_angle(_faces(h.x), _faces(h.x + 1.0), smoothstep(0.0, 1.0, h.y))
	var how: Dictionary = {"lids": 0.85 + 0.30 * _dark, "smile": 0.25}
	# pressed down as it lands and as it gathers itself, drawn out as it flies
	var squash: float = 0.0
	if h.z < 0.0:
		var rest: float = HOP - AIR
		squash = 0.20 * sin(PI * clampf(g / rest, 0.0, 1.0)) if g < rest else -0.13 * sin(PI * clampf((g - rest) / AIR, 0.0, 1.0))
		how["nod"] = 0.10 * sin(TAU * clampf((g - rest) / AIR, 0.0, 1.0)) * -1.0
	elif h.z < LOOKS and u < float(_first) * HOP + LOOKS + 0.01:
		# it looks at the bombs, left and right, then up at the lanterns as they go
		squash = 0.10 * exp(-h.z * 7.0) * cos(h.z * 20.0) + 0.012 * sin(h.z * 5.0)
		var q: float = h.z / LOOKS
		var side: float = 0.62 * (smoothstep(0.05, 0.20, q) - 2.0 * smoothstep(0.32, 0.50, q) + smoothstep(0.62, 0.76, q))
		how["look"] = side * 0.55
		how["gaze"] = Vector2(side * 0.75, 0.30 * smoothstep(0.62, 0.74, q) - 0.12 * smoothstep(0.05, 0.2, q) * (1.0 - smoothstep(0.62, 0.74, q)))
		how["lids"] = float(how["lids"]) + 0.35 * smoothstep(0.62, 0.74, q)
		yaw += 0.0
	else:
		# in the dark: that fuse is close by
		squash = 0.10 * exp(-h.z * 7.0) * cos(h.z * 20.0)
		var q: float = sin(PI * clampf(h.z / PEEKS, 0.0, 1.0))
		how["gaze"] = Vector2(0.60 * q, -0.10 * q)
		how["look"] = 0.35 * q
		how["tilt"] = -0.10 * q
	# it blinks
	var w: float = fposmod(u * 0.83 + float(k) * 0.4, 2.3)
	if w < 0.16:
		how["lids"] = lerpf(float(how["lids"]), -1.0, sin(PI * w / 0.16))
	if u > _long - 1.6:
		how["smile"] = 1.0
	how["squash"] = squash
	b.walk(func(_gone: float) -> Array: return [p, yaw], 0.0, BIG, there, how)
	b.mat.set_shader_parameter("shine", 0.05 + 0.50 * _dark)
	b.shade.transform.origin.y = _down(h.x).y + 0.012 if p.z > -3.6 else 0.10


# the ground remembers where it touched, for a moment; and it is lit where its eyes look
func _draw_under(d: Control) -> void:
	for k in 2:
		var u: float = _since(k)
		if u > _long + 2.5:
			continue
		for n in range(_first, _hops):
			var since: float = u - _lands(n)
			if since < 0.0 or since > 2.6:
				continue
			var p: Vector3 = _down(float(n)) + Vector3(0.0, 0.02, 0.0)
			var how: float = smoothstep(0.0, 0.06, since) * pow(1.0 - since / 2.6, 1.6) * _dark
			pool_at(d, p, 0.62 + 0.30 * since, Color(0.16, 0.45, 1.0, 0.75 * how))
			pool_at(d, p, 0.30, Color(0.45, 0.75, 1.0, 0.55 * how))
	for i in BOMBS.size():
		pool_at(d, BOMBS[i] + FUSE * Vector3(1.0, 0.0, 1.0) + Vector3(0.0, 0.03, 0.25), 0.75, Color(1.0, 0.50, 0.16, 0.10 + 0.05 * sin(t * 19.0 + float(i) * 2.0)))


# when hop n - 1 ended: it touched the ground at the n-th place
func _lands(n: int) -> float:
	return float(n) * HOP + (LOOKS if n > _first else 0.0) + (PEEKS if n > _second else 0.0)


func _draw_over(d: Control) -> void:
	# the fuses: a hot point, sparks thrown off it
	for i in BOMBS.size():
		var e: Vector3 = BOMBS[i] + FUSE
		if _behind(e):
			continue
		var c: Vector2 = at(e)
		var s: float = unit_at(e)
		var hot: float = 1.0 + 0.25 * sin(t * 23.0 + float(i) * 1.7)
		soft_at(d, c, 0.42 * s * hot, Color(1.0, 0.55, 0.18, 0.55))
		soft_at(d, c, 0.13 * s * hot, Color(1.0, 0.95, 0.75, 1.0))
		for q in 7:
			var life: float = 0.42 + 0.25 * h01(q * 7 + i * 31)
			var turn: float = floorf(t / life + h01(q + i * 13))
			var w: float = fposmod(t / life + h01(q + i * 13), 1.0) * life
			var a: float = TAU * h01(int(turn) * 17 + q * 5 + i)
			var v: float = 0.7 + 0.9 * h01(int(turn) * 11 + q * 3 + i)
			var o: Vector2 = Vector2(cos(a) * v * w, -(0.9 + 0.6 * sin(a)) * v * w + 2.6 * w * w) * s
			var o2: Vector2 = Vector2(cos(a) * v * (w + 0.03), -(0.9 + 0.6 * sin(a)) * v * (w + 0.03) + 2.6 * (w + 0.03) * (w + 0.03)) * s
			d.draw_line(c + o, c + o2, Color(1.0, 0.80, 0.42, 1.0 - w / life), 0.016 * s, true)
	# home: the crystals throw up their light
	for k in 2:
		var since: float = _since(k) - _long + 0.12
		if since < 0.0 or since > 1.5:
			continue
		soft_at(d, at(HOME + Vector3(0.0, 0.8, 0.0)), unit_at(HOME) * (1.2 + 1.3 * since), Color(0.45, 0.78, 1.0, 0.75 * smoothstep(0.0, 0.08, since) * exp(-since * 3.2)))
		for i in 18:
			var a: float = TAU * h01(i * 3 + 5)
			var p: Vector3 = HOME + Vector3(cos(a) * (0.25 + 0.55 * since) * (0.5 + h01(i)), 0.5 + (1.0 + 1.3 * h01(i + 40)) * since - 0.35 * since * since, 0.35)
			soft_at(d, at(p), unit_at(p) * (0.05 + 0.05 * h01(i + 9)), Color(0.70, 0.90, 1.0, (1.0 - since / 1.5) * smoothstep(0.0, 0.1, since)))


# is one of the two in front of this spot?
func _behind(e: Vector3) -> bool:
	for k in 2:
		var b: RefCounted = _two[k]
		if b.seen > 0.3 and ahead(b.p) < ahead(e) and absf(at(b.p).x - at(e).x) < 0.36 * BIG * unit_at(b.p) and at(e).y > at(b.p + Vector3(0.0, 0.84 * BIG, 0.0)).y:
			return true
	return false


# (for devtools/probe_motion.gd) what moves, as boxes, and what stands in its way: [what, where, half its size, what it may touch]
func solids() -> Array:
	var out: Array = []
	for i in BOMBS.size():
		out.append(["bomb %d" % i, Transform3D(Basis.IDENTITY, BOMBS[i] + Vector3(0.0, 0.42, 0.0)), Vector3(0.34, 0.40, 0.34), "still"])
	for k in 2:
		var b: RefCounted = _two[k]
		if b.seen > 0.3:
			out.append(["blue %d" % k, Transform3D(Basis(Vector3.UP, b.yaw), b.p + Vector3(0.0, 0.56, 0.0)), Vector3(0.40, 0.50, 0.40), "blue"])
	return out


func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Lights Out", "Remember your path, goal, and obstacles", Color(1.0, 0.82, 0.50), Color(0.10, 0.06, 0.02), Color(1.0, 0.70, 0.30, 0.22))
