extends "res://scripts/scene_poster.gd"

# STORM'S OPENING POSTER (main.gd menu_backdrop()): AN OLD HOUSE IN THE STORM (2026-12-25; plain solids before): clapboard and a shingled
# turret, a porch with its lantern lit, somebody passing behind a curtain, a leaning picket fence, the yard under water with the windows
# lying in it, a bare tree bent by the wind. Every bolt of lightning truly lights it all, with its own hard shadows. Live: the clouds, the
# bolts BEHIND the house, rain far and near, drips off the porch, rings in the puddles, smoke torn off the chimney, leaves, thunder.
# THE WORLD IS A RAY-MARCHED PICTURE with its lamps apart (devtools/scenes/storm.glsl; scripts/scene_poster.gd). Made up, never the board.

const NEAR_DROPS: int = 150
const FAR_DROPS: int = 110
const LEAVES: int = 9
const HOME: Vector3 = Vector3(0.05, 0.0, -0.6)      # the house's place and turn, as in the scene
const YAW: float = 0.45
const PUDDLES: Array = [Vector3(1.07, 0.0, 5.39), Vector3(1.33, 0.0, 3.84), Vector3(-2.56, 0.0, 3.03), Vector3(1.29, 0.0, 4.14), Vector3(-2.28, 0.0, 4.84), Vector3(1.72, 0.0, 5.56), Vector3(0.32, 0.0, 4.73), Vector3(-2.47, 0.0, 5.58), Vector3(0.10, 0.0, 2.47), Vector3(-2.54, 0.0, 5.11), Vector3(0.79, 0.0, 5.51), Vector3(-2.21, 0.0, 3.23), Vector3(-0.22, 0.0, 4.58), Vector3(2.30, 0.0, 5.45), Vector3(0.91, 0.0, 3.87), Vector3(1.34, 0.0, 5.50)]

var _near_rain: Array = []
var _far_rain: Array = []
var _bolt: Array = []
var _bolt_at: float = -10.0
var _next_bolt: float = 1.4
var _bolt_top: Vector2 = Vector2.ZERO
var _strokes: Array = [0.0]
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _sky_layer: Control = null


func _scene() -> void:
	live_title = true          # the name brightens with the lightning
	folder = "storm"
	eye = Vector3(0.0, 2.0, 9.2)
	pitch = 0.118
	focal = 810.0
	near_by = 4.0
	colors = [Color(1.0, 0.66, 0.30), Color(1.0, 0.74, 0.42), Color(0.70, 0.80, 1.0)]
	horizon = 255.0
	foot = 830.0
	_rng.seed = 7
	for _i in NEAR_DROPS:
		_near_rain.append([_rng.randf(), _rng.randf(), _rng.randf_range(0.9, 1.4), _rng.randf_range(0.7, 1.2)])
	for _i in FAR_DROPS:
		_far_rain.append([_rng.randf(), _rng.randf(), _rng.randf_range(0.5, 0.8), _rng.randf_range(0.4, 0.7)])


func _more_setup() -> void:
	_sky_layer = veiled(_draw_sky)


func _live(_delta: float) -> void:
	if t >= _next_bolt:
		_bolt_at = t
		_make_bolt()
		_next_bolt = t + _rng.randf_range(4.5, 8.0)
		_thunder_at = t + _rng.randf_range(0.1, 0.5)
	if _thunder_at > 0.0 and t >= _thunder_at:
		_thunder_at = -1.0
		_thunder()
	lamp(0, 0.92 + 0.04 * sin(t * 1.1))
	lamp(1, 0.95 + 0.10 * sin(t * 5.3) * sin(t * 2.1))
	lamp(2, _flash() * 1.15)
	_sky_layer.queue_redraw()


# a point of the house, in its own axes, on the screen
func _seen(p: Vector3) -> Vector2:
	return at(HOME + Vector3(cos(YAW) * p.x - sin(YAW) * p.z, p.y, sin(YAW) * p.x + cos(YAW) * p.z))


func _flash() -> float:
	var u: float = t - _bolt_at
	if u < 0.0 or u > 0.9:
		return 0.0
	var g: float = 0.0
	for sk in _strokes:
		var du: float = u - float(sk)
		if du >= 0.0:
			g = maxf(g, exp(-du * 12.0) * (1.0 if float(sk) == 0.0 else 0.75))
	return g


func _wind() -> float:
	return 0.6 + 0.4 * sin(t * 0.7) * sin(t * 0.31 + 1.0)


