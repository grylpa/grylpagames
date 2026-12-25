extends Sprite2D

# ONE LANE'S PEOPLE IN REAL 3-D: a picture over that lane's own strip of the street, rendered from a small world of its own
# that holds a passerby_body.gd for every passerby.gd in the lane. The camera is orthographic and level, a hundred of the
# street's units to one of its own, so every body stands exactly where its passerby stands. Who is in front is the lane's
# own order. No shadows are rendered (the ground marks draw theirs): this runs on phones.

const BODY: GDScript = preload("res://pickpocket/scripts/passerby_body.gd")
const UNIT: float = 0.01

var _vp: SubViewport = null
var _cam: Camera3D = null
var _world: Node3D = null
var _bodies: Dictionary = {}           # a passerby's instance id -> its body
var _arm: Node3D = null
var _arm_key: Array = []
var _strip: Rect2 = Rect2()
var _lamps: Array = []

func _ready() -> void:
	centered = false
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_2X            # (4x cost a laptop 6 ms a frame over the four views, 2026-12-24)
	_vp.mesh_lod_threshold = 2.0
	add_child(_vp)
	_world = Node3D.new()
	_vp.add_child(_world)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam.far = 60.0
	_vp.add_child(_cam)
	texture = _vp.get_texture()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var mt: CanvasItemMaterial = CanvasItemMaterial.new()
	mt.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	material = mt
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.60, 0.88)
	env.ambient_light_energy = 0.50
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	# the evening sky, from above and behind the viewer
	var sky: DirectionalLight3D = DirectionalLight3D.new()
	sky.rotation_degrees = Vector3(-48, 12, 0)
	sky.light_color = Color(0.80, 0.84, 1.0)
	sky.light_energy = 0.42
	_vp.add_child(sky)
	visibility_changed.connect(_run)
	_run()

func _run() -> void:
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED

# The strip of the street this lane's people can be in, and the lights that reach them: [place, color, energy, range],
# the place in the street's units with a third number toward the viewer.
func fit(strip: Rect2, lights: Array) -> void:
	var px: float = clampf(get_viewport().get_final_transform().get_scale().x * get_global_transform_with_canvas().get_scale().x / maxf(scale.x, 0.0001), 0.5, 4.0)
	var want: Vector2i = Vector2i((strip.size * px).ceil())
	if strip == _strip and _vp.size == want:
		return
	_strip = strip
	_vp.size = want
	position = strip.position
	scale = Vector2.ONE * (strip.size.y / float(want.y))
	_cam.size = strip.size.y * UNIT
	_cam.position = Vector3(strip.get_center().x * UNIT, -strip.get_center().y * UNIT, 30.0)
	for l: Node in _lamps:
		l.queue_free()
	_lamps.clear()
	for l_v: Array in lights:
		var o: OmniLight3D = OmniLight3D.new()
		var at: Vector3 = l_v[0]
		o.position = Vector3(at.x, -at.y, at.z) * UNIT
		o.light_color = l_v[1]
		o.light_energy = l_v[2]
		o.omni_range = float(l_v[3]) * UNIT
		o.omni_attenuation = 0.7
		_vp.add_child(o)
		_lamps.append(o)

# Bring every body to where its passerby is now. people: the lane's, back to front.
func follow(people: Array) -> void:
	var here: Dictionary = {}
	for who: Node2D in people:
		here[who.get_instance_id()] = true
	for id: int in _bodies.keys():
		if not here.has(id):
			(_bodies[id] as Node).queue_free()
			_bodies.erase(id)
	for i in people.size():
		var who: Node2D = people[i]
		var b: Node3D = _bodies.get(who.get_instance_id())
		if b == null:
			b = BODY.new()
			_world.add_child(b)
			b.call("dress", who)
			_bodies[who.get_instance_id()] = b
		var h: float = who.get("h")
		b.transform = Transform3D(Basis(Vector3(0, 0, 1), -float(who.call("lean_angle"))) * Basis.from_scale(Vector3.ONE * (h / 7.6 * UNIT)),
			Vector3(who.position.x * UNIT, -who.position.y * UNIT, float(i) * 0.24 * h * UNIT))
		b.call("pose", who)

# The arm that reaches in from beyond the edge, nearest of all; no points: none.
func lone_arm(pts: Array = [], h: float = 0.0, coat: Color = Color.WHITE, skin: Color = Color.WHITE) -> void:
	if pts.is_empty():
		if _arm != null:
			_arm.visible = false
		return
	if _arm == null or _arm_key != [coat, skin]:
		if _arm != null:
			_arm.queue_free()
		_arm = BODY.new()
		_world.add_child(_arm)
		_arm.call("dress_arm", coat, skin)
		_arm_key = [coat, skin]
	_arm.visible = true
	_arm.transform = Transform3D(Basis.from_scale(Vector3.ONE * (h / 7.6 * UNIT)), Vector3(0, 0, h * 1.6 * UNIT))
	_arm.call("pose_arm", pts, h)
