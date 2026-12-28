extends "res://scripts/scene_poster.gd"

# SORTING ROBOTS' OPENING POSTER (main.gd menu_backdrop()): THE HALL AT NIGHT, AT WORK (2026-12-27; a depot in the engine's 3-D before). A belt brings parcels
# out of a tunnel, two cards on each lid; one stops under the scanner, which reads it, and the next at the belt's end, where the game's two worn robots take
# turns: what passes the rule swings over to the hatch with the green check, what does not to the one with the red X, slides down the rollers and is gone
# through its strips, and the sign flares. The game in one picture; made up, never the board.
# THE HALL IS A RAY-MARCHED PICTURE with its lamps apart (devtools/scenes/sortingrobots.glsl; scripts/scene_poster.gd). THE ARMS AND THE PARCELS are real 3-D in
# it: the game's own sculpted parts (art/robot/, robots.gd) on the feet that stand in the picture, menu_robot.gdshader and menu_parcel.gdshader in the
# light of its lamps (menu_hall.gdshaderinc), their shade on the floor and the belt (menu_shade.gdshader), the belt's rollers turning with what lies on them.
# One clock (`t`): every BEAT seconds the belt moves on by one parcel, and each robot takes every second one. The two arms never meet: each swings
# inward over the belt with its arm drawn in, while the other is back at its hatch or waiting on its own side.

const ROBOT: Shader = preload("res://sortingrobots/scripts/menu_robot.gdshader")
const PARCEL: Shader = preload("res://sortingrobots/scripts/menu_parcel.gdshader")
const FLOOR: Shader = preload("res://sortingrobots/scripts/menu_shade.gdshader")
const BEAT: float = 3.0
const STEP: float = 2.7                                  # from one parcel to the next
const GO: float = 0.75                                   # the belt starts so long after a parcel has come to its end
const BOX: Vector3 = Vector3(0.86, 0.36, 0.52)
const BELT: float = 1.12                                 # how high its rollers' tops are
const END_Z: float = 1.2
const SCAN_Z: float = -1.45
const SHOULDER: Vector3 = Vector3(3.02, 1.42, -0.35)     # the right one's; the left one's x is -x
const HATCH: Vector3 = Vector3(3.70, 0.0, -4.95)         # where a parcel is set down on the chute
const WALL: float = -7.4
const K: float = 0.9                                     # the size of the robots' parts
const LINK: float = 2.7
const HAND: float = 0.648                                # from the wrist to the cups
const SLOPE: float = 0.20
const LOOSE: float = 2.62                                # when it lets go
const PAINT: Dictionary = {"paint": [Vector3(0.94, 0.300, 0.010), 0.55, 1.0, 0.0], "dark": [Vector3(0.040, 0.042, 0.048), 0.40, 0.3, 0.0], "steel": [Vector3(0.45, 0.46, 0.48), 0.9, 0.2, 0.0], "glow": [Vector3(1.0, 0.56, 0.16), 0.0, 0.0, 2.2]}
# what an arm does, from its parcel's coming to rest: [seconds, value], eased from one to the next
const TURN: Array = [[-0.95, 0.62], [-0.05, 0.474], [0.42, 0.474], [2.05, -1.717], [2.75, -1.717], [4.30, 0.62]]          # round its shoulder, from straight inward
const REACH: Array = [[-0.95, 2.05], [-0.05, 3.39], [0.50, 3.39], [1.25, 2.55], [1.35, 2.55], [2.35, 4.65], [2.72, 4.65], [3.55, 2.05]]
const RISE: Array = [[-0.95, 3.95], [0.10, 2.488], [0.28, 2.488], [1.08, 4.25], [1.65, 4.25], [2.50, 2.573], [2.66, 2.573], [3.25, 3.75], [4.30, 3.95]]
const TIP: Array = [[2.05, 0.0], [2.50, -SLOPE], [2.66, -SLOPE], [3.20, 0.0]]
const SIGNS: Array = [Vector2i(0, 1), Vector2i(3, 2), Vector2i(5, 6), Vector2i(4, 7), Vector2i(1, 5), Vector2i(2, 4), Vector2i(6, 0), Vector2i(7, 3), Vector2i(5, 1), Vector2i(0, 4), Vector2i(3, 6)]

