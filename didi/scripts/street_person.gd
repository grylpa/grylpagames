extends Node3D

# SOMEBODY IN THE POSTER'S STREET, IN REAL 3-D (menu_world.gd; 2026-12-27). They were the game's own drawing (agent.gd), which is made to be seen
# from above and standing: walked along the pavement it had its coat to us and its feet to the side -- "like egyptian glyphs" (the author).
# Here sculpted parts (res://art/walkers/, devtools/make_passersby.py) are laid along a skeleton worked out from the FEET: each is planted and
# does not slide while the body passes over it, the knee and the elbow are solved, never placed; one arm swings against the legs, the other hand
# holds the umbrella's shaft. The lookout stands.
#
# Units: head units (a person is ~7.6 high); the node is scaled to the street's. y is up, the feet on 0.

const CLOTH: Shader = preload("res://didi/scripts/street_cloth.gdshader")
const UMBRELLA: GDScript = preload("res://didi/scripts/street_umbrella.gd")
const DIR: String = "res://art/walkers/%s.res"
const THIGH: float = 1.98
const SHIN: float = 1.84
const UPPER: float = 1.25
const FORE: float = 1.0
const PALM: float = 0.17
const TORSO: float = 1.075                 # how much the sculpted coat is stretched
const HEAD: float = 1.12
const HIP_TOP: float = 4.02                # the hip over a planted foot: the leg all but straight
const BOB: float = 0.10
const STANCE: float = 0.60                 # the share of a stride a foot is on the ground
const ROLL_IN: float = 0.10
const HEEL_OFF: float = 0.44
const STRIKE_UP: float = 0.28              # the toe raised as the heel lands (rad)
const HEEL_UP: float = 0.72                # the heel raised as the toe leaves
const LIFT: float = 0.55
const ANKLE: Vector2 = Vector2(0.21, 0.196)       # the sculpted shoe's ankle from its heel's ground point: forward, up
const BALL: Vector2 = Vector2(0.80, 0.0)
const ARM_SWING: float = 0.24
const TURNED: float = 0.30                 # a walker's body is turned this much toward us, so a coat and a face are seen, not an edge

var stride: float = 4.7                    # head units, two steps
var holds: int = 1                         # the side of the hand on the umbrella: 0 the left, 1 the right
var umbrella: Node3D = null
var _p: Dictionary = {}
var _coat: Array = []
var _all: Array = []
var _tints: Dictionary = {}

static var _grain: NoiseTexture2D = null

# look: {coat: "coat_long_m", cloth, pants, skin, hair, hair_part, face, hat (""), hat_part, scarf, bag, shoe}
func dress(look: Dictionary) -> void:
	var c: Color = look["cloth"]
	var skin: Color = look["skin"]
	var hair: Color = look["hair"]
	var pants: Color = look["pants"]
	var hat: Color = look.get("hat", Color(0.2, 0.2, 0.2))
	var bag: Color = look.get("bag", Color(0.3, 0.2, 0.15))
	var scarf: Color = look.get("scarf", Color(0.6, 0.6, 0.6))
	var shoe: Color = look.get("shoe", Color(0.16, 0.10, 0.075))
	# what each kind of surface is: [color, roughness, how fine its grain, how deep]
	_tints = {
		"cloth": [c, 0.80, 1.1, 0.35], "cloth2": [c.lightened(0.07), 0.78, 1.1, 0.3], "pants": [pants, 0.85, 1.2, 0.3], "skin": [skin, 0.55, 2.0, 0.08],
		"lip": [Color(skin.r * 0.82, skin.g * 0.54, skin.b * 0.52), 0.45, 0.0, 0.0], "eye": [Color(0.90, 0.87, 0.82), 0.25, 0.0, 0.0],
		"iris": [Color(0.09, 0.055, 0.04), 0.15, 0.0, 0.0], "brow": [hair.darkened(0.25), 0.8, 0.0, 0.0], "hair": [hair, 0.5, 1.6, 0.5],
		"hat": [hat, 0.85, 1.6, 0.5], "band": [hat.darkened(0.35), 0.8, 1.4, 0.4], "shirt": [Color(0.84, 0.80, 0.72), 0.9, 1.2, 0.2],
		"scarf": [scarf, 0.9, 2.2, 0.7], "dark": [Color(0.09, 0.07, 0.06), 0.35, 0.0, 0.0], "brass": [Color(0.86, 0.68, 0.32), 0.3, 0.0, 0.0],
		"shoe": [shoe, 0.25, 0.0, 0.0], "sole": [shoe.darkened(0.3), 0.6, 0.0, 0.0], "bag": [bag, 0.5, 1.2, 0.35], "strap": [bag.darkened(0.3), 0.6, 0.0, 0.0]}
	_p["torso"] = _part(self, str(look["coat"]))
	if look.has("scarf"):
		_part(_p["torso"], "scarf")
	if look.has("bag"):
		_part(_p["torso"], "bag_shoulder")
	_p["head"] = _part(self, str(look["face"]))
	_part(_p["head"], str(look["hair_part"]))
	if look.has("hat_part"):
		_part(_p["head"], str(look["hat_part"]))
	if look.has("beard"):
		_part(_p["head"], "beard")
	for side in 2:
		for bone: String in ["arm", "fore", "hand", "thigh", "shin", "shoe"]:
			_p["%s%d" % [bone, side]] = _part(self, bone)

