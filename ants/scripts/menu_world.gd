extends "res://scripts/scene_poster.gd"

# ANTS' OPENING POSTER (main.gd menu_backdrop()): THE GARDEN FLOOR AT AN ANT'S HEIGHT, IN THE EVENING SUN (2026-12-28; a drawn trail over bare soil before).
# Big workers carry leaves past us, one after another; behind them the colony's trail runs from a fallen strawberry to the nest, each ant with a bite of
# it, the others going back for more; one more eats on the berry itself. Made up, never the board: the menu also opens mid-game.
# THE GARDEN IS A RAY-MARCHED PICTURE (devtools/scenes/ants.glsl; scripts/scene_poster.gd), its low sun behind the grass a lamp of its own. THE ANTS are real 3-D
# (devtools/make_bodies.py `make_ant`, ant_rig.gd): six jointed legs in a tripod gait, every foot planted on the ground until it is lifted. One clock (`t`).

const RIG: Script = preload("res://ants/scripts/ant_rig.gd")
const FORM: Vector4 = Vector4(1.15, 0.42, 0.34, 1.05)
const BIG: float = 0.72                  # the leaf carriers' size, and
const SMALL: float = 0.31                # the others'
const BIG_SPEED: float = 0.80
const SPEED: float = 0.52
const APART: float = 4.1                 # from one leaf carrier to the next
const NEST: Vector2 = Vector2(0.10, -3.70)
const MOUTH: Vector2 = Vector2(0.42, -2.52)       # the nest's tunnel: where it starts, and which way it goes in
const INTO: Vector2 = Vector2(-0.3567, -0.9342)
const BERRY: Vector3 = Vector3(-1.62, 0.92, 1.00)

var _march: Array = []                   # the leaf carriers' way, and the two of the trail: to the nest, and back
var _home: Array = []
var _out: Array = []
var _big: Array = []
var _small: Array = []                   # [body, which way (0 home, 1 back), its place in the row]
var _eater: RefCounted = null
var _motes: Control = null


func _scene() -> void:
	folder = "ants"
	pic = Vector2(1240.0, 1240.0)
	eye = Vector3(0.0, 2.65, 9.2)
	pitch = 0.200
	focal = 960.0
	near_by = 4.0
	colors = [Color(1.0, 0.74, 0.36)]
	haze = Color(0.34, 0.38, 0.20)
	haze_from = 13.5
	haze_far = 24.0
	sun = Vector3(0.640, 0.640, 0.425)
	sun_light = Vector3(2.35, 1.62, 0.84)
	sky_light = Vector3(0.200, 0.235, 0.190)
	fill = Vector3(0.12, 0.11, 0.09)
	sun_least = 0.35
	plan = Rect2(-7.0, -7.0, 14.0, 13.0)
	horizon = 215.0
	foot = 890.0


# the ground's height where they walk (devtools/scenes/ants.glsl `land`; in the nest its tunnel's floor, `den_floor`)
static func ground_at(x: float, z: float) -> float:
	var q: Vector2 = Vector2(x, z)
	var land: float = 0.10 + 0.045 * sin(x * 1.3 + 0.7) * cos(z * 0.9) + 0.035 * sin(x * 0.7 - z * 1.7 + 2.0) + 1.75 * exp(-q.distance_squared_to(NEST) * 0.62)
	var inward: float = (q - MOUTH).dot(INTO)
	if inward > -0.7 and absf((q - MOUTH).cross(INTO)) < 0.95:
		land = minf(land, 0.72 - 0.30 * inward)
	return land


func _more_setup() -> void:
	_march = eased(rounded([Vector2(7.4, 2.45), Vector2(3.6, 2.75), Vector2(1.2, 2.95), Vector2(-1.6, 2.80), Vector2(-4.2, 2.95), Vector2(-7.4, 2.6)], 4), 60)
	# from behind the berry round to the nest's mouth and down into it, and back beside it
	var a: Array = []
	var b: Array = []
	var way_: PackedVector2Array = PackedVector2Array()
	for k in 16:
		way_.append(Vector2(-1.90, -0.60).bezier_interpolate(Vector2(-0.90, -0.75), Vector2(-0.45, 0.85), Vector2(0.75, 0.85), float(k) / 16.0))
	for k in 17:
		way_.append(Vector2(0.75, 0.85).bezier_interpolate(Vector2(1.95, 0.85), MOUTH - INTO * 1.9, MOUTH, float(k) / 16.0))
	for k in 8:
		way_.append(MOUTH + INTO * 0.26 * float(k + 1))
	for k in way_.size():
		var d: Vector2 = (way_[mini(k + 1, way_.size() - 1)] - way_[maxi(k - 1, 0)]).normalized()
		var off: Vector2 = Vector2(-d.y, d.x) * lerpf(0.33, 0.29, smoothstep(24.0, 32.0, float(k)))
		a.append(way_[k] + off)
		b.push_front(way_[k] - off)
	_home = eased(way(PackedVector2Array(a)), 12)
	_out = eased(way(PackedVector2Array(b)), 12)
	for k in 5:
		_big.append(_ant("ant_leaf"))
	for k in 5:
		_small.append([_ant("ant_crumb"), 0, k])
	for k in 4:
		_small.append([_ant("ant_plain"), 1, k])
	_eater = _ant("ant_plain")
	_motes = _layer(_draw_motes, true)


