extends Node3D

# A PASSER-BY'S BODY IN REAL 3-D (2026-12-24; passerby.gd drew them as flat shapes, which beside the 3-D hustler looked
# it). Put together from the parts devtools/make_passersby.py sculpts, dressed in the look passerby.gd picked.
# passerby.gd STAYS THE ONE THAT KNOWS THE POSE: it works out in the street's plane where every hand, knee and foot is
# (the thefts, the wallet and the taps depend on that), and this lays the parts along those points, giving each its depth.
# So a hand that is drawn at a pocket there is at the same spot of the screen here.
#
# Units: a person stands 7.6 high; this node is scaled to theirs. x is the street's, y up, z toward the viewer.

const TALL: float = 7.6
const TORSO: float = 1.075             # the coats' height, so the shoulders come up under the chin
const HEAD: float = 1.12
const VIEW_YAW: float = 0.30           # everyone is turned this much toward the viewer, so a face is seen, not an edge
const HEAD_YAW: float = 0.22           # ... and the head a little more
const CLOTH: Shader = preload("res://pickpocket/scripts/passerby_cloth.gdshader")
const NEAR: String = "res://art/walkers/%s.res"                  # the onlookers, close by (shared with Friends' poster)
const FAR: String = "res://pickpocket/art/people_far/%s.res"     # both lanes, small
const HATS: Array = ["", "hat_cap", "hat_beanie", "hat_fedora", "hat_bowler"]
const HAIRS: Array = ["hair_short", "hair_long", "hair_bun", "hair_bald", "hair_curly"]
const FACES: Array = ["head_a", "head_b", "head_c", "head_d"]

static var _grain: NoiseTexture2D = null

var _coat: Array = []                  # the materials whose skirt sways
var _p: Dictionary = {}
var _tints: Dictionary = {}
var _far: bool = false

# who: a passerby.gd. face: which of FACES; woman: a finer build (and no beard); beard
func dress(who: Object) -> void:
	_far = int(who.lane) != 2
	var c: Color = _worn(who.coat())
	var skin: Color = who.skin
	_tints = {
		"cloth": [c, 0.95, 1.1, 0.35], "cloth2": [c.lightened(0.07), 0.9, 1.1, 0.3], "pants": [_worn((who.pants as Color).lightened(0.05)), 0.95, 1.2, 0.3],
		"skin": [skin, 0.6, 2.0, 0.08], "lip": [Color(skin.r * 0.80, skin.g * 0.52, skin.b * 0.50), 0.45, 0.0, 0.0],
		"eye": [Color(0.86, 0.84, 0.80), 0.25, 0.0, 0.0], "iris": [Color(0.09, 0.055, 0.04), 0.15, 0.0, 0.0],
		"brow": [(who.hair_col as Color).darkened(0.25), 0.8, 0.0, 0.0], "hair": [who.hair_col, 0.55, 1.6, 0.5],
		"hat": [_worn(who.hat_col), 0.95, 1.4, 0.5], "band": [(who.hat_col as Color).darkened(0.40), 0.8, 1.4, 0.3],
		"shirt": [Color(0.80, 0.78, 0.72), 0.95, 1.2, 0.2], "scarf": [_worn(who.scarf_col), 0.95, 2.2, 0.7],
		"dark": [Color(0.09, 0.07, 0.06), 0.35, 0.0, 0.0], "brass": [Color(0.86, 0.68, 0.32), 0.3, 0.0, 0.0],
		"shoe": [Color(0.13, 0.095, 0.075), 0.35, 0.0, 0.0], "sole": [Color(0.24, 0.18, 0.14), 0.8, 0.0, 0.0],
		"bag": [who.bag_col, 0.6, 1.2, 0.35]}
	var kind: String = ("coat_long_" if who.long_coat else "coat_short_") + ("f" if who.woman else "m")
	_p["torso"] = _part(self, kind)
	if who.scarf:
		_part(_p["torso"], "scarf")
	if int(who.bag) == 1:
		_part(_p["torso"], "bag_shoulder", {"strap": [(who.bag_col as Color).darkened(0.35), 0.7, 0.0, 0.0]})
	elif int(who.bag) == 2:
		_part(_p["torso"], "bag_pack", {"strap": [(who.bag_col as Color).darkened(0.30), 0.7, 0.0, 0.0]})
	_p["head"] = _part(self, FACES[int(who.face)])
	var hat: int = int(who.hat)
	var hair: int = int(who.hair)
	if hat == 0:
		_part(_p["head"], HAIRS[hair])
	else:
		_part(_p["head"], HATS[hat])
		_part(_p["head"], "hair_long_hat" if hair == 1 else ("hair_bald" if hair == 3 else "hair_under"))
	if who.beard:
		_part(_p["head"], "beard")
	for side in 2:
		for bone: String in ["arm", "fore", "hand", "thigh", "shin", "shoe"]:
			_p["%s%d" % [bone, side]] = _part(self, bone)

