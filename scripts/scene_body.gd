extends Control

# THE THINGS THAT MOVE IN A RAY-MARCHED WORLD (scene_poster.gd), IN REAL 3-D (2026-12-25). They were pictures seen from 36 directions, and it
# showed: they turned in jerks and the light on them jumped with each ("the cars in the circle turn unsmoothly and have lighting problems", the author).
# Now they are sculpted bodies (devtools/make_bodies.py) seen by a camera that is the picture's own, so a point of the world is the same spot in
# both; gone behind what stands nearer in the picture (`scene_near`), lit by the light that reaches where they stand (`scene_probe`, a small map of
# every lamp's light over the ground, devtools/make_plan.py), their paint giving back the place all round (`scene_round`), their shade on the ground.
# ANIMALS WALK: each foot stands still in the world until it is lifted and set down where the body will be over it (`Body.walk`), whatever way it bends.

const LOOK: Shader = preload("res://scripts/scene_body.gdshader")
const SHADE: Shader = preload("res://scripts/scene_shade.gdshader")
const FUR: Shader = preload("res://scripts/scene_fur.gdshader")
const FORMS: Dictionary = {"car": Vector4(0.47, 0.185, 0.06, 0.32), "cab": Vector4(0.47, 0.19, 0.06, 0.34), "truck": Vector4(0.45, 0.19, 0.07, 0.56), "cart": Vector4(0.38, 0.20, 0.10, 0.52),
	"boat": Vector4(0.40, 0.10, 0.0, 0.12), "collie": Vector4(0.30, 0.085, 0.30, 0.52), "wolf": Vector4(0.34, 0.095, 0.32, 0.56), "sheep": Vector4(0.33, 0.165, 0.25, 0.60),
	"monster": Vector4(0.36, 0.42, 0.03, 0.95), "beam": Vector4(0.90, 0.13, 0.50, 0.76)}
const WHEEL: Dictionary = {"car": 0.082, "cab": 0.084, "truck": 0.100, "cart": 0.088}

var world: Control = null
var bodies: Array = []
var _view: SubViewport = null
var _cam: Camera3D = null
var _shown: TextureRect = null
var _mats: Array = []
var _grain: Texture2D = null
var _band: Rect2 = Rect2()                # the part of the screen this view covers
var _key: String = ""


func setup(the_world: Control) -> void:
	world = the_world
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_2X if MainGlobals.is_mobile() else Viewport.MSAA_4X
	_view.positional_shadow_atlas_size = 0
	_view.mesh_lod_threshold = 3.5                    # (each body with as few triangles as its size needs: at 1, a third of the frame went on ones smaller than a pixel)
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	var env: WorldEnvironment = WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	_view.add_child(env)
	_cam = Camera3D.new()
	_cam.transform = Transform3D(Basis(Vector3.RIGHT, -float(world.pitch)), world.eye)
	_view.add_child(_cam)
	_shown = TextureRect.new()
	_shown.texture = _view.get_texture()
	_shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pm: CanvasItemMaterial = CanvasItemMaterial.new()
	pm.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	_shown.material = pm
	add_child(_shown)
	_grain = load("res://art/bodies/grain.webp")


func material_of(shader: Shader) -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("probe", load("res://%s/art/scene_probe.webp" % world.folder))
	m.set_shader_parameter("plan", Vector4(world.plan.position.x, world.plan.position.y, world.plan.size.x, world.plan.size.y))
	m.set_shader_parameter("lamps", (world.colors as Array).size())
	m.set_shader_parameter("sun", (world.sun as Vector3).normalized())
	m.set_shader_parameter("sun_light", world.sun_light)
	m.set_shader_parameter("sky_light", world.sky_light)
	m.set_shader_parameter("sun_least", world.sun_least)
	m.set_shader_parameter("fill", world.fill)
	m.set_shader_parameter("near_pic", world._near)
	m.set_shader_parameter("near_by", world.near_by)
	if shader != SHADE:
		m.set_shader_parameter("grain", _grain)
		var rp: String = "res://%s/art/scene_round.webp" % world.folder
		if ResourceLoader.exists(rp):
			m.set_shader_parameter("round_pic", load(rp))
	_mats.append(m)
	return m


