extends Control

# THE TWO ROBOTS (2026-12-25), one a belt, in real 3-D: sculpted parts (devtools/make_sorting_robot.py) seen by a camera that looks down
# exactly as the hall's picture does, so a point of the hall and a spot of the screen are the same thing (`to_screen`, `on_plane`).
# A robot REALLY TAKES the parcel: its gripper comes down on the lid, and the parcel then goes where the gripper goes. Each arm is two links
# laid out from the shoulder to the wrist every frame; the gripper always hangs straight down. Between parcels it waits, dead still, and now
# and then shifts its stance, as such machines do -- and while neither moves, the 3-D view is not rendered at all.

const S5: float = 0.7643
const C5: float = 0.6448
const DIR: String = "res://sortingrobots/art/robot/%s.res"
const REACH_TIME: float = 0.30
const GRIP_TIME: float = 0.10
const SWING_TIME: float = 0.58
const HOME_TIME: float = 0.55
const LID: float = 1.47                   # how high a parcel's lid is over the floor
const HAND: float = 0.72                  # from the wrist to the cups
const LOOKS: Dictionary = {"paint": [Color(0.95, 0.44, 0.07), 0.45, 0.40, 0.0], "dark": [Color(0.20, 0.21, 0.235), 0.40, 0.25, 0.0], "steel": [Color(0.72, 0.73, 0.76), 0.85, 0.2, 0.0], "glow": [Color(1.0, 0.72, 0.30), 0.0, 0.0, 1.6]}

var hall: Control = null
var _view: SubViewport = null
var _shown: TextureRect = null
var _shade: Control = null
var _arms: Array = []
var _stale: int = 3                       # frames still to render
var _deep: float = 0.0                    # how far down the screen the view reaches
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

class Arm:
	var side: float = -1.0
	var base: Vector3                     # the shoulder
	var parts: Dictionary = {}
	var wrist: Vector3
	var from: Vector3
	var rest: Vector3
	var elbow: Vector3
	var stage: int = 0                    # 0 waiting, 1 reaching, 2 gripping, 3 carrying off, 4 coming home, 5 shifting its stance
	var t: float = 0.0
	var next: float = 2.0
	var grip: Vector3
	var item: Node2D = null
	var item_at: Vector2


func setup(the_hall: Control) -> void:
	hall = the_hall


func to_screen(p: Vector3) -> Vector2:
	var u: float = hall.lay["u"]
	return Vector2(340.0 + p.x * u, float(hall.lay["h"]) * 0.5 + p.z * u * S5 - p.y * u * C5)


# the point at height y seen at a spot of the screen
func on_plane(s: Vector2, y: float) -> Vector3:
	var u: float = hall.lay["u"]
	return Vector3((s.x - 340.0) / u, y, (s.y - float(hall.lay["h"]) * 0.5 + y * u * C5) / (u * S5))


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lay: Dictionary = hall.lay
	var u: float = lay["u"]
	_deep = float(lay["gate"]) + float(lay["half"]) * 1.5
	_shade = Control.new()
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.draw.connect(_draw_shade)
	add_child(_shade)
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X if not MainGlobals.is_mobile() else Viewport.MSAA_2X
	_view.positional_shadow_atlas_size = 0
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	var env: WorldEnvironment = WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	_view.add_child(env)
	var cam: Camera3D = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = _deep / u
	cam.near = 0.5
	cam.far = 60.0
	var fwd: Vector3 = Vector3(0.0, -S5, -C5)
	cam.transform = Transform3D(Basis(Vector3.RIGHT, Vector3(0.0, C5, -S5), -fwd), Vector3(0.0, C5, -S5) * ((float(lay["h"]) - _deep) * 0.5 / u) - fwd * 25.0)
	_view.add_child(cam)
	_shown = TextureRect.new()
	_shown.texture = _view.get_texture()
	_shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shown.size = Vector2(680.0, _deep)
	var pm: CanvasItemMaterial = CanvasItemMaterial.new()
	pm.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	_shown.material = pm
	add_child(_shown)
	var mats: Dictionary = _materials()
	for b in 2:
		var a: Arm = Arm.new()
		a.side = -1.0 if b == 0 else 1.0
		var sh: Vector2 = lay["shoulder"]
		a.base = on_plane(Vector2(340.0 + a.side * sh.x, sh.y), lay["tall"])
		for bone: String in ["foot", "turn", "upper", "fore", "hand"]:
			if bone == "foot" and not bool(lay["foot"]):
				continue
			var mi: MeshInstance3D = MeshInstance3D.new()
			mi.mesh = load(DIR % bone)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for i in mi.mesh.get_surface_count():
				mi.set_surface_override_material(i, mats[(mi.mesh as ArrayMesh).surface_get_name(i)])
			_view.add_child(mi)
			a.parts[bone] = mi
		a.rest = _stance(a)
		a.wrist = a.rest
		a.next = 2.0 + 2.3 * float(b)
		_arms.append(a)
		_lay_out(a)
	_fit()
	get_viewport().size_changed.connect(_fit)


