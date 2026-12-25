extends Node2D

# THE HUSTLER'S TABLE: a folding table with a baize top and a cloth, a hurricane lantern on it, the
# hustler behind it (real 3-D: hustler_view.gd), his copper cups and the ball. The rest is drawn in code, animated from the
# game clock the level passes to update().
#
# Cups stand in SLOTS (evenly spaced x positions). `cup_slot[c]` is where cup c stands; the ball is
# under cup `ball_cup`. A swap moves two cups between their slots along opposite arcs, one passing
# in front of the other (lower on screen) so the two never merge; a FEINT starts the same move,
# meets in the middle and goes back.
#
# THE HANDS ARE NEVER TELEPORTED. Every move has a LEAD: the hands travel to the cups they are
# about to move (easing, `HAND_RATE`) while the cups stay put, and only then do the cups move, with
# the hands riding on them. Between moves the hands drift toward the next cups (`set_next`) or back
# to rest. The first version snapped each hand to its next cup in one frame.
#
# THE BODY FOLLOWS THE HANDS: the arms are two-bone limbs from the shoulders, and the shoulders
# shift, rise and drop toward where the hands are (a long reach pulls that shoulder in and turns
# the torso), the head follows the torso, and a slow breath runs under it all. A body that stood
# still while the arms flew around read as a puppet.
#
# The cups are identical on purpose. Anything that told one from another (a dent, a color) would
# let a player find the ball afterwards without having followed it.

const COPPER: Color = Color(0.78, 0.45, 0.24)
const BALL_COLOR: Color = Color(0.82, 0.12, 0.12)
const BAIZE: Color = Color(0.10, 0.30, 0.20)
const CLOTH: Color = Color(0.40, 0.08, 0.11)
const FRINGE: Color = Color(0.86, 0.68, 0.30)
const BRASS: Color = Color(0.92, 0.74, 0.34)
const WOOD: Color = Color(0.36, 0.21, 0.11)
const LAMP: Color = Color(1.0, 0.78, 0.45)

const CUP: GDScript = preload("res://pickpocket/scripts/cup_art.gd")
const HUSTLER: GDScript = preload("res://pickpocket/scripts/hustler_view.gd")
const HAND_RATE: float = 26.0      # 1/s: how fast a hand closes on where it is going
const LEAD_MS: float = 170.0       # the hands reach a cup this long before it moves
const LIFT: float = 0.62           # how high a cup is lifted, in cup heights: enough to show the ball

var n_cups: int = 3
var slot_x: Array = []        # x of each slot
var cup_slot: Array = []      # slot of each cup
var ball_cup: int = 0
var base_y: float = 400.0     # where a cup's rim rests on the table
var cup_h: float = 70.0
var cup_w: float = 64.0
var table_rect: Rect2 = Rect2()   # the table top, back edge to front edge
var skirt_h: float = 90.0
var hustler_top: float = 300.0
var lead_ms: float = LEAD_MS
var hs: float = 60.0          # the hustler's own unit of size (his body is drawn in it, not in cups)

var _cup: CUP = null          # the cup's picture
var _cup_px: float = 0.0
var _man: Node2D = null       # the hustler (hustler_view.gd)
var _anim: Dictionary = {}
var _lifted: Dictionary = {}  # cup -> lift height in px, for cups held up (revealed)
var _now: float = 0.0
var _last: float = -1.0
var _hand: Array = []         # current hand positions [left, right]
var _next: Array = []         # slots the hands should drift to before the next swap

# The level may hold the row of cups within `max_row_half` of the center (to the outer cup's outer
# edge), and scale the cups by `cup_k` for it -- the hustler keeps his size (see level.gd _layout).
var max_row_half: float = INF

func layout(w: float, table_top_y: float, cup_height: float, skirt: float, slots: int, cup_k: float = 1.0) -> void:
	# the hustler is drawn in his own unit (hs); the table is sized for him as much as for the cups
	hs = cup_height * 1.25
	cup_h = cup_height * cup_k
	cup_w = cup_h * 0.92
	base_y = table_top_y + cup_height * 0.30
	var tw: float = minf(w * 0.88, maxf(cup_w * 1.95 * float(slots) + cup_w * 2.6, hs * 5.2))
	table_rect = Rect2(w * 0.5 - tw * 0.5, table_top_y - cup_height * 0.30, tw, cup_height * 0.95)
	skirt_h = skirt
	# a man of ordinary build standing at a waist-high table, no wider than the middle of it
	# he STANDS at a waist-high table: his shoulders well above the cups, so his arms reach DOWN to
	# them (lower, the arms had to stick out level with the cups like a coat hanger)
	hustler_top = table_rect.position.y - hs * 3.0
	set_cups(slots)
	_hand = [_rest(0), _rest(1)]

