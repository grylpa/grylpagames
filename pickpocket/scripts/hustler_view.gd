extends Node2D

# THE HUSTLER IN REAL 3-D (2026-12-24; drawn as flat shapes he never came right, however often he was redrawn). His
# parts are SCULPTED by devtools/make_hustler.py and shipped as meshes; this poses them from what shell_table.gd says
# (where his hands are, how far he leans) and lights them with the lantern.
#  - Two pictures: the body (head and torso) lies BEHIND the table and the cups, the arms over them. Each has a WORLD OF
#    ITS OWN, lit alike (two views of one world, each showing some of it, lost their lights and shadows in this renderer),
#    and in the body's stand copies of the forearms that are only their SHADOWS, thrown on his chest. The picture over the cups
#    holds the WHOLE arm, and his torso stands in it as a HOLE (hustler_hole.gdshader): wherever the waistcoat is nearer than the
#    arm it wipes the arm away, so the sleeve goes into its armhole as it really would, however he reaches. (Until 2026-12-25 the
#    sleeve over the cups was cut off at a height guessed from the reach: its shoulder lay on the waistcoat like a patch.)
#  - The camera is ORTHOGRAPHIC, looking down a little: a point (x, y, z) in his own unit `hs` lands on the screen at
#    x * hs, and (y cos - z sin) * hs up -- so a hand is put exactly on the cup it holds.

const PITCH: float = 0.19              # how far the camera looks down, radians
const CLOTH: Shader = preload("res://pickpocket/scripts/hustler_cloth.gdshader")
const HOLE: Shader = preload("res://pickpocket/scripts/hustler_hole.gdshader")
const HAND_Z: float = 1.0              # the row of cups stands this far in front of his shoulders
const UPPER: float = 1.03
const FORE: float = 0.98
const WAIST: Vector3 = Vector3(0, -1.65, 0)
const SHOULDER: Vector3 = Vector3(0.735, -0.10, -0.02)
const BONES: Dictionary = {
	"torso": preload("res://pickpocket/art/hustler/torso.res"), "head": preload("res://pickpocket/art/hustler/head.res"),
	"lid": preload("res://pickpocket/art/hustler/lid.res"), "upper": preload("res://pickpocket/art/hustler/upper.res"),
	"fore": preload("res://pickpocket/art/hustler/fore.res"), "hand": preload("res://pickpocket/art/hustler/hand.res")}
# color, roughness, metal, how fine the weave or grain is (0: none), how deep
const LOOKS: Dictionary = {
	"skin": [Color(0.74, 0.50, 0.38), 0.6, 0.0, 3.6, 0.10], "nail": [Color(0.78, 0.53, 0.42), 0.45, 0.0, 0.0, 0.0],
	"eye": [Color(0.70, 0.67, 0.62), 0.25, 0.0, 0.0, 0.0], "iris": [Color(0.30, 0.19, 0.10), 0.2, 0.0, 0.0, 0.0],
	"pupil": [Color(0.02, 0.02, 0.02), 0.15, 0.0, 0.0, 0.0], "glint": [Color(1, 1, 1), 0.2, 0.0, 0.0, 0.0],
	"lip": [Color(0.60, 0.33, 0.28), 0.45, 0.0, 0.0, 0.0], "hair": [Color(0.15, 0.09, 0.06), 0.5, 0.0, 1.7, 0.5],
	"cap": [Color(0.34, 0.29, 0.23), 0.95, 0.0, 1.1, 0.8], "peak": [Color(0.28, 0.24, 0.19), 0.9, 0.0, 1.1, 0.8],
	"shirt": [Color(0.62, 0.58, 0.50), 0.95, 0.0, 1.2, 0.4], "cuff": [Color(0.58, 0.54, 0.46), 0.95, 0.0, 1.2, 0.4],
	"vest": [Color(0.27, 0.12, 0.18), 0.9, 0.0, 1.0, 0.6], "lapel": [Color(0.33, 0.15, 0.22), 0.7, 0.0, 1.0, 0.4],
	"brass": [Color(0.92, 0.72, 0.31), 0.3, 0.4, 0.0, 0.0], "kerchief": [Color(0.55, 0.08, 0.08), 0.7, 0.0, 1.1, 0.4],
	"garter": [Color(0.55, 0.09, 0.10), 0.6, 0.0, 1.1, 0.4]}
