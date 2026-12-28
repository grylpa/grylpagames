extends "res://scripts/scene_poster.gd"

# FRIENDS' OPENING POSTER (main.gd menu_backdrop()): A WALK IN THE PARK AT SUNSET -- the game's own story (the author: "a park, a path, a person walking and people coming at him. he waves at some and
# they wave back, he ignores some. a warm scene, at sunset. but be extra good with drawing people"). A young man strolls along the near side of the path, left to right; people come the other way along
# its far side and pass behind him. A FRIEND: he raises his hand and waves, they wave back, both say "Hi!"; a stranger: they pass. One person comes by on each of his walks, then he sets off again.
# THE PARK IS A RAY-MARCHED PICTURE with its lamps apart (2026-12-28, devtools/scenes/friendspark.glsl; scripts/scene_poster.gd; it was drawn flat before): the lake really moves, a lamp brightens as
# someone comes under it, leaves fall, birds cross, insects circle the lamps. THE PEOPLE are real 3-D bodies (walkers_view.gd), their poses from walker.gd; their shadows fall away from the picture's
# own sun and its own lamps. Made up, never the board.
# Earlier posters (git history): a park of photo cards and 3-D walkers ("both cards and funny people?"), photos on a string ("a memorial wall"), women at townhouse windows ("creepy").

const WALKER: GDScript = preload("res://friends/scripts/walker.gd")
const VIEW: GDScript = preload("res://friends/scripts/walkers_view.gd")
const PATH_Y: float = 0.55               # the path's height over the lake (friendspark.glsl), and
const HIS_Z: float = 0.0                 # where on it he walks, and
const THEIR_Z: float = -1.05             # they
const HEAD_M: float = 0.232              # a head, in meters: his body is 7.6 of them
const SUN_AT: Vector3 = Vector3(0.112, 0.078, -1.0)
const LAMPS: Array = [[-1.35, 0], [2.35, 1], [-5.00, 2], [6.00, 2]]          # x, and which lamp of the picture
const LAMP_Z: float = -2.18
const LAMP_UP: float = 2.62

# the people who come by, one a walk, in this order (walk n brings PEOPLE[n]); FRIEND says whether he knows them -- the
# FIRST is always a friend, so the poster opens on a greeting (the author)
const PEOPLE: Array = [
	{"friend": true, "skin": Color(0.80, 0.58, 0.45), "female": true, "top": "coat", "top_col": Color(0.66, 0.36, 0.22), "bottom_col": Color(0.20, 0.20, 0.25),
		"hair": "bun", "hair_col": Color(0.30, 0.19, 0.12), "bag": Color(0.46, 0.28, 0.18), "hem": 0.95, "tall": 0.93, "face": "b"},
	{"friend": false, "skin": Color(0.62, 0.44, 0.32), "top": "jacket", "top_col": Color(0.26, 0.40, 0.34), "bottom_col": Color(0.36, 0.32, 0.26),
		"hair": "short", "hair_col": Color(0.10, 0.07, 0.06), "hat": "beanie", "hat_col": Color(0.70, 0.52, 0.22), "tall": 1.08, "face": "a", "beard": true},
	{"friend": true, "skin": Color(0.55, 0.38, 0.28), "female": true, "top": "jacket", "top_col": Color(0.86, 0.76, 0.58),
		"bottom_col": Color(0.22, 0.30, 0.46), "hair": "ponytail", "hair_col": Color(0.10, 0.07, 0.06), "tall": 0.97, "face": "d"},
	{"friend": true, "skin": Color(0.88, 0.72, 0.60), "top": "jacket", "top_col": Color(0.62, 0.22, 0.24), "bottom_col": Color(0.22, 0.24, 0.30),
		"hair": "curly", "hair_col": Color(0.40, 0.24, 0.12), "tall": 1.0, "face": "d"},
	{"friend": false, "skin": Color(0.86, 0.70, 0.58), "female": true, "top": "coat", "top_col": Color(0.28, 0.30, 0.44), "bottom_col": Color(0.18, 0.18, 0.22),
		"hair": "bob", "hair_col": Color(0.78, 0.66, 0.42), "hem": 1.0, "tall": 0.90, "face": "b"},
	{"friend": false, "skin": Color(0.84, 0.68, 0.56), "top": "coat", "top_col": Color(0.34, 0.36, 0.32), "bottom_col": Color(0.30, 0.28, 0.25),
		"hair": "short", "hair_col": Color(0.72, 0.72, 0.70), "hat": "cap", "hat_col": Color(0.44, 0.38, 0.30), "stride": 4.4, "hem": 1.0, "swing": 0.7, "tall": 1.04, "face": "c", "beard": true},
]
const HIM: Dictionary = {"skin": Color(0.86, 0.66, 0.52), "top": "jacket", "top_col": Color(0.30, 0.42, 0.56), "bottom_col": Color(0.24, 0.24, 0.30),
	"hair": "short", "hair_col": Color(0.26, 0.16, 0.10), "scarf": Color(0.80, 0.34, 0.22), "stride": 4.8, "face": "a"}

