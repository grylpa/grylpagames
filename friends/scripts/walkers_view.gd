extends Sprite2D

# THE PATH'S PEOPLE IN REAL 3-D: one picture over the poster, rendered from a small world of its own holding a walker_body.gd
# for everyone. The camera is orthographic and level, a hundred of the screen's units to one of its own, so everyone stands
# exactly where the poster puts them. The light is the poster's: a low sun behind them, the evening sky round them.
# No shadows are rendered (the poster draws them on the ground): this runs on phones.

const BODY: GDScript = preload("res://friends/scripts/walker_body.gd")
const UNIT: float = 0.01

var _vp: SubViewport = null
var _cam: Camera3D = null
var _sun: OmniLight3D = null
var _bodies: Array = []
var _strip: Rect2 = Rect2()

# looks: the poster's people, in its order
func build(looks: Array) -> void:
	centered = false
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_2X            # (4x cost a laptop 6 ms a frame over the four views, 2026-12-24)
	_vp.mesh_lod_threshold = 2.0
	add_child(_vp)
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
	env.ambient_light_color = Color(0.95, 0.72, 0.74)
	env.ambient_light_energy = 0.50
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	# the sky in front of them, high and soft
	var sky: DirectionalLight3D = DirectionalLight3D.new()
	sky.rotation_degrees = Vector3(-50, -16, 0)
	sky.light_color = Color(1.0, 0.80, 0.78)
	sky.light_energy = 0.30
	_vp.add_child(sky)
	_sun = OmniLight3D.new()
	_sun.light_color = Color(1.0, 0.76, 0.44)
	_sun.light_energy = 2.4
	_sun.omni_attenuation = 0.25
	_vp.add_child(_sun)
	for lk: Dictionary in looks:
		var b: Node3D = BODY.new()
		_vp.add_child(b)
		b.call("dress", lk)
		_bodies.append(b)
	show_if(true)

func show_if(on: bool) -> void:
	if _vp != null:
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED

# strip: the part of the screen the people can be in; sun: where it stands; hs: a near person's head
func fit(strip: Rect2, sun: Vector2, hs: float) -> void:
	var px: float = clampf(get_viewport().get_final_transform().get_scale().x, 0.5, 4.0)
	var want: Vector2i = Vector2i((strip.size * px).ceil())
	if strip == _strip and _vp.size == want:
		return
	_strip = strip
	_vp.size = want
	position = strip.position
	scale = Vector2.ONE * (strip.size.y / float(want.y))
	_cam.size = strip.size.y * UNIT
	_cam.position = Vector3(strip.get_center().x * UNIT, -strip.get_center().y * UNIT, 30.0)
	_sun.position = Vector3(sun.x, -sun.y + hs * 4.0, -hs * 9.0) * UNIT
	_sun.omni_range = hs * 40.0 * UNIT
	for b: Node3D in _bodies:
		b.call("set_sun", _sun.position)

# i: which body; at: where its feet are; hk: its head's size; near: how far in front (in heads); the rest is pose()'s
func stand(i: int, at: Vector2, hk: float, near: float, p: Dictionary, d: float, wave: float, swing: float) -> void:
	var b: Node3D = _bodies[i]
	b.visible = true
	b.transform = Transform3D(Basis.from_scale(Vector3.ONE * (hk * UNIT)), Vector3(at.x * UNIT, -at.y * UNIT, near * hk * UNIT))
	b.call("pose", p, d, wave, swing)

func hide_all() -> void:
	for b: Node3D in _bodies:
		b.visible = false