static var _mats: Dictionary = {}
static var _grain: NoiseTexture2D = null

var _views: Array = []                 # [SubViewport, Camera3D, Sprite2D, the rect it shows in his units (y down)] x 2
var _parts: Dictionary = {}
var _keys: Array = []
var _holes: Array = []                  # his torso among the arms: the hole it leaves, and its shadow
var _u: float = 0.0
var _turn: float = 0.0
var _then: float = 0.0
var _px: float = 1.0
var _at_place: Vector2 = Vector2.INF

func _ready() -> void:
	_views.append(_view(Rect2(-2.35, -1.45, 4.7, 3.6), true))
	_views.append(_view(Rect2(-3.3, -0.6, 6.6, 3.6), false))
	var behind: Node3D = _stage(0)
	var front: Node3D = _stage(1)
	_parts["torso"] = _part(behind, "torso")
	_parts["head"] = _part(behind, "head")
	var hole: MeshInstance3D = MeshInstance3D.new()
	hole.mesh = BONES["torso"]
	hole.material_override = ShaderMaterial.new()
	(hole.material_override as ShaderMaterial).shader = HOLE
	hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	front.add_child(hole)
	var dark: MeshInstance3D = _part(front, "torso")
	dark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_holes = [hole, dark]
	for side in 2:
		_parts["lid%d" % side] = _part(_parts["head"], "lid")
		for bone: String in ["upper", "fore", "hand"]:
			_parts["%s%d" % [bone, side]] = _part(front, bone)
			var shade: MeshInstance3D = _part(behind, bone)
			if bone != "upper":
				shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			_parts["shade_%s%d" % [bone, side]] = shade
	visibility_changed.connect(_run)
	_run()

func _stage(view: int) -> Node3D:
	var stage: Node3D = Node3D.new()
	(_views[view][0] as SubViewport).add_child(stage)
	_light(stage)
	return stage

func _set_bone(bone: String, xf: Transform3D) -> void:
	(_parts[bone] as Node3D).transform = xf
	(_parts["shade_" + bone] as Node3D).transform = xf

func _view(r: Rect2, behind: bool) -> Array:
	var vp: SubViewport = SubViewport.new()
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_2X            # (4x cost a laptop 6 ms a frame over the four views, 2026-12-24)
	vp.positional_shadow_atlas_size = 512 if MainGlobals.is_mobile() else 1024
	vp.own_world_3d = true
	add_child(vp)
	var cam: Camera3D = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = r.size.y
	cam.rotation = Vector3(-PITCH, 0, 0)
	cam.position = cam.basis.x * r.get_center().x - cam.basis.y * r.get_center().y + cam.basis.z * 8.0
	cam.far = 20.0
	vp.add_child(cam)
	var sp: Sprite2D = Sprite2D.new()
	sp.centered = false
	sp.texture = vp.get_texture()
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var mt: CanvasItemMaterial = CanvasItemMaterial.new()
	mt.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA     # its soft edges are already weighted by their alpha
	sp.material = mt
	if behind:                          # under the table: a child of the table itself, drawn before its own strokes
		sp.show_behind_parent = true
		get_parent().add_child.call_deferred(sp)
	else:
		add_child(sp)
	return [vp, cam, sp, r]

func _part(under: Node3D, bone: String) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = BONES[bone]
	for i in mi.mesh.get_surface_count():
		mi.set_surface_override_material(i, _mat((mi.mesh as ArrayMesh).surface_get_name(i)))
	under.add_child(mi)
	return mi

static func _mat(look: String) -> ShaderMaterial:
	if _mats.has(look):
		return _mats[look]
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
	var s: Array = LOOKS[look]
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = CLOTH
	m.set_shader_parameter("tint", s[0])
	m.set_shader_parameter("rough", s[1])
	m.set_shader_parameter("metal", s[2])
	m.set_shader_parameter("grain", _grain)
	m.set_shader_parameter("fine", s[3])
	m.set_shader_parameter("deep", s[4])
	_mats[look] = m
	return m

