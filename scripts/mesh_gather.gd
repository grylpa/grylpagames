extends RefCounted

# MANY SMALL SOLIDS, FEW DRAWS (2026-12-24). A poster's live 3-D is built of hundreds of little boxes, balls and rods, each
# a node with a material of its own -- so each a draw call, on a phone some 15-30 microseconds of its CPU: Whack's poster sent
# 614 of them a frame, Headlights' 473. Nearly all of them never move against their parent. `gather(root, holders)` finds
# those and joins all that share a kind of material into ONE mesh, each piece's color in its corners; the picture is the same.
#
# WHAT IT LEAVES ALONE: whatever a holder (the poster's script, a helper of its own) keeps in a variable, in an array or a
# dictionary too -- a mesh or a material nobody holds cannot be moved or recolored later. So a poster keeps in its variables
# what it animates, as they all do, and needs nothing else. A held PARENT may move: what hangs from it is gathered under it.
# Also left: see-through materials (their order counts), hidden meshes, meshes with children, normal-mapped ones, and a mesh
# built by hand (reading it back from the GPU is slow) unless its builder left its arrays in the meta "arrays" (`commit`).
#
# FEWER KINDS OF SHADER TOO (`_alike`): each kind of material in a scene is a shader the driver has to load before the first
# frame, about 20 ms each on a laptop -- most of a 3-D menu's opening. So materials that differ only in switches that change
# nothing for them (a texture filter without a texture, emission that is black) are given the same switches. (Instanced draws,
# MultiMesh, were tried first: they need shaders of their own, and Whack opened 300 ms later.)
#
# `cell` (units of the root): only shapes in the same cube of that size are gathered together, for a scene with more
# lights than an object takes (8): a long row of lamps then still each light their own stretch.

static var warming: bool = false           # ShaderWarmer hides every mesh as it enters the tree: hidden does not count then

static func set_warming(on: bool) -> void:
	warming = on

static func gather(root: Node3D, holders: Array, cell: float = 0.0) -> void:
	var held: Dictionary = {}
	var seen: Dictionary = {}
	for h: Variant in holders:
		_collect(h, held, seen, 0)
	_alike(root)
	var known: Dictionary = {}
	var spots: Array = [root]
	spots.append_array(root.find_children("*", "Node3D", true, false))
	for p: Variant in spots:              # (some are gathered, and gone, before their turn)
		if is_instance_valid(p) and (p as Node3D).get_child_count() > 1:
			_gather_under(p as Node3D, held, cell, known)

# a hand-built mesh, its arrays kept with it so that it can be gathered
static func commit(st: SurfaceTool) -> ArrayMesh:
	var arrays: Array = st.commit_to_arrays()
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if arrays[Mesh.ARRAY_COLOR] == null:       # (one with colors of its own keeps them)
		mesh.set_meta("arrays", arrays)
	return mesh

static func _alike(root: Node3D) -> void:
	var done: Dictionary = {}
	var lit: Array = []
	var any_glow: bool = false
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		var m: StandardMaterial3D = mi.get_active_material(0) as StandardMaterial3D
		if m == null or done.has(m.get_instance_id()):
			continue
		done[m.get_instance_id()] = true
		if m.albedo_texture == null and m.normal_texture == null and m.emission_texture == null and m.roughness_texture == null and m.metallic_texture == null:
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if not m.vertex_color_use_as_albedo and (mi.mesh is PrimitiveMesh or mi.mesh.has_meta("arrays")):
			m.vertex_color_use_as_albedo = true        # (no colors in the mesh: white, so nothing changes)
			m.vertex_color_is_srgb = true
			m.set_meta("plain", true)
		if m.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
			lit.append(m)
			any_glow = any_glow or (m.emission_enabled and m.emission_operator == BaseMaterial3D.EMISSION_OP_ADD)
	if any_glow:
		for m: StandardMaterial3D in lit:
			if not m.emission_enabled:
				m.emission_enabled = true
				m.emission = Color.BLACK

