extends "res://scripts/scene_poster.gd"

# ALIENS' OPENING POSTER (main.gd menu_backdrop()): THE SPACEPORT, AT WORK (2026-12-27; pads, shuttles and holograms in the engine's 3-D before). A great SAUCER
# hovers over a deck of glowing plates and lets its passengers down its ray, one every EVERY seconds; each hops off the pad and walks through the GATE it
# fits -- a ring of steel with a film of light in it and a lit sign over it: the blue ones to the left, the three-eyed ones to the right -- and the gate flares.
# Before it all stand three of them, large, who greet us, look round at whoever comes, wink and hop. The game in one picture; made up, never the board.
# THE WORLD IS A RAY-MARCHED PICTURE with its lamps apart (devtools/scenes/aliens.glsl; scripts/scene_poster.gd). THE SAUCER IS A LAYER OF ITS OWN
# (scene_part.webp, `make_scene.py aliens part`), so it hovers. THE PASSENGERS are real 3-D (devtools/make_bodies.py `make_alien`, alien_rig.gd): every
# joint moves -- arms, feelers, lids, eyes, mouth -- and a foot stands still on the deck until it is lifted. One clock (`t`).

const RIG: Script = preload("res://aliens/scripts/alien_rig.gd")
const EVERY: float = 4.4                 # seconds from one passenger to the next
const DROP: float = 2.5                  # how long the ray takes to let one down
const REST: float = 0.65                 # it finds its feet
const SPEED: float = 1.55
const PAD: Vector3 = Vector3(0.0, 0.18, -8.0)
const PAD_R: float = 2.35
const HATCH: float = 5.80                # how high its feet are as it sets out: all of it still up in the saucer,
const LENS: float = 5.62                 # whose lens it comes down through, feet first (scene_body.gdshader `lid`; its feelers lay over the hull before, 2026-12-28)
const SHIP: Vector3 = Vector3(0.0, 6.72, -8.0)
const RIM: float = 5.02
const SPIN: float = 0.13                 # it turns, a full turn in 48 seconds
const SAUCER: Shader = preload("res://aliens/scripts/menu_saucer.gdshader")
const PART: Rect2 = Rect2(349.33, 192.0, 542.0, 230.67)        # where the saucer is in the picture (make_scene.py prints it)
const PILOT: Array = [Vector2(604.5, 244.0), Vector2(635.0, 244.0)]                # its pilot's eyes
const GATE: Vector3 = Vector3(3.12, 1.72, -2.2)                  # the right one's middle; the left one's x is -x
const GATE_YAW: float = 0.30             # both are turned inward by this
const GATE_R: float = 1.36
const SILL: float = 0.36
const FORMS: Dictionary = {"tall": Vector4(0.27, 0.30, 0.03, 1.05), "wide": Vector4(0.30, 0.36, 0.03, 0.70), "small": Vector4(0.25, 0.27, 0.03, 0.58)}
const BLUE: Color = Color(0.20, 0.50, 0.95)
const RED: Color = Color(0.91, 0.26, 0.21)
const GREEN: Color = Color(0.36, 0.77, 0.28)
const COATS: Array = [Color(0.66, 0.34, 0.87), Color(0.97, 0.66, 0.16), Color(0.36, 0.77, 0.28), Color(0.90, 0.36, 0.56)]        # the three-eyed ones'

var _ways: Array = []                    # to the blue gate; to the pink one
var _doors: Array = []                   # how far along each its gate is
var _comers: Array = []                  # [body, which way, its place in the row, its color's number]
var _hosts: Array = []                   # the three in front: [body, where, which way it faces]
var _ship: Texture2D = null
var _hull: Control = null                # the saucer
var _turning: ShaderMaterial = null
var _lids: Control = null                # its pilot's
var _light: Control = null               # light over the passengers and the saucer
var _flare: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])
var _landed: float = 9.0                 # seconds since the last one came down
var _in_ray: float = 0.0


