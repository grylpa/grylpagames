extends "res://scripts/scene_poster.gd"

# WOLVES' OPENING POSTER (main.gd menu_backdrop()): A HILL PASTURE AS THE LIGHT GOES (2026-12-25): a drystone wall with its gate and lantern, a stone
# farmhouse with lit windows, mist among the firs and a moon coming up. The flock grazes, each head going down to the grass and up again -- up at once and
# turned after the collie when it comes by, trotting its round of them. A wolf prowls round a thicket at the wood's edge: when the dog is on the far side it
# comes out toward the flock, slows and stares; when the dog comes round, it is gone behind the firs. Another goes to and fro behind the wall.
# THE WORLD IS A RAY-MARCHED PICTURE (devtools/scenes/wolves.glsl; scripts/scene_poster.gd); the animals are real 3-D (scripts/scene_body.gd), every foot
# standing still on the ground until it is lifted. **THEIR ROUNDS ARE LAID SO THAT NOTHING MEETS**: they share one clock (ROUND), so the wolf and the dog are
# always on opposite sides; devtools/probe_motion.gd measures it. (Pictures from 24 directions before: "the dogs and wolves turn sharply, and they pass
# through trees and sheep", the author.) Made up, never the board.

const ROUND: float = 11.0                       # seconds: once round for the dog, and for the wolf
const FLOCK: Array = [[-0.55, -0.95, 0.35], [0.95, -1.25, 2.75], [2.00, -0.55, 3.75], [0.55, 0.00, 0.15], [-0.45, 0.85, 5.55], [0.85, 1.15, 2.60], [2.00, 0.85, 0.75]]      # x, z, which way it stands
const MIDDLE: Vector2 = Vector2(0.75, 0.0)      # of the dog's round
const WIDE: Vector2 = Vector2(2.62, 2.50)
const THICKET: Vector2 = Vector2(-3.70, -0.40)
const PROWL: float = 1.72
const DOG_BIG: float = 1.18
const WOLF_BIG: float = 1.50

var _flock: Array = []
var _heads: PackedFloat32Array = PackedFloat32Array()
var _looks: PackedFloat32Array = PackedFloat32Array()
var _dog: RefCounted = null
var _wolves: Array = []
var _ring: Array = []                            # the dog's round, the wolf's, the other wolf's behind the wall: ways
var _poses: Array = []


func _scene() -> void:
	folder = "wolves"
	eye = Vector3(0.0, 4.6, 9.4)
	pitch = 0.330
	focal = 720.0
	near_by = 3.0
	colors = [Color(1.0, 0.66, 0.30), Color(1.0, 0.78, 0.45)]
	haze = Color(0.60, 0.47, 0.47)
	haze_from = 13.0
	haze_far = 26.0
	sun = Vector3(-0.55, 0.46, -0.45)
	sun_light = Vector3(0.92, 0.60, 0.40)
	sky_light = Vector3(0.155, 0.175, 0.275)
	plan = Rect2(-7.0, -9.0, 14.0, 16.0)
	fill = Vector3(0.42, 0.37, 0.38)
	sun_least = 0.75
	horizon = 330.0
	foot = 880.0


func _more_setup() -> void:
	for k in FLOCK.size():
		_flock.append(new_body("sheep"))
		_heads.append(0.0)
		_looks.append(0.0)
	_dog = new_body("collie")
	for k in 2:
		_wolves.append(new_body("wolf"))
	var dog: PackedVector2Array = PackedVector2Array()
	var wolf: PackedVector2Array = PackedVector2Array()
	var far_one: PackedVector2Array = PackedVector2Array()
	for k in 97:
		var a: float = TAU * float(k) / 96.0
		dog.append(MIDDLE + Vector2(-cos(a) * WIDE.x, sin(a) * WIDE.y))           # (from its left end, coming toward us first)
		wolf.append(THICKET + Vector2(-cos(a), -sin(a)) * PROWL)                  # (from its left end, going round behind the firs first)
	for k in 49:
		far_one.append(Vector2(-0.7, -7.05) + Vector2(0.0, 1.40).rotated(-PI * float(k) / 48.0))
	for k in 49:
		far_one.append(Vector2(-4.6, -7.05) + Vector2(0.0, -1.40).rotated(-PI * float(k) / 48.0))
	far_one.append(far_one[0])
	_ring = [way(dog), way(wolf), way(far_one)]
	for w: Array in _ring:
		_poses.append(_pose_on.bind(w))


# where an animal is after s units of a closed way
func _pose_on(s: float, w: Array) -> Array:
	var length: float = (w[1] as PackedFloat32Array)[-1]
	var a: Vector2 = _spot(w[0], w[1], fposmod(s - 0.20, length))
	var b: Vector2 = _spot(w[0], w[1], fposmod(s + 0.20, length))
	var c: Vector2 = _spot(w[0], w[1], fposmod(s, length))
	return [Vector3(c.x, 0.0, c.y), atan2(-(b.y - a.y), b.x - a.x)]


