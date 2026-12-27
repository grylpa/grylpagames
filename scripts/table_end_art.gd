extends RefCounted
# Loaded by path (BucketStage's TableEndArt), so there is no class_name.

# THE NEAR END OF THE POOL TABLE in Pockets (bucketmadness), real 3-D rendered ONCE (2026-12-24; the author: "the pockets are
# 3d wrong. they look like frontal holes where they should actually be horizontal holes (but seen from an angle)"). They
# were dark ellipses drawn over a flat band of wood, and the felt, drawn on top, hid their far half: what was left was
# half a disc cut into the FRONT of a board. Now the rail has a flat TOP you look down on and a front board under it, and
# the pockets are holes going down through the top: the far wall shows inside them (cloth, slate, leather, then dark),
# a raised rim runs round them -- leather at the corners, brass in the middle -- and the front board is whole.
#
# THE CAMERA IS THE FELT'S. The felt is a trapezoid (scripts/chute_view.gd): its widths and height give the eye's height
# over the table; FLAT (how much a circle lying on the table is flattened at its near edge) gives the distance. A level
# camera with a shifted frustum, so everything upright stays upright. project() is the same projection in numbers.
#
# World units: the near edge is WIDTH wide, the felt is y = 0, its near edge z = 0, toward the player is +z.

const WIDTH: float = 10.0
const FLAT: float = 0.55
const TOP: float = 0.10            # the rail's top over the felt
const DEPTH: float = 1.10          # the rail's top, from the felt to the front
const FRONT: float = 0.40          # the front board, down from the top
const HOLE_Z: float = 0.30         # the holes' centers: half in the cloth's edge, half in the rail
const FLOOR: float = -0.26          # where a hole has gone black (any lower, it showed under the front board)
const RIM: float = 0.105           # the raised rim round a hole

var ws: float = 0.0                # the felt's near width in canvas units
var eye_h: float = 0.0
var eye_z: float = 0.0
var hole_r: float = 0.56           # world units

static var _made: Dictionary = {}  # key -> Texture2D (null while it renders)

# The table as it lies on the screen: near and far width and height of the felt; the pockets' radius, canvas units.
func fit(near_w: float, far_w: float, height: float, radius: float) -> void:
	ws = maxf(near_w, 1.0)
	eye_h = WIDTH * height / maxf(near_w - far_w, 1.0)
	eye_z = eye_h / FLAT
	hole_r = radius * WIDTH / ws

# A world point -> canvas units, from the middle of the felt's near edge.
func project(p: Vector3) -> Vector2:
	var k: float = (ws / WIDTH) * eye_z / (eye_z - p.z)
	return Vector2(p.x * k, (eye_h - p.y) * k - eye_h * ws / WIDTH)

func hole(idx: int) -> Vector3:
	var x: float = WIDTH * 0.5 - hole_r * 1.36
	return Vector3([-x, 0.0, x][idx], TOP, HOLE_Z)

# A true circle far to the side of a wide view comes out LEANING, and a leaning pocket read as a tilted one: a corner hole
# is slid along the rail with its depth, enough to take off most of that lean (x moves `lean` for each unit of z).
func lean(idx: int) -> float:
	return -0.65 * hole(idx).x / eye_z

# A point `out` hole-radii from hole idx's middle, at angle a (0 = right, PI / 2 = toward the player), y over the felt.
func around(idx: int, a: float, out: float, y: float) -> Vector3:
	var h: Vector3 = hole(idx)
	var dz: float = sin(a) * hole_r * out
	return Vector3(h.x + cos(a) * hole_r * out + lean(idx) * dz, y, h.z + dz)

# The picture's place, from the middle of the felt's near edge: from over the rims' far side to under the front board.
func frame() -> Rect2:
	var top: float = project(Vector3(0.0, TOP + 0.1, HOLE_Z - hole_r - RIM * 2.0)).y - 6.0
	var bottom: float = bottom_y() + 3.0
	var half: float = project(Vector3(WIDTH * 0.5 + 0.12, 0.0, DEPTH + 0.1)).x + 2.0
	return Rect2(-half, top, half * 2.0, bottom - top)

