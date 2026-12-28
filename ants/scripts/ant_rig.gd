extends "res://scripts/scene_body.gd".Rig

# AN ANT'S JOINTS (the poster's, menu_world.gd; the bodies: devtools/make_bodies.py `make_ant`, whose numbers these are). x forward, about 2.6 long.
# Bones: 0 the middle, 1 the head and what it carries, 2 the abdomen, 3 / 4 the feelers, then upper and lower of each leg, 5 + 2 * i (i: right front, left
# front, right middle, left middle, right hind, left hind). THE TRIPOD GAIT: front and hind of one side step with the middle one of the other; each foot stands
# still on the ground, wherever that lies, until it is lifted and set down where the body will be over it.
# `how`: going (0 standing .. 1 walking), ground (Callable: the ground's height at x, z), look (turning its head, + to its left), nod, feel (Vector2: the feelers), load

const STRIDE: float = 0.66
const DUTY: float = 0.58
const HEAD: Vector3 = Vector3(0.44, 0.75, 0.0)
const WAIST: Vector3 = Vector3(-0.46, 0.62, 0.0)
const FEELER: Vector3 = Vector3(0.94, 0.90, 0.10)

var _hips: PackedVector3Array = PackedVector3Array()
var _knees: PackedVector3Array = PackedVector3Array()
var _feet: PackedVector3Array = PackedVector3Array()
var _long: PackedVector2Array = PackedVector2Array()


func setup(_kind: String) -> void:
	bones.resize(18)
	_m.resize(18)
	for i in 18:
		bones[i] = Projection.IDENTITY
		_m[i] = Transform3D.IDENTITY
	for i in 6:
		var row: int = i / 2
		var side: float = 1.0 if i % 2 == 0 else -1.0
		var x: float = 0.24 - 0.24 * float(row)
		var fx: float = [0.95, -0.05, -1.05][row]
		_hips.append(Vector3(x, 0.58, 0.13 * side))
		_knees.append(Vector3(x + (fx - x) * 0.52, 1.02, 0.52 * side))
		_feet.append(Vector3(fx, 0.06, 0.86 * side))
		_long.append(Vector2(_hips[i].distance_to(_knees[i]), _knees[i].distance_to(_feet[i])))


func lay(pose: Callable, s: float, size_: float, how: Dictionary) -> void:
	var going: float = float(how.get("going", 1.0))
	var land: Callable = how["ground"]
	var round_: float = STRIDE * size_
	var u0: float = s / round_
	var now: Array = pose.call(s)
	var turned: Basis = Basis(Vector3.UP, float(now[1]))
	var mid: Vector3 = now[0]
	var inv: Transform3D = Transform3D(turned.scaled(Vector3.ONE * size_), mid).affine_inverse()
	# the body lies as the ground under it does
	var fore: Vector3 = mid + turned * Vector3(0.8 * size_, 0.0, 0.0)
	var aft: Vector3 = mid - turned * Vector3(0.8 * size_, 0.0, 0.0)
	var climb: float = clampf(atan2(float(land.call(fore.x, fore.z)) - float(land.call(aft.x, aft.z)), 1.6 * size_), -0.7, 0.7)
	var bob: float = 0.022 * cos(u0 * TAU * 2.0) * going
	var base: Transform3D = Transform3D(Basis(Vector3.RIGHT, 0.030 * sin(u0 * TAU) * going) * Basis(Vector3.BACK, climb * 0.85 + 0.012 * sin(u0 * TAU * 2.0) * going), Vector3(0.0, bob, 0.012 * sin(u0 * TAU) * going))
	_m[0] = base
	var feel: Vector2 = how.get("feel", Vector2.ZERO)
	_m[1] = base * about(HEAD, Basis(Vector3.UP, float(how.get("look", 0.0))) * Basis(Vector3.BACK, float(how.get("nod", 0.0)) + 0.020 * sin(u0 * TAU * 2.0 + 0.8) * going))
	_m[2] = base * about(WAIST, Basis(Vector3.UP, -0.045 * sin(u0 * TAU) * going) * Basis(Vector3.BACK, -climb * 0.25 + 0.025 * sin(u0 * TAU * 2.0 + 2.2) * going + float(how.get("tail", 0.0))))
	for i in 2:
		var side: float = 1.0 if i == 0 else -1.0
		_m[3 + i] = _m[1] * about(FEELER * Vector3(1.0, 1.0, side), Basis(Vector3.UP, -side * feel.x) * Basis(Vector3.BACK, feel.y * side + 0.10 * sin(u0 * TAU + side) * going))
	for i in 6:
		var phase: float = 0.5 * float((i / 2 + i) % 2)
		var u: float = u0 + phase
		var n: float = floorf(u)
		var f: float = u - n
		var foot: Vector3 = _feet[i]
		var stand: Vector3 = _spot(pose, (n + DUTY * 0.5 - phase) * round_, foot, size_)
		var up: float = 0.0
		if f > DUTY:
			var e: float = (f - DUTY) / (1.0 - DUTY)
			stand = stand.lerp(_spot(pose, (n + 1.0 + DUTY * 0.5 - phase) * round_, foot, size_), e * e * (3.0 - 2.0 * e))
			up = 0.17 * sin(PI * e) * going
		stand.y = float(land.call(stand.x, stand.z))
		var g: Vector3 = inv * stand + Vector3(0.0, foot.y + up, 0.0)
		if i < 2 or i > 3:
			feet[i if i < 2 else i - 2] = Vector3(g.x, 0.0, g.z)
		var hip: Vector3 = base * _hips[i]
		var most: float = _long[i].x + _long[i].y - 0.004
		if hip.distance_to(g) > most:
			g = hip + (g - hip).normalized() * most
		var knee: Vector3 = joint(hip, g, _long[i].x, _long[i].y, Vector3(0.0, 1.0, 0.25 * signf(foot.z)))
		_m[5 + 2 * i] = bone(_hips[i], _knees[i], hip, knee)
		_m[6 + 2 * i] = bone(_knees[i], foot, knee, g)
	for i in 17:
		bones[i] = Projection(_m[i])
