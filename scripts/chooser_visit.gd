extends Control

# ONE VISIT to the chooser (scripts/chooser_guests.gd sends them, one after another): a character, or a party of them, crosses the screen by a way of
# its own. It begins the moment it comes in sight and tells how long it will still be seen (`in_sight`). Nothing here takes a tap.
# - The walkers and the flyers are sheets of frames (devtools/make_visitors.py; `SHEETS` is what it prints) on one quad each. A walker's pace is
#   worked out from its own stride, so its feet stand still on the table; it goes the way it is seen to face.

const RELIEF: GDScript = preload("res://scripts/relief.gd")
const SNAKE: Shader = preload("res://scripts/chooser_snake.gdshader")
const SHEET: Shader = preload("res://scripts/chooser_guest.gdshader")
# the beetle and the ball, sharp enough for their size here (devtools/make_visitor_beetle.py): [the picture's sheets as relief.gd wants them]
const BIG_LEGS: Array = [Vector2(0, 0), 256.0, 6, 25.0]
const BIG_BODY: Array = [Vector2(0, 1024), 352.0, 4, 25.0]
const BIG_BALL: Array = [Vector2(0, 1728), 256.0, 4, 14.0]
const COLS: int = 6
# a cell, frames, where its owner stands in the cell, pixels to one of its own units
const SHEETS: Dictionary = {
	"ant_a": [Vector2(340, 332), 24, Vector2(138.0, 254.5), 80.00],
	"ant_b": [Vector2(356, 308), 24, Vector2(152.0, 234.5), 80.00],
	"robot": [Vector2(364, 352), 36, Vector2(181.0, 273.6), 76.00],
	"saucer": [Vector2(372, 176), 18, Vector2(184.0, 109.6), 76.00],
	"alien_red_a": [Vector2(240, 268), 24, Vector2(92.0, 224.6), 74.36],
	"alien_red_b": [Vector2(240, 268), 24, Vector2(94.0, 223.6), 74.36],
	"alien_green_a": [Vector2(232, 192), 24, Vector2(88.0, 147.6), 74.36],
	"alien_green_b": [Vector2(236, 188), 24, Vector2(89.0, 145.6), 74.36],
	"alien_blue_a": [Vector2(232, 160), 24, Vector2(86.0, 117.6), 74.36],
	"alien_blue_b": [Vector2(232, 160), 24, Vector2(88.0, 115.6), 74.36],
	"monster_green_a": [Vector2(184, 216), 24, Vector2(68.0, 184.5), 133.33],
	"monster_green_b": [Vector2(188, 216), 24, Vector2(71.0, 180.5), 133.33],
	"monster_red_a": [Vector2(184, 216), 24, Vector2(68.0, 184.5), 133.33],
	"monster_red_b": [Vector2(188, 216), 24, Vector2(71.0, 180.5), 133.33],
}
# a walker: how large (units of the screen to one of its own), what one round of its legs covers (its own units), rounds a second
const GAIT: Dictionary = {"ant": [51.0, 1.20, 1.30], "alien_red": [46.0, 0.84, 1.75], "alien_green": [46.0, 0.84, 1.75], "alien_blue": [46.0, 0.84, 1.75],
	"monster_green": [92.0, 0.66, 1.40], "monster_red": [92.0, 0.66, 1.40]}
const PARTY: Dictionary = {"ant": ["ant"], "aliens": ["alien_blue", "alien_red", "alien_green"], "monsters": ["monster_green", "monster_red"], "robot": ["robot"], "saucer": ["saucer"]}
const HEADING: Dictionary = {"a": 0.62, "b": 0.90, "ant_b": -0.45}        # which way a sheet's walker goes: 0 to the right, + toward us
const LOOK_DOWN: float = 0.42                          # how steeply the sheets' camera looks down

const PACE: float = 105.0                              # the crawlers', units a second
const ROLLER: float = 4.4                             # the beetle and the ball (2.8 was "too small", the author)
const BEETLE_BEHIND: float = 300.0
const SNAKE_W: float = 46.0
const SNAKE_LONG: float = 690.0                        # from her nose to her tail (alone: the author did not want her little one along)