func _materials() -> Dictionary:
	var no: FastNoiseLite = FastNoiseLite.new()
	no.frequency = 0.022
	no.fractal_octaves = 4
	var nt: NoiseTexture2D = NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.generate_mipmaps = true
	nt.noise = no
	nt.changed.connect(func() -> void: _stale = 3)
	var out: Dictionary = {}
	for look: String in LOOKS:
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = load("res://sortingrobots/scripts/robot.gdshader")
		m.set_shader_parameter("tint", LOOKS[look][0])
		m.set_shader_parameter("gloss", LOOKS[look][1])
		m.set_shader_parameter("wear", LOOKS[look][2])
		m.set_shader_parameter("shine", LOOKS[look][3])
		m.set_shader_parameter("grime", nt)
		out[look] = m
	return out


func _fit() -> void:
	if _view == null or not is_inside_tree():
		return
	var k: float = clampf(get_viewport().get_final_transform().get_scale().x, 1.0, 2.2)
	_view.size = Vector2i(roundi(680.0 * k), roundi(_deep * k))
	_stale = 3


# where the gripper waits: beside its machine, a little differently each time
func _stance(a: Arm) -> Vector3:
	var r: Vector3 = Vector3(_rng.randf_range(-0.22, 0.22), _rng.randf_range(-0.12, 0.20), _rng.randf_range(-0.15, 0.15))
	if bool(hall.lay["foot"]):
		return on_plane(Vector2(340.0 + a.side * 292.0, 330.0), 2.35) + r
	return on_plane(Vector2(340.0 + a.side * 106.0, 186.0), 3.25) + r