# every object an owner's own variables reach
static func _collect(v: Variant, held: Dictionary, seen: Dictionary, depth: int) -> void:
	if depth > 6:
		return
	if v is Array:
		for e: Variant in v:
			if e is Object or e is Array or e is Dictionary:
				_collect(e, held, seen, depth + 1)
	elif v is Dictionary:
		for k: Variant in v:
			_collect(k, held, seen, depth + 1)
			_collect(v[k], held, seen, depth + 1)
	elif v is Object and is_instance_valid(v):
		var o: Object = v
		if seen.has(o.get_instance_id()):
			return
		seen[o.get_instance_id()] = true
		held[o.get_instance_id()] = true
		if o.get_script() == null or (depth > 0 and o is GDScript):
			return
		for pr: Dictionary in o.get_property_list():
			if int(pr["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and int(pr["type"]) in [TYPE_NIL, TYPE_OBJECT, TYPE_ARRAY, TYPE_DICTIONARY]:
				_collect(o.get(pr["name"]), held, seen, depth + 1)

static func _gather_under(p: Node3D, held: Dictionary, cell: float, known: Dictionary) -> void:
	var groups: Dictionary = {}
	for c: Node in p.get_children():
		if c.get_class() != "MeshInstance3D" or c.get_child_count() > 0 or c.get_script() != null or held.has(c.get_instance_id()):
			continue
		var mi: MeshInstance3D = c
		if mi.mesh == null or held.has(mi.mesh.get_instance_id()) or not (mi.visible or warming) or mi.mesh.get_surface_count() != 1:
			continue
		if not (mi.mesh is PrimitiveMesh or mi.mesh.has_meta("arrays")):
			continue
		var m: StandardMaterial3D = mi.get_active_material(0) as StandardMaterial3D
		if m == null or held.has(m.get_instance_id()) or not m.has_meta("plain") or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
				or m.next_pass != null or m.normal_enabled or m.uv1_triplanar or m.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
			continue
		var key: Array = [_look(m), mi.cast_shadow, mi.layers]
		if cell > 0.0:
			key.append(Vector3i((mi.position / cell).floor()))
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append([mi, m])
	for key: Array in groups:
		var g: Array = groups[key]
		if g.size() < 2:
			continue
		var first: MeshInstance3D = g[0][0]
		var look: StandardMaterial3D = (g[0][1] as StandardMaterial3D).duplicate()
		look.albedo_color = Color.WHITE
		var one: MeshInstance3D = MeshInstance3D.new()
		one.mesh = _joined(g, known)
		one.material_override = look
		one.cast_shadow = first.cast_shadow
		one.layers = first.layers
		p.add_child(one)
		for e: Array in g:
			(e[0] as Node).free()

# all the pieces' corners in one mesh, moved to their places. Every step is a call into the engine on a whole array (a loop in
# script over each corner took longer than it saved): the corner numbers, which only need the count before them added, go
# through a list of Vector3s, three to a triangle, moved by that much
static func _joined(g: Array, known: Dictionary) -> ArrayMesh:
	var pts: PackedVector3Array = PackedVector3Array()
	var nrm: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var cols: PackedColorArray = PackedColorArray()
	var tris: PackedVector3Array = PackedVector3Array()
	for e: Array in g:
		var mi: MeshInstance3D = e[0]
		var form: Array = _shape(mi.mesh)
		if not known.has(form[0]):
			known[form[0]] = _parts(form[1])
		var part: Array = known[form[0]]
		var at: Transform3D = mi.transform.scaled_local(form[2])
		var n0: float = float(pts.size())
		var n: int = (part[0] as PackedVector3Array).size()
		pts.append_array(at * (part[0] as PackedVector3Array))
		nrm.append_array(Transform3D(at.basis.inverse().transposed(), Vector3.ZERO) * (part[1] as PackedVector3Array))
		uvs.append_array(part[2])
		var c: PackedColorArray = PackedColorArray()
		c.resize(n)
		c.fill((e[1] as StandardMaterial3D).albedo_color)
		cols.append_array(c)
		var turn: Basis = Basis.IDENTITY if at.basis.determinant() >= 0.0 else Basis(Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1))
		tris.append_array(Transform3D(turn, Vector3(n0, n0, n0)) * (part[3] as PackedVector3Array))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pts
	arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(Array(tris.to_byte_array().to_float32_array()))
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

# a mesh's corners, normals, places in the texture, and its triangles as Vector3s of corner numbers
static func _parts(mesh: Mesh) -> Array:
	var a: Array = mesh.get_meta("arrays") if mesh.has_meta("arrays") else (mesh as PrimitiveMesh).get_mesh_arrays()
	var pts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	uvs.resize(pts.size())
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if ix.is_empty():
		ix = PackedInt32Array(range(pts.size()))
	return [pts, a[Mesh.ARRAY_NORMAL], uvs, PackedFloat32Array(Array(ix)).to_byte_array().to_vector3_array()]

# [what tells this shape from others, the mesh to repeat, the scale that makes this one of it]: a box is a unit box, a ball
# a unit ball, a rod a unit rod, each scaled
static func _shape(mesh: Mesh) -> Array:
	if mesh is BoxMesh:
		var b: BoxMesh = mesh
		var unit: BoxMesh = BoxMesh.new()
		return [["box", b.subdivide_width, b.subdivide_height, b.subdivide_depth, b.flip_faces], _with(unit, b, ["subdivide_width", "subdivide_height", "subdivide_depth", "flip_faces"]), b.size]
	if mesh is SphereMesh:
		var s: SphereMesh = mesh
		if s.radius > 0.0:
			var ball: SphereMesh = SphereMesh.new()
			_with(ball, s, ["radial_segments", "rings", "is_hemisphere"])
			ball.radius = 1.0
			ball.height = s.height / s.radius
			return [["ball", s.radial_segments, s.rings, s.is_hemisphere, snappedf(ball.height, 0.001)], ball, Vector3.ONE * s.radius]
	if mesh is CylinderMesh:
		var c: CylinderMesh = mesh
		if is_equal_approx(c.top_radius, c.bottom_radius) and c.top_radius > 0.0:
			var rod: CylinderMesh = CylinderMesh.new()
			_with(rod, c, ["radial_segments", "rings", "cap_top", "cap_bottom"])
			rod.top_radius = 1.0
			rod.bottom_radius = 1.0
			rod.height = 1.0
			return [["rod", c.radial_segments, c.rings, c.cap_top, c.cap_bottom], rod, Vector3(c.top_radius, c.height, c.top_radius)]
		return [["cone", c.radial_segments, c.rings, c.cap_top, c.cap_bottom, snappedf(c.top_radius, 0.001), snappedf(c.bottom_radius, 0.001), snappedf(c.height, 0.001)], c, Vector3.ONE]
	if mesh is TorusMesh:
		var t: TorusMesh = mesh
		return [["ring", t.rings, t.ring_segments, snappedf(t.inner_radius, 0.001), snappedf(t.outer_radius, 0.001)], t, Vector3.ONE]
	return [["mesh", mesh.get_instance_id()], mesh, Vector3.ONE]

static func _with(to: PrimitiveMesh, from: PrimitiveMesh, names: Array) -> PrimitiveMesh:
	for n: String in names:
		to.set(n, from.get(n))
	return to

# everything of a material that shows, but its color (that goes with each piece)
static func _look(m: StandardMaterial3D) -> Array:
	var a: Array = [m.shading_mode, m.cull_mode, m.blend_mode, m.depth_draw_mode, m.no_depth_test, m.disable_receive_shadows, m.disable_ambient_light,
		m.disable_fog, m.render_priority, m.billboard_mode, m.texture_filter, m.diffuse_mode, m.specular_mode,
		snappedf(m.roughness, 0.001), snappedf(m.metallic, 0.001), snappedf(m.metallic_specular, 0.001), m.clearcoat_enabled, m.rim_enabled,
		m.emission_enabled, m.normal_enabled, m.backlight_enabled, m.heightmap_enabled, m.ao_enabled, m.grow, m.proximity_fade_enabled, m.distance_fade_mode]
	if m.clearcoat_enabled:
		a.append_array([snappedf(m.clearcoat, 0.001), snappedf(m.clearcoat_roughness, 0.001)])
	if m.rim_enabled:
		a.append_array([snappedf(m.rim, 0.001), snappedf(m.rim_tint, 0.001)])
	if m.emission_enabled:
		a.append_array([m.emission, m.emission_energy_multiplier, m.emission_operator, _id(m.emission_texture)])
	if m.normal_enabled:
		a.append_array([_id(m.normal_texture), m.normal_scale])
	if m.backlight_enabled:
		a.append(m.backlight)
	if m.ao_enabled or m.heightmap_enabled or m.grow or m.detail_enabled:
		a.append(m.get_instance_id())
	for t: Texture2D in [m.albedo_texture, m.roughness_texture, m.metallic_texture]:
		a.append(_id(t))
	if m.albedo_texture != null or m.normal_enabled or m.emission_texture != null or m.roughness_texture != null:
		a.append_array([m.uv1_scale, m.uv1_offset, m.uv1_triplanar, m.uv1_world_triplanar, m.texture_repeat])
	return a

static func _id(o: Object) -> int:
	return 0 if o == null else o.get_instance_id()