# Wool and cotton, not paint: a color as cloth wears it, a little grayer.
static func _worn(c: Color) -> Color:
	var gray: float = c.get_luminance()
	return c.lerp(Color(gray, gray * 0.97, gray * 0.93), 0.26)

func _part(under: Node3D, bone: String, other: Dictionary = {}) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = load((FAR if _far else NEAR) % bone)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in mi.mesh.get_surface_count():
		var look: String = (mi.mesh as ArrayMesh).surface_get_name(i)
		var s: Array = other[look] if other.has(look) else _tints[look]
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = CLOTH
		m.set_shader_parameter("tint", s[0])
		m.set_shader_parameter("rough", s[1])
		m.set_shader_parameter("grain", _grain_tex())
		m.set_shader_parameter("fine", s[2])
		m.set_shader_parameter("deep", s[3])
		if look in ["eye", "iris", "brow", "lip"]:
			m.set_shader_parameter("edge", 0.0)
		mi.set_surface_override_material(i, m)
		if bone == "arm":
			m.set_shader_parameter("joined", 1.0)
		if bone.begins_with("coat"):
			_coat.append(m)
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

# --- the pose --------------------------------------------------------------------------------------------------

# A point of the street's plane (passerby.gd's: from the feet, y down, in pixels) in this body's units, at a depth z.
func _at(p: Vector2, h: float, z: float) -> Vector3:
	return Vector3(p.x, -p.y, 0.0) * (TALL / h) + Vector3(0, 0, z)

func pose(who: Object) -> void:
	var h: float = who.h
	var face: float = float(who.turned())              # -1 facing left .. 1 facing right, through the viewer
	var yaw: float = face * (PI * 0.5 - VIEW_YAW)
	var turn: Basis = Basis(Vector3.UP, yaw)
	var fwd: Vector3 = turn * Vector3(0, 0, 1)
	var left: Vector3 = turn * Vector3(1, 0, 0)            # toward their left hand
	var wide: float = float(who.build)
	var d: float = float(who.dir)
	var near: int = 1 if d > 0.0 else 0                    # which hand (0 left, 1 right) is on the viewer's side
	var lift: float = -float(who.bob()) * TALL / h
	var hips: Vector3 = Vector3(0, 3.80 + lift, 0)
	var sway: float = float(who.swing())                   # the shoulders turn against the hips as they walk
	var chest: Basis = turn * Basis(Vector3.UP, sway * 0.16 * d) * Basis(Vector3.RIGHT, 0.03 + float(who.stoop()))
	(_p["torso"] as Node3D).transform = Transform3D(chest * Basis.from_scale(Vector3(wide, TORSO, 0.5 + 0.5 * wide)), hips)
	# the head: a little further toward the viewer than the body; a glance back turns it right round over the shoulder
	var look: float = lerpf(face * (PI * 0.5 - VIEW_YAW - HEAD_YAW), -d * 1.02, float(who.glancing()))
	var neck: Vector3 = hips + chest * Vector3(0, 2.60, -0.04)
	(_p["head"] as Node3D).transform = Transform3D(Basis(Vector3.UP, look) * Basis(Vector3.RIGHT, 0.03 + float(who.nod())) * Basis.from_scale(Vector3.ONE * HEAD), neck + Vector3(0, 0.575, 0) + fwd * 0.10)
	var far_leg: float = 0.0
	var ahead: float = 0.0
	var behind: float = 0.0
	for side in 2:
		var front: bool = side == near
		var sgn: float = 1.0 if side == 0 else -1.0        # their left is +x of the sculpt
		# --- the leg, along the plane's own hip, knee and ankle, each set out to its side
		var lp: Array = who.leg_points(front)
		var out: Vector3 = left * sgn * 0.23 * wide
		var hp: Vector3 = _at(lp[0], h, 0.0) + out
		var kn: Vector3 = _at(lp[1], h, 0.0) + out * 0.95
		var an: Vector3 = _at(lp[2], h, 0.0) + out * 0.80
		_lay("thigh%d" % side, _bone(hp, kn, fwd, 1.90))
		_lay("shin%d" % side, _bone(kn, an, fwd, 1.82))
		var foot_pitch: float = float(who.foot_pitch(front))
		_lay("shoe%d" % side, Transform3D(turn * Basis(Vector3.RIGHT, foot_pitch), an))
		# how far this leg pushes the coat's skirt out, 1.45 below the hips
		far_leg = (kn - hp).dot(fwd) * 0.76
		ahead = maxf(ahead, far_leg)
		behind = minf(behind, far_leg)
		# --- the arm: the shoulder is the body's own; the hand is where the plane has it, the elbow between them
		var ap: Array = who.arm_points(front)
		var sh: Vector3 = hips + chest * Vector3(sgn * 0.70 * wide * (0.92 if who.woman else 1.0), 2.08 * TORSO, -0.02)
		var zs: float = sh.z
		var hd: Vector3 = _at(ap[2], h, 0.0)
		# hanging, the hand is out at the side of the hip; working (at a pocket, the chin, reaching), it comes in
		var busy: float = float(who.arm_busy(front))
		hd += (left * sgn * 0.80 * wide).lerp(Vector3(0, 0, (0.62 if front else -0.35)), busy)
		if busy < 1.0:
			hd.x = lerpf(hd.x, _at(ap[2], h, 0.0).x + (left * sgn * 0.80 * wide).x * 0.9, 1.0 - busy)
		hd.y -= 0.34 * float(who.at_chin(front))
		var el2: Vector3 = _at(ap[1], h, zs)
		_arm(side, sgn, sh, hd, el2, fwd, turn)
	for m: ShaderMaterial in _coat:
		m.set_shader_parameter("stride", Vector2(ahead, behind))