# its umbrella: see street_umbrella.gd
func give(canopy: Color, second: Color, print_i: int, clear: bool, wide: float) -> void:
	umbrella = UMBRELLA.new()
	add_child(umbrella)
	umbrella.call("make", canopy, second, print_i, clear, wide)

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
		if bone == "arm":
			m.set_shader_parameter("joined", 1.0)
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

# how much of them is seen at all (the lookout, only in the flash)
func show_by(k: float) -> void:
	visible = k > 0.004
	for m: ShaderMaterial in _all:
		m.set_shader_parameter("seen", k)
	umbrella.call("show_by", k)

# --- the feet -----------------------------------------------------------------------------------------------------

static func _sm(u: float) -> float:
	var x: float = clampf(u, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)

# on the ground: [the heel's place (forward, up), the toe's angle up], in the stride's own frame (the hip at ph * stride)
func _planted(ph: float, land: float) -> Array:
	var heel: Vector2 = Vector2(land, 0.0)
	if ph < ROLL_IN:
		return [heel, STRIKE_UP * (1.0 - _sm(ph / ROLL_IN))]
	if ph < HEEL_OFF:
		return [heel, 0.0]
	var ang: float = -HEEL_UP * _sm((ph - HEEL_OFF) / (STANCE - HEEL_OFF))
	return [heel + BALL - BALL.rotated(ang), ang]          # (it turns about the ball of the foot)

func _foot(ph: float) -> Array:
	var land: float = stride * 0.21
	if ph < STANCE:
		return _planted(ph, land)
	var u: float = (ph - STANCE) / (1.0 - STANCE)
	var p0: Array = _planted(STANCE, land)
	var a0: Vector2 = (p0[0] as Vector2) + ANKLE.rotated(float(p0[1]))
	var a1: Vector2 = Vector2(land + stride, 0.0) + ANKLE.rotated(STRIKE_UP)
	# it leaves the ground already moving and slows only to land; highest early in the swing, the heel kicked up behind
	var ank: Vector2 = Vector2(lerpf(a0.x, a1.x, lerpf(u, _sm(u), 0.55)), lerpf(a0.y, a1.y, u) + LIFT * sin(PI * pow(u, 0.62)) * (1.0 - 0.55 * u))
	var ang: float = lerpf(float(p0[1]), STRIKE_UP, _sm(u * 1.5))
	return [ank - ANKLE.rotated(ang), ang]