# (`own`: a body of one game's own, kept in its folder: {"mesh": path, "form": as in FORMS, "rig": its Rig, set up})
func body(kind: String, tint: Color = Color.WHITE, own: Dictionary = {}) -> Body:
	var b: Body = Body.new()
	b.kind = kind
	b.form = own.get("form", FORMS.get(kind, Vector4.ZERO))
	var hue: Vector3 = Vector3(tint.r * tint.r, tint.g * tint.g, tint.b * tint.b)
	b.owner = self
	b.mat = material_of(LOOK)
	b.mat.set_shader_parameter("tint", hue)
	b.node = MeshInstance3D.new()
	b.node.mesh = load(str(own.get("mesh", "res://art/bodies/%s.res" % kind)))
	b.node.material_override = b.mat
	b.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.node.extra_cull_margin = 1.0
	_view.add_child(b.node)
	b.shade = MeshInstance3D.new()
	var pl: PlaneMesh = PlaneMesh.new()
	pl.size = Vector2(3.4, 3.0)
	b.shade.mesh = pl
	b.shade_mat = material_of(SHADE)
	b.shade_mat.set_shader_parameter("form", b.form)
	b.shade.material_override = b.shade_mat
	b.shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_view.add_child(b.shade)
	if own.has("rig"):
		b.rig = own["rig"]
		b.mat.set_shader_parameter("alive", true)
	elif kind in ["collie", "wolf", "sheep", "monster"]:
		b.rig = Biped.new() if kind == "monster" else Rig.new()
		b.rig.setup(kind)
		b.mat.set_shader_parameter("alive", true)
		if kind != "sheep":
			var mm: MultiMesh = MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = b.node.mesh
			mm.instance_count = 7
			for i in 7:
				mm.set_instance_transform(i, Transform3D.IDENTITY)
			b.fur = MultiMeshInstance3D.new()
			b.fur.multimesh = mm
			b.fur_mat = material_of(FUR)
			b.fur_mat.set_shader_parameter("tint", hue)
			b.fur_mat.set_shader_parameter("hair", 0.055 if kind == "monster" else 0.030)
			b.fur.material_override = b.fur_mat
			b.fur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			b.fur.extra_cull_margin = 1.0
			_view.add_child(b.fur)
	bodies.append(b)
	return b


# the camera is the picture's: its middle stands at the picture's middle, wherever that lies on the screen
func fit() -> void:
	var full: Vector2 = Vector2(MainGlobals.full_screen_size)
	var k: float = clampf(get_viewport().get_final_transform().get_scale().x, 1.0, 2.0) if is_inside_tree() else 1.0
	var key: String = "%s %s %s %s" % [full, world._o, world._s, k]
	if key == _key:
		return
	_key = key
	var top: float = clampf(world._o.y + (float(world.horizon) - 40.0) * world._s, 0.0, full.y * 0.7)
	_band = Rect2(0.0, floorf(top), full.x, full.y - floorf(top))
	_view.size = Vector2i((_band.size * k).ceil())
	_shown.position = _band.position
	_shown.size = _band.size
	var f: float = float(world.focal) * world._s
	var mid: Vector2 = world._o + world.pic * 0.5 * world._s
	var off: Vector2 = _band.get_center() - mid
	_cam.set_frustum(0.5 * _band.size.y / f, Vector2(off.x, -off.y) * 0.5 / f, 0.5, 140.0)
	var a: Vector2 = (_band.position - world._o) / (world.pic * world._s)
	var b: Vector2 = _band.size / (world.pic * world._s)
	for m in _mats:
		(m as ShaderMaterial).set_shader_parameter("to_pic", Vector4(a.x, a.y, b.x, b.y))


func tick(hues: PackedVector3Array) -> void:
	fit()
	for m in _mats:
		(m as ShaderMaterial).set_shader_parameter("hue", hues)
	if is_visible_in_tree():
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE


# hidden, it keeps no picture in memory
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and _view != null and not is_visible_in_tree():
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_view.size = Vector2i(2, 2)
		_key = ""