var kind: String = ""
var files: Array[String] = []                          # which sheets it wears
var over_pictures: bool = true                         # the grid; false: the list
var done: bool = false
var _parts: Array[Node2D] = []
var _pic: Texture2D = null                             # the beetle's and the ball's
var _pts: PackedVector2Array = PackedVector2Array()    # the snake's body
var _uvs: PackedVector2Array = PackedVector2Array()
var _cols: PackedColorArray = PackedColorArray()
var _idx: PackedInt32Array = PackedInt32Array()
var _way: Curve2D = null
var _s: float = 0.0                                    # how far a crawler's leader has come,
var _last: float = 0.0                                 # where its way leaves the screen, and
var _long: float = 0.0                                 # how far behind it the last of them is
var _end: float = 0.0
var _t: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


# which sheets `who` wears this time
static func sheets_for(who: String, rng: RandomNumberGenerator) -> Array[String]:
	var out: Array[String] = []
	if who == "beetle":
		return ["beetle"]
	var h: String = "b" if rng.randf() < 0.35 else "a"
	for one: String in PARTY.get(who, []):
		out.append(one if SHEETS.has(one) else "%s_%s" % [one, h])
	return out


# (in the tree, its size set)
func begin(who: String, the_files: Array[String], pics: Array[Texture2D], sd: int) -> void:
	kind = who
	files = the_files
	_rng.seed = sd
	if kind in ["snake", "beetle"]:
		_pic = null if pics.is_empty() else pics[0]
		_set_crawling()
		return
	_set_out(pics)
	# (from the moment it comes in sight)
	while _t < _end * 0.5 and not in_sight(0.0):
		_t += 0.05
	_go()


func tick(delta: float) -> void:
	_t += delta
	if kind in ["snake", "beetle"]:
		_crawl(delta)
	else:
		_go()


# will any of it be seen `ahead` seconds from now? (its shade does not count, nor the thin edge of a picture)
func in_sight(ahead: float) -> bool:
	if kind in ["snake", "beetle"]:
		return _s + PACE * ahead < _last + _long - 50.0
	var screen: Rect2 = Rect2(Vector2.ZERO, size)
	for part: Node2D in _parts:
		if not part is Guest:
			continue
		var n: Guest = part
		var cell: Vector2 = Vector2(n.sheet[0]) * n.k
		var foot: Vector2 = Vector2(n.sheet[2]) * n.k
		var at: Vector2 = _flown(_t + ahead) if _way != null else n.start + n.step * (_t + ahead)
		var body: Rect2 = Rect2(at - cell * 0.5, cell).grow(-14.0) if _way != null else Rect2(at.x - 26.0, at.y - foot.y + 14.0, 52.0, foot.y - 14.0)
		if screen.intersects(body):
			return true
	return false


# ---- those that crawl along a winding way: the mother snake, the beetle after the ball ------------------------------

# THEY COME STRAIGHT IN (the author: "the snakes start parallel to the screen edge before going in, make them go in right away"): the way crosses the
# screen's edge squarely, or nearly, at both its ends, and winds only in between.
func _set_crawling() -> void:
	var rim: float = 16.0 if kind == "snake" else 62.0    # from the leader's middle to its front
	var upright: bool = _rng.randf() < 0.25               # from above or below, now and then
	var one: float = _rng.randf_range(0.24, 0.76)
	var other: float = _rng.randf_range(0.24, 0.76)
	var a: Vector2 = Vector2(0.0, size.y * one)
	var b: Vector2 = Vector2(size.x, size.y * other)
	var inward: Vector2 = Vector2.RIGHT
	if upright:
		a = Vector2(size.x * one, 0.0)
		b = Vector2(size.x * other, size.y)
		inward = Vector2.DOWN
	if _rng.randf() < 0.5:
		var c: Vector2 = a
		a = b
		b = c
		inward = -inward
	var enter: Vector2 = inward.rotated(_rng.randf_range(-0.22, 0.22))
	var leave_by: Vector2 = inward.rotated(_rng.randf_range(-0.22, 0.22))
	var far: float = a.distance_to(b)
	var bend: float = _rng.randf_range(75.0, 110.0) if kind == "snake" else _rng.randf_range(50.0, 80.0)
	var across: Vector2 = (b - a).normalized().orthogonal() * (1.0 if _rng.randf() < 0.5 else -1.0)
	var waves: float = maxf(1.0, roundf(far / 560.0))
	const LEAD: float = 140.0                             # the straight piece outside, at each end
	_way = Curve2D.new()
	_way.bake_interval = 6.0
	_way.add_point(a - enter * LEAD)
	for i: int in 121:
		var k: float = float(i) / 120.0
		var calm: float = smoothstep(0.0, 0.3, k) * smoothstep(0.0, 0.3, 1.0 - k)
		_way.add_point(a.bezier_interpolate(a + enter * far * 0.36, b - leave_by * far * 0.36, b, k) + across * bend * sin(k * TAU * waves) * calm)
	_way.add_point(b + leave_by * LEAD)
	_s = LEAD - rim
	_last = _way.get_baked_length() - LEAD + rim
	if kind == "snake":
		_long = SNAKE_LONG
		_end = _last + SNAKE_LONG
		_add_snake(SNAKE_W, SNAKE_LONG / SNAKE_W, 0.0, Vector3(0.90, 0.64, 0.25), Vector3(0.20, 0.115, 0.075))
	else:
		_long = BEETLE_BEHIND
		_end = _last + BEETLE_BEHIND + 60.0
		_add_roller("ball", 0.0)
		_add_roller("beetle", BEETLE_BEHIND)