func _scene() -> void:
	folder = "aliens"
	pic = Vector2(1240.0, 1240.0)
	eye = Vector3(0.0, 2.6, 10.0)
	pitch = 0.06
	focal = 900.0
	near_by = 5.0
	colors = [Color(0.55, 1.0, 0.95), Color(0.20, 0.52, 1.0), Color(1.0, 0.28, 0.72), Color.BLACK, Color(0.10, 0.85, 0.90), Color.BLACK]
	haze = Color(0.50, 0.28, 0.48)
	haze_from = 20.0
	haze_far = 46.0
	sun = Vector3(-0.52, 0.56, 0.645)
	sun_light = Vector3(0.95, 0.88, 1.10)
	sky_light = Vector3(0.200, 0.180, 0.340)
	fill = Vector3(0.22, 0.20, 0.24)
	plan = Rect2(-9.0, -11.0, 18.0, 17.0)
	horizon = 195.0
	foot = 905.0


func _more_setup() -> void:
	_ship = load("res://aliens/art/scene_part.webp")
	_hull = _layer(_draw_ship, false)
	_turning = ShaderMaterial.new()
	_turning.shader = SAUCER
	_turning.set_shader_parameter("where_pic", load("res://aliens/art/saucer_where.webp"))
	_turning.set_shader_parameter("plates", load("res://aliens/art/saucer_plates.webp"))
	_turning.set_shader_parameter("part", Vector4(PART.position.x, PART.position.y, PART.size.x, PART.size.y))
	_turning.set_shader_parameter("pic", pic)
	_turning.set_shader_parameter("eye", (eye - SHIP) * 2.10 / 4.9)
	_turning.set_shader_parameter("view", Vector3(sin(pitch), cos(pitch), focal))
	_hull.material = _turning
	_lids = _layer(_draw_lids, false)
	var fwd: Vector2 = Vector2(-sin(GATE_YAW), cos(GATE_YAW))
	var g: Vector2 = Vector2(GATE.x, GATE.z)
	var a: Array = [Vector2(PAD.x, PAD.z), Vector2(1.15, -7.55), Vector2(2.9, -6.8), g - fwd * 3.6, g - fwd * 2.4, g - fwd * 1.2, g, g + fwd * 0.6]
	# out of the gate and round to the side in one even curve
	var q: Vector2 = a[-1]
	for k in 9:
		var turn: float = (PI * 0.5 + GATE_YAW) * (1.0 - (float(k) + 0.5) / 9.0)
		q += Vector2(cos(turn), sin(turn)) * 0.40
		a.append(q)
	a.append(q + Vector2(1.6, 0.0))
	a.append(q + Vector2(4.2, 0.0))
	var b: Array = []
	for p: Vector2 in a:
		b.append(Vector2(-p.x, p.y))
	_ways = [eased(rounded(b, 3), 260), eased(rounded(a, 3), 260)]
	for k in 2:
		_doors.append(length_to(_ways[k], Vector2(g.x * (-1.0 if k == 0 else 1.0), g.y)))
	for k in 4:
		_comers.append([_alien("small" if k % 2 == 0 else "wide", BLUE if k % 2 == 0 else COATS[k / 2]), k % 2, k, k / 2])
	_hosts = [[_alien("tall", RED), Vector3(-1.34, 0.0, 1.10), -1.23], [_alien("small", BLUE), Vector3(0.02, 0.0, 1.85), -1.52], [_alien("wide", GREEN), Vector3(1.40, 0.0, 1.15), -1.86]]
	if not mobile:                       # (a computer's menu starts higher: they stand further back)
		for h: Array in _hosts:
			h[1] = Vector3(h[1].x * 0.95, 0.0, h[1].z - 1.35)
	_light = _layer(_draw_light, true)