func _light(stage: Node3D) -> void:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.50, 0.55, 0.80)
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)
	# the lantern at his right hand; the street's lamps from above; the evening's blue on his far edge. ONE shadow, the
	# lantern's, and a spot's (a single picture; an all-round lamp's takes two): every shadow draws him once more, and
	# this runs on phones.
	var key: SpotLight3D = SpotLight3D.new()
	_keys.append(key)
	key.spot_range = 9.0
	key.spot_angle = 80.0                   # (at 62 the hand on the farthest cup, right by the lantern, fell out of its light)
	key.spot_angle_attenuation = 0.25
	key.light_energy = 1.6
	key.light_color = Color(1.0, 0.74, 0.42)
	key.shadow_enabled = true               # in both: a light without a shadow is mixed in differently here, and shows a seam
	key.shadow_blur = 2.0
	key.shadow_bias = 0.08
	key.shadow_normal_bias = 2.0
	stage.add_child(key)
	var top: DirectionalLight3D = DirectionalLight3D.new()
	top.rotation_degrees = Vector3(-42, -28, 0)
	top.light_energy = 0.55
	top.light_color = Color(1.0, 0.92, 0.80)
	stage.add_child(top)
	var rim: DirectionalLight3D = DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-25, 145, 0)
	rim.light_energy = 0.5
	rim.light_color = Color(0.62, 0.72, 1.0)
	stage.add_child(rim)

func _run() -> void:
	for v: Array in _views:
		(v[0] as SubViewport).render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED

# `u`: his unit in the table's units. The pictures are rendered at the screen's own pixels.
func fit(u: float) -> void:
	var px: float = clampf(get_viewport().get_final_transform().get_scale().x * get_global_transform_with_canvas().get_scale().x, 0.5, 4.0) if is_inside_tree() else 1.0
	if is_equal_approx(u, _u) and is_equal_approx(px, _px) and position == _at_place:
		return
	_u = u
	_px = px
	_at_place = position
	for v: Array in _views:
		var r: Rect2 = v[3]
		var want: Vector2i = Vector2i((r.size * u * px).ceil())
		(v[0] as SubViewport).size = want
		var sp: Sprite2D = v[2]
		sp.position = r.position * u
		if sp.show_behind_parent:
			sp.position += position
		sp.scale = Vector2.ONE * (r.size.y * u / float(want.y))

# How far a hand reaches across him: 0 on its own side, 1 well over on the other.
func _across(h: Vector2, sgn: float) -> float:
	return smoothstep(0.7, 2.0, SHOULDER.x - sgn * h.x)

# A point of the screen (in his units from between his shoulders, y down) at a depth z.
func _at(p: Vector2, z: float) -> Vector3:
	return Vector3(p.x, (-p.y + z * sin(PITCH)) / cos(PITCH), z)