# mostly from the sides, now and then from above or below
func _side_angle() -> float:
	return _rng.randf_range(-0.75, 0.75) + (PI if _rng.randf() < 0.5 else 0.0)


func _add_roller(what: String, behind: float) -> void:
	var n: Node2D = Node2D.new()
	RELIEF.skin(n, true)
	n.set_meta("what", what)
	n.set_meta("behind", behind)
	n.visible = false
	n.draw.connect(_draw_roller.bind(n))
	add_child(n)
	_parts.append(n)


func _add_snake(w: float, long: float, behind: float, base: Vector3, mark: Vector3) -> void:
	for ghost: float in [1.0, 0.0]:
		var n: Node2D = Node2D.new()
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = SNAKE
		m.set_shader_parameter("len", long)
		m.set_shader_parameter("ghost", ghost)
		m.set_shader_parameter("base", base)
		m.set_shader_parameter("mark", mark)
		n.material = m
		n.set_meta("what", "snake")
		n.set_meta("w", w)
		n.set_meta("long", long)
		n.set_meta("behind", behind)
		n.set_meta("ghost", ghost)
		n.draw.connect(_draw_snake.bind(n))
		if ghost > 0.5:
			n.position = Vector2(5.0, 8.0) * w / 46.0
		else:
			var tongue: Node2D = Node2D.new()
			tongue.set_meta("what", "tongue")
			tongue.set_meta("w", w)
			tongue.set_meta("behind", behind)
			tongue.draw.connect(_draw_tongue.bind(tongue))
			add_child(tongue)
			_parts.append(tongue)
		add_child(n)
		_parts.append(n)


func _crawl(delta: float) -> void:
	# (a snake glides in long pushes)
	_s += (PACE * (1.0 + 0.16 * sin(_t * 1.7)) if kind == "snake" else PACE) * delta
	if _s > _end:
		done = true
		return
	if kind == "snake":
		_shape_snake()
	for n: Node2D in _parts:
		n.queue_redraw()
		if kind == "snake":
			continue
		var at_s: float = _s - float(n.get_meta("behind"))
		n.visible = at_s > 0.0 and at_s < _way.get_baked_length()
		if not n.visible:
			continue
		var p: Vector2 = _way.sample_baked(at_s, true)
		var q: Vector2 = _way.sample_baked(minf(at_s + 14.0, _way.get_baked_length()), true)
		var dir: Vector2 = (q - p).normalized() if q.distance_to(p) > 0.5 else Vector2.RIGHT.rotated(n.rotation)
		n.position = p
		n.rotation = lerp_angle(n.rotation, dir.angle(), 1.0 - exp(-delta * 9.0)) if n.has_meta("seen") else dir.angle()
		n.set_meta("seen", true)


