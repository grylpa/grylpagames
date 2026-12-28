extends "res://scripts/scene_body.gd"

# THE TYRANT OF DINO'S POSTER (menu_world.gd), a real 3-D body in the ray-marched clearing: one skin over 22 bones (devtools/make_tyrant.py, whose joints these are), seen by the picture's
# own camera, gone behind what stands nearer in it, lit by its sun with his own shadow on him. HE STANDS ON HIS FEET: they never leave their places on the ground; whatever his hips do,
# his knees bend for it. His spine bends along its whole length, never at one pin.
# `pose()`: hips (how far they are moved: forward, up, to his right), bow (his whole trunk tipping, + down in front), neck (Vector2: + down, + to his left), head (Vector3: + nose down, + to
# his left, + rolled over to his right), jaw (how wide), tail (Vector2: + up, + to his left), arms (Vector2: right, left), breath (-1 .. 1), lids, gaze (Vector2: + to the front, + up)

const HIP: Vector3 = Vector3(0.02, 2.52, 0.34)
const KNEE: Vector3 = Vector3(0.70, 1.72, 0.56)
const ANKLE: Vector3 = Vector3(-0.16, 1.02, 0.52)
const SHOULDER: Vector3 = Vector3(1.62, 2.30, 0.37)
const ELBOW: Vector3 = Vector3(1.50, 1.93, 0.52)
const HEAD: Vector3 = Vector3(2.66, 3.70, 0.0)
const HINGE: Vector3 = Vector3(2.7197, 3.5734, 0.0)
const EYE: Vector3 = Vector3(3.2207, 3.9392, 0.3504)
const SPINE: Array = [Vector3(0.40, 2.62, 0.0), Vector3(1.60, 2.72, 0.0), Vector3(2.12, 3.22, 0.0)]          # chest, neck, neck
const TAIL: Array = [Vector3(-0.70, 2.70, 0.0), Vector3(-1.55, 2.66, 0.0), Vector3(-2.50, 2.55, 0.0), Vector3(-3.50, 2.48, 0.0)]

var _mat: ShaderMaterial = null
var _body: MeshInstance3D = null
var _m: Array = []


func setup(the_world: Control) -> void:
	super(the_world)
	_view.positional_shadow_atlas_size = 0
	var env: Environment = (_view.get_child(0) as WorldEnvironment).environment
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.80, 0.86)
	env.ambient_light_energy = 0.95
	for l: Array in [[Vector3(-0.504, 0.736, 0.452), Color(1.0, 0.90, 0.70), 3.3, true], [Vector3(0.75, 0.20, -0.62), Color(0.70, 0.92, 0.95), 1.10, false], [Vector3(0.25, -0.55, 0.80), Color(0.72, 0.80, 0.42), 0.30, false]]:
		var d: DirectionalLight3D = DirectionalLight3D.new()
		d.light_color = l[1]
		d.light_energy = l[2]
		d.light_specular = 0.8 if l[3] else 0.12
		d.shadow_enabled = l[3]
		d.shadow_bias = 0.03
		d.shadow_normal_bias = 1.2
		d.shadow_blur = 1.6
		d.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		d.directional_shadow_max_distance = 22.0
		d.basis = Basis.looking_at(-(l[0] as Vector3))
		_view.add_child(d)
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://dino/scripts/tyrant.gdshader")
	_mat.set_shader_parameter("near_pic", world._near)
	_mat.set_shader_parameter("near_by", world.near_by)
	_mat.set_shader_parameter("hide", load("res://dino/art/hide.webp"))
	_mat.set_shader_parameter("eye_at", Vector4(EYE.x, EYE.y, EYE.z, 0.086))
	_mats.append(_mat)
	_body = MeshInstance3D.new()
	_body.mesh = load("res://dino/art/dino_tyrant.res")
	_body.material_override = _mat
	_body.extra_cull_margin = 3.0
	_view.add_child(_body)
	_m.resize(22)


func stand(where: Vector3, yaw: float, size_: float) -> void:
	_body.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size_), where)


# a point of him as he now stands -> the world's
func spot(bone: int, p: Vector3) -> Vector3:
	return _body.transform * ((_m[bone] as Transform3D) * p)


static func _at(joint: Vector3, b: Basis) -> Transform3D:
	return Transform3D(b, joint - b * joint)