func set_cups(n: int) -> void:
	n_cups = n
	slot_x.clear()
	cup_slot.clear()
	var cx: float = table_rect.get_center().x
	var pitch: float = minf(cup_w * 1.85, (table_rect.size.x - cup_w * 2.4) / float(maxi(1, n - 1)))
	if max_row_half < INF and n > 1:
		pitch = minf(pitch, (max_row_half - cup_w * 0.5) / (float(n - 1) * 0.5))
	for i in n:
		slot_x.append(cx + (float(i) - float(n - 1) * 0.5) * pitch)
		cup_slot.append(i)
	ball_cup = 0
	_anim = {}
	_lifted = {}
	_next = []
	if _hand.size() != 2:
		_hand = [_rest(0), _rest(1)]
	queue_redraw()

func is_lifted(c: int) -> bool:
	return _lifted.has(c)

func busy() -> bool:
	return not _anim.is_empty()

func cup_in_slot(s: int) -> int:
	for c in n_cups:
		if int(cup_slot[c]) == s:
			return c
	return -1

# --- moves -------------------------------------------------------------------
# Every move's t0 is when the CUPS start moving; the hands spend lead_ms before it getting there.

func start_peek(cup: int, now: float, up_ms: float, hold_ms: float) -> void:
	_anim = {"type": "peek", "cup": cup, "t0": now + lead_ms, "up": up_ms, "hold": hold_ms}

func start_reveal(cup: int, now: float, up_ms: float) -> void:
	_anim = {"type": "reveal", "cup": cup, "t0": now + lead_ms, "up": up_ms}

func start_swap(slot_a: int, slot_b: int, now: float, dur_ms: float, feint: bool) -> void:
	_next = []
	_anim = {"type": "swap", "a": cup_in_slot(slot_a), "b": cup_in_slot(slot_b),
		"sa": slot_a, "sb": slot_b, "t0": now + lead_ms, "dur": dur_ms, "feint": feint}

# The hands start toward these two slots as soon as the current move ends.
func set_next(slot_a: int, slot_b: int) -> void:
	_next = [slot_a, slot_b]

func lower_all() -> void:
	_lifted = {}
	_anim = {}
	_next = []
	queue_redraw()

func update(now: float) -> void:
	_now = now
	var dt: float = 0.0 if _last < 0.0 else clampf(now - _last, 0.0, 100.0) / 1000.0
	_last = now
	if not _anim.is_empty():
		var t: String = _anim["type"]
		var el: float = now - float(_anim["t0"])
		if t == "swap" and el >= float(_anim["dur"]):
			if not bool(_anim["feint"]):
				cup_slot[int(_anim["a"])] = int(_anim["sb"])
				cup_slot[int(_anim["b"])] = int(_anim["sa"])
			_anim = {}
		elif t == "peek" and el >= float(_anim["up"]) * 2.0 + float(_anim["hold"]):
			_anim = {}
		elif t == "reveal" and el >= float(_anim["up"]):
			_lifted[int(_anim["cup"])] = cup_h * LIFT
			_anim = {}
	_move_hands(dt)
	_ease_lean(dt)
	queue_redraw()

# --- the hands ---------------------------------------------------------------

# At rest his hands lie on two of the cups, one each side of him, as a hustler's do between moves.
# (Resting them on the table beyond the outer cups laid both arms across the whole row.)
func _rest(side: int) -> Vector2:
	if slot_x.is_empty():
		return Vector2(table_rect.get_center().x, base_y)
	var n: int = slot_x.size()
	var s_l: int = 0 if n <= 3 else 1
	var s_r: int = n - 1 - s_l
	var sl: int = s_l if side == 0 else s_r
	return Vector2(float(slot_x[sl]), base_y - cup_h * 0.97)