func _alien(kind: String, tint: Color) -> RefCounted:
	var rig: RefCounted = RIG.new()
	rig.setup(kind)
	return new_body(kind, tint, {"mesh": "res://aliens/art/alien_%s.res" % kind, "form": FORMS[kind], "rig": rig})


# 0 .. 1 .. 0: up from a to b, down from c to d
static func _hill(x: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, x) * (1.0 - smoothstep(c, d, x))


# a hop from `a` to `b`: [how high, 0 .. 1; how much it is sunk down before and after]
static func _hopped(x: float, a: float, b: float) -> Vector2:
	var q: float = clampf((x - a) / (b - a), 0.0, 1.0)
	var after: float = maxf(x - b, 0.0)
	return Vector2(4.0 * q * (1.0 - q), 0.11 * _hill(x, a - 0.22, a - 0.05, a, a + 0.09) - 0.06 * sin(PI * q) + 0.11 * exp(-after * 7.0) * sin(minf(after * 15.0, PI * 3.0)))


# --- the passengers -------------------------------------------------------------------------------------------------------------------

func _pose_on(s: float, which: int, up: float, spin: float) -> Array:
	var p: Array = along(_ways[which], s)
	var q: Vector3 = p[0]
	var side: float = -1.0 if which == 0 else 1.0
	var off: Vector2 = Vector2((q.x - GATE.x * side) * side, q.z - GATE.z)
	var deep: float = absf(off.x * -sin(GATE_YAW) + off.y * cos(GATE_YAW))
	var high: float = PAD.y * (1.0 - smoothstep(PAD_R - 0.10, PAD_R + 0.30, Vector2(q.x - PAD.x, q.z - PAD.z).length()))
	if absf(off.x) < 1.4:
		high = maxf(high, SILL * (1.0 - smoothstep(0.62, 1.05, deep)))
	return [Vector3(q.x, high + up, q.z), float(p[1]) + spin]


# (for devtools/probe_motion.gd) the pad they come down on and the gates' steps
func walked_over(p: Vector2) -> bool:
	var q: Vector2 = Vector2((absf(p.x) - GATE.x), p.y - GATE.z).rotated(-GATE_YAW)
	return p.distance_to(Vector2(PAD.x, PAD.z)) < PAD_R + 0.1 or (absf(q.x) < 1.15 and absf(q.y) < 0.85)


func _live(_delta: float) -> void:
	_flare[0] = 0.0
	_flare[1] = 0.0
	_landed = 9.0
	_in_ray = 0.0
	var lap: float = EVERY * 4.0
	for m: Array in _comers:
		_come(m, fposmod(t + 7.6 - EVERY * float(m[2]), lap), floori((t + 7.6 - EVERY * float(m[2])) / lap))
	_greet()
	lamp(0, 0.78 + 0.05 * sin(t * 5.3) + 0.30 * _in_ray)
	for k in 2:
		lamp(1 + k, 0.86 + 0.07 * sin(t * 2.3 + 2.0 * float(k)) + 1.10 * _flare[k])
	lamp(4, 1.05 + 0.10 * sin(t * 0.9) + 0.60 * exp(-_landed * 2.6))
	_hull.queue_redraw()
	_lids.queue_redraw()
	_turning.set_shader_parameter("spin", _spun())
	_light.queue_redraw()


