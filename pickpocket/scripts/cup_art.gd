extends Node

# THE HUSTLER'S CUP, a real turned shape in spun copper (2026-12-24), rendered ONCE per size into a picture shell_table.gd
# draws for every cup -- they are identical on purpose (see there), and nothing is rendered while they move. (Painted as
# strips and ovals its closed base never looked right: an open mouth, a glowing rim, a paper disc.)
#
# Units: the cup is 1 high; its picture is `FRAME` of those, the middle of its rim on the table at the picture's `FOOT`.

const COPPER: Shader = preload("res://pickpocket/scripts/cup_copper.gdshader")
const FRAME: Vector2 = Vector2(1.30, 1.40)
const FOOT: Vector2 = Vector2(0.65, 1.18)

var texture: Texture2D = null
var _vp: SubViewport = null

# rim, top: their radii; tilt: how open an oval a circle lying flat is seen as; px: the cup's height in screen pixels
func render(rim: float, top: float, tilt: float, px: float) -> void:
	if _vp == null:
		_vp = SubViewport.new()
		_vp.own_world_3d = true
		_vp.transparent_bg = true
		_vp.msaa_3d = Viewport.MSAA_8X
		add_child(_vp)
		var cam: Camera3D = Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = FRAME.y
		var down: float = asin(tilt)
		cam.rotation = Vector3(-down, 0, 0)
		# heights are not to look shortened by the tilt: the cup is made taller by as much
		cam.position = cam.basis.y * (FOOT.y - FRAME.y * 0.5) + cam.basis.z * 6.0
		_vp.add_child(cam)
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = _turn(_profile(rim, top, 1.0 / cos(down)))
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = COPPER
		mi.material_override = m
		_vp.add_child(mi)
		texture = _vp.get_texture()
	_vp.size = Vector2i((FRAME * px).ceil())
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE

# The outline from the middle of the closed base, over its rounded edge, down the side, over two beads, to the rolled rim.
func _profile(rim: float, top: float, tall: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for r: float in [0.0, 0.08, 0.2, 0.4, 0.55, 0.62]:
		pts.append(Vector2(top * r, tall - 0.010 * r * r))            # a hair domed
	for k in 7:                                                        # a shallow turned step in it
		var u: float = float(k) / 6.0
		pts.append(Vector2(top * lerpf(0.64, 0.72, u), tall - 0.004 - 0.012 * smoothstep(0.0, 1.0, u)))
	var e: float = 0.055
	for k in 11:                                                       # the rounded edge
		var a: float = PI * 0.5 * (1.0 - float(k) / 10.0)
		pts.append(Vector2(top - e + cos(a) * e, tall - 0.016 - e + sin(a) * e))
	for k in range(1, 40):
		var y: float = lerpf(tall - 0.016 - e, 0.075, float(k) / 39.0)
		var x: float = lerpf(rim * 0.94, top, y / tall)
		for bead: float in [0.17, 0.235]:
			x += 0.011 * exp(-pow((y - bead) / 0.014, 2.0))
		pts.append(Vector2(x, y))
	for k in 13:                                                       # the rolled rim
		var a2: float = PI * 0.75 - PI * 1.35 * float(k) / 12.0
		pts.append(Vector2(rim * 0.965 + cos(a2) * 0.036, 0.040 + sin(a2) * 0.036))
	return pts

func _turn(line: PackedVector2Array) -> ArrayMesh:
	const ROUND: int = 96
	var vs: PackedVector3Array = PackedVector3Array()
	var ns: PackedVector3Array = PackedVector3Array()
	var ix: PackedInt32Array = PackedInt32Array()
	for i in line.size():
		var d: Vector2 = line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]
		var n: Vector2 = Vector2(-d.y, d.x).normalized()
		if i == 0:
			n = Vector2(0, 1)
		for k in ROUND + 1:
			var a: float = TAU * float(k) / float(ROUND)
			vs.append(Vector3(line[i].x * cos(a), line[i].y, line[i].x * sin(a)))
			ns.append(Vector3(n.x * cos(a), n.y, n.x * sin(a)))
	for i in line.size() - 1:
		for k in ROUND:
			var q: int = i * (ROUND + 1) + k
			ix.append_array([q, q + 1, q + ROUND + 1, q + 1, q + ROUND + 2, q + ROUND + 1])
	var a_m: Array = []
	a_m.resize(Mesh.ARRAY_MAX)
	a_m[Mesh.ARRAY_VERTEX] = vs
	a_m[Mesh.ARRAY_NORMAL] = ns
	a_m[Mesh.ARRAY_INDEX] = ix
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a_m)
	return m
