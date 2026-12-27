extends Node3D

# AN UMBRELLA IN REAL 3-D for the poster's people (street_person.gd): a dome of eight panels stretched between its ribs -- the cloth sags a
# little between them and its edge is cut in shallow curves -- with the game's own prints (agent.gd PRINTS, drawn by street_canopy.gdshader), ribs
# and stretchers under it, a steel shaft, a wooden crook, a tip. The hand is at the origin, the shaft goes up y. The lookout's is clear.

const CANOPY: Shader = preload("res://didi/scripts/street_canopy.gdshader")
const CLEAR: Shader = preload("res://didi/scripts/street_canopy_clear.gdshader")
const RIM_UP: float = 2.70                 # the rim above the hand,
const DOME: float = 0.92                   # and the top above the rim
const PANELS: int = 8
const ACROSS: int = 6                      # squares a panel, across and from top to rim
const DOWN: int = 8

var _skin: ShaderMaterial = null
var _metal: Array = []
static var _meshes: Dictionary = {}        # one canopy for each width

# wide: the radius
func make(canopy: Color, second: Color, print_i: int, clear: bool, wide: float) -> void:
	_skin = ShaderMaterial.new()
	_skin.shader = CLEAR if clear else CANOPY
	_skin.set_shader_parameter("base", canopy)
	if not clear:
		_skin.set_shader_parameter("second", second)
		_skin.set_shader_parameter("print_i", print_i)
	var c: MeshInstance3D = MeshInstance3D.new()
	c.mesh = _dome(wide)
	c.material_override = _skin
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.position.y = RIM_UP
	add_child(c)
	var steel: StandardMaterial3D = _solid(Color(0.62, 0.64, 0.68), 0.30)
	var wood: StandardMaterial3D = _solid(Color(0.42, 0.24, 0.12), 0.40)
	_stick(Vector3(0.0, -0.2, 0.0), Vector3(0.0, RIM_UP + DOME + 0.05, 0.0), 0.045, steel, 8)
	_stick(Vector3(0.0, RIM_UP + DOME, 0.0), Vector3(0.0, RIM_UP + DOME + 0.34, 0.0), 0.05, steel, 8)
	_stick(Vector3(0.0, -0.30, 0.0), Vector3(0.0, 0.34, 0.0), 0.062, wood, 10)
	# the crook
	var last: Vector3 = Vector3(0.0, -0.30, 0.0)
	for k in range(1, 8):
		var a: float = PI * float(k) / 7.0
		var next: Vector3 = Vector3(0.0, -0.30 - 0.17 * sin(a), 0.17 - 0.17 * cos(a))
		_stick(last, next, 0.062, wood, 8)
		last = next
	# the ribs just under the cloth, and the stretchers from a ring on the shaft to their middles
	for i in PANELS:
		var way: Vector3 = Vector3(sin(TAU * i / PANELS), 0.0, cos(TAU * i / PANELS))
		var mid: Vector3 = way * wide * 0.52 + Vector3.UP * (RIM_UP + _rise(0.52) - 0.05)
		_stick(Vector3(0.0, RIM_UP + 0.10, 0.0), mid, 0.018, steel, 4)
		_stick(mid, way * wide * 0.99 + Vector3.UP * (RIM_UP - 0.02), 0.018, steel, 4)

func show_by(k: float) -> void:
	_skin.set_shader_parameter("seen", k)
	for m: StandardMaterial3D in _metal:
		m.albedo_color = Color(m.get_meta("of")) * Color(k, k, k)
		m.metallic_specular = 0.5 * k          # (or its glint is left standing in the dark)

func _solid(c: Color, rough: float) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.set_meta("of", c)
	_metal.append(m)
	return m

func _stick(a: Vector3, b: Vector3, r: float, m: Material, sides: int) -> void:
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = a.distance_to(b)
	cm.radial_segments = sides
	cm.rings = 1
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var y: Vector3 = (b - a).normalized()
	var x: Vector3 = y.cross(Vector3(0.31, 0.2, 0.93)).normalized()
	mi.transform = Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5)

# how high the dome is at a share of its radius: flat at the top, falling faster to the rim
static func _rise(r: float) -> float:
	return DOME * (1.0 - pow(r, 2.1))

# a point of the canopy: i a panel, u across it (0..1), r from the top to the rim (0..1)
static func _at(wide: float, i: int, u: float, r: float) -> Vector3:
	var a0: float = TAU * float(i) / PANELS
	var a1: float = TAU * float(i + 1) / PANELS
	var p0: Vector2 = Vector2(sin(a0), cos(a0))
	var p1: Vector2 = Vector2(sin(a1), cos(a1))
	var taut: float = 4.0 * u * (1.0 - u)                  # 0 at the ribs, 1 in the middle of the panel
	var q: Vector2 = p0.lerp(p1, u) * r * (1.0 - 0.055 * taut * r)          # (cloth is straight between its ribs, its edge cut in)
	return Vector3(q.x * wide, _rise(r) - 0.075 * taut * r * r + 0.03 * taut * r, q.y * wide)

static func _dome(wide: float) -> ArrayMesh:
	if _meshes.has(wide):
		return _meshes[wide]
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in PANELS:
		for ky in DOWN:
			for kx in ACROSS:
				var c: Array = []
				for o: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
					var u: float = (float(kx) + o.x) / ACROSS
					var r: float = (float(ky) + o.y) / DOWN
					var here: Vector3 = _at(wide, i, u, maxf(r, 0.004))
					var du: Vector3 = _at(wide, i, minf(u + 0.02, 1.0), maxf(r, 0.004)) - _at(wide, i, maxf(u - 0.02, 0.0), maxf(r, 0.004))
					var dr: Vector3 = _at(wide, i, u, minf(r + 0.02, 1.0)) - _at(wide, i, u, maxf(r - 0.02, 0.004))
					var n: Vector3 = du.cross(dr).normalized()
					c.append([here, n if n.y > 0.0 else -n, Vector2(u, r), float(i)])
				for v: int in [0, 1, 2, 0, 2, 3]:
					st.set_normal(c[v][1])
					st.set_uv(c[v][2])
					st.set_uv2(Vector2(c[v][3], 0.0))
					st.add_vertex(c[v][0])
	var made: ArrayMesh = st.commit()
	_meshes[wide] = made
	return made