class Body extends RefCounted:
	var owner: Control = null
	var kind: String = ""
	var form: Vector4 = Vector4.ZERO         # half its length and width, how high its belly is, how tall it is
	var node: MeshInstance3D = null
	var shade: MeshInstance3D = null
	var fur: MultiMeshInstance3D = null
	var mat: ShaderMaterial = null
	var shade_mat: ShaderMaterial = null
	var fur_mat: ShaderMaterial = null
	var rig: Rig = null
	var p: Vector3 = Vector3.ZERO              # where it is now, which way its nose points, how long it is, and whether it is there at all
	var yaw: float = 0.0
	var big: float = 1.0
	var seen: float = 0.0

	func place(at_p: Vector3, turned: float, size_: float, there: float, lamps: float = 1.0) -> void:
		p = at_p
		yaw = turned
		big = size_
		seen = there
		var on: bool = there > 0.004
		node.visible = on
		shade.visible = on
		if fur != null:
			fur.visible = on
		if not on:
			return
		node.transform = Transform3D(Basis(Vector3.UP, turned).scaled(Vector3.ONE * size_), at_p)
		shade.transform = Transform3D(Basis(Vector3.UP, turned).scaled(Vector3.ONE * size_), at_p + Vector3(0.0, 0.012, 0.0))
		var w: Control = owner.world
		var hz: float = 1.0 - exp(-pow(maxf(w.ahead(at_p) - w.haze_from, 0.0) / w.haze_far, 1.4))
		for m: ShaderMaterial in ([mat, fur_mat] if fur != null else [mat]):
			m.set_shader_parameter("haze", Vector4(w.haze.r, w.haze.g, w.haze.b, hz))
			m.set_shader_parameter("seen", there)
		mat.set_shader_parameter("shine", lamps)
		shade_mat.set_shader_parameter("seen", there * (1.0 - hz))
		if fur != null:
			fur.transform = node.transform

	# another color (for one that is out of sight)
	func dye(tint: Color) -> void:
		for m: ShaderMaterial in ([mat, fur_mat] if fur != null else [mat]):
			m.set_shader_parameter("tint", Vector3(tint.r * tint.r, tint.g * tint.g, tint.b * tint.b))

	# A vehicle `s` units along a way (scene_poster.gd `way`): its front and its rear axle both on it, so it turns as a car does; wheels rolling and
	# steered, and nosing down as it brakes (`push`: how hard it speeds up, below 0 brakes).
	func drive(way: Array, s: float, size_: float, there: float, push: float = 0.0, lamps: float = 1.0) -> void:
		var half: float = 0.29 * size_
		var a: Vector2 = owner.world._spot(way[0], way[1], s - half)
		var b: Vector2 = owner.world._spot(way[0], way[1], s + half)
		var c: Vector2 = owner.world._spot(way[0], way[1], s + half + 0.10)
		var d: Vector2 = owner.world._spot(way[0], way[1], s + half - 0.10)
		var mid: Vector2 = (a + b) * 0.5
		var turned: float = atan2(-(b.y - a.y), b.x - a.x)
		place(Vector3(mid.x, 0.0, mid.y), turned, size_, there, lamps)
		if there <= 0.004:
			return
		mat.set_shader_parameter("roll", fposmod(s / (float(WHEEL.get(kind, 0.09)) * size_), TAU))
		mat.set_shader_parameter("steer", clampf(wrapf(atan2(-(c.y - d.y), c.x - d.x) - turned, -PI, PI), -0.6, 0.6) if kind != "cart" else 0.0)
		mat.set_shader_parameter("lean", clampf(push * 0.016, -0.03, 0.03))
		mat.set_shader_parameter("brake", smoothstep(0.05, 0.5, -push))

	# An animal that has gone `s` units; `pose` tells where it is after any number of units: [Vector3, yaw]. `how`: head (0 up .. 1 down to the grass),
	# look (turning its head, + to its left), nod, wag, gait ("walk" / "trot"), going (0 standing .. 1 on its way)
	func walk(pose: Callable, s: float, size_: float, there: float, how: Dictionary) -> void:
		var now: Array = pose.call(s)
		place(now[0], now[1], size_, there)
		if there <= 0.004:
			return
		rig.lay(pose, s, size_, how)
		mat.set_shader_parameter("bones", rig.bones)
		if fur != null:
			fur_mat.set_shader_parameter("bones", rig.bones)
		shade_mat.set_shader_parameter("feet", PackedVector4Array([Vector4(rig.feet[0].x, rig.feet[0].z, rig.feet[1].x, rig.feet[1].z), Vector4(rig.feet[2].x, rig.feet[2].z, rig.feet[3].x, rig.feet[3].z)]))


