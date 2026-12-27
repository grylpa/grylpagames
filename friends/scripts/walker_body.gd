extends Node3D

# A STROLLER'S BODY IN REAL 3-D (2026-12-24, the author of Pickpocket's new people: "these people look fantastic as does their
# walk. maybe you can apply this to the friends poster?"). walker.gd stays the one that knows how a person WALKS -- the feet
# planted, the knees solved, the arms' swing, the wave -- and this lays sculpted parts (devtools/make_passersby.py, the
# `friends` set) along that skeleton, turned a little toward us so a face is seen and not an edge.
#
# Units: head units, as walker.gd's (a person ~7.6 high); the node is scaled to theirs. x is the screen's, y up, z toward us.

const WALKER: GDScript = preload("res://friends/scripts/walker.gd")
const CLOTH: Shader = preload("res://friends/scripts/walker_cloth.gdshader")
const DIR: String = "res://art/walkers/%s.res"      # (shared with Pickpocket's onlookers)
const VIEW_YAW: float = 0.34           # how far everyone is turned toward the viewer
const HEAD_YAW: float = 0.30           # ... and the head a little more
const TORSO: float = 1.075
const HEAD: float = 1.12
const UPPER: float = 1.25              # the sculpted sleeve, elbow to wrist and palm
const FORE: float = 1.0
const PALM: float = 0.17
const ANKLE: Vector2 = Vector2(0.21, -0.196)      # the sculpted shoe's ankle from its heel's ground point

static var _grain: NoiseTexture2D = null

var _p: Dictionary = {}
var _coat: Array = []
var _faces: Array = []
var _all: Array = []
var _tints: Dictionary = {}

# look: one of menu_world.gd's PEOPLE
func dress(look: Dictionary) -> void:
	var c: Color = look["top_col"]
	var skin: Color = look["skin"]
	var hair: Color = look["hair_col"]
	var hat_c: Color = look.get("hat_col", Color(0.3, 0.28, 0.26))
	var bag_c: Color = look.get("bag", Color.WHITE) if look.get("bag") != null else Color.WHITE
	var scarf_c: Color = look.get("scarf", Color.WHITE) if look.get("scarf") != null else Color.WHITE
	var pants: Color = look["bottom_col"]
	var woman: bool = bool(look.get("female", false))
	_tints = {
		"cloth": [c, 0.95, 1.1, 0.35], "cloth2": [c.lightened(0.07), 0.9, 1.1, 0.3], "pants": [pants.lightened(0.04), 0.95, 1.2, 0.3],
		"skin": [skin, 0.6, 2.0, 0.08], "lip": [Color(skin.r * 0.82, skin.g * 0.54, skin.b * 0.52), 0.45, 0.0, 0.0],
		"eye": [Color(0.90, 0.87, 0.82), 0.25, 0.0, 0.0], "iris": [Color(0.09, 0.055, 0.04), 0.15, 0.0, 0.0],
		"brow": [hair.darkened(0.25), 0.8, 0.0, 0.0], "hair": [hair, 0.55, 1.6, 0.5], "hat": [hat_c, 0.95, 1.6, 0.6], "band": [hat_c.darkened(0.25), 0.9, 1.4, 0.4],
		"shirt": [Color(0.84, 0.80, 0.72), 0.95, 1.2, 0.2], "scarf": [scarf_c, 0.95, 2.2, 0.7], "dark": [Color(0.09, 0.07, 0.06), 0.35, 0.0, 0.0],
		"brass": [Color(0.86, 0.68, 0.32), 0.3, 0.0, 0.0], "shoe": [Color(0.20, 0.12, 0.085), 0.35, 0.0, 0.0], "sole": [Color(0.24, 0.18, 0.14), 0.8, 0.0, 0.0],
		"bag": [bag_c, 0.6, 1.2, 0.35], "strap": [bag_c.darkened(0.3), 0.7, 0.0, 0.0]}
	_p["torso"] = _part(self, ("coat_long_" if str(look.get("top", "")) == "coat" else "coat_short_") + ("f" if woman else "m"))
	if look.get("scarf") != null:
		_part(_p["torso"], "scarf")
	if look.get("bag") != null:
		_part(_p["torso"], "bag_shoulder")
	_p["head"] = _part(self, "head_" + str(look.get("face", "a")))
	var hat: String = str(look.get("hat", ""))
	if hat != "":
		_part(_p["head"], "hat_beanie" if hat == "beanie" else "hat_flat")
		_part(_p["head"], "hair_under")
	else:
		_part(_p["head"], {"short": "hair_short", "curly": "hair_curly", "bun": "hair_bun", "ponytail": "hair_tail", "bob": "hair_long"}[str(look.get("hair", "short"))])
	if bool(look.get("beard", false)):
		_part(_p["head"], "beard")
	for side in 2:
		for bone: String in ["arm", "fore", "hand", "thigh", "shin", "shoe"]:
			_p["%s%d" % [bone, side]] = _part(self, bone)