# Where each hand is headed, and whether it is riding a cup (then it is placed exactly).
func _hand_targets() -> Array:
	var cx: float = table_rect.get_center().x
	var to_l: Vector2 = _rest(0)
	var to_r: Vector2 = _rest(1)
	var ride: Array = [false, false]
	var on_move: bool = not _anim.is_empty() and _now >= float(_anim["t0"])
	var anim_hand: int = -1
	if not _anim.is_empty():
		match String(_anim["type"]):
			"swap":
				var ta: Vector2 = _grip(int(_anim["a"]))
				var tb: Vector2 = _grip(int(_anim["b"]))
				var a_left: bool = float(slot_x[int(_anim["sa"])]) <= float(slot_x[int(_anim["sb"])])
				to_l = ta if a_left else tb
				to_r = tb if a_left else ta
				ride = [on_move, on_move]
			"peek", "reveal":
				var tp: Vector2 = _grip(int(_anim["cup"]))
				if float(slot_x[int(cup_slot[int(_anim["cup"])])]) < cx:
					to_l = tp
					ride[0] = on_move
					anim_hand = 0
				else:
					to_r = tp
					ride[1] = on_move
					anim_hand = 1
	elif _next.size() == 2:
		var xa: float = float(slot_x[int(_next[0])])
		var xb: float = float(slot_x[int(_next[1])])
		var ga: Vector2 = _grip(cup_in_slot(int(_next[0])))
		var gb: Vector2 = _grip(cup_in_slot(int(_next[1])))
		to_l = ga if xa <= xb else gb
		to_r = gb if xa <= xb else ga
	# cups held up: with two, the left one in the left hand and the right one in the right
	var held: Array = _lifted.keys()
	held.sort_custom(func(p: int, q: int) -> bool: return _grip(p).x < _grip(q).x)
	if held.size() >= 2:
		to_l = _grip(int(held[0]))
		to_r = _grip(int(held[held.size() - 1]))
		ride = [true, true]
	elif held.size() == 1:
		# the hand on its side, unless that hand is busy lifting another cup
		var g: Vector2 = _grip(int(held[0]))
		var hand: int = 0 if g.x < cx else 1
		if hand == anim_hand:
			hand = 1 - hand
		if hand == 0:
			to_l = g
		else:
			to_r = g
		ride[hand] = true
	return [to_l, to_r, ride]

func _move_hands(dt: float) -> void:
	var t: Array = _hand_targets()
	var ride: Array = t[2]
	var k: float = 1.0 - exp(-HAND_RATE * dt)
	for i in 2:
		var target: Vector2 = t[i]
		var cur: Vector2 = _hand[i]
		if bool(ride[i]) and cur.distance_to(target) < cup_w * 0.6:
			_hand[i] = target
		else:
			# glide there, low over the table, easing in
			_hand[i] = cur.lerp(target, k)

# The point a hand holds a cup by: its top.
func _grip(c: int) -> Vector2:
	if c < 0:
		return _rest(0)
	var pose: Vector3 = _cup_pose(c)
	return Vector2(pose.x, pose.y - pose.z - cup_h * 0.97)

# --- cup geometry ------------------------------------------------------------

func _cup_pose(c: int) -> Vector3:
	var x: float = float(slot_x[int(cup_slot[c])])
	var y: float = base_y
	var lift: float = float(_lifted.get(c, 0.0))
	if _anim.is_empty():
		return Vector3(x, y, lift)
	var el: float = maxf(0.0, _now - float(_anim["t0"]))
	match String(_anim["type"]):
		"swap":
			var a: int = int(_anim["a"])
			var b: int = int(_anim["b"])
			if c == a or c == b:
				var u: float = clampf(el / float(_anim["dur"]), 0.0, 1.0)
				var k: float
				var arc: float
				if bool(_anim["feint"]):
					k = 0.42 * sin(u * PI)
					arc = sin(u * PI)
				else:
					k = u * u * (3.0 - 2.0 * u)
					arc = sin(k * PI)
				var xa: float = float(slot_x[int(_anim["sa"])])
				var xb: float = float(slot_x[int(_anim["sb"])])
				var depth: float = arc * cup_h * 0.30
				if c == a:
					return Vector3(lerpf(xa, xb, k), y + depth, lift)
				return Vector3(lerpf(xb, xa, k), y - depth, lift)
		"peek":
			if c == int(_anim["cup"]):
				var up: float = float(_anim["up"])
				var hold: float = float(_anim["hold"])
				var f: float
				if el < up:
					f = el / up
				elif el < up + hold:
					f = 1.0
				else:
					f = 1.0 - (el - up - hold) / up
				f = clampf(f, 0.0, 1.0)
				return Vector3(x, y, lift + cup_h * LIFT * (f * f * (3.0 - 2.0 * f)))
		"reveal":
			if c == int(_anim["cup"]):
				var f2: float = clampf(el / float(_anim["up"]), 0.0, 1.0)
				return Vector3(x, y, cup_h * LIFT * (f2 * f2 * (3.0 - 2.0 * f2)))
	return Vector3(x, y, lift)