func bottom_y() -> float:
	return project(Vector3(0.0, TOP - FRONT, DEPTH + 0.03)).y

# The picture, or null until it is rendered. `sharp`: screen pixels a canvas unit.
func texture(host: Node, sharp: float) -> Texture2D:
	var key: String = "%d %d %d %d %.2f" % [roundi(ws), roundi(eye_h * 100.0), roundi(eye_z * 100.0), roundi(hole_r * 1000.0), sharp]
	if not _made.has(key):
		if not host.is_inside_tree() or DisplayServer.get_name() == "headless":
			return null
		_made[key] = null
		var rn: _Renderer = _Renderer.new()
		rn.art = self
		rn.key = key
		rn.made = _made
		rn.sharp = sharp
		host.add_child(rn)
	return _made[key]

class _Renderer extends Node:
	var art: RefCounted = null         # the table end being drawn
	var made: Dictionary = {}          # where the finished picture goes (the script's own _made)
	var key: String = ""
	var sharp: float = 1.0
	var _vp: SubViewport = null
	var _holes: Array = []
	var _leans: Array = []
	var _basis: Basis = Basis.IDENTITY     # the leaning of the pocket being built

	func _ready() -> void:
		var fr: Rect2 = art.frame()
		var px: Vector2i = Vector2i(maxi(8, roundi(fr.size.x * sharp)), maxi(8, roundi(fr.size.y * sharp)))
		_vp = SubViewport.new()
		_vp.size = px * 2                       # twice the size, then halved: every edge smooth
		_vp.own_world_3d = true
		_vp.transparent_bg = true
		_vp.msaa_3d = Viewport.MSAA_4X
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(_vp)
		_camera(fr)
		_lights()
		for i in 3:
			var h: Vector3 = art.hole(i)
			_holes.append(Vector3(h.x, h.z, art.hole_r))
			_leans.append(art.lean(i))
		_build()
		for _k in 3:
			await RenderingServer.frame_post_draw
		if not is_inside_tree():
			made.erase(key)
			queue_free()
			return
		var img: Image = _vp.get_texture().get_image()
		img.resize(px.x, px.y, Image.INTERPOLATE_LANCZOS)
		made[key] = ImageTexture.create_from_image(img)
		queue_free()

	# If the level goes away while this renders, the next one must start it again.
	func _exit_tree() -> void:
		if made.get(key, null) == null:
			made.erase(key)

	func _camera(fr: Rect2) -> void:
		var cam: Camera3D = Camera3D.new()
		cam.near = 0.5
		cam.far = 200.0
		cam.keep_aspect = Camera3D.KEEP_HEIGHT
		# canvas units -> units on the near plane: at the felt's near edge one world unit is ws / WIDTH canvas units
		var to_near: float = (WIDTH / art.ws) * cam.near / art.eye_z
		var horizon: float = -art.eye_h * art.ws / WIDTH           # the eye's level, from the felt's near edge
		cam.set_frustum(fr.size.y * to_near, Vector2(0.0, -(fr.get_center().y - horizon) * to_near), cam.near, cam.far)
		cam.position = Vector3(0.0, art.eye_h, art.eye_z)
		_vp.add_child(cam)
		cam.current = true

	func _lights() -> void:
		var we: WorldEnvironment = WorldEnvironment.new()
		var e: Environment = Environment.new()
		e.background_mode = Environment.BG_CLEAR_COLOR
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.80, 0.66, 0.54)
		e.ambient_light_energy = 0.42
		e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		we.environment = e
		_vp.add_child(we)
		# the lamp hangs over the table, beyond the rail: the top is lit, the front board is in its own shade
		var key_l: DirectionalLight3D = DirectionalLight3D.new()
		key_l.rotation_degrees = Vector3(-74.0, 168.0, 0.0)
		key_l.light_color = Color(1.0, 0.91, 0.74)
		key_l.light_energy = 1.55
		key_l.light_specular = 0.25
		_vp.add_child(key_l)
		# a low warm light from the player's side, for the front board's moldings
		var fill: DirectionalLight3D = DirectionalLight3D.new()
		fill.rotation_degrees = Vector3(-28.0, -32.0, 0.0)
		fill.light_color = Color(1.0, 0.80, 0.58)
		fill.light_energy = 0.38
		fill.light_specular = 0.12
		_vp.add_child(fill)

	func _mat(kind: int) -> ShaderMaterial:
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = preload("res://scripts/table_end.gdshader")
		m.set_shader_parameter("kind", kind)
		m.set_shader_parameter("holes", PackedVector3Array(_holes))
		m.set_shader_parameter("leans", PackedFloat32Array(_leans))
		return m

	func _std(col: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
		var m: StandardMaterial3D = StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = rough
		m.metallic = metal
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		return m

	func _put(mesh: Mesh, m: Material, at: Vector3 = Vector3.ZERO) -> MeshInstance3D:
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = m
		mi.transform = Transform3D(_basis, at)
		_vp.add_child(mi)
		return mi

	func _build() -> void:
		var hw: float = WIDTH * 0.5 + 0.10
		# the cushion: cloth rising from the felt to the rail
		_put(_extrude([Vector2(-0.17, 0.0), Vector2(-0.13, 0.055), Vector2(-0.05, 0.088), Vector2(0.02, 0.092)], hw, 0.0, 0.9), _mat(1))
		# the rail: its flat top, a rounded nose, then the front board with a groove and a bead along its foot
		var prof: Array = [Vector2(0.0, TOP), Vector2(DEPTH - 0.12, TOP)]
		for k in 7:
			var a: float = PI * 0.5 * (1.0 - float(k + 1) / 7.0)
			prof.append(Vector2(DEPTH - 0.12 + cos(a) * 0.12, TOP - 0.12 + sin(a) * 0.12))
		_put(_extrude(prof, hw, 0.0, 0.95), _mat(0))
		var low: float = TOP - FRONT
		var board: Array = [Vector2(DEPTH, TOP - 0.12), Vector2(DEPTH - 0.035, TOP - 0.135), Vector2(DEPTH - 0.035, low + 0.13),
			Vector2(DEPTH - 0.06, low + 0.115), Vector2(DEPTH - 0.06, low + 0.095)]
		for k2 in 9:
			var a2: float = PI * (0.5 - float(k2) / 8.0)
			board.append(Vector2(DEPTH - 0.02 + cos(a2) * 0.045, low + 0.045 + sin(a2) * 0.045))
		_put(_extrude(board, hw, 1.05, 2.0), _mat(0))
		# pearl diamonds let into the top, and a cube of blue chalk left on it
		for x: float in [-3.1, -2.05, -1.05, 1.05, 2.05, 3.1]:
			_put(_flat_diamond(0.062, 0.105), _std(Color(0.95, 0.92, 0.84), 0.2), Vector3(x, TOP + 0.004, DEPTH * 0.62))
		var cs: float = 0.17
		var cube: BoxMesh = BoxMesh.new()
		cube.size = Vector3(cs, cs * 0.85, cs)
		var chalk: MeshInstance3D = _put(cube, _std(Color(0.24, 0.45, 0.78), 0.95), Vector3(2.62, TOP + cs * 0.425, DEPTH * 0.40))
		chalk.rotation_degrees.y = 24.0
		_put(_ring(0.0, 0.055, 0.0, 0.0, Vector2.ZERO), _std(Color(0.12, 0.26, 0.52), 1.0), Vector3(2.62, TOP + cs * 0.85 + 0.003, DEPTH * 0.40))
		_put(_flat_shadow(0.17), _shadow_mat(), Vector3(2.60, TOP + 0.003, DEPTH * 0.44))
		for i in 3:
			_basis = Basis(Vector3.RIGHT, Vector3.UP, Vector3(float(_leans[i]), 0.0, 1.0))
			_pocket(Vector3(art.hole(i).x, 0.0, HOLE_Z), art.hole_r, i == 1)

	# One pocket: the wall going down, the dark at the foot of it, the rim round it.
	func _pocket(at: Vector3, r: float, is_brass: bool) -> void:
		_put(_wall(r), _mat(2), at)
		_put(_ring(0.0, r, FLOOR, FLOOR, Vector2.ZERO), _flat_black(), at)
		var m: StandardMaterial3D = _std(Color(0.80, 0.58, 0.24), 0.28, 0.75) if is_brass else _std(Color(0.27, 0.145, 0.070), 0.52)
		_put(_rim(r), m, at)
		# where the rim meets the wood and the cloth: a soft line of shade, so it sits ON them
		_put(_contact(r + RIM, r + RIM + 0.11), _shadow_mat(), at)
		if is_brass:
			for a: float in [0.16, 0.38, 0.62, 0.84]:           # the screws that hold the plate, on the rail's side
				var d: Vector3 = Vector3(cos(a * PI), 0.0, sin(a * PI)) * (r + RIM * 0.5)
				_put(_ring(0.0, 0.020, 0.0, 0.0, Vector2.ZERO), _std(Color(0.30, 0.19, 0.07), 0.5, 0.4), at + _basis * d + Vector3(0.0, _rim_y(a * PI) + 0.004, 0.0))
		else:
			for k in 26:                                          # the leather's stitches
				var a2: float = TAU * float(k) / 26.0
				var q: MeshInstance3D = _put(_flat_diamond(0.012, 0.034), _std(Color(0.80, 0.66, 0.44), 0.8),
					at + _basis * Vector3(cos(a2) * (r + RIM * 0.52), _rim_y(a2) + 0.004, sin(a2) * (r + RIM * 0.52)))
				q.transform.basis = _basis * Basis(Vector3.UP, -a2)

	func _flat_black() -> StandardMaterial3D:
		var m: StandardMaterial3D = _std(Color(0.0, 0.0, 0.0), 1.0)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		return m

	func _shadow_mat() -> StandardMaterial3D:
		var m: StandardMaterial3D = _flat_black()
		m.albedo_color = Color.WHITE
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		return m

	# The rim's top: a little lower over the cloth than over the rail (z = sin a), and that slowly -- a quick step down
	# dented its far edge.
	func _rim_y(a: float) -> float:
		return lerpf(TOP + 0.015, TOP + 0.055, smoothstep(-1.0, 0.2, sin(a)))

	# Quads of a surface over (u around / along, v across), with smooth normals from the points themselves.
	func _surface(nu: int, nv: int, at: Callable, uv: Callable, tint: Callable = Callable()) -> ArrayMesh:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in nu + 1:
			for j in nv + 1:
				var u: float = float(i) / float(nu)
				st.set_uv(uv.call(u, j))
				if tint.is_valid():
					st.set_color(tint.call(u, j))
				st.set_smooth_group(0)
				st.add_vertex(at.call(u, j))
		for i in nu:
			for j in nv:
				var a: int = i * (nv + 1) + j
				var b: int = a + nv + 1
				for idx: int in [a, a + 1, b, b, a + 1, b + 1]:
					st.add_index(idx)
		st.generate_normals()
		return st.commit()

	# A profile of (z, y) points drawn out along x. UV.y runs v0..v1 down the profile (the wood's grain lies along it, and
	# the shader cuts the holes only where it is under 1).
	func _extrude(prof: Array, hw: float, v0: float, v1: float) -> ArrayMesh:
		var run: Array = [0.0]
		for i in range(1, prof.size()):
			run.append(float(run[i - 1]) + (prof[i] as Vector2).distance_to(prof[i - 1]))
		var total: float = maxf(float(run[run.size() - 1]), 0.001)
		return _surface(8, prof.size() - 1,
			func(u: float, j: int) -> Vector3: return Vector3(lerpf(-hw, hw, u), (prof[j] as Vector2).y, (prof[j] as Vector2).x),
			func(u: float, j: int) -> Vector2: return Vector2(u, lerpf(v0, v1, float(run[j]) / total)))

	func _wall(r: float) -> ArrayMesh:
		return _surface(64, 16,
			func(u: float, j: int) -> Vector3:
				var y: float = lerpf(_rim_y(u * TAU) - 0.01, FLOOR, float(j) / 16.0)
				return Vector3(cos(u * TAU) * r, y, sin(u * TAU) * r),
			func(u: float, j: int) -> Vector2: return Vector2(u, float(j) / 16.0))

	# The rim: a rounded band from inside the hole's edge, over, and down to the wood or the cloth.
	func _rim(r: float) -> ArrayMesh:
		return _surface(72, 10,
			func(u: float, j: int) -> Vector3:
				var a: float = u * TAU
				var t: float = PI * (1.0 - float(j) / 10.0)
				var rr: float = r + RIM * 0.5 + cos(t) * RIM * 0.5
				var base: float = _rim_y(a) - 0.055
				var y: float = base + pow(maxf(sin(t), 0.0), 0.6) * 0.055 - (0.10 if j == 0 else ((0.02 if sin(a) * rr + HOLE_Z > 0.05 else 0.075) if j == 10 else 0.0))
				return Vector3(cos(a) * rr, y, sin(a) * rr),
			func(u: float, j: int) -> Vector2: return Vector2(u, float(j) / 10.0))

	func _contact(r0: float, r1: float) -> ArrayMesh:
		return _surface(64, 1,
			func(u: float, j: int) -> Vector3:
				var a: float = u * TAU
				var rr: float = r0 - 0.02 if j == 0 else r1
				# on the wood over the rail, on the cloth beyond it
				var y: float = TOP + 0.003 if sin(a) * rr + HOLE_Z > 0.0 else 0.004
				return Vector3(cos(a) * rr, y, sin(a) * rr),
			func(u: float, j: int) -> Vector2: return Vector2(u, float(j)),
			func(_u: float, j: int) -> Color: return Color(0, 0, 0, 0.55 if j == 0 else 0.0))

	# A flat ring or disc lying down.
	func _ring(r0: float, r1: float, y0: float, y1: float, off: Vector2) -> ArrayMesh:
		return _surface(40, 1,
			func(u: float, j: int) -> Vector3:
				var rr: float = r0 if j == 0 else r1
				return Vector3(cos(u * TAU) * rr + off.x, y0 if j == 0 else y1, sin(u * TAU) * rr + off.y),
			func(u: float, j: int) -> Vector2: return Vector2(u, float(j)))

	func _flat_shadow(r: float) -> ArrayMesh:
		return _surface(28, 1,
			func(u: float, j: int) -> Vector3: return Vector3(cos(u * TAU) * r * float(j) * 1.1, 0.0, sin(u * TAU) * r * float(j)),
			func(u: float, j: int) -> Vector2: return Vector2(u, float(j)),
			func(_u: float, j: int) -> Color: return Color(0, 0, 0, 0.6 if j == 0 else 0.0))

	func _flat_diamond(rx: float, rz: float) -> ArrayMesh:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_normal(Vector3.UP)
		for v: Vector3 in [Vector3(0, 0, -rz), Vector3(rx, 0, 0), Vector3(0, 0, rz), Vector3(0, 0, -rz), Vector3(0, 0, rz), Vector3(-rx, 0, 0)]:
			st.add_vertex(v)
		return st.commit()