var _w: float = 680.0
var _hs: float = 30.0             # his head's size on the screen
var _yn: float = 800.0            # the near side of the path (his feet)
var _yf: float = 760.0            # the far side (theirs)
var _far_k: float = 0.86          # the far side's people a little smaller

var _him: RefCounted = null
var _people: Array = []           # a walker per entry of PEOPLE
var _view: Sprite2D = null        # the people, real 3-D (walkers_view.gd): PEOPLE in their order, then him
var _shadows: CanvasGroup = null
var _shadow_draw: Node2D = null
var _birds: Control = null
var _glints: Array = []           # the sun's sparkles on the lake: [where, half their size, how fast, when]
var _words: Control = null
var _near_lamp: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0])


func _scene() -> void:
	folder = "friends"
	stem = "park"
	pic = Vector2(1240.0, 1240.0)
	eye = Vector3(0.0, 2.9, 6.3)
	pitch = 0.149
	focal = 1000.0
	near_by = 3.0
	colors = [Color(1.0, 0.70, 0.36), Color(1.0, 0.70, 0.36), Color(1.0, 0.70, 0.36)]
	water = 1.0
	horizon = 380.0
	foot = 900.0


func _more_setup() -> void:
	_birds = veiled(_paint_birds)
	_him = WALKER.new(HIM)
	for lk in PEOPLE:
		_people.append(WALKER.new(lk))
	# the shadows in one group, so where parts (or people) overlap the shade is no darker
	_shadows = CanvasGroup.new()
	_shadows.self_modulate = Color(1.0, 1.0, 1.0, 0.52)
	add_child(_shadows)
	_shadow_draw = Node2D.new()          # (not a Control: in the group one was never seen)
	_shadow_draw.draw.connect(func() -> void: _paint_shadows(_shadow_draw))
	_shadows.add_child(_shadow_draw)
	_view = VIEW.new()
	add_child(_view)
	_view.call("build", PEOPLE + [HIM])
	_words = _layer(_paint_greetings, false)


# (told while it is still being set up, too)
func _shown_changed(shown: bool) -> void:
	if _view != null:
		_view.call("show_if", shown)


func _laid_out() -> void:
	_w = float(MainGlobals.full_screen_size.x)
	var his: Vector3 = Vector3(0.0, PATH_Y, HIS_Z)
	var theirs: Vector3 = Vector3(0.0, PATH_Y, THEIR_Z)
	_hs = unit_at(his) * HEAD_M
	_yn = at(his).y
	_yf = at(theirs).y
	_far_k = unit_at(theirs) / unit_at(his)
	_glints.clear()
	for k in 60:
		var f: float = float(k)
		var u: float = fposmod(f * 0.618, 1.0)
		var far: float = 1.0 / lerpf(1.0 / 70.0, 1.0 / 17.5, u)
		var off: float = (fposmod(f * 0.377, 1.0) + fposmod(f * 0.713, 1.0) - 1.0) * (0.030 + 0.075 * u)
		var p: Vector3 = Vector3((SUN_AT.x + off) * far, 0.0, eye.z - far)
		if not hidden_at(p):
			_glints.append([at(p), Vector2(7.0 + 11.0 * u, 1.5 + 1.6 * u) * _s, 1.6 + 1.9 * fposmod(f * 0.53, 1.0), f * 2.4])


