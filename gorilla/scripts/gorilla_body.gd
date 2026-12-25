extends RefCounted

# THE SCULPTED GORILLAS' PARTS (2026-12-24, devtools/make_gorillas.py): a part is its solid skin plus its fur, the same
# surface drawn in layers (fur.gdshader) as ONE MultiMesh. Load by path.

const DIR: String = "res://gorilla/art/figures/%s.res"
const FUR: Shader = preload("res://gorilla/scripts/fur.gdshader")
const HIDE: Shader = preload("res://gorilla/scripts/hide.gdshader")
const HAIRS: Texture2D = preload("res://gorilla/art/hairs.png")

var layers: int = 10
var fur: Color = Color(0.15, 0.135, 0.13)
var skin: Color = Color(0.15, 0.13, 0.125)
var silver: Color = Color(0.50, 0.50, 0.52)
var eye: Color = Color(0.20, 0.10, 0.045)
var hair: float = 0.16                 # the longest hair, in the mesh's units
var freq: float = 1.3
var rim: float = 0.9
var _hide: ShaderMaterial = null
var _mats: Dictionary = {}

# comb: which way the hair lies, in the part's own space
func part(under: Node3D, bone: String, comb: Vector3 = Vector3(0, -1, 0)) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = load(DIR % bone)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in mi.mesh.get_surface_count():
		mi.set_surface_override_material(i, _material((mi.mesh as ArrayMesh).surface_get_name(i)))
	under.add_child(mi)
	if ResourceLoader.exists(DIR % (bone + "_coat")):
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = load(DIR % (bone + "_coat"))
		mm.instance_count = layers
		for k in layers:
			mm.set_instance_transform(k, Transform3D.IDENTITY)
		var coat: MultiMeshInstance3D = MultiMeshInstance3D.new()
		coat.multimesh = mm
		coat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		coat.material_override = _fur_for(comb, bone.ends_with("arm") or bone.ends_with("thigh"))
		mi.add_child(coat)
	return mi

func _fur_for(comb: Vector3, joined: bool) -> ShaderMaterial:
	var key: String = "%s%s" % [comb, joined]
	if not _mats.has(key):
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = FUR
		m.set_shader_parameter("hairs", HAIRS)
		m.set_shader_parameter("base", fur)
		m.set_shader_parameter("layers", float(layers))
		m.set_shader_parameter("hair", hair)
		m.set_shader_parameter("freq", freq)
		m.set_shader_parameter("comb", comb)
		m.set_shader_parameter("sun_rim", rim)
		m.set_shader_parameter("joined", 1.0 if joined else 0.0)
		m.set_shader_parameter("silver", silver)
		_mats[key] = m
	return _mats[key]

func _material(look: String) -> Material:
	if look == "fur":
		if _hide == null:
			_hide = ShaderMaterial.new()
			_hide.shader = HIDE
			_hide.set_shader_parameter("skin", skin)
			_hide.set_shader_parameter("base", fur)
			_hide.set_shader_parameter("sun_rim", rim * 0.5)
		return _hide
	if not _mats.has(look):
		var m: StandardMaterial3D = StandardMaterial3D.new()
		m.albedo_color = eye if look == "eye" else Color(0.012, 0.01, 0.01)
		m.roughness = 0.12
		_mats[look] = m
	return _mats[look]

# a limb's part from joint a to joint b (it is sculpted hanging down -y, its front +z turned toward `front`)
static func along(mi: Node3D, a: Vector3, b: Vector3, front: Vector3, scl: float) -> void:
	var y: Vector3 = (a - b).normalized()
	var x: Vector3 = y.cross(front).normalized()
	mi.transform = Transform3D(Basis(x, y, x.cross(y)).scaled(Vector3.ONE * scl), a)