# The cup under a point, or -1. Generous, so a finger finds it.
func cup_at(p: Vector2) -> int:
	var best: int = -1
	var best_d: float = 1.0e9
	for c in n_cups:
		var pose: Vector3 = _cup_pose(c)
		var r: Rect2 = Rect2(pose.x - cup_w * 0.65, pose.y - pose.z - cup_h * 1.15, cup_w * 1.3, cup_h * 1.45)
		if r.has_point(p):
			var d: float = absf(p.x - pose.x)
			if d < best_d:
				best_d = d
				best = c
	return best

# --- drawing -----------------------------------------------------------------

func _draw() -> void:
	if _hand.size() != 2:
		return
	_show_table()
	var order: Array = []
	for c in n_cups:
		order.append(c)
	order.sort_custom(func(p: int, q: int) -> bool: return _cup_pose(p).y < _cup_pose(q).y)
	for c in order:
		var cp: Vector3 = _cup_pose(c)
		if c == ball_cup and cp.z > 2.0:
			_draw_ball(Vector2(cp.x, cp.y))
		_draw_cup(cp)
	_draw_lantern()
	_pose_hustler()
	_fit_cup()

# He is real 3-D (hustler_view.gd): his body lies behind this table, his arms over the cups.
func _pose_hustler() -> void:
	if _man == null:
		_man = HUSTLER.new()
		_man.position = Vector2(table_rect.get_center().x, hustler_top + hs * 1.30)
		add_child.call_deferred(_man)
		return
	if not _man.is_node_ready():
		return
	var o: Vector2 = Vector2(table_rect.get_center().x, hustler_top + hs * 1.30)
	_man.position = o
	_man.fit(hs)
	_man.pose([(_hand[0] - o) / hs, (_hand[1] - o) / hs], _lean_now / hs, clampf(cup_w * 0.32 / (hs * 0.285), 0.7, 1.05), (_lantern_pos() + Vector2(0, -hs * 0.6) - o) / hs, _now)

# Where the shoulders and the head are, given the hands: each shoulder moves a share of the way
# its hand has moved from rest (in, and up or down with it), a long reach pulls it further, the
# head follows the torso, and the whole body breathes.
# How far the torso wants to lean for where the hands are: the reaches beyond an arm's length, summed.
func _lean_target() -> float:
	if _hand.size() != 2:
		return 0.0
	var u: float = hs
	var cx: float = table_rect.get_center().x
	var sh_y: float = hustler_top + u * 1.30
	var pull: float = 0.0
	for pair in [[Vector2(cx - u * 0.84, sh_y), _hand[0]], [Vector2(cx + u * 0.84, sh_y), _hand[1]]]:
		var v: Vector2 = (pair[1] as Vector2) - (pair[0] as Vector2)
		var over: float = v.length() - u * 1.80
		if over > 0.0:
			pull += v.x / v.length() * over
	return clampf(pull, -u * 0.80, u * 0.80)

const LEAN_RATE: float = 5.0     # 1/s: a torso is heavier than a hand (HAND_RATE is 26)
var _lean_now: float = 0.0

func _ease_lean(dt: float) -> void:
	_lean_now = lerpf(_lean_now, _lean_target(), 1.0 - exp(-dt * LEAN_RATE))

static var _glow: GradientTexture2D = null

# A soft round falloff, white in the middle and clear at the edge, tinted by whoever draws it.
func _glow_tex() -> GradientTexture2D:
	if _glow == null:
		_glow = GradientTexture2D.new()
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		var gr: Gradient = Gradient.new()
		gr.set_color(0, Color(1, 1, 1, 1))
		gr.add_point(0.35, Color(1, 1, 1, 0.45))
		gr.set_color(gr.get_point_count() - 1, Color(1, 1, 1, 0))
		_glow.gradient = gr
		_glow.width = 128
		_glow.height = 128
	return _glow