func _live(delta: float) -> void:
	_him.set("t", t)
	for w: RefCounted in _people:
		w.set("t", t)
	_stand_people()
	_wave_state(delta)
	# a lamp brightens as someone comes under it
	var want: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0])
	for wv: Array in _walkers_now():
		for lp: Array in LAMPS:
			var off: float = absf(float(wv[1]) - at(Vector3(float(lp[0]), PATH_Y, THEIR_Z)).x) / (_hs * 7.0)
			var i: int = lp[1]
			want[i] = maxf(want[i], 1.0 - smoothstep(0.15, 1.0, off))
	for i in 3:
		_near_lamp[i] = lerpf(_near_lamp[i], want[i], 1.0 - exp(-delta * 3.0))
		lamp(i, 0.72 + 0.50 * _near_lamp[i] + 0.03 * sin(t * (1.9 + 0.4 * float(i)) + float(i) * 2.0))
	for c: CanvasItem in [_birds, _shadow_draw, _words]:
		c.queue_redraw()


# --- the people -----------------------------------------------------------------------------------------------------

# his walk across, and the two who come by on each: where they meet him (a share of the screen), who they are
const MEET_AT: Array = [0.47]
const PACE_THEM: float = 1.30      # their cadence against his

func _speed() -> float:
	# head units a second * the head's size: a stroll (with his stride, ~0.92 strides a second)
	return _hs * 4.4

# a person's speed on the screen: their own stride and size at PACE_THEM times his cadence
func _speed_of(idx: int) -> float:
	var lk: Dictionary = PEOPLE[idx]
	return _speed() * _far_k * float(lk.get("tall", 1.0)) * float(lk.get("stride", 4.7)) / float(HIM["stride"]) * PACE_THEM

# his walk across; out at the right, he comes straight back in at the left (the author: "dont wait"). So ONE person comes
# by on each walk, met near the middle (MEET_AT), and the people walk a little FASTER than he strolls (`_speed_of`,
# PACE_THEM): only then is everyone he meets on screen during that walk alone -- the next walk's person comes in at the
# right only after he has gone out there (else he passed them once, then met them), and the last walk's has gone out at
# the left before he comes back in (else he met them, then passed them again). Checked by simulation, phone and desktop.
func _cycle() -> float:
	return (_w + 2.0 * _margin()) / _speed()

func _margin() -> float:
	return _hs * 2.2

# where everyone is at time tt: [his x (or NAN between walks), [[person index, x, wave], ...]]
func _scene_at(tt: float) -> Array:
	var cyc: float = _cycle()
	var v: float = _speed()
	var mg: float = _margin()
	var n: int = int(floor(tt / cyc))
	var local: float = tt - float(n) * cyc
	var his_x: float = -mg + v * local
	var out: Array = []
	# the walkers of this walk and the next (the next walk's first is already on its way as this one ends)
	for wk in [n - 1, n, n + 1]:
		for m in MEET_AT.size():
			var idx: int = posmod(wk * MEET_AT.size() + m, PEOPLE.size())
			var meet_x: float = _w * float(MEET_AT[m])
			var t_meet: float = float(wk) * cyc + (meet_x + mg) / v
			var vk: float = _speed_of(idx)
			var x: float = meet_x - vk * (tt - t_meet)
			if x > -mg and x < _w + mg:
				out.append([idx, x, wk, t_meet])
	return [his_x if his_x < _w + mg else NAN, out, n]

var _wave_his: float = 0.0
var _wave_them: Dictionary = {}
var _greet_start: Dictionary = {}   # when each greeting began: he says "Hi!" first, they answer a beat later
var _say_his: float = 0.0
var _say_them: Dictionary = {}
const SAY_S: float = 0.85
const ANSWER_S: float = 0.30