func _draw_roller(n: Node2D) -> void:
	var s: float = _s - float(n.get_meta("behind"))
	var fall: Vector2 = Vector2(6.0, 10.0).rotated(-n.rotation)
	var k: float = ROLLER
	if str(n.get_meta("what")) == "ball":
		var wink: float = fposmod(_t, 3.5)
		var shut: float = 0.0 if wink > 0.14 else 1.0 - absf(wink - 0.07) / 0.07
		RELIEF.cast(n, _pic, BIG_BALL, 0, fall * 1.3, k, 0.45)
		RELIEF.stamp(n, _pic, BIG_BALL, roundi(shut * 3.0), Vector2.ZERO, k, Color(0.16, 0.48, 1.0))
		return
	var leg: int = int(fposmod(s / (20.0 * k), 1.0) * 24.0) % 24
	var snap: int = roundi((1.0 - pow(0.5 + 0.5 * sin(_t * 3.0), 4.0)) * 7.0)
	var hue: Color = Color(0.62, 0.30, 0.92)
	RELIEF.cast(n, _pic, BIG_LEGS, leg, fall, k, 0.34)
	RELIEF.cast(n, _pic, BIG_BODY, snap, fall * 1.4, k, 0.42)
	RELIEF.stamp(n, _pic, BIG_LEGS, leg, Vector2.ZERO, k, hue)
	RELIEF.stamp(n, _pic, BIG_BODY, snap, Vector2.ZERO, k, hue)


# where a snake's spine is, `back` behind her nose: her body goes exactly where her head has been
func _spine(behind: float, back: float) -> Vector2:
	var s: float = _s - behind - back
	var l: float = _way.get_baked_length()
	if s < 0.0:
		return _way.sample_baked(0.0) + (_way.sample_baked(0.0) - _way.sample_baked(12.0)).normalized() * -s
	if s > l:
		return _way.sample_baked(l) + (_way.sample_baked(l) - _way.sample_baked(l - 12.0)).normalized() * (s - l)
	return _way.sample_baked(s, true)


# her body for this frame, worked out once: she and her shadow are the same shape
func _shape_snake() -> void:
	const W: float = SNAKE_W
	const ROWS: int = 60
	var long: float = SNAKE_LONG / W
	if _idx.is_empty():
		for i: int in ROWS + 1:
			var u: float = float(i) / float(ROWS) * (long + 0.1) - 0.05
			for v: float in [-0.9, 0.0, 0.9]:
				_uvs.append(Vector2(u, v))
			if i < ROWS:
				var k: int = i * 3
				for q: int in 2:
					_idx.append_array(PackedInt32Array([k + q, k + q + 1, k + q + 3, k + q + 1, k + q + 4, k + q + 3]))
	var gap: float = (long + 0.1) * W / float(ROWS)
	var before: Vector2 = _spine(0.0, -0.05 * W - gap)
	var here: Vector2 = _spine(0.0, -0.05 * W)
	_pts.clear()
	_cols.clear()
	for i: int in ROWS + 1:
		var after: Vector2 = _spine(0.0, -0.05 * W + gap * float(i + 1))
		var dir: Vector2 = (before - after).normalized()
		var side: Vector2 = Vector2(-dir.y, dir.x) * W * 0.9
		var col: Color = Color(dir.x * 0.5 + 0.5, dir.y * 0.5 + 0.5, 0.0)
		_pts.append(here - side)
		_pts.append(here)
		_pts.append(here + side)
		_cols.append(col)
		_cols.append(col)
		_cols.append(col)
		before = here
		here = after


func _draw_snake(n: Node2D) -> void:
	if _pts.is_empty():
		return
	if float(n.get_meta("ghost")) < 0.5:
		var b: float = fposmod(_t, 5.2)
		(n.material as ShaderMaterial).set_shader_parameter("blink", 1.0 - clampf(absf(b - 0.09) / 0.09, 0.0, 1.0))
	RenderingServer.canvas_item_add_triangle_array(n.get_canvas_item(), _idx, _pts, _cols, _uvs)