# hands: the two grips (from between his shoulders at rest, in his units, y down); lean: sideways, his units;
# grip: how large a cup's top is against the one his hand was sculpted round; lamp: the flame; t: ms
func pose(hands: Array, lean: float, grip: float, lamp: Vector2, t: float) -> void:
	var breath: float = sin(t * 0.0021)
	var roll: float = -asin(clampf(lean / 1.65, -0.6, 0.6))
	# a hand across his body brings its shoulder round with it (eased: a chest is heavier than a hand)
	var turn: float = 0.60 * (_across(hands[0], -1.0) - _across(hands[1], 1.0))
	_turn = lerpf(_turn, turn, 1.0 - exp(-clampf(t - _then, 0.0, 100.0) * 0.009))
	_then = t
	var mid: float = ((hands[0] as Vector2).x + (hands[1] as Vector2).x) * 0.5
	var bend: Basis = Basis(Vector3(0, 0, 1), roll) * Basis(Vector3(0, 1, 0), clampf(lean * 0.35, -0.3, 0.3) + _turn) \
			* Basis(Vector3(1, 0, 0), 0.11 + absf(lean) * 0.12 + breath * 0.008)
	var torso: Transform3D = Transform3D(bend, WAIST - bend * WAIST + Vector3(0, breath * 0.018, 0))
	(_parts["torso"] as Node3D).transform = torso
	for nd: Node3D in _holes:
		nd.transform = torso
	# the head keeps itself nearly upright over the leaning body, his face to the player
	(_parts["head"] as Node3D).transform = Transform3D(Basis(Vector3(0, 0, 1), roll * 0.35 + 0.04) \
			* Basis(Vector3(0, 1, 0), clampf(lean * 0.25 + mid * 0.04, -0.22, 0.22)) * Basis(Vector3(1, 0, 0), 0.05 + breath * 0.006),
			torso * Vector3(0, 0.64, 0.04))
	# a blink every few seconds, now and then two
	var bt: float = fposmod(t, 4300.0)
	var shut: float = maxf(0.0, 1.0 - absf(bt - 200.0) / 110.0)
	if int(t / 4300.0) % 3 == 1:
		shut = maxf(shut, 1.0 - absf(bt - 520.0) / 110.0)
	shut = smoothstep(0.0, 0.7, shut)
	for side in 2:
		var sgn: float = -1.0 if side == 0 else 1.0
		(_parts["lid%d" % side] as Node3D).transform = Transform3D(Basis(Vector3(1, 0, 0), lerpf(-0.35, 0.62, shut)), Vector3(sgn * 0.128, 0.015, 0.325))
		_arm(side, sgn, torso * (SHOULDER * Vector3(sgn, 1, 1)), hands[side], grip)
	for key: SpotLight3D in _keys:
		var from: Vector3 = _at(lamp, 1.7)
		key.transform = Transform3D(Basis.looking_at(Vector3(0.1, -0.2, 0.3) - from), from)

func _arm(side: int, sgn: float, joint: Vector3, h: Vector2, grip: float) -> void:
	# reaching across himself his shoulder comes forward, or the sleeve would run through his chest
	var sh: Vector3 = joint + Vector3(-sgn * 0.03, 0.0, 0.20) * _across(h, sgn)
	var hand: Vector3 = _at(h, HAND_Z)
	# the hand turns with the arm reaching to it, half as far as a wrist lets it
	var yaw: float = clampf(atan2(hand.x - sh.x, hand.z - sh.z + 0.6) * 0.55, -0.7, 0.7)
	var hb: Basis = Basis(Vector3(0, 1, 0), yaw)
	var wrist: Vector3 = hand + hb * (Vector3(0, 0.125, -0.32) * grip)
	var d: Vector3 = wrist - sh
	var far: float = d.length()
	var stretch: float = clampf(far / (UPPER + FORE - 0.03), 1.0, 1.4)      # a reach a little beyond his arm
	var l1: float = UPPER * stretch
	var l2: float = FORE * stretch
	var n: Vector3 = d / maxf(far, 0.001)
	var along: float = (l1 * l1 - l2 * l2 + far * far) / (2.0 * far)
	# the elbow out and down; for an arm across his body, forward, clear of his chest
	var across: float = _across(h, sgn)
	var out: Vector3 = Vector3(sgn, -0.55, -0.25).lerp(Vector3(sgn * 0.45, -0.10, 1.0), across)
	out = (out - n * out.dot(n)).normalized()
	var elbow: Vector3 = sh + n * along + out * sqrt(maxf(0.0, l1 * l1 - along * along))
	_set_bone("upper%d" % side, _hang(sh, elbow, stretch))
	_set_bone("fore%d" % side, _hang(elbow, wrist, stretch))
	_set_bone("hand%d" % side, Transform3D(hb * Basis.from_scale(Vector3(-sgn, 1, 1) * grip), hand))

# A bone sculpted hanging down from its joint, laid from a toward b.
func _hang(a: Vector3, b: Vector3, stretch: float) -> Transform3D:
	var y: Vector3 = (a - b).normalized()
	var x: Vector3 = y.cross(Vector3(0, 0, 1)).normalized()
	return Transform3D(Basis(x, y * stretch, x.cross(y)), a)