func _wave_state(delta: float) -> void:
	var sc: Array = _scene_at(t)
	var his_x: float = sc[0]
	var want_his: float = 0.0
	for e in sc[1]:
		var idx: int = e[0]
		var x: float = e[1]
		var key: String = "%d_%d" % [int(e[2]), idx]
		var friend: bool = bool(PEOPLE[idx]["friend"])
		var want: float = 0.0
		# only the people of THIS walk of his, as they come up to him and just after they pass
		if friend and not is_nan(his_x) and int(e[2]) == int(sc[2]):
			var gap: float = x - his_x
			# from a little before they meet until a little after they have passed
			if gap < _hs * 10.5 and gap > _hs * 1.8:
				want = 1.0
				if not _greet_start.has(key):
					_greet_start[key] = t
		if want > 0.0:
			want_his = 1.0
		var cur: float = float(_wave_them.get(key, 0.0))
		_wave_them[key] = move_toward(cur, want, delta * 3.2)
	_wave_his = move_toward(_wave_his, want_his, delta * 3.2)
	# the words: his for SAY_S from the greeting's start, theirs from ANSWER_S later, each fading in and out
	var say_his: float = 0.0
	for e3 in sc[1]:
		var key3: String = "%d_%d" % [int(e3[2]), int(e3[0])]
		if _greet_start.has(key3):
			var since: float = t - float(_greet_start[key3])
			say_his = maxf(say_his, _say_curve(since))
			_say_them[key3] = _say_curve(since - ANSWER_S)
	_say_his = say_his
	# forget the ones gone by
	if _greet_start.size() > 12:
		var keep2: Dictionary = {}
		for e4 in sc[1]:
			var k4: String = "%d_%d" % [int(e4[2]), int(e4[0])]
			if _greet_start.has(k4):
				keep2[k4] = _greet_start[k4]
		_greet_start = keep2
	if _wave_them.size() > 12:
		var keep: Dictionary = {}
		for e2 in sc[1]:
			var k2: String = "%d_%d" % [int(e2[2]), int(e2[0])]
			if _wave_them.has(k2):
				keep[k2] = _wave_them[k2]
		_wave_them = keep

func _say_curve(since: float) -> float:
	if since <= 0.0 or since >= SAY_S:
		return 0.0
	return minf(1.0, minf(since / 0.15, (SAY_S - since) / 0.25))

# everyone on the path now: [walker, x, ground y, head size, facing], the far side first
func _walkers_now() -> Array:
	var sc: Array = _scene_at(t)
	var his_x: float = sc[0]
	var walkers: Array = []
	for e in sc[1]:
		var idx: int = e[0]
		var x: float = e[1]
		var w: RefCounted = _people[idx]
		# each their own height
		var hk: float = _hs * _far_k * float((PEOPLE[idx] as Dictionary).get("tall", 1.0))
		w.set("dist", (_w + _margin() - x) / hk)
		w.set("wave_w", float(_wave_them.get("%d_%d" % [int(e[2]), idx], 0.0)))
		walkers.append([w, x, _yf, hk, -1.0, float(_say_them.get("%d_%d" % [int(e[2]), idx], 0.0))])
	if not is_nan(his_x):
		_him.set("dist", (his_x + _margin()) / _hs)
		_him.set("wave_w", _wave_his)
		walkers.append([_him, his_x, _yn, _hs, 1.0, _say_his])
	return walkers

func _stand_people() -> void:
	_view.call("fit", Rect2(0.0, _yf - 8.9 * _hs, _w, _yn - _yf + 9.5 * _hs), at(eye + SUN_AT * 100.0), _hs)
	_view.call("hide_all")
	for wv: Array in _walkers_now():
		var who: RefCounted = wv[0]
		var i: int = _people.find(who)
		var him: bool = i < 0
		var look: Dictionary = who.get("look")
		_view.call("stand", PEOPLE.size() if him else i, Vector2(wv[1], wv[2]), float(wv[3]), 4.0 if him else 0.0, who.call("pose"), float(wv[4]),
			float(who.get("wave_w")), float(look.get("swing", 1.0)))