# The robot on belt b takes `item` (its middle at item.position, on the screen) and carries it off; the item is freed when it is gone.
func take(b: int, item: Node2D) -> void:
	var a: Arm = _arms[b]
	if a.item != null and is_instance_valid(a.item):
		# still busy with the last one: that one goes on its way by itself
		var last: Node2D = a.item
		var tw: Tween = last.create_tween()
		tw.tween_property(last, "position:x", last.position.x + a.side * 520.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(last.queue_free)
	a.item = item
	a.item_at = item.position
	a.grip = on_plane(item.position - Vector2(0.0, 0.12 * float(hall.lay["u"])), LID) + Vector3(0.0, HAND * float(hall.lay["k"]), 0.0)
	_go(a, 1)


func _go(a: Arm, stage: int) -> void:
	a.stage = stage
	a.t = 0.0
	a.from = a.wrist


# nothing taken is left hanging when a level starts over
func clear() -> void:
	for a: Arm in _arms:
		if a.item != null and is_instance_valid(a.item):
			a.item.queue_free()
		a.item = null
		if a.stage in [1, 2, 3]:
			_go(a, 4)


func _process(delta: float) -> void:
	var moved: bool = false
	for a: Arm in _arms:
		if a.stage != 0:
			_step(a, delta)
			moved = true
		else:
			a.next -= delta
			if a.next <= 0.0:
				a.next = _rng.randf_range(3.5, 7.5)
				a.rest = _stance(a)
				_go(a, 5)
	if moved:
		_stale = 2
		_shade.queue_redraw()
	if _stale > 0 and is_visible_in_tree():
		_stale -= 1
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE


static func _ease(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * x * (x * (x * 6.0 - 15.0) + 10.0)


func _step(a: Arm, delta: float) -> void:
	a.t += delta
	match a.stage:
		1:      # out over the parcel, then down on it
			var k: float = _ease(a.t / REACH_TIME)
			a.wrist = a.from.lerp(a.grip, k) + Vector3(0.0, 0.9 * sin(PI * k) * (1.0 - 0.35 * k), 0.0)
			if a.t >= REACH_TIME:
				a.wrist = a.grip
				_go(a, 2)
		2:
			a.wrist = a.grip - Vector3(0.0, 0.05 * sin(PI * clampf(a.t / GRIP_TIME, 0.0, 1.0)), 0.0)
			if a.t >= GRIP_TIME:
				a.wrist = a.grip
				_go(a, 3)
		3:      # up, and round the shoulder out of the picture
			var s: float = clampf(a.t / SWING_TIME, 0.0, 1.0)
			var up: float = 1.0 - pow(1.0 - minf(1.0, s * 1.9), 2.0)
			var out: float = s * s * (1.6 - 0.6 * s)
			a.wrist = a.grip + Vector3(a.side * out * 4.2, up * 1.0, -out * 1.5)
			if a.item != null and is_instance_valid(a.item):
				a.item.position = a.item_at + to_screen(a.wrist) - to_screen(a.grip)
				a.item.scale = Vector2.ONE * (1.0 + 0.07 * up)
				a.item.rotation = a.side * out * 0.22
			if s >= 1.0:
				if a.item != null and is_instance_valid(a.item):
					a.item.queue_free()
				a.item = null
				_go(a, 4)
		4, 5:
			var span: float = HOME_TIME if a.stage == 4 else 0.9
			a.wrist = a.from.lerp(a.rest, _ease(a.t / span))
			if a.t >= span:
				a.stage = 0
	_lay_out(a)


# Shoulder to wrist in two links of the same length, the elbow up and a little out; every joint's axis is square to the arm's own plane.
func _lay_out(a: Arm) -> void:
	var k: float = hall.lay["k"]
	var ln: float = 3.0 * k
	var to: Vector3 = a.wrist - a.base
	var d: float = clampf(to.length(), 0.4, ln * 2.0 - 0.002)
	var dir: Vector3 = to.normalized()
	var pole: Vector3 = Vector3(a.side * float(hall.lay["lean"]), 1.0, -0.15)
	if not bool(hall.lay["foot"]):
		# (waiting on a phone it folds toward the viewer: straight up, its elbow stood over the clock)
		pole = Vector3(0.0, 1.0, 0.95).lerp(pole, smoothstep(0.2, 2.2, a.wrist.z - a.rest.z + absf(a.wrist.x - a.rest.x) * 0.5))
	pole = (pole - dir * pole.dot(dir)).normalized()
	a.elbow = a.base + dir * d * 0.5 + pole * sqrt(maxf(0.0, ln * ln - d * d * 0.25))
	var tip: Vector3 = a.base + dir * d
	var axis: Vector3 = pole.cross(dir).normalized()
	_put(a, "upper", a.base, axis, a.elbow - a.base, k)
	_put(a, "fore", a.elbow, axis, tip - a.elbow, k)
	var flat: Vector3 = Vector3(axis.x, 0.0, axis.z).normalized()
	var stand: Basis = Basis(flat, Vector3.UP, flat.cross(Vector3.UP))
	(a.parts["turn"] as Node3D).transform = Transform3D(stand.scaled(Vector3.ONE * k), a.base)
	(a.parts["hand"] as Node3D).transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * k), tip)
	if a.parts.has("foot"):
		(a.parts["foot"] as Node3D).transform = Transform3D(Basis.IDENTITY.scaled(Vector3(k, float(hall.lay["tall"]) / 1.42, k)), Vector3(a.base.x, 0.0, a.base.z))


func _put(a: Arm, bone: String, at_p: Vector3, axis: Vector3, along: Vector3, k: float) -> void:
	var y: Vector3 = along.normalized()
	(a.parts[bone] as Node3D).transform = Transform3D(Basis(axis, y, axis.cross(y)).scaled(Vector3.ONE * k), at_p)


# The arm's shadow on the belts and the parcels while it is out over them, thrown by the same light as in the picture.
func _draw_shade() -> void:
	var u: float = hall.lay["u"]
	for a: Arm in _arms:
		var out: float = smoothstep(0.6, 2.4, a.wrist.z - a.rest.z)
		if out <= 0.0:
			continue
		var pts: PackedVector2Array = PackedVector2Array()
		for p: Vector3 in [a.base, a.elbow, a.wrist]:
			var hgt: float = p.y - 1.2
			pts.append(to_screen(Vector3(p.x + 0.395 * hgt, 1.2, p.z + 0.488 * hgt)))
		for i in 5:
			_shade.draw_polyline(pts, Color(0.0, 0.01, 0.03, 0.075 * out), u * (0.22 + 0.13 * float(i)), true)