# THE THUNDER after each bolt: the game's own recorded rolls, 0.1-0.5 s after the flash, as loud as in the game; only from the menu on the
# screen, never from the off-screen copy that prepares a poster's shaders; a roll still rumbling stops when the menu closes.
var _thunder_at: float = -1.0
var _thunder_turn: bool = false
var _thunder_ready: bool = false

func _thunder() -> void:
	if not is_visible_in_tree() or get_viewport().get_parent() is ShaderWarmer:
		return
	var g: GenericGameUtil = StormG.game
	if g == null:
		return
	if not _thunder_ready:
		_thunder_ready = true
		# (not thunder_3: 24 s long, its player would be taken for the next roll but one -- a bolt every 4.5-8 s, two
		# players in turn -- and cut off mid-rumble; these three, 6.3-8.1 s, always end first)
		var rolls: Array = [load("res://art/sounds/thunder_1.ogg"), load("res://art/sounds/thunder_2.ogg"),
			load("res://art/sounds/thunder_4.ogg")]
		for nm in ["menu_thunder", "menu_thunder2"]:
			g.add_sound(self, nm, rolls)
	_thunder_turn = not _thunder_turn
	g.play_sound("menu_thunder2" if _thunder_turn else "menu_thunder")


func _shown_changed(shown: bool) -> void:
	super._shown_changed(shown)
	if not shown and _thunder_ready and StormG.game != null:
		StormG.game.stop_sound("menu_thunder")
		StormG.game.stop_sound("menu_thunder2")
	_thunder_at = -1.0