# the shadows on the path: away from the sun, long, toward us; and one from each lamp they are near, as faint as its light is there
func _paint_shadows(d: CanvasItem) -> void:
	for wv: Array in _walkers_now():
		var z: float = HIS_Z if wv[0] == _him else THEIR_Z
		var foot_at: Vector3 = Vector3((float(wv[1]) - at(Vector3(0.0, PATH_Y, z)).x) / unit_at(Vector3(0.0, PATH_Y, z)), PATH_Y, z)
		_shade(d, wv, foot_at, Vector2(-0.292, 2.575), 1.0)
		for lp: Array in LAMPS:
			var from: Vector2 = Vector2(foot_at.x - float(lp[0]), foot_at.z - LAMP_Z)
			var far: float = from.length()
			var strong: float = 0.50 * clampf(1.0 - far / 3.6, 0.0, 1.0)
			if strong > 0.02:
				_shade(d, wv, foot_at, from / (LAMP_UP - 0.9), strong, false)

# one shadow: `run`, how far along the ground (x, z) it goes for each meter of the body's height
func _shade(d: CanvasItem, wv: Array, foot_at: Vector3, run: Vector2, strong: float, anew: bool = true) -> void:
	var step: float = 0.12
	var tip: Vector2 = (at(foot_at + Vector3(run.x, 0.0, run.y) * step) - at(foot_at)) / (step * unit_at(foot_at))
	var hk: float = wv[3]
	var xf: Transform2D = Transform2D(Vector2(hk * float(wv[4]), 0.0), -tip * hk, Vector2(wv[1], wv[2]))
	(wv[0] as RefCounted).call("paint_shadow", d, xf, Color(0.12, 0.05, 0.12, strong), anew)


func _paint_greetings(d: Control) -> void:
	for wv: Array in _walkers_now():
		var say: float = wv[5]
		if say > 0.01:
			var hk: float = wv[3]
			_bubble(d, Vector2(float(wv[1]) + float(wv[4]) * hk * 0.9, float(wv[2]) - hk * 8.6), say, float(wv[4]))


# --- the park's small life --------------------------------------------------------------------------------------------

func _paint_birds(d: Control) -> void:
	for b in 3:
		var u: float = fposmod(t / (30.0 + 7.0 * float(b)) + float(b) * 0.37, 1.0)
		var p: Vector2 = Vector2(lerpf(-40.0, _w + 40.0, u), at(Vector3(0.0, 9.0 + 2.2 * float(b), -40.0)).y + sin(t * 0.7 + float(b)) * _hs * 0.3)
		var flap: float = sin(t * (7.0 + float(b)) + float(b)) * smoothstep(-0.5, 0.3, sin(t * 0.8 + float(b) * 2.0))
		var s: float = _hs * (0.26 - 0.04 * float(b))
		d.draw_polyline(PackedVector2Array([p + Vector2(-s, -s * 0.35 * flap), p + Vector2(-s * 0.4, -s * 0.1 * flap - s * 0.12), p,
			p + Vector2(s * 0.4, -s * 0.1 * flap - s * 0.12), p + Vector2(s, -s * 0.35 * flap)]), Color(0.24, 0.12, 0.18, 0.85), maxf(1.0, s * 0.16), true)


# the sun's sparkles on the lake, spread wider the nearer they are; and insects round the lamps
func _draw_under(d: Control) -> void:
	for g: Array in _glints:
		var how: float = pow(maxf(0.0, sin(t * float(g[2]) + float(g[3]))), 3.0)
		if how > 0.02:
			var c: Vector2 = g[0]
			var half: Vector2 = g[1]
			d.draw_texture_rect(_soft, Rect2(c - half, half * 2.0), false, Color(1.0, 0.86, 0.58, 0.85 * how))
	for lp: Array in LAMPS:
		for k in 5:
			var f: float = float(k)
			var a: float = t * (1.3 + 0.37 * f) + f * 2.1 + float(lp[0])
			var p: Vector3 = Vector3(float(lp[0]) + cos(a) * (0.26 + 0.09 * sin(t * 0.9 + f)), PATH_Y + LAMP_UP + 0.10 * sin(a * 1.7 + f) + 0.12 * sin(t * 0.6 + f * 3.0), LAMP_Z + 0.2 * sin(a))
			soft_at(d, at(p), 3.6 * _s, Color(1.0, 0.82, 0.48, 0.75))