# The lantern's flame in the level's coordinates, for its additive glow over the scene.
func lantern_world() -> Vector2:
	return position + _lantern_pos() + Vector2(0, -cup_h * 0.45)

func _lantern_pos() -> Vector2:
	return Vector2(table_rect.position.x + table_rect.size.x * 0.10, table_rect.position.y + cup_h * 0.15)

func _oval(c: Vector2, rx: float, ry: float, n: int = 14) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for k in n:
		var a: float = TAU * float(k) / float(n)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts

# The table itself is drawn once (scripts/drawn_once.gd) and again only when the row is laid out anew: ~130 shapes that never move
# under cups that do. It lies over the hustler's body, which is a child drawn behind this node too, so it is kept the last child.
var _top_pic: DrawnOnce = null

func _show_table() -> void:
	if _top_pic == null:
		_top_pic = DrawnOnce.make(_draw_table)
		_top_pic.show_behind_parent = true
		add_child.call_deferred(_top_pic)
		return
	if not _top_pic.is_inside_tree():
		return
	if _top_pic.get_index() != get_child_count() - 1:
		move_child.call_deferred(_top_pic, -1)
	var looks: Array = [table_rect, skirt_h, cup_w, cup_h, base_y, slot_x.duplicate()]
	if looks != _top_looks:
		_top_looks = looks
		_top_pic.queue_redraw()

var _top_looks: Array = []