# A BOLT: the main channel from the cloud base to the hills, split again and again with sideways jitter so it is jagged at every scale;
# branches breaking off it, forking again, thinner and fading; each a [points, width, strength]
func _bolt_path(a: Vector2, b: Vector2, rough: float, depth: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array([a, b])
	var r: float = rough
	for _d in depth:
		var nxt: PackedVector2Array = PackedVector2Array()
		for i in pts.size() - 1:
			var p0: Vector2 = pts[i]
			var p1: Vector2 = pts[i + 1]
			var mid: Vector2 = (p0 + p1) * 0.5
			var nrm: Vector2 = (p1 - p0).orthogonal().normalized()
			nxt.append(p0)
			nxt.append(mid + nrm * _rng.randf_range(-r, r))
		nxt.append(pts[pts.size() - 1])
		pts = nxt
		r *= 0.55
	return pts


func _make_bolt() -> void:
	var full: Vector2 = Vector2(MainGlobals.full_screen_size)
	var top: Vector2 = Vector2(full.x * _rng.randf_range(0.15, 0.85), full.y * 0.07)
	var end: Vector2 = Vector2(top.x + _rng.randf_range(-120.0, 120.0), _o.y + 512.0 * _s)
	var main: PackedVector2Array = _bolt_path(top, end, 60.0, 7)
	_bolt = [[main, 2.6, 1.0]]
	_bolt_top = top
	for _b in _rng.randi_range(4, 7):
		var place: int = _rng.randi_range(int(main.size() * 0.1), int(main.size() * 0.75))
		var p: Vector2 = main[place]
		var d: Vector2 = (main[mini(place + 4, main.size() - 1)] - p).normalized().rotated(_rng.randf_range(0.5, 1.0) * (1.0 if _rng.randf() < 0.5 else -1.0))
		var length: float = _rng.randf_range(50.0, 150.0)
		var br: PackedVector2Array = _bolt_path(p, p + d * length, length * 0.25, 5)
		_bolt.append([br, 1.3, 0.7])
		if _rng.randf() < 0.6:
			var at2: int = _rng.randi_range(2, br.size() - 3)
			var q: Vector2 = br[at2]
			var d2: Vector2 = d.rotated(_rng.randf_range(-0.9, 0.9))
			_bolt.append([_bolt_path(q, q + d2 * length * 0.45, length * 0.12, 4), 0.8, 0.45])
	# and two or three return strokes in quick succession, each re-lighting the channel
	_strokes = [0.0, _rng.randf_range(0.08, 0.14), _rng.randf_range(0.22, 0.32)]


func _bolt_glow() -> float:
	var u: float = t - _bolt_at
	var g: float = 0.0
	for sk in _strokes:
		var du: float = u - float(sk)
		if du >= 0.0:
			g = maxf(g, exp(-du * 18.0))
	return g if u < 0.8 else 0.0


func _rain(c: Control, drops: Array, full: Vector2, floor_y: float, col: Color, length: float, speed: float) -> void:
	var slant: Vector2 = Vector2(-0.22 - 0.12 * _wind(), 1.0).normalized()
	for d in drops:
		var y: float = fmod(float(d[1]) * floor_y + t * speed * float(d[2]), floor_y + 60.0) - 40.0
		var x: float = float(d[0]) * (full.x + 160.0) + y * slant.x / slant.y + 60.0
		c.draw_line(Vector2(x, y), Vector2(x, y) + slant * length * float(d[3]), col, 1.5)


# behind the house: clouds driven past, the bolt, the far rain
func _draw_sky(d: Control) -> void:
	var full: Vector2 = Vector2(MainGlobals.full_screen_size)
	var fl: float = _flash()
	var bg: float = _bolt_glow()
	var low: float = _o.y + 500.0 * _s
	for k in 14:
		var y: float = low * (0.05 + 0.75 * h01(k + 200))
		var r: float = (90.0 + 120.0 * h01(k + 220)) * _s
		var x: float = full.x + r - fmod(h01(k + 240) * (full.x + r * 2.0) + t * (9.0 + 15.0 * h01(k + 260)), full.x + r * 2.0)
		var near_bolt: float = clampf(1.0 - Vector2(x, y).distance_to(_bolt_top) / 320.0, 0.0, 1.0)
		var body: Color = Color(0.10, 0.13, 0.19) if k % 2 == 0 else Color(0.30, 0.35, 0.44)
		body = body.lerp(Color(0.80, 0.85, 1.0), minf(1.0, fl * 0.35 + bg * near_bolt * 0.6))
		d.draw_texture_rect(_soft, Rect2(x - r * 1.5, y - r * 0.55, r * 3.0, r * 1.1), false, Color(body, 0.42))
	if bg > 0.02:
		soft_at(d, _bolt_top, 330.0, Color(0.80, 0.85, 1.0, 0.75 * bg))
		for br in _bolt:
			var line: PackedVector2Array = br[0]
			var w: float = float(br[1])
			var a: float = float(br[2]) * bg
			d.draw_polyline(line, Color(0.55, 0.62, 1.0, 0.10 * a), w * 9.0, true)
			d.draw_polyline(line, Color(0.75, 0.82, 1.0, 0.35 * a), w * 3.2, true)
			d.draw_polyline(line, Color(1.0, 1.0, 1.0, minf(1.0, 1.4 * a)), w, true)
	_rain(d, _far_rain, full, low + 170.0 * _s, Color(0.62, 0.70, 0.84, 0.20), 16.0, 600.0)


func _draw_under(d: Control) -> void:
	# rings where the rain meets the water
	for k in PUDDLES.size() * 2:
		var u: float = t * 1.15 + h01(k + 300)
		var n: int = floori(u)
		u -= float(n)
		var p: Vector3 = (PUDDLES[k % PUDDLES.size()] as Vector3) + Vector3(h01(k * 7 + n * 13) - 0.5, 0.0, (h01(k * 5 + n * 17) - 0.5) * 0.8) * 0.22
		var r: float = (0.02 + 0.13 * u) * unit_at(p)
		d.draw_set_transform(at(p), 0.0, Vector2(1.0, 0.36))
		d.draw_arc(Vector2.ZERO, r, 0.0, TAU, 22, Color(0.55, 0.65, 0.80, 0.42 * (1.0 - u) * smoothstep(0.0, 0.1, u)), 1.6, true)
	d.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_over(d: Control) -> void:
	var full: Vector2 = Vector2(MainGlobals.full_screen_size)
	var fl: float = _flash()
	_shadow_figure(d)
	# smoke torn off the chimney
	var ch: Vector2 = _seen(Vector3(-0.95, 4.86, -0.45))
	for k in 9:
		var su: float = fposmod(t * 0.35 + float(k) / 9.0, 1.0)
		soft_at(d, ch + Vector2(-su * 140.0 * _wind() - 10.0 * su, -su * 46.0 + 8.0 * sin(t + float(k)) * su), 10.0 + su * 38.0, Color(Color(0.50, 0.54, 0.62).lerp(Color(0.9, 0.93, 1.0), fl * 0.6), 0.42 * sin(su * PI)))
	# the porch roof overflowing: beads letting go along its edge, falling ever faster, each splashing on the ground
	for k in 15:
		var u: float = fposmod(t * (0.95 + 0.35 * h01(k + 10)) + h01(k + 30), 1.0)
		var x: float = lerpf(-1.62, 0.72, (float(k) + 0.5) / 15.0)
		var top: Vector2 = _seen(Vector3(x, 1.22, 2.18))
		var low: Vector2 = _seen(Vector3(x, 0.02, 2.22))
		if u < 0.80:
			var f: float = u / 0.80
			var p: Vector2 = top.lerp(low, f * f)
			d.draw_line(p - Vector2(0.0, 2.0 + 13.0 * f), p, Color(0.80, 0.88, 1.0, 0.50), 1.5, true)
		else:
			var q: float = (u - 0.80) / 0.20
			for e in [-1.0, 0.2, 1.0]:
				d.draw_circle(low + Vector2(float(e) * 9.0 * q, -9.0 * q + 12.0 * q * q), 1.2, Color(0.85, 0.92, 1.0, 0.6 * (1.0 - q)))
	# the pipe at the corner pouring out
	var a0: Vector3 = Vector3(-1.60, 0.10, 1.38)
	var line: PackedVector2Array = PackedVector2Array()
	for k in 9:
		var f: float = float(k) / 8.0
		line.append(_seen(a0 + Vector3(-0.16 * f, -0.11 * f * f, 0.24 * f)))
	d.draw_polyline(line, Color(0.70, 0.79, 0.90, 0.45), 6.0 * _s, true)
	d.draw_polyline(line, Color(0.90, 0.95, 1.0, 0.45 + 0.12 * sin(t * 17.0)), 2.2 * _s, true)
	soft_at(d, line[8], (15.0 + 2.0 * sin(t * 11.0)) * _s, Color(0.86, 0.92, 1.0, 0.55))
	_rain(d, _near_rain, full, scene_bottom + 40.0, Color(0.74, 0.83, 0.96, 0.36), 28.0, 950.0)
	for k in LEAVES:
		var lu: float = fmod(t * (0.12 + 0.06 * h01(k)) + h01(k + 40), 1.0)
		var turn: float = lu * 18.0 + float(k)
		d.draw_set_transform(Vector2(full.x * (1.1 - 1.3 * lu), scene_bottom * (0.35 + 0.5 * h01(k + 80)) + sin(lu * 9.0 + float(k)) * 30.0), turn, Vector2(1.0, 0.45 + 0.4 * absf(sin(turn))))
		d.draw_colored_polygon(LEAF, Color(0.50, 0.34, 0.13, 0.9))
	d.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

const LEAF: PackedVector2Array = [Vector2(-7.0, 0.0), Vector2(-3.5, -3.6), Vector2(1.5, -3.8), Vector2(7.5, 0.0), Vector2(1.5, 3.8), Vector2(-3.5, 3.6)]


func _paint_top(_full: Vector2, _bottom: float) -> void:
	var fl: float = _flash()
	title("STORM", "Save your house from the storm", Color(0.80, 0.90, 1.0).lerp(Color.WHITE, fl), Color(0.02, 0.04, 0.10),
		Color(0.35, 0.55, 1.0, 0.18 + 0.35 * fl), null, 86, Color(0.88, 0.92, 1.0))


# SOMEONE INSIDE: their shadow, soft, on the lit curtain of the window under the porch -- a head, the neck and shoulders, an arm with a
# bucket hanging from it -- passing now and then, cut off at the window's bars and frame. The body; the arm and pail hang from SHOULDER
const SIL: Array = [Vector2(0.00, -0.92), Vector2(0.10, -0.88), Vector2(0.13, -0.76), Vector2(0.09, -0.62), Vector2(0.07, -0.56),
	Vector2(0.24, -0.48), Vector2(0.30, -0.36), Vector2(0.28, 0.10), Vector2(0.22, 1.10), Vector2(-0.22, 1.10), Vector2(-0.25, 0.05),
	Vector2(-0.30, -0.36), Vector2(-0.24, -0.48), Vector2(-0.07, -0.56), Vector2(-0.09, -0.62), Vector2(-0.13, -0.76), Vector2(-0.10, -0.88)]
const SHOULDER: Vector2 = Vector2(0.27, -0.40)
const WALK_SPEED: float = 0.55     # window half-widths a second: an unhurried walk
const STEP: float = 0.34           # how far one step carries them

func _walk_x(u: float) -> float:
	var legs: Array = [[0.5, -1.6, -0.15], [4.6, -0.15, 1.6], [7.0, 1.6, -1.6]]
	var x: float = -1.6
	for leg in legs:
		var t0: float = float(leg[0])
		var dur: float = absf(float(leg[2]) - float(leg[1])) / WALK_SPEED + 0.5
		if u >= t0:
			var k: float = clampf((u - t0) / dur, 0.0, 1.0)
			# constant pace with eased ends: the distance is the integral of a trapezoid of speed (peak v, ramps r)
			var r: float = 0.5 / dur
			var v: float = 1.0 / (1.0 - r)
			var dist: float = v * (0.5 * r + (k - r))
			if k < r:
				dist = v * k * k / (2.0 * r)
			elif k > 1.0 - r:
				dist = 1.0 - v * (1.0 - k) * (1.0 - k) / (2.0 * r)
			x = lerpf(float(leg[1]), float(leg[2]), dist)
	return x


func _shadow_figure(d: Control) -> void:
	# THE WALK, read from the travel itself: the steps' phase is the distance walked, so the bob, the sway and the
	# bucket's swing come and go with the pace and never run while they stand
	var u: float = fmod(t, 12.0)
	var x: float = _walk_x(u)
	var x2: float = _walk_x(fmod(u + 0.05, 12.0))
	var vel: float = clampf((x2 - x) / 0.05 / WALK_SPEED, -1.0, 1.0) if u < 11.9 else 0.0
	var walked: float = 0.0
	var probe: float = 0.0
	while probe < u:
		var xa: float = _walk_x(probe)
		probe += 0.1
		walked += absf(_walk_x(minf(probe, u)) - xa)
	var phase: float = walked / STEP * PI
	var pace: float = absf(vel)
	var facing: float = 1.0 if vel >= 0.0 else -1.0
	var bob: float = -0.035 * absf(sin(phase)) * pace
	var lean: float = 0.05 * vel
	var sway: float = 0.03 * sin(phase) * pace
	# the bucket: a pendulum hung from the shoulder, swinging with the steps and lagging them, settling when they stop
	var swing: float = (0.22 * sin(phase - 0.9) * pace) - 0.10 * vel
	var wc: Vector3 = Vector3(-0.92, 0.86, 1.115)
	var hw: float = 0.30
	var hh: float = 0.36
	var o: Vector2 = _seen(wc)
	var ax: Vector2 = _seen(wc + Vector3(hw, 0.0, 0.0)) - o
	var ay: Vector2 = _seen(wc + Vector3(0.0, -hh, 0.0)) - o
	# the four PANES between the cross bars (2.5 wide): the shadow is on the curtain BEHIND the glass, so the bars and
	# the frame stay in front of it (clipped to the whole opening, it walked in front of the window, the author)
	var bar: float = 0.012 / hw
	var panes: Array = []
	for qx in [[-1.0, -bar], [bar, 1.0]]:
		for qy in [[-1.0, -bar * hw / hh], [bar * hw / hh, 1.0]]:
			panes.append(PackedVector2Array([o + ax * qx[0] + ay * qy[0], o + ax * qx[1] + ay * qy[0], o + ax * qx[1] + ay * qy[1], o + ax * qx[0] + ay * qy[1]]))
	var base: Vector2 = Vector2(x, 0.12 + bob)
	var body_rot: float = lean + sway
	# the arm (a tapered limb) and the bucket (a pail with its bail) in the shoulder's frame, before the swing
	var arm: Array = [Vector2(-0.05, 0.0), Vector2(0.05, 0.0), Vector2(0.04, 0.68), Vector2(-0.04, 0.68)]
	var pail: Array = [Vector2(-0.12, 0.74), Vector2(0.12, 0.74), Vector2(0.10, 0.98), Vector2(-0.10, 0.98)]
	var bail: Array = []
	for bk in 9:
		var ba: float = PI * float(bk) / 8.0
		bail.append(Vector2(cos(ba) * 0.12, 0.74 - sin(ba) * 0.08))
	var parts: Array = [[SIL, false], [arm, true], [pail, true], [bail, true]]
	for ring_i in 4:
		var grow: float = 1.0 + 0.05 * float(3 - ring_i)
		for part in parts:
			var poly: PackedVector2Array = PackedVector2Array()
			var pts: Array = part[0]
			for sp in pts:
				var q: Vector2 = sp as Vector2
				if bool(part[1]):
					q = SHOULDER + q.rotated(swing)
				q = (q * grow).rotated(body_rot) * Vector2(facing, 1.0) * 0.72
				q += base
				poly.append(o + ax * q.x + ay * q.y)
			if pts.size() == 9:
				# the bail is a line, drawn as a thin band
				var band: PackedVector2Array = PackedVector2Array()
				for bp in poly:
					band.append(bp)
				for bi in range(poly.size() - 1, -1, -1):
					band.append(poly[bi] + (ay.normalized() * 1.2))
				poly = band
			for pane in panes:
				for clipped in Geometry2D.intersect_polygons(poly, pane):
					# (a sliver clipped at the frame can be degenerate: it cannot be triangulated, and drawing it errors)
					if clipped.size() >= 3 and not Geometry2D.triangulate_polygon(clipped).is_empty():
						d.draw_colored_polygon(clipped, Color(0.32, 0.17, 0.08, 0.10 + 0.07 * float(ring_i)))