# two bones from a to b (b brought within reach), the joint toward `pole`
static func _joint(a: Vector3, b: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var d: Vector3 = b - a
	var dl: float = clampf(d.length(), absf(l1 - l2) + 0.001, l1 + l2 - 0.001)
	var u: Vector3 = d.normalized()
	var along: float = (l1 * l1 + dl * dl - l2 * l2) / (2.0 * dl)
	var out: Vector3 = (pole - u * pole.dot(u)).normalized()
	return a + u * along + out * sqrt(maxf(0.0, l1 * l1 - along * along))

# a bone sculpted hanging down -y for `long`, laid from a to b, its front kept toward `front`
static func _bone(a: Vector3, b: Vector3, front: Vector3, long: float) -> Transform3D:
	var y: Vector3 = (a - b).normalized()
	var x: Vector3 = y.cross(front).normalized()
	return Transform3D(Basis(x, y * ((a - b).length() / long), x.cross(y)), a)

func _lay(bone: String, xf: Transform3D) -> void:
	(_p[bone] as Node3D).transform = xf

# --- the pose -----------------------------------------------------------------------------------------------------

# walked: head units so far; d: +1 to the right, -1 to the left; sway: the umbrella's own slow sway (rad)
func walk(walked: float, d: float, sway: float) -> void:
	var ph: float = fposmod(walked / stride, 1.0)
	_pose(ph, Vector3(d, 0.0, 0.0), d * (PI * 0.5 - TURNED), sway, false)

# facing us, a little aside, the weight on both feet
func stand(yaw: float, sway: float) -> void:
	_pose(0.0, Vector3(0.0, 0.0, 1.0).rotated(Vector3.UP, yaw), yaw, sway, true)

func _pose(ph: float, go: Vector3, yaw: float, sway: float, still: bool) -> void:
	var turn: Basis = Basis(Vector3.UP, yaw)
	var fwd: Vector3 = turn * Vector3(0, 0, 1)
	var left: Vector3 = turn * Vector3(1, 0, 0)
	var hips: Vector3 = Vector3(0.0, HIP_TOP - (0.03 if still else BOB - BOB * cos(TAU * 2.0 * (ph - 0.26))), 0.0)
	var beat: float = 0.0 if still else cos(TAU * ph)            # +1: the left foot is landing
	var chest: Basis = turn * Basis(Vector3.UP, 0.10 * beat) * Basis(Vector3.RIGHT, 0.02 if still else 0.10)
	_lay("torso", Transform3D(chest * Basis.from_scale(Vector3(1.0, TORSO, 1.0)), hips))
	var neck: Vector3 = hips + chest * Vector3(0, 2.60, -0.04)
	_lay("head", Transform3D(Basis(Vector3.UP, yaw * 0.90) * Basis(Vector3.RIGHT, 0.07) * Basis.from_scale(Vector3.ONE * HEAD), neck + Vector3(0, 0.575, 0) + fwd * 0.08))
	var ahead: float = 0.0
	var behind: float = 0.0
	for side in 2:
		var sgn: float = 1.0 if side == 0 else -1.0
		var fp: float = ph if side == 0 else fposmod(ph + 0.5, 1.0)
		var f: Array = [Vector2(-0.21 + 0.10 * sgn, 0.0), 0.0] if still else _foot(fp)
		var heel: Vector2 = (f[0] as Vector2) - Vector2(0.0 if still else fp * stride, 0.0)
		var ank: Vector2 = heel + ANKLE.rotated(float(f[1]))
		var out: Vector3 = left * sgn * (0.23 if still else 0.21)
		var hp: Vector3 = hips + out
		var an: Vector3 = go * ank.x + Vector3.UP * ank.y + out * (1.25 if still else 0.78)
		# never past straight
		var reach: float = THIGH + SHIN - 0.004
		if hp.distance_to(an) > reach:
			an = hp + (an - hp).normalized() * reach
		var kn: Vector3 = _joint(hp, an, THIGH, SHIN, go + left * sgn * 0.08)
		_lay("thigh%d" % side, _bone(hp, kn, fwd, 1.90))
		_lay("shin%d" % side, _bone(kn, an, fwd, 1.82))
		_lay("shoe%d" % side, Transform3D(Basis(Vector3.UP, sgn * 0.12) * turn * Basis(Vector3.RIGHT, -float(f[1])), an))
		var push: float = (kn - hp).dot(fwd) * 0.84
		ahead = maxf(ahead, push)
		behind = minf(behind, push)
		var sh: Vector3 = hips + chest * Vector3(sgn * 0.70, 2.08 * TORSO, -0.02)
		if side == holds:
			_hold(side, sgn, sh, hips, chest, fwd, left, sway + 0.02 * beat)
			continue
		var a: float = 0.05 - sgn * ARM_SWING * beat
		var b: float = 0.16 + 0.16 * _sm(maxf(0.0, a) / ARM_SWING)
		var u_dir: Vector3 = (fwd * sin(a) - Vector3.UP * cos(a) + left * sgn * 0.13).normalized()
		var f_dir: Vector3 = (fwd * sin(a + b) - Vector3.UP * cos(a + b) - left * sgn * 0.02).normalized()
		var el: Vector3 = sh + u_dir * UPPER
		_lay("arm%d" % side, _bone(sh, el, fwd, UPPER))
		var fx: Transform3D = _bone(el, el + f_dir * (FORE + PALM), fwd, FORE + PALM)
		_lay("fore%d" % side, fx)
		_lay("hand%d" % side, Transform3D(fx.basis.orthonormalized() * Basis.from_scale(Vector3(sgn, 1, 1) * 1.08), el + f_dir * FORE))
	for m: ShaderMaterial in _coat:
		m.set_shader_parameter("stride", Vector2(ahead, behind))

# the hand on the shaft, before the breast; the shaft leaning back over the shoulder so that the canopy's middle is over the head
func _hold(side: int, sgn: float, sh: Vector3, hips: Vector3, chest: Basis, fwd: Vector3, left: Vector3, sway: float) -> void:
	var grip: Vector3 = hips + chest * Vector3(sgn * 0.46, 1.78, 0.74)
	var over: Vector3 = Vector3(0.0, grip.y + 3.55, 0.0) + fwd * (-0.26 + sin(sway) * 3.0) + left * sgn * 0.06
	var shaft: Vector3 = (over - grip).normalized()
	var x: Vector3 = shaft.cross(fwd).normalized()
	umbrella.transform = Transform3D(Basis(x, shaft, x.cross(shaft)), grip)
	var hand: Vector3 = grip - fwd * 0.10 + left * sgn * 0.10
	var el: Vector3 = _joint(sh, hand, UPPER, FORE + PALM, -Vector3.UP - fwd * 0.45 + left * sgn * 0.35)
	_lay("arm%d" % side, _bone(sh, el, fwd, UPPER))
	var fx: Transform3D = _bone(el, hand, Vector3.UP, FORE + PALM)
	_lay("fore%d" % side, fx)
	_lay("hand%d" % side, Transform3D(fx.basis.orthonormalized() * Basis(Vector3.UP, sgn * PI * 0.5) * Basis.from_scale(Vector3(sgn, 1, 1) * 1.08), el + (hand - el).normalized() * FORE))