# the tongue: out, two quick waves, in again
func _draw_tongue(n: Node2D) -> void:
	var w: float = n.get_meta("w")
	var behind: float = n.get_meta("behind")
	var c: float = fposmod(_t + behind * 0.013, 2.9)
	if c > 0.75:
		return
	var out: float = smoothstep(0.0, 0.14, c) * (1.0 - smoothstep(0.55, 0.75, c))
	var nose: Vector2 = _spine(behind, w * 0.10)
	var dir: Vector2 = (nose - _spine(behind, w * 0.7)).normalized()
	var side: Vector2 = Vector2(-dir.y, dir.x)
	var wave: float = sin(c * 34.0) * 0.16
	var stem: PackedVector2Array = PackedVector2Array()
	for i: int in 9:
		var k: float = float(i) / 8.0
		stem.append(nose + dir * (k * 0.72 * out * w) + side * (wave * k * k * w * out))
	var tip: Vector2 = stem[8]
	var ahead: Vector2 = (dir + side * wave * 1.5).normalized()
	var red: Color = Color(0.72, 0.10, 0.16)
	n.draw_polyline(stem, red, w * 0.075, true)
	for sg: float in [-1.0, 1.0]:
		var fork: PackedVector2Array = PackedVector2Array()
		for i: int in 6:
			var k: float = float(i) / 5.0
			fork.append(tip + ahead * (k * 0.30 * out * w) + side * sg * (k * k * 0.15 * w * out))
		n.draw_polyline(fork, red, w * 0.05, true)


# ---- those from sheets: walkers go straight, flyers sweep across and linger -----------------------------------------------------

func _set_out(pics: Array[Texture2D]) -> void:
	for i: int in files.size():
		var n: Guest = Guest.new()
		n.setup(pics[i], SHEETS[files[i]])
		n.turn = [0.0, 0.37, 0.71][i]
		add_child(n)
		_parts.append(n)
	if not GAIT.has(PARTY[kind][0]):
		_set_flying(_parts[0])
		return
	var left: bool = _rng.randf() < 0.5                  # which side they come from
	var h: String = files[0].right(1)
	var yaw: float = HEADING.get(files[0], HEADING[h])
	for i: int in _parts.size():
		var n: Guest = _parts[i]
		var g: Array = GAIT[PARTY[kind][i]]
		n.k = float(g[0]) / float(n.sheet[3])
		n.rounds = g[2]
		n.step = Vector2(cos(yaw), sin(yaw) * sin(LOOK_DOWN)) * float(g[0]) * float(g[1]) * n.rounds
		n.flip = not left
		if n.flip:
			n.step.x = -n.step.x
	# through a point near the middle, one behind the other, each a little to its own side
	var pace: Vector2 = (_parts[0] as Guest).step
	var dir: Vector2 = pace.normalized()
	var through: Vector2 = size * Vector2(0.5, _rng.randf_range(0.36, 0.66))
	var beside: float = 72.0 if kind == "aliens" else 95.0
	var out: Rect2 = Rect2(Vector2.ZERO, size).grow_individual(beside, 50.0, beside, 165.0)
	var back: float = 0.0
	while out.has_point(through - dir * back):
		back += 10.0
	var on: float = 0.0
	while out.has_point(through + dir * on):
		on += 10.0
	var gap: float = {"aliens": 104.0, "monsters": 150.0}.get(kind, 0.0)
	for i: int in _parts.size():
		(_parts[i] as Guest).start = through - dir * (back + gap * float(i)) + Vector2(0.0, [0.0, -26.0, 12.0][i])
	_end = (back + on + gap * float(_parts.size() - 1) + 30.0) / pace.length()
	_go()