func _part(under: Node3D, bone: String) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = load(DIR % bone)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in mi.mesh.get_surface_count():
		var look: String = (mi.mesh as ArrayMesh).surface_get_name(i)
		var s: Array = _tints[look]
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = CLOTH
		m.set_shader_parameter("tint", s[0])
		m.set_shader_parameter("rough", s[1])
		m.set_shader_parameter("grain", _grain_tex())
		m.set_shader_parameter("fine", s[2])
		m.set_shader_parameter("deep", s[3])
		if look in ["eye", "iris", "brow", "lip"]:
			m.set_shader_parameter("edge", 0.0)
			m.set_shader_parameter("rim", Color(0, 0, 0, 0))
		if bone == "arm":
			m.set_shader_parameter("joined", 1.0)
		if bone.begins_with("head") or bone == "beard":
			m.set_shader_parameter("face", 1.0)
			_faces.append(m)
		if bone.begins_with("coat"):
			_coat.append(m)
		mi.set_surface_override_material(i, m)
		_all.append(m)
	under.add_child(mi)
	return mi

static func _grain_tex() -> NoiseTexture2D:
	if _grain == null:
		var no: FastNoiseLite = FastNoiseLite.new()
		no.frequency = 0.05
		_grain = NoiseTexture2D.new()
		_grain.width = 256
		_grain.height = 256
		_grain.seamless = true
		_grain.as_normal_map = true
		_grain.bump_strength = 2.0
		_grain.generate_mipmaps = true
		_grain.noise = no
	return _grain

func set_sun(at: Vector3) -> void:
	for m: ShaderMaterial in _all:
		m.set_shader_parameter("sun_at", at)

# --- the pose --------------------------------------------------------------------------------------------------

