extends "res://scripts/scene_body.gd".Rig

# A SPACEPORT PASSENGER'S JOINTS (the poster's, menu_world.gd; the bodies: devtools/make_bodies.py `make_alien`, whose numbers these are): "tall" has one eye,
# "wide" three, "small" two. Bones: 0 the body, 1 / 2 feet, 3 / 4 arms, 5 / 6 forearms, 7 / 8 feelers, 9 .. 11 lids, 12 .. 14 eyes, 15 the mouth's corners, 16 its
# middle (its right, +z, first). It walks as Detour's monsters do: a foot stands still on the deck until it is lifted.
# `how`: going (0 standing .. 1 walking), halt (where along its way both feet are on the ground), look (turning its body, + to its left), gaze (Vector2: its eyes,
# + to its left / up), lids (0 half open .. 1 wide, -1 shut), wink (that much of its right lid shut), arms (Vector2: how far its right and left arm are up: -0.5
# hanging .. 1.6 over its head), wave (Vector2: each forearm's swing), feel (Vector2: the feelers' lean, sideways / forward), hop (how high it is), squash, tilt, nod, smile (-1 .. 1)

const UNIT: float = 2.2
const KINDS: Dictionary = {
	"tall": {"eyes": [Vector3(0.0, 1.68, 0.36)], "arm": [Vector3(0.50, 1.16, 0.10), Vector3(0.76, 0.90, 0.20)], "foot": Vector3(0.27, 0.0, 0.16), "feel": Vector3(0.0, 2.36, 0.0), "two": false, "stride": 0.50, "low": 0.55},
	"wide": {"eyes": [Vector3(-0.37, 1.08, 0.42), Vector3(0.0, 1.20, 0.50), Vector3(0.37, 1.08, 0.42)], "arm": [Vector3(0.62, 0.84, 0.10), Vector3(0.90, 0.72, 0.22)], "foot": Vector3(0.32, 0.0, 0.16), "feel": Vector3(0.28, 1.40, 0.0), "two": true, "stride": 0.52, "low": 0.40},
	"small": {"eyes": [Vector3(-0.19, 0.82, 0.40), Vector3(0.19, 0.82, 0.40)], "arm": [Vector3(0.46, 0.68, 0.08), Vector3(0.68, 0.56, 0.18)], "foot": Vector3(0.24, 0.0, 0.14), "feel": Vector3(0.15, 1.13, 0.0), "two": true, "stride": 0.42, "low": 0.35}}
const DUTY: float = 0.60

var _k: Dictionary = {}
var _eyes: Array = []
var _shoulder: Vector3 = Vector3.ZERO
var _elbow: Vector3 = Vector3.ZERO
var _foot: Vector3 = Vector3.ZERO
var _feel: Vector3 = Vector3.ZERO


# the picture's x (its right), y, z (toward us) -> the body's: forward, up, to its right
static func _of(p: Vector3) -> Vector3:
	return Vector3(p.z, p.y, p.x) / UNIT


func setup(kind: String) -> void:
	_k = KINDS[kind]
	for e: Vector3 in _k["eyes"]:
		_eyes.append(_of(Vector3(-e.x, e.y, e.z)))
	_shoulder = _of(_k["arm"][0])
	_elbow = _of(_k["arm"][1])
	_foot = _of(_k["foot"])
	_feel = _of(_k["feel"])
	bones.resize(18)
	_m.resize(18)
	for i in 18:
		bones[i] = Projection.IDENTITY
		_m[i] = Transform3D.IDENTITY