func _draw_table(d: Control) -> void:
	var r: Rect2 = table_rect
	var inset: float = r.size.x * 0.05
	var light: Vector2 = _lantern_pos()
	var top: PackedVector2Array = PackedVector2Array([
		Vector2(r.position.x + inset, r.position.y), Vector2(r.end.x - inset, r.position.y),
		Vector2(r.end.x, r.end.y), Vector2(r.position.x, r.end.y)])
	var cols: PackedColorArray = PackedColorArray()
	for p in top:
		var k: float = 0.55 + 0.45 * clampf(1.0 - p.distance_to(light) / (r.size.x * 0.9), 0.0, 1.0)
		cols.append(Color(BAIZE.r * k * 1.15, BAIZE.g * k, BAIZE.b * k))
	d.draw_polygon(top, cols)
	# a soft pool of light where the cups stand
	var pc: Vector2 = Vector2(r.get_center().x, base_y - cup_h * 0.05)
	d.draw_texture_rect(_glow_tex(), Rect2(pc - Vector2(r.size.x * 0.42, r.size.y * 0.55), Vector2(r.size.x * 0.84, r.size.y * 1.1)), false, Color(0.95, 0.85, 0.55, 0.16))
	# THE TABLE (2026-11-10 facelift): a shadow on the pavement under it; worn rings in the baize
	# where the cups always stand; a wooden rail along its front edge with a lit top and brass
	# corners; the stakes -- a short stack of coins and a folded note -- at its far end.
	d.draw_colored_polygon(_oval(Vector2(r.get_center().x, r.end.y + skirt_h + 6.0), r.size.x * 0.56, maxf(8.0, skirt_h * 0.16), 22), Color(0, 0, 0, 0.42))
	for sx in slot_x:
		var ring: PackedVector2Array = _oval(Vector2(float(sx), base_y), cup_w * 0.62, cup_w * 0.62 * VIEW_TILT, 22)
		ring.append(ring[0])
		d.draw_polyline(ring, Color(1, 1, 1, 0.07), maxf(1.0, cup_w * 0.05), true)
	var speck: RandomNumberGenerator = RandomNumberGenerator.new()
	speck.seed = 77
	for k in 70:
		var fy: float = speck.randf()
		var fx2: float = speck.randf()
		var sp: Vector2 = Vector2(lerpf(r.position.x + inset * (1.0 - fy), r.end.x - inset * (1.0 - fy), fx2), lerpf(r.position.y, r.end.y, fy))
		d.draw_rect(Rect2(sp, Vector2(1.5, 1.0)), Color(1, 1, 1, 0.05) if speck.randf() < 0.5 else Color(0, 0, 0, 0.10))
	# the stakes
	var st: Vector2 = Vector2(r.end.x - r.size.x * 0.085, r.position.y + r.size.y * 0.52)
	var note: PackedVector2Array = PackedVector2Array([st + Vector2(-cup_w * 0.52, -cup_w * 0.10), st + Vector2(cup_w * 0.10, -cup_w * 0.16),
		st + Vector2(cup_w * 0.16, cup_w * 0.02), st + Vector2(-cup_w * 0.46, cup_w * 0.08)])
	d.draw_colored_polygon(note, Color(0.55, 0.66, 0.50))
	d.draw_polyline(PackedVector2Array([note[0], note[1], note[2], note[3], note[0]]), Color(0.25, 0.35, 0.25, 0.8), 1.0, true)
	d.draw_line(note[0].lerp(note[3], 0.5), note[1].lerp(note[2], 0.5), Color(0.25, 0.35, 0.25, 0.5), 1.0)
	for k in 4:
		var cc: Vector2 = st + Vector2(cup_w * 0.16, cup_w * 0.02 - float(k) * cup_w * 0.045)
		d.draw_colored_polygon(_oval(cc, cup_w * 0.17, cup_w * 0.17 * VIEW_TILT, 14), BRASS.darkened(0.30 - 0.06 * float(k)))
		d.draw_colored_polygon(_oval(cc + Vector2(0, -cup_w * 0.018), cup_w * 0.17, cup_w * 0.17 * VIEW_TILT, 14), BRASS.darkened(0.08 - 0.02 * float(k)))
	d.draw_colored_polygon(_oval(st + Vector2(cup_w * 0.14, cup_w * 0.02 - 3.0 * cup_w * 0.045 - cup_w * 0.03), cup_w * 0.07, cup_w * 0.07 * VIEW_TILT, 10), Color(1.0, 0.96, 0.78, 0.55))
	d.draw_colored_polygon(_oval(st + Vector2(-cup_w * 0.22, cup_w * 0.16), cup_w * 0.14, cup_w * 0.14 * VIEW_TILT, 14), Color(0.78, 0.78, 0.80))
	# the front rail
	var rail_h: float = maxf(5.0, cup_h * 0.13)
	var rail: Rect2 = Rect2(r.position.x - 3.0, r.end.y - 1.0, r.size.x + 6.0, rail_h)
	var wl: float = 0.60 + 0.40 * clampf(1.0 - absf(rail.position.x - light.x) / (r.size.x * 0.9), 0.0, 1.0)
	d.draw_polygon(PackedVector2Array([rail.position, Vector2(rail.end.x, rail.position.y), rail.end, Vector2(rail.position.x, rail.end.y)]),
		PackedColorArray([WOOD.lightened(0.12) * wl, WOOD.darkened(0.25), WOOD.darkened(0.50), WOOD.darkened(0.15) * wl]))
	d.draw_line(rail.position, Vector2(rail.end.x, rail.position.y), Color(1.0, 0.86, 0.60, 0.40), 1.5)
	for cxp in [rail.position.x + rail_h * 0.7, rail.end.x - rail_h * 0.7]:
		d.draw_circle(Vector2(cxp, rail.position.y + rail_h * 0.5), rail_h * 0.28, BRASS.darkened(0.2))
		d.draw_circle(Vector2(cxp - 0.6, rail.position.y + rail_h * 0.5 - 0.6), rail_h * 0.12, BRASS.lightened(0.3))
	# the cloth down the front: soft folds, shaded from the lantern, a gold fringe
	var sk: Rect2 = Rect2(r.position.x, r.end.y + maxf(5.0, cup_h * 0.13) - 1.0, r.size.x, skirt_h)
	var folds: int = 14
	for k in folds:
		var x0: float = sk.position.x + sk.size.x * float(k) / float(folds)
		var x1: float = sk.position.x + sk.size.x * float(k + 1) / float(folds)
		var xm: float = (x0 + x1) * 0.5
		var lite: float = 0.62 + 0.38 * clampf(1.0 - absf(xm - light.x) / (r.size.x * 0.9), 0.0, 1.0)
		var cl: Color = Color(CLOTH.r * lite, CLOTH.g * lite, CLOTH.b * lite)
		d.draw_polygon(PackedVector2Array([Vector2(x0, sk.position.y), Vector2(xm, sk.position.y), Vector2(xm, sk.end.y), Vector2(x0, sk.end.y)]),
			PackedColorArray([cl.darkened(0.35), cl.lightened(0.05), cl.lightened(0.05), cl.darkened(0.35)]))
		d.draw_polygon(PackedVector2Array([Vector2(xm, sk.position.y), Vector2(x1, sk.position.y), Vector2(x1, sk.end.y), Vector2(xm, sk.end.y)]),
			PackedColorArray([cl.lightened(0.05), cl.darkened(0.35), cl.darkened(0.35), cl.lightened(0.05)]))
	d.draw_rect(Rect2(sk.position.x, sk.position.y, sk.size.x, 7.0), Color(0, 0, 0, 0.35))
	var fringe_y: float = sk.end.y
	var x: float = sk.position.x + 3.0
	while x < sk.end.x - 2.0:
		d.draw_line(Vector2(x, fringe_y - 5.0), Vector2(x + 0.5, fringe_y + 6.0), FRINGE.darkened(0.1), 1.5)
		x += 4.0
	d.draw_rect(Rect2(sk.position.x, fringe_y - 8.0, sk.size.x, 4.0), FRINGE.darkened(0.2))
	d.draw_rect(Rect2(sk.position.x, fringe_y - 8.0, sk.size.x, 1.5), FRINGE.lightened(0.2))
	# a gold braid above the fringe: two lines and a run of small scallops between them
	var braid_y: float = fringe_y - 8.0 - maxf(9.0, skirt_h * 0.16)
	d.draw_line(Vector2(sk.position.x, braid_y), Vector2(sk.end.x, braid_y), FRINGE.darkened(0.15), 1.5)
	d.draw_line(Vector2(sk.position.x, braid_y + maxf(6.0, skirt_h * 0.10)), Vector2(sk.end.x, braid_y + maxf(6.0, skirt_h * 0.10)), FRINGE.darkened(0.15), 1.5)
	var sc_w: float = maxf(8.0, skirt_h * 0.14)
	var sxp: float = sk.position.x + sc_w * 0.5
	while sxp < sk.end.x:
		d.draw_arc(Vector2(sxp, braid_y + 1.0), sc_w * 0.42, 0.0, PI, 8, FRINGE.darkened(0.05), 1.3)
		sxp += sc_w
	# a tassel at each front corner
	for tx in [sk.position.x + 4.0, sk.end.x - 4.0]:
		d.draw_line(Vector2(tx, sk.position.y + 2.0), Vector2(tx, sk.position.y + skirt_h * 0.34), FRINGE.darkened(0.1), 2.0)
		d.draw_circle(Vector2(tx, sk.position.y + skirt_h * 0.36), maxf(3.0, skirt_h * 0.045), FRINGE)
		d.draw_colored_polygon(PackedVector2Array([Vector2(tx - skirt_h * 0.035, sk.position.y + skirt_h * 0.38), Vector2(tx + skirt_h * 0.035, sk.position.y + skirt_h * 0.38),
			Vector2(tx + skirt_h * 0.06, sk.position.y + skirt_h * 0.56), Vector2(tx - skirt_h * 0.06, sk.position.y + skirt_h * 0.56)]), FRINGE.darkened(0.18))