func _come(m: Array, u: float, lap_no: int) -> void:
	var b: RefCounted = m[0]
	var which: int = m[1]
	if which == 1:
		var coat: int = posmod(int(m[3]) + lap_no * 2 + (lap_no / 2), COATS.size())
		if not b.has_meta("coat") or int(b.get_meta("coat")) != coat:
			b.set_meta("coat", coat)
			b.dye(COATS[coat])
	var size_: float = 2.2 * (0.98 if which == 0 else 0.86)
	# down the ray: slowly out, gently in
	var d: float = clampf(u / DROP, 0.0, 1.0)
	var up: float = (HATCH - PAD.y) * (1.0 - d * d * (3.0 - 2.0 * d) * (0.72 + 0.28 * d))
	var air: float = 1.0 - smoothstep(0.90, 1.0, d)
	var way_: Array = _ways[which]
	var home: float = float(along(way_, 0.0)[1])
	var spin: float = wrapf(-PI * 0.5 - home, -PI, PI) * (1.0 - smoothstep(0.30, DROP + REST, u)) + 0.34 * sin(u * 1.7 + float(which)) * (1.0 - smoothstep(0.25, 1.0, d))
	var x: float = maxf(u - DROP - REST, 0.0)
	var s: float = SPEED * (x * x / 1.2 if x < 0.6 else x - 0.3)
	var going: float = clampf(x / 0.45, 0.0, 1.0)
	var full: float = (way_[1] as PackedFloat32Array)[-1]
	var there: float = smoothstep(0.0, 0.05, u) if s < full else 0.0
	var since: float = u - DROP
	if since > 0.0:
		_landed = minf(_landed, since)
	_in_ray = maxf(_in_ray, _hill(u, -0.3, 0.3, DROP - 0.2, DROP + 0.5))
	var near_: float = (s - float(_doors[which])) / SPEED                      # seconds from the gate's film
	_flare[which] = maxf(_flare[which], _hill(near_, -0.40, 0.0, 0.05, 0.95) if x > 0.0 else 0.0)
	var glad: Vector2 = _hopped(near_, 0.95, 1.33) if x > 0.0 else Vector2.ZERO
	var land: float = maxf(since, 0.0)
	var seed_: float = float(m[2]) * 1.9
	var how: Dictionary = {"going": going, "halt": 0.0, "dangle": air, "hop": 0.20 * glad.x,
		"look": 0.0, "nod": 0.10 * _hill(since, 0.05, 0.25, 0.4, 0.7),
		"gaze": Vector2(0.35 * _hill(since, 0.1, 0.4, 0.8, 1.2) * (1.0 if which == 0 else -1.0), -0.30 * air + 0.10 * _hill(near_, -1.6, -1.0, -0.4, 0.0)),
		"lids": 0.42 + 0.30 * air + 0.35 * _hill(near_, -0.8, -0.3, 0.3, 0.9),
		"arms": Vector2.ONE * (-0.30 + 0.75 * air + 0.25 * _hill(since, -0.1, 0.05, 0.2, 0.5) + 1.2 * glad.x) + Vector2(1.0, -1.0) * 0.16 * sin(u * 4.2) * air,
		"wave": Vector2(sin(u * 4.7), sin(u * 4.1 + 1.0)) * 0.25 * air,
		"feel": Vector2(0.10 * sin(u * 3.1 + seed_) + 0.16 * sin(s * 5.0) * going, -0.30 * air + 0.10 * sin(s * 10.0) * going + 0.25 * exp(-land * 3.0) * sin(land * 13.0)),
		"squash": 0.17 * exp(-land * 6.0) * sin(minf(land * 14.0, PI * 3.0)) - 0.05 * air + glad.y, "smile": 0.3 + 0.7 * smoothstep(-0.4, 0.3, near_)}
	how["lids"] = lerpf(float(how["lids"]), -1.0, _blink(seed_, 2.7))
	b.walk(_pose_on.bind(which, up, spin), s, size_, there, how)
	b.mat.set_shader_parameter("lid", LENS - (_bob().y / _s - 13.0) / 50.0 if air > 0.0 else 1000.0)
	b.mat.set_shader_parameter("lid_light", Vector3(0.80, 1.0, 0.98))
	# its shade stays on the pad while it comes down, and is only faint there
	if up > 0.01 and there > 0.004:
		b.shade.transform.origin.y = PAD.y + 0.02
		b.shade_mat.set_shader_parameter("seen", there * clampf(1.0 - up / 2.4, 0.0, 1.0) * 0.8)