func _set_flying(n: Guest) -> void:
	var robot: bool = kind == "robot"
	n.k = (49.0 if robot else 53.0) / float(n.sheet[3])
	n.rounds = 0.36 if robot else 0.62
	if over_pictures:
		# its shade on the table, far below it
		var g: Gradient = Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		g.colors = PackedColorArray([Color(0, 0, 0, 0.42), Color(0, 0, 0, 0.26), Color(0, 0, 0, 0.0)])
		var gt: GradientTexture2D = GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 128
		gt.height = 128
		n.shade = Sprite2D.new()
		n.shade.texture = gt
		n.shade.scale = Vector2(1.35, 0.52) if robot else Vector2(1.7, 0.62)
		add_child(n.shade)
		move_child(n.shade, 0)
		_parts.append(n.shade)
	var from: float = _side_angle()
	var mid: Vector2 = size * Vector2(_rng.randf_range(0.40, 0.60), _rng.randf_range(0.36, 0.60))
	var reach: float = size.length() * 0.5 + 190.0
	var a: Vector2 = mid + Vector2.from_angle(from) * reach
	var b: Vector2 = mid + Vector2.from_angle(from + PI + _rng.randf_range(-0.7, 0.7)) * reach
	var dir: Vector2 = (b - a).normalized()
	var side: Vector2 = dir.orthogonal() * (1.0 if _rng.randf() < 0.5 else -1.0)
	_way = Curve2D.new()
	_way.bake_interval = 8.0
	_way.add_point(a, Vector2.ZERO, (mid - a) * 0.45 + side * 190.0)
	_way.add_point(mid, -dir * 170.0 + side * 40.0, dir * 170.0 - side * 40.0)
	_way.add_point(b, (mid - b) * 0.45 - side * 190.0, Vector2.ZERO)
	_end = 11.5 if robot else 8.5
	_go()


# how far along its way a flyer is: it comes fast, lingers in the middle, and is off again
func _flown(at_t: float) -> Vector2:
	var x: float = clampf(at_t / _end, 0.0, 1.0) * 2.0 - 1.0
	var slow: float = 0.10 if kind == "robot" else 0.30
	return _way.sample_baked((0.5 + 0.5 * (slow * x + (1.0 - slow) * x * x * x)) * _way.get_baked_length(), true)


func _go() -> void:
	if _t > _end:
		done = true
		return
	for part: Node2D in _parts:
		if not part is Guest:
			continue
		var n: Guest = part
		if _way != null:
			var v: Vector2 = (_flown(_t + 0.12) - _flown(_t - 0.12)) / 0.24
			n.position = _flown(_t) + Vector2(3.0 * sin(_t * 1.1), 7.0 * sin(_t * 1.9))
			n.rotation = clampf(v.x * 0.00085, -0.30, 0.30) + 0.02 * sin(_t * 1.3)
			if n.shade != null:
				n.shade.position = _flown(_t) + Vector2(46.0, 150.0 if kind == "robot" else 128.0)
		else:
			n.position = n.start + n.step * _t
		n.show_at(_t)
	# of a party on foot, the nearer is drawn over the farther
	if _way == null and _parts.size() > 1:
		var order: Array[Node2D] = _parts.duplicate()
		order.sort_custom(func(x: Node2D, y: Node2D) -> bool: return x.position.y < y.position.y)
		for i: int in order.size():
			if order[i].get_index() != i:
				move_child(order[i], i)


class Guest extends Node2D:
	var sheet: Array = []
	var pic: Texture2D = null
	var k: float = 1.0                     # units of the screen to a pixel of the sheet
	var rounds: float = 1.0                # of its loop, a second
	var turn: float = 0.0                  # where in its loop it starts
	var step: Vector2 = Vector2.ZERO       # a walker's way, a second
	var start: Vector2 = Vector2.ZERO
	var flip: bool = false
	var shade: Sprite2D = null

	func setup(the_pic: Texture2D, the_sheet: Array) -> void:
		pic = the_pic
		sheet = the_sheet
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = SHEET
		m.set_shader_parameter("grid", Vector2(COLS, ceili(float(sheet[1]) / float(COLS))))
		material = m

	func show_at(at_t: float) -> void:
		var f: float = fposmod(at_t * rounds + turn, 1.0) * float(sheet[1])
		var i: int = int(f) % int(sheet[1])
		var j: int = (i + 1) % int(sheet[1])
		var m: ShaderMaterial = material
		m.set_shader_parameter("one", Vector2(i % COLS, floori(float(i) / float(COLS))))
		m.set_shader_parameter("two", Vector2(j % COLS, floori(float(j) / float(COLS))))
		m.set_shader_parameter("along", f - floorf(f))

	func _draw() -> void:
		var cell: Vector2 = Vector2(sheet[0]) * k
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1.0 if flip else 1.0, 1.0))
		draw_texture_rect(pic, Rect2(-Vector2(sheet[2]) * k if step != Vector2.ZERO else -cell * 0.5, cell), false)