func _draw_lantern() -> void:
	var u: float = cup_h
	var p: Vector2 = _lantern_pos()
	var g: Vector2 = p + Vector2(0, -u * 0.50)
	draw_texture_rect(_glow_tex(), Rect2(g - Vector2(u * 2.4, u * 2.4), Vector2(u * 4.8, u * 4.8)), false, Color(LAMP, 0.30))
	draw_texture_rect(_glow_tex(), Rect2(g - Vector2(u * 0.7, u * 0.7), Vector2(u * 1.4, u * 1.4)), false, Color(LAMP, 0.45))
	draw_colored_polygon(_oval(p + Vector2(0, u * 0.02), u * 0.30, u * 0.07), Color(0, 0, 0, 0.35))
	# base, glass chimney with the flame, cap, wire guards and the handle
	draw_rect(Rect2(p.x - u * 0.20, p.y - u * 0.16, u * 0.40, u * 0.16), Color(0.20, 0.18, 0.16))
	draw_rect(Rect2(p.x - u * 0.20, p.y - u * 0.16, u * 0.40, u * 0.03), Color(0.45, 0.40, 0.32))
	var glass: PackedVector2Array = PackedVector2Array()
	for k in 16:
		var a: float = TAU * float(k) / 16.0
		glass.append(p + Vector2(cos(a) * u * 0.17, -u * 0.48 + sin(a) * u * 0.32))
	draw_colored_polygon(glass, Color(1.0, 0.88, 0.62, 0.55))
	draw_colored_polygon(_oval(p + Vector2(0, -u * 0.40), u * 0.08, u * 0.16), Color(1.0, 0.70, 0.30, 0.45))
	draw_colored_polygon(_oval(p + Vector2(0, -u * 0.44), u * 0.05, u * 0.11), Color(1.0, 0.96, 0.80))
	draw_rect(Rect2(p.x - u * 0.14, p.y - u * 0.86, u * 0.28, u * 0.08), Color(0.20, 0.18, 0.16))
	draw_arc(p + Vector2(0, -u * 0.86), u * 0.16, PI, TAU, 12, Color(0.25, 0.23, 0.20), 2.0)
	draw_line(p + Vector2(-u * 0.19, -u * 0.16), p + Vector2(-u * 0.19, -u * 0.80), Color(0.20, 0.18, 0.16), 2.0)
	draw_line(p + Vector2(u * 0.19, -u * 0.16), p + Vector2(u * 0.19, -u * 0.80), Color(0.20, 0.18, 0.16), 2.0)