func _ant(kind: String) -> RefCounted:
	var rig: RefCounted = RIG.new()
	rig.setup(kind)
	var body: RefCounted = new_body(kind, Color.WHITE, {"mesh": "res://ants/art/%s.res" % kind, "form": FORM, "rig": rig})
	var deep: Vector2 = MOUTH + INTO * 1.95
	body.mat.set_shader_parameter("dark_tone", Vector3(0.070, 0.047, 0.023))
	body.mat.set_shader_parameter("dark", Vector4(deep.x, 0.40, deep.y, 1.85))
	return body


func _pose_on(s: float, on: Array) -> Array:
	var p: Array = along(on, s)
	var q: Vector3 = p[0]
	return [Vector3(q.x, ground_at(q.x, q.z), q.z), p[1]]


# (for devtools/probe_motion.gd) they walk over crumbs of soil and small pebbles
func walked_over(p: Vector2) -> bool:
	return p.distance_to(Vector2(BERRY.x, BERRY.z)) > 0.86          # (the berry's round side stands out over them there)


func _live(_delta: float) -> void:
	lamp(0, 1.0 + 0.10 * sin(t * 0.37) + 0.05 * sin(t * 0.83 + 1.0))
	# the leaf carriers, evenly one after another
	var full: float = (_march[1] as PackedFloat32Array)[-1]
	var row: float = APART * float(_big.size())
	for k in _big.size():
		var s: float = fposmod(t * BIG_SPEED + APART * float(k) + 5.7, row)
		var there: float = 1.0 if s < full else 0.0
		var g: float = float(k) * 1.7
		_big[k].walk(_pose_on.bind(_march), s, BIG * (1.0 + 0.07 * sin(g * 2.3)), there, {"ground": ground_at, "nod": 0.05 * sin(t * 1.3 + g), "look": 0.05 * sin(t * 0.7 + g),
			"feel": Vector2(0.16 * sin(t * 2.9 + g), 0.16 * sin(t * 3.7 + g * 2.0))})
	for m: Array in _small:
		var on: Array = _home if m[1] == 0 else _out
		var many: int = 5 if m[1] == 0 else 4
		var long: float = (on[1] as PackedFloat32Array)[-1]
		var s: float = fposmod(t * SPEED + long * float(m[2]) / float(many), long)
		var g: float = float(m[2]) * 2.1 + float(m[1])
		# (each way ends out of sight: behind the berry, and down in the nest's dark)
		var there: float = 1.0 if s > 0.02 and s < long - 0.02 else 0.0
		(m[0] as RefCounted).walk(_pose_on.bind(on), s, SMALL * (1.0 + 0.06 * sin(g * 3.1)), there, {"ground": ground_at, "nod": 0.04 * sin(t * 1.9 + g), "look": 0.10 * sin(t * 1.1 + g),
			"feel": Vector2(0.20 * sin(t * 4.1 + g), 0.20 * sin(t * 5.3 + g))})
	_eat()
	_motes.queue_redraw()


func _stand(_way: float) -> Array:
	return [Vector3.ZERO, 0.0]


static func _flat(_x: float, _z: float) -> float:
	return 0.0


# the one on the berry: its head goes down for a bite, comes up to chew, its feelers busy
func _eat() -> void:
	var c: float = fposmod(t, 3.4)
	var bite: float = smoothstep(0.2, 0.7, c) * (1.0 - smoothstep(1.5, 2.0, c))
	_eater.walk(_stand, 0.0, 0.40, 1.0, {"going": 0.0, "ground": _flat, "nod": -0.42 * bite + 0.05 * sin(t * 9.0) * (0.35 + 0.65 * bite), "look": 0.22 * sin(t * 0.8) * (1.0 - bite),
		"feel": Vector2(0.24 * sin(t * 4.7), 0.24 * sin(t * 6.1)), "tail": 0.05 * sin(t * 2.2)})
	_eater.node.transform = Transform3D(Basis(Vector3.BACK, -0.42).scaled(Vector3.ONE * 0.40), Vector3(-1.26, 1.80, 1.27))
	_eater.shade.visible = false
	_eater.p = _eater.node.position


# motes and seeds drifting in the low sun, and the dew catching it
func _draw_motes(d: Control) -> void:
	for k in 22:
		var g: float = float(k)
		var p: Vector3 = Vector3(lerpf(-3.6, 3.6, h01(k + 900)) + 0.5 * sin(t * 0.21 + g), 0.7 + 3.6 * fposmod(h01(k + 901) + t * 0.010 * (0.5 + h01(k + 905)), 1.0), lerpf(3.4, -4.5, h01(k + 902)))
		var q: float = fposmod(h01(k + 901) + t * 0.010 * (0.5 + h01(k + 905)), 1.0)
		var there: float = smoothstep(0.0, 0.12, q) * (1.0 - smoothstep(0.85, 1.0, q)) * (0.45 + 0.55 * sin(t * 0.9 + g * 2.0) ** 2)
		soft_at(d, at(p), unit_at(p) * (0.045 + 0.035 * h01(k + 903)), Color(1.0, 0.84, 0.46, 0.80 * there))


func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Ants", "Keep the colony from carrying the food home", Color(1.0, 0.92, 0.70), Color(0.12, 0.09, 0.03), Color(1.0, 0.85, 0.5, 0.25))