func lay(pose: Callable, s: float, size_: float, how: Dictionary) -> void:
	var going: float = float(how.get("going", 1.0))
	var round_: float = float(_k["stride"]) * size_
	var from: float = float(how.get("halt", 0.0)) - 0.05 * round_
	var u0: float = (s - from) / round_
	var now: Array = pose.call(s)
	var inv: Transform3D = Transform3D(Basis(Vector3.UP, float(now[1])).scaled(Vector3.ONE * size_), now[0]).affine_inverse()
	var hop: float = float(how.get("hop", 0.0))
	for i in 2:
		var side: Vector3 = Vector3(1.0, 1.0, 1.0 if i == 0 else -1.0)
		var phase: float = 0.5 * float(i)
		var u: float = u0 + phase
		var n: float = floorf(u)
		var f: float = u - n
		var foot: Vector3 = _foot * side
		var s0: float = from + (n + DUTY * 0.5 - phase) * round_
		var stand: Vector3 = _spot(pose, s0, foot, size_)
		var turned: float = float(pose.call(s0)[1])
		var up: float = 0.0
		var tip: float = 0.0
		if f > DUTY:
			var e: float = (f - DUTY) / (1.0 - DUTY)
			var k: float = e * e * (3.0 - 2.0 * e)
			stand = stand.lerp(_spot(pose, s0 + round_, foot, size_), k)
			turned = lerp_angle(turned, float(pose.call(s0 + round_)[1]), k)
			up = 0.085 * sin(PI * e)
			tip = 0.42 * sin(TAU * e) * (1.0 - e * 0.4)
		var g: Vector3 = inv * stand
		feet[i] = Vector3(g.x, 0.0, g.z)
		feet[i + 2] = feet[i]
		# (off the ground, its feet hang down a little)
		var b: Basis = Basis(Vector3.UP, wrapf(turned - float(now[1]), -PI, PI)) * Basis(Vector3.BACK, -tip - 0.45 * float(how.get("dangle", 0.0)))
		_m[1 + i] = Transform3D(b, Vector3(g.x, clampf(g.y, -0.08, 0.08) + up + hop * (0.86 if i == 0 else 0.94), g.z) - b * foot)
	var over: float = cos((u0 - DUTY * 0.5) * TAU) * going
	var sunk: float = float(how.get("squash", 0.0))
	var turn: float = float(how.get("look", 0.0)) + 0.09 * sin((u0 - DUTY * 0.5) * TAU) * going
	var lean: Basis = Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, 0.075 * over) * Basis(Vector3.BACK, -0.05 * going + float(how.get("nod", 0.0)))
	var base: Transform3D = Transform3D(lean.scaled_local(Vector3(1.0 + 0.45 * sunk, 1.0 - sunk, 1.0 + 0.45 * sunk)), Vector3(0.0, 0.016 * absf(over) * going, 0.024 * over))
	base = Transform3D(Basis.IDENTITY, Vector3(0.0, hop, 0.0)) * about(Vector3(0.0, float(_k["low"]) * 0.4, 0.0), Basis(Vector3.RIGHT, float(how.get("tilt", 0.0)))) * base
	_m[0] = base
	var arms: Vector2 = how.get("arms", Vector2(-0.35, -0.35))
	var wave: Vector2 = how.get("wave", Vector2.ZERO)
	var feel: Vector2 = how.get("feel", Vector2.ZERO)
	for i in 2:
		var z: float = 1.0 if i == 0 else -1.0
		var lift: float = arms.x if i == 0 else arms.y
		var swing: float = 0.45 * over * z * going * (1.0 - clampf(lift, 0.0, 1.0))
		_m[3 + i] = base * about(_shoulder * Vector3(1.0, 1.0, z), Basis(Vector3.RIGHT, -z * lift) * Basis(Vector3.BACK, swing))
		var bent: float = 0.35 * maxf(lift, 0.0) + (wave.x if i == 0 else wave.y)
		_m[5 + i] = _m[3 + i] * about(_elbow * Vector3(1.0, 1.0, z), Basis(Vector3.RIGHT, -z * bent) * Basis(Vector3.BACK, 0.25 * swing))
		var root: Vector3 = _feel * Vector3(1.0, 1.0, z)
		_m[7 + i] = base * about(root, Basis(Vector3.RIGHT, feel.x + 0.10 * over - 0.05 * z * sunk * 6.0) * Basis(Vector3.BACK, -feel.y))
	var gaze: Vector2 = how.get("gaze", Vector2.ZERO)
	var lids: float = float(how.get("lids", 0.4))
	var wink: float = float(how.get("wink", 0.0))
	for i in _eyes.size():
		var c: Vector3 = _eyes[i]
		var open_: float = lerpf(lids, -1.0, wink) if i == 0 else lids
		_m[9 + i] = base * about(c, Basis(Vector3.BACK, open_ * (0.95 if open_ > 0.0 else 1.05)))
		_m[12 + i] = base * about(c, Basis(Vector3.UP, gaze.x) * Basis(Vector3.BACK, gaze.y))
	var smile: float = float(how.get("smile", 0.0))
	_m[15] = base * Transform3D(Basis.IDENTITY, Vector3(-0.004, 0.022, 0.0) * smile)
	_m[16] = base * Transform3D(Basis.IDENTITY, Vector3(0.003, -0.022, 0.0) * smile)
	for i in 17:
		bones[i] = Projection(_m[i])