# p: walker.gd's pose(), facing +x, y down; d: +1 walking to the right, -1 to the left; wave: 0..1; swing: the arms'
func pose(p: Dictionary, d: float, wave: float, swing: float) -> void:
	var yaw: float = d * (PI * 0.5 - VIEW_YAW)
	var turn: Basis = Basis(Vector3.UP, yaw)
	var fwd: Vector3 = turn * Vector3(0, 0, 1)
	var left: Vector3 = turn * Vector3(1, 0, 0)
	var near: int = 1 if d > 0.0 else 0                    # which side (0 left, 1 right) is the viewer's
	var hip2: Vector2 = p["hip"]
	hip2.y -= ANKLE.y - (WALKER.ANK as Vector2).y          # the sculpted shoe is lower than the drawn one: so are the hips
	var hips: Vector3 = Vector3(0, -hip2.y, 0)
	var beat: float = cos(TAU * float(p["ph"]))
	# the shoulders turn against the hips, with the arms
	var chest: Basis = turn * Basis(Vector3.UP, -0.15 * d * beat * swing * (1.0 - 0.6 * wave)) * Basis(Vector3.RIGHT, 0.02 + float(p["lean"]))
	(_p["torso"] as Node3D).transform = Transform3D(chest * Basis.from_scale(Vector3(1.0, TORSO, 1.0)), hips)
	var neck: Vector3 = hips + chest * Vector3(0, 2.60, -0.04)
	(_p["head"] as Node3D).transform = Transform3D(Basis(Vector3.UP, d * (PI * 0.5 - VIEW_YAW - HEAD_YAW)) * Basis(Vector3.RIGHT, 0.02 - 0.05 * wave)
		* Basis(Vector3(0, 0, 1), d * 0.05 * wave) * Basis.from_scale(Vector3.ONE * HEAD), neck + Vector3(0, 0.575, 0) + fwd * 0.08)
	var ahead: float = 0.0
	var behind: float = 0.0
	for side in 2:
		var key: String = "n" if side == near else "f"
		var sgn: float = 1.0 if side == 0 else -1.0
		# --- the leg: the walker's own foot, the knee solved again for the sculpted ankle
		var ang: float = float(p[key + "fang"])
		var an2: Vector2 = (p[key + "heel"] as Vector2) + ANKLE.rotated(-ang)
		var kn2: Vector2 = WALKER.call("_ik", hip2, an2, WALKER.THIGH, WALKER.SHIN, 1.0)
		var out: Vector3 = left * sgn * 0.21
		var hp: Vector3 = _at(hip2, d) + out
		var kn: Vector3 = _at(kn2, d) + out * 0.92
		var an: Vector3 = _at(an2, d) + out * 0.78
		_lay("thigh%d" % side, _bone(hp, kn, fwd, 1.90))
		_lay("shin%d" % side, _bone(kn, an, fwd, 1.82))
		_lay("shoe%d" % side, Transform3D(turn * Basis(Vector3.RIGHT, -ang), an))
		var push: float = (kn - hp).dot(fwd) * 0.84
		ahead = maxf(ahead, push)
		behind = minf(behind, push)
		# --- the arm, swinging in the body's own plane; a wave lifts it out to the side, where the hand is seen
		var w: float = smoothstep(0.0, 1.0, wave) if side == near else 0.0
		var up_a: Vector2 = ((p[key + "elbow"] as Vector2) - (p["shoulder"] as Vector2)).normalized()
		var fo_a: Vector2 = ((p[key + "wrist"] as Vector2) - (p[key + "elbow"] as Vector2)).normalized()
		var sh: Vector3 = hips + chest * Vector3(sgn * 0.70 * (0.92 if key == "x" else 1.0), 2.08 * TORSO, -0.02)
		var u_dir: Vector3 = (fwd * up_a.x - Vector3.UP * up_a.y + left * sgn * lerpf(0.13, 0.32, w)).normalized()
		var f_dir: Vector3 = (fwd * fo_a.x - Vector3.UP * fo_a.y + left * sgn * lerpf(-0.02, 0.10, w)).normalized()
		var el: Vector3 = sh + u_dir * UPPER
		var hand: Vector3 = el + f_dir * (FORE + PALM)
		_lay("arm%d" % side, _bone(sh, el, fwd, UPPER))
		var fx: Transform3D = _bone(el, hand, fwd, FORE + PALM)
		_lay("fore%d" % side, fx)
		# waving, the palm turns half to the one it greets, half to us
		var hx: Basis = fx.basis.orthonormalized() * Basis(Vector3.UP, sgn * w * PI * 0.22) * Basis.from_scale(Vector3(sgn, 1, 1) * 1.08)
		_lay("hand%d" % side, Transform3D(hx, el + f_dir * FORE))
	for m: ShaderMaterial in _coat:
		m.set_shader_parameter("stride", Vector2(ahead, behind))
	for m2: ShaderMaterial in _faces:
		m2.set_shader_parameter("smile", smoothstep(0.0, 1.0, wave))

func _at(q: Vector2, d: float) -> Vector3:
	return Vector3(q.x * d, -q.y, 0.0)

func _lay(bone: String, xf: Transform3D) -> void:
	(_p[bone] as Node3D).transform = xf

# A bone sculpted hanging down -y for `long`, laid from a to b, its front (+z) kept toward fwd.
func _bone(a: Vector3, b: Vector3, fwd: Vector3, long: float) -> Transform3D:
	var y: Vector3 = (a - b).normalized()
	var x: Vector3 = y.cross(fwd).normalized()
	return Transform3D(Basis(x, y * ((a - b).length() / long), x.cross(y)), a)