# --- the three in front ------------------------------------------------------------------------------------------------------------------

func _blink(seed_: float, each: float) -> float:
	var x: float = fposmod(t + seed_, each + 0.9 * sin(seed_ * 5.0))
	return maxf(_hill(x, 0.0, 0.07, 0.09, 0.19), 0.0 if fposmod(seed_, 2.0) > 1.0 else _hill(x, 0.30, 0.36, 0.38, 0.47))


func _stand(_way: float, at_p: Vector3, turned: float) -> Array:
	return [at_p, turned]


func _greet() -> void:
	# what goes on behind them: who has just come down, and who comes out of which gate
	var c: float = fposmod(t + 7.6, EVERY * 2.0)
	var out_at: Array = []
	for k in 2:
		out_at.append(DROP + REST + 0.3 + float(_doors[k]) / SPEED + EVERY * float(k))
	var since: Array = [wrapf(c - fposmod(out_at[0], EVERY * 2.0), -EVERY, EVERY), wrapf(c - fposmod(out_at[1], EVERY * 2.0), -EVERY, EVERY)]        # seconds since one stepped out of each gate
	var to_blue: float = _hill(since[0], -0.55, 0.15, 1.5, 2.2)
	var to_pink: float = _hill(since[1], -0.55, 0.15, 1.5, 2.2)
	for k in 3:
		var h: Array = _hosts[k]
		var seed_: float = 1.3 + 2.1 * float(k)
		var breath: float = 0.011 * sin(t * (2.1 + 0.3 * float(k)) + seed_)
		var idle: float = 0.10 * sin(t * 0.53 + seed_ * 2.0)
		var how: Dictionary = {"going": 0.0, "squash": breath, "feel": Vector2(0.11 * sin(t * 1.9 + seed_), 0.08 * sin(t * 2.6 + seed_ * 1.7)), "smile": 0.55 + 0.25 * sin(t * 0.7 + seed_),
			"tilt": 0.025 * sin(t * 1.15 + seed_), "arms": Vector2(-0.34 + 0.05 * sin(t * 2.0 + seed_), -0.34 + 0.05 * sin(t * 1.8 + seed_ + 1.0)), "lids": 0.50, "look": 0.0, "gaze": Vector2(idle, 0.05 * sin(t * 0.41 + seed_))}
		if k == 0:          # the tall one waves at us, then looks round as a blue one steps out behind it
			var w: float = _hill(since[1], -0.35, 0.10, 2.3, 2.8)
			how["arms"] = Vector2(lerpf(how["arms"].x, 1.35, w), how["arms"].y)
			how["wave"] = Vector2(0.42 * sin(t * 9.0) * w + 0.25 * w, 0.0)
			how["tilt"] = float(how["tilt"]) - 0.07 * w
			how["look"] = -0.62 * to_blue
			how["gaze"] += Vector2(-0.55 * to_blue, 0.06 * to_blue)
			how["lids"] = 0.46 + 0.35 * maxf(w * 0.6, to_blue)
			how["smile"] = lerpf(how["smile"], 1.0, w)
		elif k == 1:        # the little one hops for joy, once for every blue one through its gate, and winks
			var j: Vector2 = _hopped(float(since[0]), 0.10, 0.52)
			var j2: Vector2 = _hopped(float(since[0]), 0.80, 1.18)
			how["hop"] = 0.24 * j.x + 0.18 * j2.x
			how["squash"] = breath + (j.y if float(since[0]) < 0.75 else j2.y)
			how["arms"] += Vector2.ONE * (1.25 * maxf(j.x, j2.x) + 0.25 * _hill(since[0], -0.1, 0.1, 1.2, 1.6))
			how["feel"] += Vector2(0.0, -0.45 * (j.x + j2.x))
			how["look"] = 0.30 * to_pink - 0.10 * to_blue
			how["gaze"] += Vector2(0.45 * to_pink - 0.40 * to_blue, 0.12 * maxf(to_pink, to_blue))
			how["wink"] = _hill(since[0], 2.35, 2.45, 2.72, 2.86)
			how["lids"] = 0.55 + 0.35 * maxf(j.x, to_pink * 0.6)
			how["smile"] = lerpf(how["smile"], 1.0, _hill(since[0], 0.0, 0.2, 2.6, 3.2))
		else:               # the wide one watches the three-eyed ones come out, and cheers with both arms
			var j: Vector2 = _hopped(float(since[1]), 0.72, 1.12)
			var cheer: float = _hill(since[1], 0.35, 0.70, 1.5, 2.0)
			how["look"] = 0.55 * to_pink * (1.0 - cheer * 0.8)
			how["gaze"] += Vector2(0.50 * to_pink * (1.0 - cheer), 0.08 * to_pink)
			how["arms"] += Vector2(1.45, 1.45) * cheer
			how["wave"] = Vector2(1.0, 1.0) * 0.30 * sin(t * 11.0) * cheer
			how["hop"] = 0.16 * j.x
			how["squash"] = breath + j.y
			how["lids"] = 0.44 + 0.40 * maxf(to_pink * 0.7, cheer)
			how["smile"] = lerpf(how["smile"], 1.0, maxf(cheer, to_pink * 0.6))
		how["lids"] = lerpf(float(how["lids"]), -1.0, _blink(seed_, 3.3 + 0.5 * float(k)))
		var b: RefCounted = h[0]
		b.walk(_stand.bind(h[1], h[2]), 0.0, 2.2 * [0.86, 0.86, 0.92][k], 1.0, how)
		b.shade_mat.set_shader_parameter("seen", 1.0 - 1.6 * float(how.get("hop", 0.0)))        # (its shade is fainter while it is in the air)