var _view: SubViewport = null
var _arms: Array = []                    # of the two: {part: MeshInstance3D}
var _boxes: Array = []                   # the parcels' meshes, used in turn
var _mats: Array = []
var _shades: Array = []                  # on the floor, on the belt
var _light: Control = null
var _flare: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])
var _reading: float = 0.0                # how far the scanner's line has come over the lid (0 .. 1), and
var _verdict: Vector2 = Vector2.ZERO     # what it says: green, red


func _scene() -> void:
	folder = "sortingrobots"
	pic = Vector2(1240.0, 1240.0)
	eye = Vector3(0.0, 5.3, 10.8)
	pitch = 0.31
	focal = 960.0
	near_by = 5.0
	colors = [Color(1.0, 0.72, 0.38), Color(0.20, 1.0, 0.42), Color(1.0, 0.20, 0.12), Color(1.0, 0.74, 0.34), Color(1.0, 0.52, 0.12), Color(0.45, 0.85, 1.0)]
	haze = Color(0.24, 0.25, 0.28)
	haze_from = 14.0
	haze_far = 60.0
	sun = Vector3(0.42, 0.66, 0.622)
	sun_light = Vector3(0.42, 0.50, 0.70)
	sky_light = Vector3(0.155, 0.190, 0.290)
	fill = Vector3(0.20, 0.18, 0.16)
	sun_least = 0.25
	plan = Rect2(-7.0, -7.2, 14.0, 12.2)
	horizon = 215.0
	foot = 900.0


func _more_setup() -> void:
	_light = _layer(_draw_light, true)            # (under the robots and the parcels: what shines there lies behind them)
	bodies = BODIES.new()
	bodies.setup(self)
	add_child(bodies)
	_view = bodies._view
	for on_belt in [false, true]:
		var pl: PlaneMesh = PlaneMesh.new()
		pl.size = Vector2(2.3, 6.9) if on_belt else Vector2(10.4, 9.6)
		var m: ShaderMaterial = bodies.material_of(FLOOR)
		m.set_shader_parameter("belt", 1.12 if on_belt else 0.0)
		var at_p: Vector3 = Vector3(0.0, BELT + 0.004, -1.2) if on_belt else Vector3(0.0, 0.012, -2.2)
		_shades.append(_mesh(pl, m, Transform3D(Basis.IDENTITY, at_p)))
	var looks: Dictionary = {}
	for look: String in PAINT:
		var m: ShaderMaterial = bodies.material_of(ROBOT)
		m.set_shader_parameter("tint", PAINT[look][0])
		m.set_shader_parameter("gloss", PAINT[look][1])
		m.set_shader_parameter("wear", PAINT[look][2])
		m.set_shader_parameter("shine", PAINT[look][3])
		looks[look] = m
	for i in 2:
		var parts: Dictionary = {}
		for bone: String in ["foot", "turn", "upper", "fore", "hand"]:
			var mesh: ArrayMesh = load("res://sortingrobots/art/robot/%s.res" % bone)
			var mi: MeshInstance3D = _mesh(mesh, null, Transform3D.IDENTITY)
			for k in mesh.get_surface_count():
				mi.set_surface_override_material(k, looks[mesh.surface_get_name(k)])
			parts[bone] = mi
		# (its foot stands in the picture too, with its shade; this one is over it, in the arm's own paint)
		(parts["foot"] as Node3D).transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.004), Vector3(SHOULDER.x * (-1.0 if i == 0 else 1.0), 0.0, SHOULDER.z))
		_arms.append(parts)
	var bm: BoxMesh = BoxMesh.new()
	bm.size = BOX * 2.0
	for i in 6:
		var m: ShaderMaterial = bodies.material_of(PARCEL)
		m.set_shader_parameter("half_size", BOX)
		_mats.append(m)
		_boxes.append(_mesh(bm, m, Transform3D.IDENTITY))


func _mesh(mesh: Mesh, m: Material, where_: Transform3D) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = where_
	_view.add_child(mi)
	return mi


# --- the clockwork ---------------------------------------------------------------------------------------------------------------------