# how far round, 0..1 a round, slowing by `how` as it passes the part `at_u` of it
static func _round_at(u: float, at_u: float, how: float) -> float:
	return u - how * sin((u - at_u) * TAU) / TAU


func _live(delta: float) -> void:
	var u: float = t / ROUND
	var dog_l: float = (_ring[0][1] as PackedFloat32Array)[-1]
	_dog.walk(_poses[0], _round_at(u, 0.0, 0.12) * dog_l, DOG_BIG, 1.0, {"gait": "trot", "wag": 0.25 * sin(t * 5.0), "tail": 0.25, "look": 0.35})
	# the wolf comes out at the thicket's right side when the dog is at its round's right, far from it, and stares at the flock as it slows
	var wolf_u: float = _round_at(u, 0.5, 0.42)
	var out: float = maxf(cos((wolf_u - 0.5) * TAU), 0.0)
	_wolves[0].walk(_poses[1], wolf_u * (_ring[1][1] as PackedFloat32Array)[-1], WOLF_BIG, 1.0, {"look": 0.75 * out, "head": 0.30 - 0.22 * out, "tail": -0.1})
	_wolves[1].walk(_poses[2], t * 0.80 + 3.0, WOLF_BIG, 1.0, {"head": 0.18, "look": 0.25 * sin(t * 0.4)})
	for k in FLOCK.size():
		var f: Array = FLOCK[k]
		var p: Vector3 = Vector3(f[0], 0.0, f[1])
		# down to the grass for a while, up for a look round, each in its own time; up, and after the dog, as it goes by
		var v: float = fposmod(t / (8.0 + 5.0 * h01(k + 50)) + h01(k + 60), 1.0)
		var near_: float = 1.0 - smoothstep(1.3, 2.2, p.distance_to(_dog.p))
		var want: float = smoothstep(0.0, 0.10, v) * (1.0 - smoothstep(0.70, 0.80, v)) * (0.90 + 0.10 * sin(t * 3.1 + float(k))) * (1.0 - near_)
		_heads[k] = lerpf(_heads[k], want, 1.0 - exp(-delta * 3.0))
		var to: Vector3 = _dog.p - p
		var turn: float = clampf(wrapf(atan2(-to.z, to.x) - float(f[2]), -PI, PI), -1.1, 1.1) * near_ + 0.25 * sin(t * 0.31 + float(k) * 2.1) * (1.0 - _heads[k])
		_looks[k] = lerpf(_looks[k], turn, 1.0 - exp(-delta * 2.5))
		_flock[k].walk(func(_g: float) -> Array: return [p, float(f[2])], 0.0, 1.20 + 0.12 * h01(k + 70), 1.0, {"head": _heads[k], "look": _looks[k], "going": 0.0, "nod": 0.05 * sin(t * 3.7 + float(k) * 1.3) * _heads[k]})
	lamp(0, 0.95 + 0.03 * sin(t * 0.9))
	lamp(1, 0.95 + 0.12 * sin(t * 6.3) * sin(t * 2.7))


func _draw_over(d: Control) -> void:
	# smoke from the farmhouse, straight up in the still air
	var ch: Vector2 = at(Vector3(3.58, 2.28, -7.12))
	for k in 8:
		var su: float = fposmod(t * 0.10 + float(k) / 8.0, 1.0)
		soft_at(d, ch + Vector2(12.0 * su * sin(t * 0.35 + su * 5.0) + 10.0 * su, -96.0 * su) * _s, (5.0 + 20.0 * su) * _s, Color(0.78, 0.68, 0.72, 0.34 * sin(su * PI)))
	# mist lying along the wood
	for k in 5:
		var x: float = fposmod(h01(k + 90) * 14.0 + t * (0.05 + 0.04 * h01(k + 95)), 14.0) - 7.0
		var p: Vector3 = Vector3(x, 0.35, -9.0 - 1.5 * h01(k + 100))
		var u: float = unit_at(p)
		d.draw_texture_rect(_soft, Rect2(at(p) - Vector2(2.6, 0.42) * u, Vector2(5.2, 0.84) * u), false, Color(0.80, 0.66, 0.66, 0.30 * smoothstep(7.0, 4.5, absf(x))))
	# fireflies over the grass
	for k in 14:
		var p: Vector3 = Vector3(lerpf(-3.4, 3.6, h01(k + 110)) + 0.5 * sin(t * 0.31 + float(k)), 0.35 + 0.3 * h01(k + 120) + 0.16 * sin(t * 0.7 + float(k) * 2.0), lerpf(-4.0, 3.0, h01(k + 130)) + 0.4 * cos(t * 0.27 + float(k) * 1.7))
		var a: float = pow(maxf(sin(t * (0.9 + 0.5 * h01(k + 140)) + float(k) * 2.4), 0.0), 3.0)
		soft_at(d, at(p), unit_at(p) * 0.075, Color(0.90, 1.0, 0.45, 0.85 * a))


func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Wolves", "Guard your flock from the wolves", Color(0.96, 0.93, 0.84), Color(0.05, 0.08, 0.04),
		Color(0.0, 0.0, 0.0, 0.45))