# An animal's bones (the numbers are make_bodies.py's JOINTS): laid out each frame from where its feet stand.
class Rig extends RefCounted:
	var bones: Array[Projection] = []
	var feet: PackedVector3Array = PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
	var is_sheep: bool = false
	var j: Dictionary = {}
	var _m: Array[Transform3D] = []

	func setup(kind: String) -> void:
		is_sheep = kind == "sheep"
		if is_sheep:
			j = {"neck": Vector3(0.215, 0.480, 0), "head": Vector3(0.345, 0.560, 0), "f": [Vector3(0.165, 0.300, 0.080), Vector3(0.165, 0.160, 0.080), Vector3(0.165, 0.018, 0.080)],
				"h": [Vector3(-0.235, 0.300, 0.080), Vector3(-0.250, 0.165, 0.080), Vector3(-0.235, 0.018, 0.080)]}
		else:
			j = {"neck": Vector3(0.215, 0.500, 0), "head": Vector3(0.345, 0.560, 0) if kind == "wolf" else Vector3(0.330, 0.620, 0), "tail": Vector3(-0.335, 0.470, 0), "tail2": Vector3(-0.440, 0.350, 0),
				"f": [Vector3(0.165, 0.400, 0.062), Vector3(0.120, 0.275, 0.064), Vector3(0.150, 0.130, 0.062), Vector3(0.158, 0.020, 0.062)],
				"h": [Vector3(-0.235, 0.410, 0.058), Vector3(-0.175, 0.285, 0.066), Vector3(-0.300, 0.165, 0.062), Vector3(-0.268, 0.020, 0.062)]}
		bones.resize(18)
		_m.resize(18)
		for i in 18:
			bones[i] = Projection.IDENTITY
			_m[i] = Transform3D.IDENTITY

	static func about(q: Vector3, b: Basis) -> Transform3D:
		return Transform3D(b, q - b * q)

	# the bone that lay from a to b now lies from a2 toward b2
	static func bone(a: Vector3, b: Vector3, a2: Vector3, b2: Vector3) -> Transform3D:
		var r: Basis = Basis(Quaternion((b - a).normalized(), (b2 - a2).normalized()))
		return Transform3D(r, a2 - r * a)

	# the joint between a and c, `l1` from a and `l2` from c, bent toward `way_`
	static func joint(a: Vector3, c: Vector3, l1: float, l2: float, way_: Vector3) -> Vector3:
		var d: Vector3 = c - a
		var n: float = clampf(d.length(), absf(l1 - l2) + 0.002, l1 + l2 - 0.0005)
		var u: Vector3 = d.normalized()
		var x: float = (l1 * l1 - l2 * l2 + n * n) / (2.0 * n)
		var side: Vector3 = (way_ - u * way_.dot(u)).normalized()
		return a + u * x + side * sqrt(maxf(l1 * l1 - x * x, 0.0))

	func lay(pose: Callable, s: float, size_: float, how: Dictionary) -> void:
		var trot: bool = str(how.get("gait", "walk")) == "trot"
		var going: float = float(how.get("going", 1.0))
		var round_: float = float(how.get("stride", 0.44 if is_sheep else (0.74 if trot else 0.62))) * size_        # what one round of the legs covers
		var duty: float = 0.52 if trot else 0.64
		var up: float = (0.085 if trot else 0.055) * going * (0.7 if is_sheep else 1.0)
		var phases: Array = [0.0, 0.5, 0.5, 0.0] if trot else [0.25, 0.75, 0.0, 0.5]           # right front, left front, right hind, left hind (right: +z)
		var now: Array = pose.call(s)
		var inv: Transform3D = Transform3D(Basis(Vector3.UP, float(now[1])).scaled(Vector3.ONE * size_), now[0]).affine_inverse()
		var u0: float = s / round_
		var bob: float = (0.012 * cos(u0 * TAU * 2.0) if trot else 0.006 * cos(u0 * TAU * 2.0 + 0.6)) * going
		# its back bends the way it turns
		var ahead: Array = pose.call(s + 0.45 * size_)
		var bend: float = clampf(wrapf(float(ahead[1]) - float(now[1]), -PI, PI) * 0.55, -0.35, 0.35)
		var down: float = float(how.get("head", 0.0))
		var base: Transform3D = Transform3D(Basis(Vector3.BACK, 0.012 * sin(u0 * TAU * 2.0) * going - (0.07 * down if is_sheep else 0.0)), Vector3(0.0, bob - (0.018 * down if is_sheep else 0.026), 0.0))
		_m[0] = base
		var chest: Transform3D = base * about(Vector3(-0.02, 0.44, 0.0), Basis(Vector3.UP, bend * 0.5))
		var tilt: float = float(how.get("look", 0.0))
		if is_sheep:
			# its neck is a piece of its own, half of it in the fleece while the head is up and drawn out as it goes down
			var na: Vector3 = Vector3(0.090, 0.395, 0.0)
			var nb: Vector3 = Vector3(0.325, 0.545, 0.0)
			var turn: Basis = Basis(Vector3.UP, tilt * 0.6)
			var a: float = lerpf(0.569, -0.86, down)
			var root: Vector3 = na.lerp(Vector3(0.215, 0.425, 0.0), down)
			var b2: Vector3 = root + Vector3(cos(a), sin(a), 0.0) * na.distance_to(nb)
			b2 = Vector3(root.x, 0.0, 0.0) + turn * (b2 - Vector3(root.x, 0.0, 0.0))
			_m[1] = base * bone(na, nb, root, b2)
			_m[2] = base * Transform3D(turn * Basis(Vector3.BACK, -0.82 * down + float(how.get("nod", 0.0))), b2) * Transform3D(Basis.IDENTITY, -nb)
		else:
			_m[1] = chest
			var low: Basis = Basis(Vector3.UP, bend * 0.5 + tilt * 0.45) * Basis(Vector3.BACK, -0.75 * down + 0.03 * sin(u0 * TAU * 2.0 + 1.0) * going)
			var neck: Transform3D = chest * about(j["neck"], low)
			_m[2] = neck
			_m[3] = neck * about(j["head"], Basis(Vector3.UP, tilt * 0.55) * Basis(Vector3.BACK, 0.62 * down + float(how.get("nod", 0.0))))
			var wag: float = float(how.get("wag", 0.0))
			var lift: float = float(how.get("tail", 0.0))
			_m[4] = base * about(j["tail"], Basis(Vector3.UP, wag * 0.5 - bend * 0.4) * Basis(Vector3.BACK, -lift * 0.7))
			_m[5] = _m[4] * about(j["tail2"], Basis(Vector3.UP, wag * 0.6) * Basis(Vector3.BACK, -lift * 0.8 + 0.06 * sin(u0 * TAU * 2.0) * going))
		for i in 4:
			var front: bool = i < 2
			var side: Vector3 = Vector3(1.0, 1.0, 1.0 if i % 2 == 0 else -1.0)
			var rest: Array = j["f" if front else "h"]
			var q: PackedVector3Array = PackedVector3Array()
			for r: Vector3 in rest:
				q.append(r * side)
			var foot: Vector3 = q[q.size() - 1]
			# where this foot stands, or is on its way to
			var u: float = u0 + float(phases[i])
			var n: float = floorf(u)
			var f: float = u - n
			var stand: Vector3 = _spot(pose, (n + duty * 0.5 - float(phases[i])) * round_, foot, size_)
			var lift_: float = 0.0
			var fold: float = 0.0
			if f > duty:
				var e: float = (f - duty) / (1.0 - duty)
				var next: Vector3 = _spot(pose, (n + 1.0 + duty * 0.5 - float(phases[i])) * round_, foot, size_)
				stand = stand.lerp(next, e * e * (3.0 - 2.0 * e))
				lift_ = up * sin(PI * e) * (1.0 if front else 0.8)
				fold = sin(PI * minf(e * 1.25, 1.0)) * going
			else:
				fold = -0.0
			var g: Vector3 = inv * stand + Vector3(0.0, foot.y + lift_, 0.0)
			feet[i] = Vector3(g.x, 0.0, g.z)
			var hip: Vector3 = (chest if front and not is_sheep else base) * q[0]
			hip += Vector3(clampf((g.x - foot.x) * 0.42, -0.09, 0.09), 0.0, 0.0)            # (the shoulder and the haunch swing with the leg)
			if is_sheep:
				var k: Vector3 = joint(hip, g, q[0].distance_to(q[1]) + 0.004, q[1].distance_to(q[2]) + 0.004, Vector3(1.0 if front else -1.0, 0.0, 0.0))
				_m[3 + 2 * i] = bone(q[0], q[1], hip, k)
				_m[4 + 2 * i] = bone(q[1], q[2], k, g)
			else:
				var back: float = clampf((foot.x - g.x) * 1.6, -0.15, 0.5) * (0.6 if f < duty else 1.0)       # (the heel comes up as the leg trails)
				var rise: Vector3 = Basis(Vector3.BACK, -(back + fold * (1.25 if front else 0.55))) * (q[2] - q[3])
				var w: Vector3 = g + rise
				var most: float = q[0].distance_to(q[1]) + q[1].distance_to(q[2]) - 0.003
				if hip.distance_to(w) > most:
					w = hip + (w - hip).normalized() * most
				var k2: Vector3 = joint(hip, w, q[0].distance_to(q[1]), q[1].distance_to(q[2]), Vector3(-1.0 if front else 1.0, 0.0, 0.0))
				_m[6 + 3 * i] = bone(q[0], q[1], hip, k2)
				_m[7 + 3 * i] = bone(q[1], q[2], k2, w)
				_m[8 + 3 * i] = bone(q[2], q[3], w, g if hip.distance_to(g + rise) <= most else w - rise)
		for i in 18:
			bones[i] = Projection(_m[i])

	static func _spot(pose: Callable, s: float, foot: Vector3, size_: float) -> Vector3:
		var at_: Array = pose.call(s)
		return (at_[0] as Vector3) + Basis(Vector3.UP, float(at_[1])) * (Vector3(foot.x, 0.0, foot.z) * size_)