static func _key(keys: Array, x: float) -> float:
	if x <= float(keys[0][0]):
		return keys[0][1]
	for k in range(1, keys.size()):
		if x < float(keys[k][0]):
			var q: float = (x - float(keys[k - 1][0])) / (float(keys[k][0]) - float(keys[k - 1][0]))
			return lerpf(keys[k - 1][1], keys[k][1], q * q * q * (q * (q * 6.0 - 15.0) + 10.0))
	return keys[-1][1]


static func _hill(x: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, x) * (1.0 - smoothstep(c, d, x))


# how many parcels the belt has moved on by
static func _gone(x: float) -> float:
	var q: float = clampf((fposmod(x, BEAT) - GO) / (BEAT - GO), 0.0, 1.0)
	return floorf(x / BEAT) + q * q * (3.0 - 2.0 * q)


# a parcel lies a little askew
static func _askew(n: int) -> float:
	return 0.075 * sin(float(n) * 2.7 + 0.6)


# the wrist and how the hand is held, `x` seconds after parcel n came to rest (n even: the left robot's)
func _wrist(n: int, x: float) -> Transform3D:
	var side: float = -1.0 if posmod(n, 2) == 0 else 1.0
	var turn: float = _key(TURN, x)
	var far_: float = _key(REACH, x)
	var idle: float = _hill(x, 3.6, 4.2, 4.7, 5.05)
	var up: float = _key(RISE, x) - 0.035 * _hill(x, 0.08, 0.16, 0.20, 0.28) + 0.05 * sin(x * 5.0) * idle
	var p: Vector3 = Vector3(side * (SHOULDER.x - cos(turn) * far_), up, SHOULDER.z + sin(turn) * far_)
	return Transform3D(Basis(Vector3.UP, _askew(n) * _hill(x, -0.7, -0.1, 0.5, 1.7) + side * 0.16 * sin(x * 2.4) * idle) * Basis(Vector3.RIGHT, _key(TIP, x)), p)


# where parcel n is once the hand has it, `x` seconds after it came to rest
func _carried(n: int, x: float) -> Transform3D:
	var h: Transform3D = _wrist(n, minf(x, LOOSE))
	var at_p: Transform3D = Transform3D(h.basis, h.origin - h.basis.y * (HAND + BOX.y))
	if x > LOOSE:
		# down the rollers, faster and faster
		var u: float = x - LOOSE
		at_p.origin -= h.basis.z * (1.15 * u * u if u < 1.0 else 1.15 + 2.3 * (u - 1.0))
	return at_p