# A polished copper cup, upside down, drawn as the ROUND solid it is, seen a little from above:
# the body is built from strips around its FRONT half, each following the curve of the rim (the
# rim's front edge bows toward the viewer, it is not a straight line), shaded by which way that
# strip faces -- a sharp highlight where it faces the lantern, a dark reflection, a warm second
# reflection, darkening toward the silhouette. The top (the cup's base) is a full ellipse.
const VIEW_TILT: float = 0.30      # how far from above the table is seen: ellipse height / width

func _draw_cup(pose: Vector3) -> void:
	var x: float = pose.x
	var yb: float = pose.y - pose.z
	var rb: float = cup_w * 0.5
	var tilt: float = VIEW_TILT
	# its shadow on the baize, wider and softer as it rises
	var sa: float = clampf(0.45 - pose.z / cup_h * 0.35, 0.08, 0.45)
	draw_colored_polygon(_oval(Vector2(x + rb * 0.12, pose.y + rb * 0.05), rb * (1.12 + pose.z / cup_h * 0.3), rb * tilt * 1.25, 28), Color(0, 0, 0, sa))
	# the cup itself: one picture of a real turned shape (cup_art.gd)
	if _cup != null and _cup.texture != null:
		var box: Vector2 = CUP.FRAME * cup_h
		draw_texture_rect(_cup.texture, Rect2(Vector2(x, yb) - CUP.FOOT * cup_h, box), false)

func _fit_cup() -> void:
	var px: float = cup_h * clampf(get_viewport().get_final_transform().get_scale().x * get_global_transform_with_canvas().get_scale().x, 0.5, 4.0)
	if _cup != null and is_equal_approx(px, _cup_px):
		return
	if _cup == null:
		_cup = CUP.new()
		add_child.call_deferred(_cup)
	_cup_px = px
	# twice the pixels it is seen at: it moves, and stays clean between them
	_cup.render.call_deferred(cup_w * 0.5 / cup_h * 1.06, cup_w * 0.32 / cup_h, VIEW_TILT, px * 2.0)

func _draw_ball(at: Vector2) -> void:
	var r: float = cup_w * 0.25       # was 0.18: too small to spot at a glance
	draw_colored_polygon(_oval(at + Vector2(r * 0.2, 0), r * 1.1, r * 0.3), Color(0, 0, 0, 0.4))
	for k in 6:
		var f: float = 1.0 - float(k) / 6.0
		draw_circle(at - Vector2(r * 0.25 * (1.0 - f), r + r * 0.25 * (1.0 - f)), r * f,
			BALL_COLOR.darkened(0.45).lerp(BALL_COLOR.lightened(0.15), 1.0 - f))
	draw_circle(at - Vector2(r * 0.40, r * 1.42), r * 0.18, Color(1, 0.95, 0.9, 0.8))