# DETOUR'S MONSTER: a round shaggy body on two short legs (make_bodies.py `make_monster`, the same bones: 0 the body, 1 / 2 the feet, 3 / 4 the arms,
# 5 the eyelids, 6 / 7 the eyes). It waddles: each foot stands still in the world until it is lifted, the body leaning over the one that stands.
# `how`: going (0 standing .. 1 walking), halt (where along its way it will stand: both feet are on the ground there), look (turning its body, + to its left),
# gaze (Vector2: its eyes, + to its left / up), lids (0 sulky, + open wide, -1 shut), arms (0 hanging .. 1 thrown up), squash (- stretched, + sunk down)
class Biped extends Rig:
	const EYE: Vector3 = Vector3(0.262, 0.715, 0.148)
	const FOOT: Vector3 = Vector3(0.05, 0.0, 0.175)
	const SHOULDER: Vector3 = Vector3(0.02, 0.570, 0.340)
	const STRIDE: float = 0.66                 # what one round of its two legs covers
	const DUTY: float = 0.60

	func setup(_kind: String) -> void:
		bones.resize(18)
		_m.resize(18)
		for i in 18:
			bones[i] = Projection.IDENTITY
			_m[i] = Transform3D.IDENTITY

	func lay(pose: Callable, s: float, size_: float, how: Dictionary) -> void:
		var going: float = float(how.get("going", 1.0))
		var round_: float = STRIDE * size_
		var from: float = float(how.get("halt", 0.0)) - 0.05 * round_          # (there one foot has just come down and the other is still on the ground)
		var u0: float = (s - from) / round_
		var now: Array = pose.call(s)
		var inv: Transform3D = Transform3D(Basis(Vector3.UP, float(now[1])).scaled(Vector3.ONE * size_), now[0]).affine_inverse()
		for i in 2:
			var side: Vector3 = Vector3(1.0, 1.0, 1.0 if i == 0 else -1.0)
			var phase: float = 0.5 * float(i)
			var u: float = u0 + phase
			var n: float = floorf(u)
			var f: float = u - n
			var foot: Vector3 = FOOT * side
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
				up = 0.115 * sin(PI * e)
				tip = 0.45 * sin(TAU * e) * (1.0 - e * 0.4)
			var g: Vector3 = inv * stand
			feet[i] = Vector3(g.x, 0.0, g.z)
			feet[i + 2] = feet[i]
			var b: Basis = Basis(Vector3.UP, wrapf(turned - float(now[1]), -PI, PI)) * Basis(Vector3.BACK, -tip)
			_m[1 + i] = Transform3D(b, Vector3(g.x, clampf(g.y, -0.10, 0.06) + up, g.z) - b * foot)       # (going down steps, a foot stays by its body)
		# the body over whichever foot stands (the right one, +z, in the middle of its stand at 0.3)
		var over: float = cos((u0 - DUTY * 0.5) * TAU) * going
		var sunk: float = float(how.get("squash", 0.0))
		var hop: float = float(how.get("hop", 0.0))
		var turn: float = float(how.get("look", 0.0)) + 0.10 * sin((u0 - DUTY * 0.5) * TAU) * going
		var lean: Basis = Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, 0.085 * over) * Basis(Vector3.BACK, -0.05 * going)
		var base: Transform3D = Transform3D(lean.scaled_local(Vector3(1.0 + 0.45 * sunk, 1.0 - sunk, 1.0 + 0.45 * sunk)), Vector3(0.0, 0.022 * absf(over) * going, 0.030 * over))
		base = Transform3D(Basis.IDENTITY, Vector3(0.0, hop, 0.0)) * about(Vector3(0.0, 0.30, 0.0), Basis(Vector3.RIGHT, float(how.get("tilt", 0.0)))) * base
		for i in 2:
			_m[1 + i].origin.y += hop * (0.8 if i == 0 else 0.9)
		_m[0] = base
		var thrown: float = float(how.get("arms", 0.0))
		var scratch: Vector2 = how.get("scratch", Vector2.ZERO)        # how far its right hand is up at its head; the rubbing
		for i in 2:
			var z: float = 1.0 if i == 0 else -1.0
			var at_: Vector3 = SHOULDER * Vector3(1.0, 1.0, z)
			var up_: float = 2.0 * thrown
			var swing: float = (0.50 + 0.35 * float(how.get("glad", 0.0))) * over * z * going * (1.0 - thrown) + 0.5 * thrown
			if i == 0:
				up_ = lerpf(up_, 2.92 + 0.13 * scratch.y, scratch.x)
				swing = lerpf(swing, 0.16 - 0.14 * scratch.y, scratch.x)
			_m[3 + i] = base * about(at_, Basis(Vector3.RIGHT, -z * up_) * Basis(Vector3.BACK, swing))
		var lids: float = float(how.get("lids", 0.0))
		# each lid is a cap on its eye, its edge sculpted slanting down to the middle (a scowl); `brows` rolls each one: 0 the scowl, 0.42 level, more: asking
		var brows: Vector2 = how.get("brows", Vector2.ZERO)
		var uneven: float = float(how.get("quizzical", 0.0))                # one brow up, the other down
		for i in 2:
			var z: float = 1.0 if i == 0 else -1.0
			var open_: float = lids + uneven * z * (0.45 if lids > -0.5 else 0.0)
			_m[5 + 3 * i] = base * about(EYE * Vector3(1.0, 1.0, z), Basis(Vector3.BACK, open_ * (0.75 if open_ > 0.0 else 1.05)) * Basis(Vector3.RIGHT, z * (brows.x if i == 0 else brows.y)))
		var gaze: Vector2 = how.get("gaze", Vector2.ZERO)
		for i in 2:
			_m[6 + i] = base * about(EYE * Vector3(1.0, 1.0, 1.0 if i == 0 else -1.0), Basis(Vector3.UP, gaze.x) * Basis(Vector3.BACK, gaze.y))
		var smile: float = float(how.get("smile", 0.0))        # 0 its sulky arch .. 1 a grin
		_m[9] = base * Transform3D(Basis.IDENTITY, Vector3(-0.015, 0.155, 0.0) * smile)
		_m[10] = base * Transform3D(Basis.IDENTITY, Vector3(0.012, -0.060, 0.0) * smile)
		for i in 11:
			bones[i] = Projection(_m[i])