func _live(_delta: float) -> void:
	var now: float = t + 1.4                       # (it opens with a parcel in the air)
	var head: int = floori(now / BEAT)
	var rolled: float = _gone(now)
	var over: PackedVector4Array = PackedVector4Array()
	var over_belt: PackedVector4Array = PackedVector4Array()
	_flare[0] = 0.0
	_flare[1] = 0.0
	# the parcels: one on its way to its hatch, one at the belt's end or taken from it, three behind it
	(_boxes[posmod(head - 2, 6)] as MeshInstance3D).visible = false
	for n in range(head - 1, head + 4):
		var x: float = now - BEAT * float(n)
		var slot: int = posmod(n, 6)
		var mi: MeshInstance3D = _boxes[slot]
		mi.visible = x < LOOSE + 1.9
		if n != int(mi.get_meta("n", -999999)):
			mi.set_meta("n", n)
			(_mats[slot] as ShaderMaterial).set_shader_parameter("signs", SIGNS[posmod(n * 4, SIGNS.size())])
			(_mats[slot] as ShaderMaterial).set_shader_parameter("id", float(posmod(n * 7, 23)))
		if not mi.visible:
			continue
		var lies: Transform3D = _on_belt(n, rolled) if x < 0.28 else _carried(n, x)
		mi.transform = lies
		var low: float = lies.origin.y - BOX.y
		if over_belt.size() < 5:
			over_belt.append(Vector4(lies.origin.x, lies.origin.z, maxf(low - BELT, 0.0), 1.0))
		if x > 0.28 and over.size() < 5:
			over.append(Vector4(lies.origin.x, lies.origin.z, maxf(low, 0.0), 1.0))
		var in_: float = x - LOOSE
		_flare[posmod(n, 2)] = maxf(_flare[posmod(n, 2)], _hill(in_, 0.95, 1.30, 1.45, 2.6))
	while over.size() < 5:
		over.append(Vector4.ZERO)
	while over_belt.size() < 5:
		over_belt.append(Vector4.ZERO)
	# the arms
	var lines: PackedVector4Array = PackedVector4Array()
	var high: PackedFloat32Array = PackedFloat32Array()
	for i in 2:
		var x: float = fposmod(now - BEAT * float(i) + 0.95, BEAT * 2.0) - 0.95
		var n: int = roundi((now - x) / BEAT)
		var j: Array = _lay_out(i, _wrist(n, x))
		lines.append(Vector4(j[0].x, j[0].z, j[1].x, j[1].z))
		lines.append(Vector4(j[1].x, j[1].z, j[2].x, j[2].z))
		high.append((j[0].y + j[1].y) * 0.5)
		high.append((j[1].y + j[2].y) * 0.5)
	for k in 2:
		var m: ShaderMaterial = (_shades[k] as MeshInstance3D).material_override
		var y: float = 0.0 if k == 0 else BELT
		m.set_shader_parameter("boxes", over if k == 0 else over_belt)
		m.set_shader_parameter("arms", lines)
		m.set_shader_parameter("arms_up", Vector4(high[0] - y, high[1] - y, high[2] - y, high[3] - y))
	(_shades[1] as MeshInstance3D).material_override.set_shader_parameter("roll", fposmod(rolled * STEP / 0.098, TAU))
	# the scanner reads the one that has stopped under it: the next one's
	var x0: float = fposmod(now, BEAT)
	_reading = clampf((x0 - 0.02) / 0.72, 0.0, 1.0)
	var told: float = _hill(x0, 0.70, 0.82, 1.4, 2.0)
	_verdict = Vector2(told, 0.0) if posmod(head + 1, 2) == 0 else Vector2(0.0, told)
	lamp(0, 1.0 + 0.012 * sin(t * 7.0))
	lamp(1, 0.80 + 0.05 * sin(t * 2.1) + 1.15 * _flare[0])
	lamp(2, 0.80 + 0.05 * sin(t * 1.9 + 1.0) + 1.15 * _flare[1])
	lamp(3, 0.75 + 0.75 * _hill(x0, -0.1, 0.12, 0.55, 0.85))
	lamp(4, 0.45 + 0.75 * pow(0.5 + 0.5 * sin(t * 4.2), 2.0))
	lamp(5, 0.90 + 0.10 * sin(t * 1.3))
	# its line goes over that parcel's lid and down its front, on the parcel itself: an arm before it hides it
	for i in _mats.size():
		var reads: bool = i == posmod(head + 1, 6) and _reading > 0.0 and _reading < 1.0
		(_mats[i] as ShaderMaterial).set_shader_parameter("scan", Vector2(_reading, _hill(_reading, 0.0, 0.12, 0.88, 1.0) if reads else 0.0))
	_light.queue_redraw()


# (for devtools/probe_motion.gd) everything that moves or stands in the way, as boxes: [what, where its middle is, half its size, what it may touch]
func solids() -> Array:
	var out: Array = []
	for i in 2:
		var h: Transform3D = (_arms[i]["hand"] as Node3D).transform
		out.append(["hand %d" % i, Transform3D(h.basis.orthonormalized(), h.origin - h.basis.y * 0.34), Vector3(0.42, 0.29, 0.28), "parcel"])
		for bone: String in ["upper", "fore"]:
			var a: Transform3D = (_arms[i][bone] as Node3D).transform
			out.append(["%s %d" % [bone, i], Transform3D(a.basis.orthonormalized(), a.origin + a.basis.y * LINK * 0.5 / K), Vector3(0.24, LINK * 0.5 - 0.30, 0.24), ""])
	for i in _boxes.size():
		if (_boxes[i] as MeshInstance3D).visible:
			out.append(["parcel %d" % i, (_boxes[i] as MeshInstance3D).transform, BOX * 0.985, "hand"])
	out.append(["scanner", Transform3D(Basis.IDENTITY, Vector3(0.0, 2.42, SCAN_Z)), Vector3(1.66, 0.27, 0.80), "scanner"])
	for z: float in [SCAN_Z - 0.62, SCAN_Z + 0.62]:
		for x: float in [-1.48, 1.48]:
			out.append(["scanner", Transform3D(Basis.IDENTITY, Vector3(x, 1.08, z)), Vector3(0.12, 1.08, 0.11), "scanner"])
	out.append(["tunnel", Transform3D(Basis.IDENTITY, Vector3(0.0, 2.23, -5.25)), Vector3(1.50, 0.11, 0.95), "scanner"])
	for x: float in [-2.35, 2.35]:
		out.append(["lamp", Transform3D(Basis.IDENTITY, Vector3(x, 5.73, -0.9)), Vector3(0.50, 0.40, 0.50), "lamp"])
	return out