# leaves coming down from the two trees, turning as they fall
func _draw_over(d: Control) -> void:
	for k in 9:
		var f: float = float(k)
		var period: float = 8.0 + 1.3 * fposmod(f * 2.7, 3.0)
		var n: float = floorf(t / period + f * 0.391)
		var u: float = fposmod(t / period + f * 0.391, 1.0)
		var h: float = fposmod(sin(n * 12.9 + f * 78.2) * 437.58, 1.0)
		var z: float = -2.9 + 0.7 * fposmod(h * 7.0, 1.0)
		var x: float = (-3.6 + 3.0 * h if k % 2 == 0 else 3.0 + 2.6 * h) + 0.30 * sin(u * 13.0 + f) + 0.5 * u
		var p: Vector2 = at(Vector3(x, lerpf(4.1, PATH_Y + 0.02, u), z))
		var a: float = smoothstep(0.0, 0.05, u) * (1.0 - smoothstep(0.94, 1.0, u))
		var s: float = unit_at(Vector3(x, 1.0, z)) * 0.052
		var wide: float = 0.25 + 0.75 * absf(sin(t * (2.1 + 0.3 * f) + f))
		d.draw_set_transform(p, sin(u * 13.0 + f + 1.0) * 0.9 + f, Vector2(s, s * wide))
		d.draw_colored_polygon(LEAF, (Color(0.86, 0.42, 0.12) if k % 3 != 0 else Color(0.90, 0.64, 0.18)) * Color(1.0, 1.0, 1.0, a))
	d.draw_set_transform(Vector2.ZERO)

const LEAF: PackedVector2Array = [Vector2(-1.0, 0.0), Vector2(-0.45, -0.42), Vector2(0.25, -0.44), Vector2(1.0, 0.0), Vector2(0.25, 0.44), Vector2(-0.45, 0.42)]


# (for devtools/probe_motion.gd) who walks, as boxes: [what, where, half its size, what it may touch]
func solids() -> Array:
	var out: Array = []
	for wv: Array in _walkers_now():
		var z: float = HIS_Z if wv[0] == _him else THEIR_Z
		var x: float = (float(wv[1]) - at(Vector3(0.0, PATH_Y, z)).x) / unit_at(Vector3(0.0, PATH_Y, z))
		out.append(["walker %d" % _people.find(wv[0]), Transform3D(Basis.IDENTITY, Vector3(x, PATH_Y + 0.88, z)), Vector3(0.22, 0.85, 0.24), ""])
	return out


func _bubble(d: Control, where: Vector2, a: float, facing: float) -> void:
	var font: Font = MainGlobals.get_text_font()
	var fs: int = int(maxf(12.0, _hs * 0.62))
	var tw: float = font.get_string_size("Hi!", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var r: Rect2 = Rect2(where - Vector2(tw * 0.5 + fs * 0.45, fs * 0.95), Vector2(tw + fs * 0.9, fs * 1.3))
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.97, 0.90, 0.92 * a)
	sb.set_corner_radius_all(int(fs * 0.6))
	sb.shadow_color = Color(0.2, 0.08, 0.1, 0.25 * a)
	sb.shadow_size = 4
	d.draw_style_box(sb, r)
	var tail: PackedVector2Array = PackedVector2Array([Vector2(where.x - facing * fs * 0.25, r.end.y - 1.0), Vector2(where.x + facing * fs * 0.15, r.end.y - 1.0),
		Vector2(where.x - facing * fs * 0.45, r.end.y + fs * 0.45)])
	d.draw_colored_polygon(tail, Color(1.0, 0.97, 0.90, 0.92 * a))
	d.draw_string(font, Vector2(r.position.x + fs * 0.45, r.position.y + fs * 0.98), "Hi!", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.55, 0.22, 0.16, a))

func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Friends", "Recognize your friends on an evening stroll", Color(1.0, 0.90, 0.66), Color(0.16, 0.08, 0.16),
		Color(1.0, 0.78, 0.46, 0.25))