# --- THE LONE ARM of the thief beyond the screen's edge (level.gd's corner theft): a sleeve, a cuff and a hand ---
func dress_arm(coat: Color, skin: Color) -> void:
	var c: Color = _worn(coat)
	_tints = {"cloth": [c, 0.95, 1.1, 0.35], "cloth2": [c.lightened(0.07), 0.9, 1.1, 0.3], "skin": [skin, 0.6, 2.0, 0.08], "nail": [skin.lightened(0.15), 0.4, 0.0, 0.0]}
	for bone: String in ["arm", "fore", "hand"]:
		_p[bone + "0"] = _part(self, bone)
		_p[bone + "1"] = _p[bone + "0"]

# pts: shoulder, elbow, fingers on the wallet, in the street's units from this node's place, h a person's height
func pose_arm(pts: Array, h: float) -> void:
	var d: float = 1.0 if (pts[2] as Vector2).x > (pts[0] as Vector2).x else -1.0
	_arm(1 if d > 0.0 else 0, -1.0 if d > 0.0 else 1.0, _at(pts[0], h, 0.7), _at(pts[2], h, 0.7), _at(pts[1], h, 0.7), Vector3(d, 0, 0), Basis(Vector3.UP, d * PI * 0.5))

func _arm(side: int, sgn: float, sh: Vector3, hand: Vector3, hint: Vector3, fwd: Vector3, turn: Basis) -> void:
	const UPPER: float = 1.25
	const FORE: float = 1.0
	const PALM: float = 0.17
	var l1: float = UPPER
	var l2: float = FORE + PALM
	var v: Vector3 = hand - sh
	var far: float = maxf(v.length(), 0.01)
	var stretch: float = maxf(1.0, far / (l1 + l2 - 0.01))
	l1 *= stretch
	l2 *= stretch
	far = maxf(far, absf(l1 - l2) + 0.01)
	var n: Vector3 = v / maxf(v.length(), 0.01)
	var along: float = (l1 * l1 - l2 * l2 + far * far) / (2.0 * far)
	# the elbow goes the plane's way (behind and below), and a little out from the body
	var out: Vector3 = (hint - sh) - fwd * 0.25 + turn * Vector3(sgn * 0.25, 0, 0)
	out = (out - n * out.dot(n))
	out = out.normalized() if out.length() > 0.001 else -fwd
	var elbow: Vector3 = sh + n * along + out * sqrt(maxf(0.0, l1 * l1 - along * along))
	_lay("arm%d" % side, _bone(sh, elbow, fwd, UPPER))
	var fx: Transform3D = _bone(elbow, hand, fwd, FORE + PALM)
	_lay("fore%d" % side, fx)
	var hx: Basis = fx.basis.orthonormalized() * Basis.from_scale(Vector3(sgn, 1, 1) * 1.08)
	_lay("hand%d" % side, Transform3D(hx, elbow + (hand - elbow) * (FORE / (FORE + PALM))))

func _lay(bone: String, xf: Transform3D) -> void:
	(_p[bone] as Node3D).transform = xf

# A bone sculpted hanging down -y for `long`, laid from a to b, its front (+z) kept toward fwd.
func _bone(a: Vector3, b: Vector3, fwd: Vector3, long: float) -> Transform3D:
	var y: Vector3 = (a - b).normalized()
	var x: Vector3 = y.cross(fwd).normalized()
	return Transform3D(Basis(x, y * ((a - b).length() / long), x.cross(y)), a)