func _on_belt(n: int, rolled: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _askew(n)), Vector3(0.0, BELT + BOX.y, END_Z + STEP * (rolled - float(n))))


# Shoulder to wrist in two links of the same length, the elbow up; every joint's axis is square to the arm's own plane. [shoulder, elbow, wrist]
func _lay_out(i: int, hand: Transform3D) -> Array:
	var parts: Dictionary = _arms[i]
	var base: Vector3 = Vector3(SHOULDER.x * (-1.0 if i == 0 else 1.0), SHOULDER.y, SHOULDER.z)
	var to: Vector3 = hand.origin - base
	var d: float = minf(to.length(), LINK * 2.0 - 0.002)
	var dir: Vector3 = to.normalized()
	var pole: Vector3 = (Vector3.UP - dir * dir.y).normalized()
	var elbow: Vector3 = base + dir * d * 0.5 + pole * sqrt(maxf(0.0, LINK * LINK - d * d * 0.25))
	var axis: Vector3 = pole.cross(dir).normalized()
	_put(parts["upper"], base, axis, elbow - base)
	_put(parts["fore"], elbow, axis, hand.origin - elbow)
	(parts["turn"] as Node3D).transform = Transform3D(Basis(axis, Vector3.UP, axis.cross(Vector3.UP)).scaled(Vector3.ONE * K), base)
	(parts["hand"] as Node3D).transform = Transform3D(hand.basis.scaled(Vector3.ONE * K), hand.origin)
	return [base, elbow, hand.origin]


func _put(part: Node3D, at_p: Vector3, axis: Vector3, along_: Vector3) -> void:
	var y: Vector3 = along_.normalized()
	part.transform = Transform3D(Basis(axis, y, axis.cross(y)).scaled(Vector3.ONE * K), at_p)


# --- light, in 2-D --------------------------------------------------------------------------------------------------------------------------

func _draw_light(d: Control) -> void:
	# what it says, on the lamps at its corners
	var told: float = maxf(_verdict.x, _verdict.y)
	if told > 0.01:
		var hue: Color = Color(0.25, 1.0, 0.45) if _verdict.x > _verdict.y else Color(1.0, 0.25, 0.15)
		for q: Vector2 in [Vector2(-1.44, 0.58), Vector2(1.44, 0.58)]:
			var p: Vector3 = Vector3(q.x, 2.77, SCAN_Z + q.y)
			soft_at(d, at(p), unit_at(p) * 0.75, Color(hue, 0.85 * told))
	# the signs over the hatches flare as one goes through
	for i in 2:
		if _flare[i] > 0.01:
			var side: float = -1.0 if i == 0 else 1.0
			var hue: Color = Color(0.20, 1.0, 0.45) if i == 0 else Color(1.0, 0.24, 0.14)
			var p: Vector3 = Vector3(HATCH.x * side, 4.55, WALL + 0.5)
			soft_at(d, at(p), unit_at(p) * 2.6, Color(hue, 0.42 * _flare[i]))
			var h: Vector3 = Vector3(HATCH.x * side, 1.9, WALL + 0.4)
			soft_at(d, at(h), unit_at(h) * 1.9, Color(hue, 0.30 * _flare[i]))


func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Sorting Robots", "Sort items by hidden rules", Color(1.0, 0.82, 0.30), Color(0.07, 0.06, 0.05), Color(1.0, 0.7, 0.2, 0.22))