# (nose down, to his left, rolled)
static func _turn(down: float, left: float, roll: float = 0.0) -> Basis:
	return Basis(Vector3.UP, left) * Basis(Vector3.BACK, -down) * Basis(Vector3.RIGHT, roll)

static func _from_to(a: Vector3, b: Vector3) -> Basis:
	return Basis(Quaternion(a.normalized(), b.normalized()))


func pose(how: Dictionary) -> void:
	var hips: Vector3 = how.get("hips", Vector3.ZERO)
	var bow: float = float(how.get("bow", 0.0))
	var neck: Vector2 = how.get("neck", Vector2.ZERO)
	var head: Vector3 = how.get("head", Vector3.ZERO)
	var tail: Vector2 = how.get("tail", Vector2.ZERO)
	var sway: float = float(how.get("sway", 0.0))
	var arms: Vector2 = how.get("arms", Vector2.ZERO)
	var breath: float = float(how.get("breath", 0.0))
	_m[0] = Transform3D(Basis.IDENTITY, hips) * _at(Vector3(0.0, 2.6, 0.0), _turn(bow, 0.0, float(how.get("roll", 0.0))))
	_m[1] = (_m[0] as Transform3D) * _at(SPINE[0], _turn(bow * 0.35 + neck.x * 0.14, neck.y * 0.16) * Basis.from_scale(Vector3(1.0, 1.0 + 0.012 * breath, 1.0 + 0.020 * breath)))
	_m[2] = (_m[1] as Transform3D) * _at(SPINE[1], _turn(neck.x * 0.46, neck.y * 0.36))
	_m[3] = (_m[2] as Transform3D) * _at(SPINE[2], _turn(neck.x * 0.40, neck.y * 0.48))
	_m[4] = (_m[3] as Transform3D) * _at(HEAD, _turn(head.x, head.y, head.z))
	_m[5] = (_m[4] as Transform3D) * _at(HINGE, _turn(float(how.get("jaw", 0.0)), 0.0))
	for k in 4:
		_m[6 + k] = (_m[0 if k == 0 else 5 + k] as Transform3D) * _at(TAIL[k], _turn(tail.x * 0.3 - bow * (0.7 if k == 0 else 0.1), -tail.y * (0.14 + 0.10 * float(k)) - sway * sin(t_of(how) - 0.7 * float(k)) * (0.05 + 0.035 * float(k))))
	for i in 2:
		var side: Vector3 = Vector3(1.0, 1.0, 1.0 if i == 0 else -1.0)
		# the leg: his foot stays; his knee bends as his hips need
		var hip: Vector3 = HIP * side
		var knee: Vector3 = KNEE * side
		var ankle: Vector3 = ANKLE * side
		var h: Vector3 = (_m[0] as Transform3D) * hip
		var a: float = hip.distance_to(knee)
		var b: float = knee.distance_to(ankle)
		var line: Vector3 = ankle - h
		var far: float = clampf(line.length(), absf(a - b) + 0.01, a + b - 0.01)
		var along_: float = (a * a - b * b + far * far) / (2.0 * far)
		var out: Vector3 = knee - h
		out = (out - line.normalized() * out.dot(line.normalized())).normalized()
		var k: Vector3 = h + line.normalized() * along_ + out * sqrt(maxf(a * a - along_ * along_, 0.0))
		var turn: Basis = _from_to(knee - hip, k - h)
		_m[10 + i] = Transform3D(turn, h - turn * hip)
		turn = _from_to(ankle - knee, ankle - k)
		_m[12 + i] = Transform3D(turn, ankle - turn * ankle)
		_m[14 + i] = Transform3D.IDENTITY
		_m[16 + i] = Transform3D.IDENTITY
		var up: float = arms.x if i == 0 else arms.y
		_m[18 + i] = (_m[1] as Transform3D) * _at(SHOULDER * side, _turn(-up * 0.55, 0.0))
		_m[20 + i] = (_m[18 + i] as Transform3D) * _at(ELBOW * side, _turn(-up * 0.75, 0.0))
	var all: Array[Projection] = []
	for x: Transform3D in _m:
		all.append(Projection(x))
	_mat.set_shader_parameter("bones", all)
	_mat.set_shader_parameter("lids", float(how.get("lids", 0.0)))
	var gaze: Vector2 = how.get("gaze", Vector2.ZERO)
	_mat.set_shader_parameter("gaze", Vector3(0.45 + gaze.x, gaze.y, 0.85))


static func t_of(how: Dictionary) -> float:
	return float(how.get("time", 0.0))