# --- what is drawn in 2-D: the saucer, and light -------------------------------------------------------------------------------------------

func _spun() -> float:
	return fposmod(t * SPIN, TAU)


func _bob() -> Vector2:
	return Vector2(2.6 * sin(t * 0.61), 13.0 + 4.2 * sin(t * 0.97)) * _s


func _draw_ship(d: Control) -> void:
	var o: Vector2 = _o + _bob()
	d.draw_texture_rect(_ship, Rect2(o + PART.position * _s, PART.size * _s), false)


func _draw_lids(d: Control) -> void:
	var o: Vector2 = _o + _bob()
	var shut: float = _blink(0.4, 4.1)
	if shut > 0.02:
		for p: Vector2 in PILOT:
			var r: float = 15.0 * _s
			d.draw_set_transform(o + p * _s - Vector2(0.0, r * (1.0 - shut)), 0.0, Vector2(1.0, maxf(shut, 0.05)))
			d.draw_circle(Vector2.ZERO, r, Color(0.86, 0.60, 0.33), true, -1.0, true)
		d.draw_set_transform(Vector2.ZERO)


func _draw_light(d: Control) -> void:
	var bob: Vector2 = _bob()
	# the saucer's lights, running round its rim
	for k in 24:
		var a: float = fposmod(TAU * (float(k) + 0.5) / 24.0 + _spun(), TAU)
		var seen: float = smoothstep(-0.30, -0.10, sin(a))
		if seen <= 0.0:
			continue
		var q: float = fposmod(float(k) / 8.0 - t * 0.55, 1.0)
		var on: float = 0.20 + 0.80 * _hill(q, 0.0, 0.18, 0.30, 0.75)
		var p: Vector3 = SHIP + Vector3(cos(a), 0.0, sin(a)) * RIM
		soft_at(d, at(p) + bob, unit_at(p) * 0.62, Color(1.0, 0.78, 0.40, 0.75 * on * seen))
	# rings of light going down the ray
	for k in 3:
		var q: float = fposmod(t * 0.30 + float(k) / 3.0, 1.0)
		var y: float = lerpf(5.7, 0.25, q)
		var r: float = lerpf(1.26, 2.02, q)
		var c: Vector2 = at(Vector3(PAD.x, y, PAD.z))
		var high: float = absf(at(Vector3(PAD.x, y, PAD.z + r)).y - at(Vector3(PAD.x, y, PAD.z - r)).y) * 0.5
		var u: float = unit_at(Vector3(PAD.x, y, PAD.z))
		var pts: PackedVector2Array = PackedVector2Array()
		for i in 41:
			pts.append(c + Vector2(cos(TAU * float(i) / 40.0) * r * u, sin(TAU * float(i) / 40.0) * high))
		d.draw_polyline(pts, Color(0.55, 1.0, 0.95, 0.30 * sin(PI * q)), 2.6 * _s, true)
	# the light of the ray on whoever is in it
	for m: Array in _comers:
		var b: RefCounted = m[0]
		var up: float = b.p.y - PAD.y
		if b.seen > 0.01 and up > 0.02 and absf(b.p.x) < 0.5 and b.p.z < -7.0:
			var mid: Vector3 = b.p + Vector3(0.0, 0.8, 0.0)
			var k: float = clampf(up / 1.2, 0.0, 1.0)
			soft_at(d, at(mid), unit_at(mid) * 2.0, Color(0.50, 1.0, 0.95, 0.20 * k + 0.75 * (1.0 - b.seen) + 0.30 * _hill(up, 1.5, 3.0, 3.6, 4.6)))
	soft_at(d, at(Vector3(0.0, 5.9, -8.0)) + bob, unit_at(PAD) * 1.9, Color(0.60, 1.0, 0.97, 0.22 + 0.16 * _in_ray))
	# a gate's film, bright as someone goes through it
	for k in 2:
		var side: float = -1.0 if k == 0 else 1.0
		var g: Vector3 = Vector3(GATE.x * side, GATE.y, GATE.z)
		var hue: Color = Color(0.30, 0.62, 1.0) if k == 0 else Color(1.0, 0.36, 0.78)
		var f: float = _flare[k]
		if f > 0.01:
			d.draw_set_transform(at(g), 0.0, Vector2(cos(GATE_YAW), 1.0) * unit_at(g))
			d.draw_circle(Vector2.ZERO, GATE_R - 0.02, Color(hue, 0.26 * f), true, -1.0, true)
			d.draw_set_transform(Vector2.ZERO)
			soft_at(d, at(g), unit_at(g) * 2.9, Color(hue, 0.42 * f))
			for i in 14:
				var a: float = TAU * (h01(i * 7 + k) + 0.06 * t)
				var far_: float = GATE_R * (0.55 + (1.0 - f) * (0.7 + 0.6 * h01(i + 40)))
				var p: Vector3 = g + Vector3(cos(a) * far_ * cos(GATE_YAW), sin(a) * far_, 0.3)
				soft_at(d, at(p), unit_at(p) * (0.06 + 0.07 * h01(i + 90)), Color(hue.lightened(0.45), 0.95 * f))
	# a few stars that twinkle
	for k in 14:
		var p: Vector2 = _o + Vector2(90.0 + 1060.0 * h01(k + 200), 20.0 + 250.0 * h01(k + 300)) * _s
		var a: float = pow(maxf(sin(t * (0.7 + 0.9 * h01(k + 400)) + float(k) * 2.1), 0.0), 4.0)
		if a > 0.02 and not Rect2(PART.position * _s + _o, PART.size * _s).grow(10.0).has_point(p):
			soft_at(d, p, (5.0 + 5.0 * h01(k + 500)) * _s, Color(0.85, 0.92, 1.0, 0.9 * a))


func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Aliens", "Work the spaceport gates", Color(0.70, 1.0, 0.85), Color(0.03, 0.05, 0.12), Color(0.4, 1.0, 0.8, 0.30))
