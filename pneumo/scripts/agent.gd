extends Area2D

# A CAPSULE AND ITS TUBES ON ONE TRACK (rebuilt 2026-12-07).
#
# SINCE THE SAME DAY EVERY CAPSULE IS SINGLE: the level gives it no tubes (body_ids = []), because a chain across doors
# that change under it cannot be kept consistent. The tube code below still works for a chain and is kept, unused.
#
# The capsule is a TRACK -- one smooth line through the board's cells, sampled every couple of pixels (`_tp`, its
# forward tangent `_ta`, its length so far `_ts`) -- and the distance along it of the head (`_head_s`). Every part sits
# on the track: the head at `_head_s`, tube i a fixed spacing behind it (or, while it bounces, where the elastic chain
# has it). Nothing else says where the capsule is: the cell it is in, the way it faces, whether it is in a lobby or
# touching another capsule, are all read from the parts' places on the track.
#
# The track is laid a cell at a time by whichever end LEADS -- the head going forward, the last tube backing up after a
# bounce -- with the same rule both ways (level.decide): a door turns it, a wall or a gate that is not its receiver
# makes it bounce, its own receiver takes it in. A cell is decided as the leading end reaches the center of the cell
# before it (the turn's arc begins there), and stays decided -- unless a door changes while the leading end is still
# far enough out to take the new way smoothly (`_replan_lead`: at least RELAY_MIN_FRAC of a cell from the door's
# center for a turn, and still running straight in). Everything between the two ends only follows the track, so the
# tubes always go round the turns the leading end took. When the capsule reverses (a bounce), the new leading end
# decides again from the next cell on: the track it came by is never retraced blindly.
#
# The old capsule (until 2026-12-07) kept two separate records -- the level's cells and the head's own trail of
# points -- and a dozen special cases to keep them in step; whenever they parted, a capsule crossed a door against its
# setting, backed the way it came, or stood frozen and uncounted. That is why it was rebuilt.

signal remove_agent(id)
signal agent_pressed(_transaction_id, _board_pos)
signal sig_agent_started_moving(_transaction_id)

var board_pos: Vector2i          # the cell the head is in (read from the track every frame)
var direction: int = 0           # the way the head travels, 0 right, 1 down, 2 left, 3 up
var arrived: bool = false
var was_hit: bool = false
var agent_type: int = 1
var agent_id: int = 0
var speed_scale: float = 1.0
var is_moving: bool = false
var transaction_id: int = -1
var time_created_ms: int = 0
# Held still by the coach for a step that is about something ELSE -- the doors. Behaves exactly like a pause.
var tutorial_hold: bool = false

var nbody_parts: int = 0
var bodies: Array = []
var body_ids = [1, 2, 3]
var body_dist: float = 34.0
var head_dist: float = 34.0
var body_scene: PackedScene = load("res://pneumo/scenes/tube_animation.tscn")
var color
var isready: bool = false
var game: GenericGameUtil

const KIND_GO: int = 0           # it passes on to the next cell
const KIND_BOUNCE: int = 1       # it meets a face in this cell and bounces
const KIND_DELIVER: int = 2      # its own receiver: it goes in
const KIND_COIL: int = 3         # the stretch back inside its own dispatcher, at spawn (backing up, a face)

# A turn is ONE quarter circle through the door's cell, from the center of the cell before to the center of the cell
# after (TURN_RADIUS_FRAC of a tile): it passes 0.41 tiles from the door's center, round the flap, not over it. A
# circle, not a Bezier: constant curvature reads as one movement. The first turn out of a dispatcher has only a tile
# of run-up and starts at rest: FIRST_LEG_RADIUS_FRAC, so it runs a quarter tile straight first.
const TURN_RADIUS_FRAC: float = 1.0
const FIRST_LEG_RADIUS_FRAC: float = 0.75
# A door changed under the leading end is taken while that end is at least this far from the door's center (a turn;
# straight on, RELAY_STRAIGHT_MIN_FRAC) and still running within RELAY_MAX_TILT_DEG of straight in. Closer, the flap
# would strike it, and it keeps the setting it has.
const RELAY_MIN_FRAC: float = 0.6
const RELAY_STRAIGHT_MIN_FRAC: float = 0.25
const RELAY_MAX_TILT_DEG: float = 10.0
const KEEP_BEHIND_TILES: float = 2.0     # track kept behind the trailing end
const WALL_EXTRA_TILES: float = 0.5      # track laid past a face, for the squash to press into
# Arriving drives INTO the dock at twice the speed (as in Valet); each part fades only as it crosses the dock's mouth.
const DOCK_SPEED_K: float = 2.0
# Gates are drawn at z 100. A capsule in a gate's mouth is drawn under them, then over them once clear.
const Z_IN_GATE: int = 90
const Z_ON_BOARD: int = 110
const EMERGED_FRAC: float = 0.33
# A right angle in 0.12 s at most, for the head and every tube's drawing.
const TURN_SPEED: float = PI * 0.5 / 0.12

# --- the track -----------------------------------------------------------------------------------------------------
var _tp: PackedVector2Array = PackedVector2Array()
var _ta: PackedFloat32Array = PackedFloat32Array()     # the FORWARD tangent's angle at each sample
var _ts: PackedFloat64Array = PackedFloat64Array()     # length along the track, increasing
# The cells the track passes through, in order: {cell, din, dout (forward), kind, dir (+1 laid by the head going
# forward, -1 by the last tube backing), dtype (the door setting it was laid by, -1 none), turn, s_lo, s_mid, s_hi
# (its stretch of track), s_wall (KIND_BOUNCE / KIND_COIL: where the leading part's center meets the face)}
var _nodes: Array = []
var _fwd_next: Dictionary = {}       # {cell, din}: the next cell the head decides, going forward
var _back_next: Dictionary = {}      # {cell, din (the way the last tube travels)}: backing up
var _head_s: float = 0.0
var _dir: int = 1                    # +1 forward (the head leads), -1 backing up (the last tube leads)
var _first_leg: bool = true
var _lobby_s: float = 0.0
var _last_ms: int = 0

# --- its own dispatcher -----------------------------------------------------------------------------------------------
var _dock_center: Vector2 = Vector2.INF
var _out_dir: Vector2 = Vector2.ZERO
var _out_of_dock: bool = false       # the last tube has come out past the lobby's center: the dispatcher is behind it
var _spawn_pos: Vector2 = Vector2.ZERO
var _emerged: bool = false           # far enough out to be drawn over the gates

# --- drawing -----------------------------------------------------------------------------------------------------------
var _head_angle: float = 0.0
var _gone_sent: bool = false


func _ready() -> void:
	game = PneumoG.game
	set_type(agent_type)
	$Head.set_modulate(color)
	$Head.play("HeadEyes")
	$Head.speed_scale = 0.5
	$Skeleton.modulate = color.darkened(0.1)
	$Skeleton.add_point(Vector2.ZERO)
	nbody_parts = body_ids.size()
	# Starts BEHIND the gates and rises above them once it has left the mouth (_rise_above_gate_once_clear).
	z_index = Z_IN_GATE
	# z_index is RELATIVE here: the skeleton must be negative to sit under the train without lifting anything else.
	$Skeleton.z_index = -20
	for i in nbody_parts:
		var body = body_scene.instantiate()
		var anim = body.get_node("animation")
		body.mouse_click.connect(_on_body_input_event)
		anim.play("main")
		# a third of the 24-frame cycle apart, as the old 3-frame animation did with (i+2)%3
		anim.frame = ((i + 2) % 3) * 8
		anim.speed_scale = 0.5
		body.modulate = color
		# relative, like the head: just behind the head, still above the skeleton
		body.z_index = -(i + 1)
		add_child(body)
		bodies.append(body)
		body.hide()
		$Skeleton.add_point(Vector2.ZERO)
		PneumoCapsuleArt.attach(body, anim, false)
	# the drawn canisters (capsule_art.gd): the lead capsule's own, with its nose
	PneumoCapsuleArt.attach($Head, $Head, true)
	$Skeleton.width = 3.0
	isready = true
	time_created_ms = MainGlobals.timems()
	_last_ms = time_created_ms

func set_id(_id):
	agent_id = _id

func set_color(_color):
	color = _color
	$Head.set_modulate(color)
	$Skeleton.modulate = color.darkened(0.1)
	for body in bodies:
		body.modulate = color

func set_type(_agent_type):
	agent_type = _agent_type
	# the color tells the speed band (0.8 .. 2.2)
	var coloridx: int = 0
	if speed_scale < 1.3:
		coloridx = 0
	elif speed_scale < 1.75:
		coloridx = 1
	else:
		coloridx = 2
	color = game.color_by_index(coloridx)
	set_color(color)

func _lv() -> Node:
	return get_parent()

func _tile() -> float:
	return float(game.tile_size)

static func _rev(d: int) -> int:
	return (d + 2) % 4

func _dvec(d: int) -> Vector2:
	return Vector2(game.DirArray[d])

# --- the pieces of track ---------------------------------------------------------------------------------------------

# A stretch of track in the order the leading part will travel it: points, the travel tangent at each, and the length
# from the start.
class Piece:
	const STEP: float = 2.0
	var pts: PackedVector2Array = PackedVector2Array()
	var angs: PackedFloat32Array = PackedFloat32Array()
	var lens: PackedFloat64Array = PackedFloat64Array()

	func _init(p0: Vector2, a0: float) -> void:
		pts.append(p0)
		angs.append(a0)
		lens.append(0.0)

	func total() -> float:
		return lens[lens.size() - 1]

	func last_pt() -> Vector2:
		return pts[pts.size() - 1]

	func last_ang() -> float:
		return angs[angs.size() - 1]

	func add(p: Vector2, a: float) -> void:
		var d: float = last_pt().distance_to(p)
		if d < 0.001:
			angs[angs.size() - 1] = a
			return
		lens.append(total() + d)
		pts.append(p)
		angs.append(a)

	func line(to: Vector2) -> void:
		var p_from: Vector2 = last_pt()
		var d: float = p_from.distance_to(to)
		if d < 0.001:
			return
		var a: float = (to - p_from).angle()
		var n: int = maxi(1, ceili(d / STEP))
		for k in range(1, n + 1):
			add(p_from.lerp(to, float(k) / float(n)), a)

	func arc(center: Vector2, sweep: float) -> void:
		var from_v: Vector2 = last_pt() - center
		var rad: float = from_v.length()
		var n: int = maxi(2, ceili(absf(sweep) * rad / STEP))
		var side: float = PI * 0.5 * signf(sweep)
		for k in range(1, n + 1):
			var v: Vector2 = from_v.rotated(sweep * float(k) / float(n))
			add(center + v, v.angle() + side)

	func cubic(c1: Vector2, c2: Vector2, p3: Vector2) -> void:
		var p0: Vector2 = last_pt()
		var n: int = maxi(6, ceili((p0.distance_to(c1) + c1.distance_to(c2) + c2.distance_to(p3)) / STEP))
		for k in range(1, n + 1):
			var u: float = float(k) / float(n)
			var w: float = 1.0 - u
			var p: Vector2 = p0 * (w * w * w) + c1 * (3.0 * w * w * u) + c2 * (3.0 * w * u * u) + p3 * (u * u * u)
			var dp: Vector2 = (c1 - p0) * (3.0 * w * w) + (c2 - c1) * (6.0 * w * u) + (p3 - c2) * (3.0 * u * u)
			add(p, dp.angle() if dp.length() > 0.0001 else last_ang())

# Onto the line into a cell: straight when already on it, else a smooth curve from the way it is going now.
func _link(pc: Piece, to: Vector2, dv: Vector2) -> void:
	var p0: Vector2 = pc.last_pt()
	var d: float = p0.distance_to(to)
	if d < 0.01:
		return
	var u: Vector2 = (to - p0) / d
	if u.dot(dv) > 0.99995 and absf(angle_difference(pc.last_ang(), dv.angle())) < 0.01:
		pc.line(to)
	else:
		pc.cubic(p0 + Vector2.from_angle(pc.last_ang()) * d * 0.4, to - dv * d * 0.4, to)

func _idx(s: float) -> int:
	var n: int = _ts.size()
	if n < 2:
		return 0
	return clampi(_ts.bsearch(s, true) - 1, 0, n - 2)

func _frac(i: int, s: float) -> float:
	var seg: float = _ts[i + 1] - _ts[i]
	return clampf((s - _ts[i]) / seg, 0.0, 1.0) if seg > 0.000001 else 0.0

func _pos_at(s: float) -> Vector2:
	if _ts.size() < 2:
		return _tp[0] if not _tp.is_empty() else position
	var i: int = _idx(s)
	return _tp[i].lerp(_tp[i + 1], _frac(i, s))

func _ang_at(s: float) -> float:
	if _ts.size() < 2:
		return _ta[0] if not _ta.is_empty() else 0.0
	var i: int = _idx(s)
	return lerp_angle(_ta[i], _ta[i + 1], _frac(i, s))

func _end_s() -> float:
	return _ts[_ts.size() - 1]

# Adds a piece at the far end (forward) and returns the length its start lies at.
func _append(pc: Piece) -> float:
	var s0: float = _end_s()
	for k in range(1, pc.pts.size()):
		_tp.append(pc.pts[k])
		_ta.append(pc.angs[k])
		_ts.append(s0 + pc.lens[k])
	return s0

# Adds a piece, laid in the order the last tube travels backing up, at the near end.
func _prepend(pc: Piece) -> float:
	var s0: float = _ts[0]
	var np: PackedVector2Array = PackedVector2Array()
	var na: PackedFloat32Array = PackedFloat32Array()
	var ns: PackedFloat64Array = PackedFloat64Array()
	for k in range(pc.pts.size() - 1, 0, -1):
		np.append(pc.pts[k])
		na.append(wrapf(pc.angs[k] + PI, -PI, PI))
		ns.append(s0 - pc.lens[k])
	_tp = np + _tp
	_ta = na + _ta
	_ts = ns + _ts
	return s0

# Drops the track beyond `s` (it then ends exactly there).
func _cut_after(s: float) -> void:
	if _ts.size() < 2 or s >= _end_s():
		return
	var p: Vector2 = _pos_at(s)
	var a: float = _ang_at(s)
	var keep: int = maxi(1, _ts.bsearch(s, false))
	_tp = _tp.slice(0, keep)
	_ta = _ta.slice(0, keep)
	_ts = _ts.slice(0, keep)
	if s - _end_s() > 0.001:
		_tp.append(p)
		_ta.append(a)
		_ts.append(s)

# Drops the track before `s` (it then starts exactly there).
func _cut_before(s: float) -> void:
	if _ts.size() < 2 or s <= _ts[0]:
		return
	var p: Vector2 = _pos_at(s)
	var a: float = _ang_at(s)
	var first: int = mini(_ts.bsearch(s, true), _ts.size() - 1)
	_tp = _tp.slice(first)
	_ta = _ta.slice(first)
	_ts = _ts.slice(first)
	if _ts[0] - s > 0.001:
		_tp = PackedVector2Array([p]) + _tp
		_ta = PackedFloat32Array([a]) + _ta
		_ts = PackedFloat64Array([s]) + _ts

# --- the parts on the track ------------------------------------------------------------------------------------------

func _nominal(i: int) -> float:          # part i's distance behind the head (0 the head, 1 the first tube)
	return 0.0 if i == 0 else head_dist + float(i - 1) * body_dist

# Leftover spacing from a bounce eases back to normal over POST_RELAX_MS.
const POST_RELAX_MS: float = 160.0
var _post_off: PackedFloat64Array = PackedFloat64Array()
var _post_ms: float = -1.0

func _part_s(i: int) -> float:
	if _sim_on and i < _sim_s.size():
		return _sim_s[i]
	var off: float = _nominal(i)
	if _post_ms >= 0.0 and i < _post_off.size():
		var u: float = clampf((MainGlobals.timems() - _post_ms) / POST_RELAX_MS, 0.0, 1.0)
		if u < 1.0:
			off += _post_off[i] * (1.0 - u * u * (3.0 - 2.0 * u))
	return _head_s - off

func _tail_s() -> float:
	return _part_s(bodies.size())

func _lead_s() -> float:
	return _part_s(0) if _dir > 0 else _tail_s()

func _speed_px_ms() -> float:
	return _tile() * speed_scale / maxf(1.0, float(game.major_tick_time_ms) * game.time_scale)

# Where the last tube (or, with none, the head) is.
func tail_point() -> Vector2:
	return _pos_at(_tail_s())

var reversed: bool:
	get:
		return _dir < 0

# --- spawn ---------------------------------------------------------------------------------------------------------------

# THE WHOLE CAPSULE EXISTS FROM THE START, coiled back inside its dispatcher: the track runs straight back through it, so
# every tube has its place and slides out in turn. Backing up before it is all out, it goes back in no further than it
# came from (the KIND_COIL face, where its last tube started).
func start_at(cell: Vector2i, dir: int) -> void:
	var tile: float = _tile()
	var ctr: Vector2 = game.board_to_px(cell)
	var ov: Vector2 = _dvec(dir)
	_dock_center = ctr - ov * tile
	_out_dir = ov
	_spawn_pos = ctr
	_emerged = false
	var n: int = bodies.size()
	var coil: float = _nominal(n) * 1.5 + tile * 2.0
	var pc: Piece = Piece.new(ctr - ov * coil, ov.angle())
	pc.line(ctr)
	_tp = pc.pts
	_ta = pc.angs
	_ts = pc.lens
	_head_s = _end_s()
	_lobby_s = _head_s
	_nodes = []
	if n > 0:
		var w: float = _lobby_s - _nominal(n)
		_nodes.append({"cell": cell - Vector2i(game.DirArray[dir]), "din": dir, "dout": dir, "kind": KIND_COIL, "dir": -1,
			"dtype": -1, "turn": false, "s_lo": _ts[0], "s_mid": w, "s_hi": w, "s_wall": w})
	_nodes.append({"cell": cell, "din": dir, "dout": dir, "kind": KIND_GO, "dir": 1, "dtype": -1, "turn": false,
		"s_lo": _lobby_s, "s_mid": _lobby_s, "s_hi": _lobby_s, "s_wall": 0.0})
	_fwd_next = {"cell": cell + Vector2i(game.DirArray[dir]), "din": dir}
	_back_next = {}
	_dir = 1
	_first_leg = true
	_out_of_dock = n == 0
	direction = dir
	_head_angle = ov.angle()
	position = ctr
	z_index = Z_IN_GATE
	_extend()
	_place(0.0)

# --- laying the track -----------------------------------------------------------------------------------------------------

# Lays cell `c`, entered the way `din` (the leading end's travel), as the level decided it (`dec`: exit, kind, dtype), from
# the leading end of the track on: the far end going forward (`sg` +1), the near end backing up (-1).
func _lay(sg: int, c: Vector2i, din: int, dec: Dictionary) -> void:
	var tile: float = _tile()
	var ctr: Vector2 = game.board_to_px(c)
	var dv: Vector2 = _dvec(din)
	var ex: int = int(dec["exit"])
	var ev: Vector2 = _dvec(ex)
	var kind: int = int(dec["kind"])
	var p0: Vector2 = _tp[_tp.size() - 1] if sg > 0 else _tp[0]
	var a0: float = _ta[_ta.size() - 1] if sg > 0 else wrapf(_ta[0] + PI, -PI, PI)
	var pc: Piece = Piece.new(p0, a0)
	var turn: bool = ex != din
	var l_lo: float = 0.0
	var l_mid: float = 0.0
	var l_wall: float = 0.0
	if not turn:
		_link(pc, ctr, dv)
		l_lo = pc.total()
		l_mid = l_lo
		if kind == KIND_BOUNCE:
			pc.line(ctr + dv * (tile * 0.5 - PneumoCapsuleArt.LEN))
			l_wall = pc.total()
			pc.line(ctr + dv * tile * (0.5 + WALL_EXTRA_TILES))
		elif kind == KIND_DELIVER:
			pc.line(ctr + dv * (tile * 3.0 + _nominal(bodies.size())))
	elif kind == KIND_GO:
		var room: float = (ctr - p0).dot(dv)
		var rad: float = clampf(tile * (FIRST_LEG_RADIUS_FRAC if (_first_leg and sg > 0) else TURN_RADIUS_FRAC), 1.0, maxf(1.0, room))
		var a_pt: Vector2 = ctr - dv * rad
		_link(pc, a_pt, dv)
		l_lo = pc.total()
		pc.arc(a_pt + ev * rad, PI * 0.5 * signf(dv.cross(ev)))
		l_mid = l_lo + rad * PI * 0.25
	else:
		# KNOCKED round toward a side it cannot go: a quarter turn on a tight radius in the door's own cell, ending with
		# its nose at that side's face, which it then bounces off
		var kr: float = clampf(tile * 0.5 - PneumoCapsuleArt.LEN, 2.0, maxf(2.0, (ctr - p0).dot(dv)))
		var k_a: Vector2 = ctr - dv * kr
		_link(pc, k_a, dv)
		l_lo = pc.total()
		pc.arc(k_a + ev * kr, PI * 0.5 * signf(dv.cross(ev)))
		l_mid = l_lo + kr * PI * 0.25
		l_wall = pc.total()
		pc.line(ctr + ev * tile * (0.5 + WALL_EXTRA_TILES))
	var l_hi: float = pc.total()
	var nd: Dictionary = {"cell": c, "kind": kind, "dir": sg, "dtype": int(dec.get("dtype", -1)), "turn": turn}
	if sg > 0:
		var s0: float = _append(pc)
		nd["din"] = din
		nd["dout"] = ex
		nd["s_lo"] = s0 + l_lo
		nd["s_mid"] = s0 + l_mid
		nd["s_hi"] = s0 + l_hi
		nd["s_wall"] = s0 + l_wall
		_nodes.append(nd)
		_fwd_next = {"cell": c + Vector2i(game.DirArray[ex]), "din": ex} if kind == KIND_GO else {}
		_first_leg = false
	else:
		var s1: float = _prepend(pc)
		nd["din"] = _rev(ex)
		nd["dout"] = _rev(din)
		nd["s_lo"] = s1 - l_hi
		nd["s_mid"] = s1 - l_mid
		nd["s_hi"] = s1 - l_lo
		nd["s_wall"] = s1 - l_wall
		_nodes.push_front(nd)
		_back_next = {"cell": c + Vector2i(game.DirArray[ex]), "din": ex} if kind == KIND_GO else {}

# The leading end lays the next cell once it reaches the end of what is laid.
func _extend() -> void:
	var guard: int = 0
	if _dir > 0:
		while not _fwd_next.is_empty() and _head_s >= _end_s() - 0.01 and guard < 8:
			guard += 1
			var nx: Dictionary = _fwd_next
			_fwd_next = {}
			_lay(1, nx["cell"], int(nx["din"]), _lv().decide(nx["cell"], int(nx["din"]), true, self))
	else:
		while not _back_next.is_empty() and _tail_s() <= _ts[0] + 0.01 and guard < 8:
			guard += 1
			var nx: Dictionary = _back_next
			_back_next = {}
			_lay(-1, nx["cell"], int(nx["din"]), _lv().decide(nx["cell"], int(nx["din"]), false, self))

# The first cell ahead of the leading end that it has not yet passed.
func _next_node_idx(sg: int, ls: float) -> int:
	if sg > 0:
		for i in _nodes.size():
			if float(_nodes[i]["s_hi"]) > ls + 0.01:
				return i
	else:
		for i in range(_nodes.size() - 1, -1, -1):
			if float(_nodes[i]["s_lo"]) < ls - 0.01:
				return i
	return -1

# Can the leading end still take a new way at this cell? Not yet in the cell's turn, running straight in, and far enough
# from its center.
func _can_relay(nd: Dictionary, sg: int, ls: float, din: int, dec: Dictionary) -> bool:
	var dv: Vector2 = _dvec(din)
	var travel: Vector2 = Vector2.from_angle(_ang_at(ls) + (0.0 if sg > 0 else PI))
	if travel.dot(dv) < cos(deg_to_rad(RELAY_MAX_TILT_DEG)):
		return false
	var room: float = (game.board_to_px(nd["cell"]) - _pos_at(ls)).dot(dv)
	var need: float = RELAY_MIN_FRAC if int(dec["exit"]) != din else RELAY_STRAIGHT_MIN_FRAC
	return room >= _tile() * need

# THE LEADING END READS THE DOORS AGAIN: after a door has changed, and whenever the capsule reverses (then it also sets
# which cell the new leading end decides next). The next cell ahead is laid again if the doors now say otherwise and it
# can still go that way; else what is laid stands.
func _replan_lead(reversal: bool) -> void:
	var sg: int = _dir
	var ls: float = _lead_s()
	if reversal:
		if sg > 0:
			_back_next = {}
		else:
			_fwd_next = {}
	var i: int = _next_node_idx(sg, ls)
	if i < 0:
		if reversal:
			# nothing laid ahead (it turned round at the very end of its track): it decides from the cell it is in
			var c: Vector2i = game.px_to_board(_pos_at(ls))
			var din: int = game.dt_to_dir(Vector2i(Vector2.from_angle(_ang_at(ls) + (0.0 if sg > 0 else PI)).round()))
			if din >= 0:
				if sg > 0:
					_cut_after(ls)
				else:
					_cut_before(ls)
				_lay(sg, c, din, _lv().decide(c, din, sg > 0, self))
		return
	var nd: Dictionary = _nodes[i]
	if int(nd["kind"]) == KIND_COIL:
		return
	var din_t: int = int(nd["din"]) if sg > 0 else _rev(int(nd["dout"]))
	var old_exit: int = int(nd["dout"]) if sg > 0 else _rev(int(nd["din"]))
	var old_kind: int = int(nd["kind"])
	if int(nd["dir"]) != sg:
		# crossed against the way it was laid, any cell lets it back out the way it came in (a bounce's cell too)
		old_kind = KIND_GO
	var dec: Dictionary = _lv().decide(nd["cell"], din_t, sg > 0, self)
	var same: bool = int(dec["exit"]) == old_exit and int(dec["kind"]) == old_kind
	if not same and _can_relay(nd, sg, ls, din_t, dec):
		if sg > 0:
			_nodes = _nodes.slice(0, i)
			_cut_after(ls)
		else:
			_nodes = _nodes.slice(i + 1)
			_cut_before(ls)
		_lay(sg, nd["cell"], din_t, dec)
		return
	if not reversal:
		return
	# keeps this cell as laid; the cell after it is decided when the leading end gets there
	if sg > 0:
		_cut_after(float(nd["s_hi"]))
		_nodes = _nodes.slice(0, i + 1)
		_fwd_next = {"cell": nd["cell"] + Vector2i(game.DirArray[old_exit]), "din": old_exit} if old_kind == KIND_GO else {}
	else:
		_cut_before(float(nd["s_lo"]))
		_nodes = _nodes.slice(i)
		_back_next = {"cell": nd["cell"] + Vector2i(game.DirArray[old_exit]), "din": old_exit} if old_kind == KIND_GO else {}

# A door was turned (by the player, or opened after use): the leading end takes it if it still can.
func door_changed(_cell: Vector2i) -> void:
	if was_hit or arrived or _ts.size() < 2:
		return
	_replan_lead(false)

# Old track behind the trailing end is dropped (kept KEEP_BEHIND_TILES, never the dispatcher's stretch while a tube is in it).
func _trim() -> void:
	var keep: float = _tile() * KEEP_BEHIND_TILES
	if _dir > 0:
		if not _out_of_dock:
			return
		var lim: float = _tail_s() - keep
		if _ts[0] < lim - _tile():
			_cut_before(lim)
			while _nodes.size() > 1 and float(_nodes[0]["s_hi"]) < lim:
				_nodes.pop_front()
	else:
		var lim2: float = _head_s + keep
		if _end_s() > lim2 + _tile():
			_cut_after(lim2)
			while _nodes.size() > 1 and float(_nodes[_nodes.size() - 1]["s_lo"]) > lim2:
				_nodes.pop_back()

# --- the bounce --------------------------------------------------------------------------------------------------------------
#
# THE BOUNCE IS AN ELASTIC CHAIN (2026-11-12): the head and each tube are equal masses joined by springs at their usual
# spacing, all coming on at the capsule's speed, along the track; the part at the face stops against it and rebounds,
# the compression runs down the chain -- each tube squashing by how far it is pressed into its neighbor -- and the chain
# springs back out the other way, the other end now leading. Nothing turns round and nothing passes through anything.
# The LINKS are soft (SPRING_K): the chain closes up until the tubes touch. The TUBES are firm but squishy (CONTACT_K).
# A LONE CAPSULE (no tubes) meets the face at its own speed on a face as soft as that speed needs to squash it to
# SINGLE_SQUASH_PX, and comes off as fast as it came in. A slow chain plays the same bounce in slow motion (every
# stiffness scaled by (v / SIM_MIN_SPEED)^2, every damping by v / SIM_MIN_SPEED). Once settled it picks up speed together,
# over LAUNCH_S, to exactly its running speed.
const BOUNCE_SQUASH: float = 0.55
const BOUNCE_BULGE: float = 0.5
const SPRING_K: float = 500.0
const SPRING_DAMP: float = 5.0
const CONTACT_K: float = 4000.0
const CONTACT_DAMP: float = 14.0
const SIM_MIN_SPEED: float = 260.0
const MIN_ALONG: float = 0.6
const SIM_MAX_MS: float = 900.0
const SINGLE_SQUASH_PX: float = 5.2
const SINGLE_DAMP: float = 0.0
const LAUNCH_S: float = 0.12
var _face_k: float = CONTACT_K
var _face_damp: float = CONTACT_DAMP
var _k1: float = 1.0
var _k2: float = 1.0
var _launch: bool = false
var _launch_to: float = 0.0
var _sim_on: bool = false
var _sim_sign: int = 1                    # +1 the face is ahead of the head; -1 behind the last tube
var _sim_s: PackedFloat64Array = PackedFloat64Array()   # each part's place on the track
var _sim_v: PackedFloat64Array = PackedFloat64Array()   # px per second, + forward
var _sim_rest: PackedFloat64Array = PackedFloat64Array()
var _sim_wall: float = 0.0
var _sim_t: float = 0.0

func _start_sim(sg: int, wall: float) -> void:
	var n: int = bodies.size()
	var v0: float = _speed_px_ms() * 1000.0
	if n > 0:
		var slow: float = clampf(v0 / SIM_MIN_SPEED, 0.15, 1.0)
		v0 = maxf(v0, SIM_MIN_SPEED * 0.15)
		_k1 = slow
		_k2 = slow * slow
		_face_k = CONTACT_K * _k2
		_face_damp = CONTACT_DAMP * _k1
	else:
		v0 = maxf(20.0, v0)
		_face_k = pow(v0 / SINGLE_SQUASH_PX, 2.0)
		_face_damp = SINGLE_DAMP
		_k1 = 1.0
		_k2 = 1.0
	_sim_s.resize(n + 1)
	_sim_v.resize(n + 1)
	_sim_rest.resize(n + 1)
	for i in n + 1:
		_sim_s[i] = _part_s(i)
		_sim_v[i] = float(sg) * v0
		_sim_rest[i] = 0.0 if i == 0 else (head_dist if i == 1 else body_dist)
	_sim_sign = sg
	_sim_wall = wall
	_sim_t = 0.0
	_launch = false
	_post_ms = -1.0
	_sim_on = true
	# the other end leads from here: it reads the doors from the next cell on
	_dir = -sg
	_replan_lead(true)

func _sim_step(delta: float) -> void:
	var n: int = _sim_s.size()
	var w: int = 0 if _sim_sign > 0 else n - 1      # the part at the face
	var sg: float = float(_sim_sign)
	var left: float = minf(delta, 0.05)
	var touch: float = 2.0 * PneumoCapsuleArt.LEN
	if _launch:
		for i in n:
			_sim_v[i] = move_toward(_sim_v[i], -sg * _launch_to, _launch_to / LAUNCH_S * left)
			_sim_s[i] += _sim_v[i] * left
		left = 0.0
	var acc: PackedFloat64Array = PackedFloat64Array()
	acc.resize(n)
	while left > 0.0:
		var h: float = minf(left, 0.002)
		left -= h
		acc.fill(0.0)
		for i in range(1, n):
			var g: float = _sim_s[i - 1] - _sim_s[i]
			var rv: float = _sim_v[i - 1] - _sim_v[i]
			var f: float = SPRING_K * _k2 * (g - _sim_rest[i]) + SPRING_DAMP * _k1 * rv
			if g < touch:
				f -= CONTACT_K * _k2 * (touch - g) - CONTACT_DAMP * _k1 * rv
			acc[i - 1] -= f
			acc[i] += f
		var pen: float = sg * (_sim_s[w] - _sim_wall)
		if pen > 0.0:
			acc[w] -= sg * (_face_k * pen + _face_damp * maxf(0.0, sg * _sim_v[w]))
		for i in n:
			_sim_v[i] += acc[i] * h
			_sim_s[i] += _sim_v[i] * h
	_sim_t += delta * 1000.0
	_head_s = _sim_s[0]
	# squash: each part by how far it is pressed into what it touches (its neighbors, the face)
	for i in n:
		var p_in: float = 0.0
		if i >= 1:
			p_in = maxf(p_in, touch - (_sim_s[i - 1] - _sim_s[i]))
		if i + 1 < n:
			p_in = maxf(p_in, touch - (_sim_s[i] - _sim_s[i + 1]))
		if i == w:
			p_in = maxf(p_in, 2.0 * sg * (_sim_s[w] - _sim_wall))
		var along: float = maxf(MIN_ALONG, 1.0 - maxf(0.0, p_in) / touch)
		_set_squash(i, (1.0 - along) / (1.0 - BOUNCE_SQUASH))
	var all_back: bool = true
	var settled: bool = true
	for i in n:
		if sg * _sim_v[i] >= 0.0:
			all_back = false
		if i >= 1 and absf((_sim_s[i - 1] - _sim_s[i]) - _sim_rest[i]) > 3.0:
			settled = false
	if _launch:
		var up: bool = true
		for i in n:
			if absf(_sim_v[i] + sg * _launch_to) > 0.5:
				up = false
		if up:
			_end_sim()
	elif all_back and settled and sg * (_sim_s[w] - _sim_wall) < -1.0:
		_launch = true
		_launch_to = _speed_px_ms() * 1000.0
	elif _sim_t > SIM_MAX_MS / _k1:
		_end_sim()

func _end_sim() -> void:
	_sim_on = false
	_launch = false
	var n: int = _sim_s.size()
	_head_s = _sim_s[0]
	_post_off.resize(n)
	for i in n:
		_post_off[i] = (_sim_s[0] - _sim_s[i]) - _nominal(i)
		_set_squash(i, 0.0)
	_post_ms = float(MainGlobals.timems())

# A part is squashed in its OWN frame (local x is the track's way), never the agent: scaling the agent scales every
# child's position too.
func _set_squash(i: int, amt: float) -> void:
	var along: float = 1.0 - (1.0 - BOUNCE_SQUASH) * amt
	var across: float = 1.0 + (1.0 - BOUNCE_SQUASH) * amt * BOUNCE_BULGE
	if i == 0:
		$Head.scale = Vector2(along, across)
		return
	var b: Node2D = bodies[i - 1]
	if not b.has_meta("base_scale"):
		b.set_meta("base_scale", b.scale)
	var base: Vector2 = b.get_meta("base_scale")
	b.scale = Vector2(base.x * along, base.y * across)

# --- every frame ---------------------------------------------------------------------------------------------------------

func _held() -> bool:
	if tutorial_hold or game == null or game.paused() or not game.playing or game.level_is_done or not game.level_is_ready:
		return true
	var lv: Node = _lv()
	return lv != null and bool(lv.get("tutorial_hold_capsules"))

func _process(delta: float) -> void:
	var now_ms: int = MainGlobals.timems()
	if _held():
		time_created_ms += now_ms - _last_ms
		_last_ms = now_ms
		return
	var dt_ms: float = float(mini(now_ms - _last_ms, 100))
	_last_ms = now_ms
	if was_hit or _ts.size() < 2:
		return
	if not is_moving and now_ms - time_created_ms > game.time_to_auto_start_moving_ms:
		is_moving = true
		sig_agent_started_moving.emit(transaction_id)
	if _sim_on:
		_sim_step(dt_ms / 1000.0)
		_extend()
	elif is_moving:
		_head_s += float(_dir) * _speed_px_ms() * dt_ms * (DOCK_SPEED_K if arrived else 1.0)
		_extend()
		_meet_faces()
	_check_out_of_dock()
	_check_door_use()
	if not _sim_on:
		_trim()
	_place(delta)
	_rise_above_gate_once_clear()
	if not _dock_in.is_empty():
		_fade_into_dock()

# The leading part reaching a face bounces; the leading part reaching its own receiver's lobby is delivered (a chain: only its head).
func _meet_faces() -> void:
	if _dir > 0:
		var nd: Dictionary = _nodes[_nodes.size() - 1]
		if int(nd["dir"]) == 1 and int(nd["kind"]) == KIND_BOUNCE and _head_s >= float(nd["s_wall"]):
			_head_s = float(nd["s_wall"])
			_start_sim(1, _head_s)
		elif int(nd["dir"]) == 1 and int(nd["kind"]) == KIND_DELIVER and not arrived and _head_s >= float(nd["s_mid"]):
			_arrive(nd)
		elif _head_s > _end_s():
			# (never expected: the end of the track with nothing decided) a face where it stops
			_head_s = _end_s()
			_start_sim(1, _head_s)
	else:
		var nd0: Dictionary = _nodes[0]
		var ts: float = _tail_s()
		var k: int = int(nd0["kind"])
		if int(nd0["dir"]) == -1 and (k == KIND_BOUNCE or k == KIND_COIL) and ts <= float(nd0["s_wall"]):
			_head_s += float(nd0["s_wall"]) - ts
			_start_sim(-1, float(nd0["s_wall"]))
		elif int(nd0["dir"]) == -1 and k == KIND_DELIVER and not arrived and ts <= float(nd0["s_mid"]):
			_arrive(nd0)      # a single capsule backing into its own receiver (level.decide)
		elif ts < _ts[0]:
			_head_s += _ts[0] - ts
			_start_sim(-1, _ts[0])

# Once its last tube has come out past the lobby's center, its dispatcher is behind it for good.
func _check_out_of_dock() -> void:
	if _out_of_dock or _tail_s() < _lobby_s:
		return
	_out_of_dock = true
	if not _nodes.is_empty() and int(_nodes[0]["kind"]) == KIND_COIL:
		_nodes.pop_front()
	for i in bodies.size():
		bodies[i].z_index = -(i + 1)
		bodies[i].modulate.a = 1.0

# DOORS THAT OPEN AFTER USE (level.door_used): a door that turned the LEADING part -- the head going forward, the last
# tube backing up -- opens once that part has left its cell.
func _check_door_use() -> void:
	var lead_i: int = 0 if _dir > 0 else bodies.size()
	var ls: float = _part_s(lead_i)
	for nd in _nodes:
		if not bool(nd["turn"]) or int(nd["dtype"]) <= 0 or nd.has("used"):
			continue
		if not nd.has("turned_by"):
			if (_dir > 0 and ls >= float(nd["s_mid"])) or (_dir < 0 and ls <= float(nd["s_mid"])):
				nd["turned_by"] = lead_i
			continue
		var part_i: int = int(nd["turned_by"])
		if game.px_to_board(_pos_at(_part_s(part_i))) != nd["cell"]:
			nd["used"] = true
			_lv().door_used(nd["cell"], int(nd["dtype"]))

# --- placing and drawing -----------------------------------------------------------------------------------------------------

func _place(delta: float) -> void:
	var hp: Vector2 = _pos_at(_head_s)
	position = hp
	var ha: float = _ang_at(_head_s)
	var step: float = TURN_SPEED * delta
	if delta <= 0.0:
		_head_angle = ha
	else:
		_head_angle += clampf(wrapf(ha - _head_angle, -PI, PI), -step, step)
	$Head.rotation = _head_angle
	for i in bodies.size():
		var s: float = _part_s(i + 1)
		var b: Node2D = bodies[i]
		b.position = _pos_at(s) - hp
		var ta: float = _ang_at(s)
		if delta <= 0.0 or not b.has_meta("turned"):
			b.rotation = ta
			b.set_meta("turned", true)
		else:
			b.rotation += clampf(wrapf(ta - b.rotation, -PI, PI), -step, step)
		b.show()
		$Skeleton.set_point_position(i + 1, b.position)
	_hide_in_dock()
	board_pos = game.px_to_board(hp)
	var travel: float = ha if _dir > 0 else ha + PI
	direction = posmod(roundi(travel / (PI * 0.5)), 4)

# EACH TUBE STAYS UNDER ITS DISPATCHER UNTIL IT HAS ITSELF PASSED THE MOUTH: hidden inside, under the gate and faded in
# across the mouth (once the capsule is thrown its dispatcher is dimmed, and a tube under it showed through), the link
# line starting at the mouth's edge.
func _hide_in_dock() -> void:
	if _out_of_dock or _dock_center == Vector2.INF or bodies.is_empty():
		return
	var tile: float = _tile()
	var mouth: float = tile * 0.5
	var lip: Vector2 = _dock_center + _out_dir * mouth - position
	for i in bodies.size():
		var depth: float = (position + (bodies[i] as Node2D).position - _dock_center).dot(_out_dir)
		bodies[i].visible = depth >= 0.0
		var in_mouth: bool = depth < mouth + body_dist * 0.5
		bodies[i].z_index = (Z_IN_GATE - z_index - (i + 1)) if in_mouth else -(i + 1)
		var a: float = clampf(depth / mouth, 0.0, 1.0)
		bodies[i].modulate.a = a * a * (3.0 - 2.0 * a)
		if depth < mouth:
			$Skeleton.set_point_position(i + 1, lip)

# Drawn behind the gates while still in the mouth of its dispatcher, in front of them once clear.
func _rise_above_gate_once_clear() -> void:
	if _emerged or arrived:
		return
	if position.distance_to(_spawn_pos) < _tile() * EMERGED_FRAC:
		return
	_emerged = true
	z_index = Z_ON_BOARD
	$Skeleton.z_index = -20

# --- delivery -----------------------------------------------------------------------------------------------------------------

# INTO THE DOCK, UNDER THE GATE (2026-11-12, 2026-12-07): its head at its receiver's lobby's center, the capsule goes on
# at DOCK_SPEED_K straight into the dock, drawn under the gates, each part fading and shrinking a little only as it
# crosses the dock's mouth; removed once its last part is in. An arrived capsule is never in a crash.
var _dock_in: Dictionary = {}
var _dock_base: Dictionary = {}

func _arrive(nd: Dictionary) -> void:
	arrived = true
	_emerged = true
	z_index = Z_IN_GATE
	var tile: float = _tile()
	# the way it travels into the dock: a node laid backing up stores its ways in the track's forward order
	var way: int = int(nd["dout"]) if int(nd["dir"]) > 0 else _rev(int(nd["din"]))
	var gate: Vector2i = nd["cell"] + Vector2i(game.DirArray[way])
	var dock_px: Vector2 = game.board_to_px(gate)
	var dirv: Vector2 = _dvec(way)
	_dock_in = {"mouth": dock_px - dirv * tile * 0.5, "dir": dirv, "depth": tile * 0.5}
	_lv().on_capsule_delivered(self, gate)

func _dock_depth(local_p: Vector2) -> float:
	var gp: Vector2 = position + local_p
	return clampf((gp - (_dock_in["mouth"] as Vector2)).dot(_dock_in["dir"]) / float(_dock_in["depth"]), 0.0, 1.0)

func _fade_into_dock() -> void:
	var parts: Array = [$Head] + bodies
	for part in parts:
		if part == null or not is_instance_valid(part):
			continue
		var n: Node2D = part as Node2D
		if not _dock_base.has(n):
			_dock_base[n] = n.scale
		var k: float = _dock_depth(n.position)
		n.modulate.a = 1.0 - k
		n.scale = (_dock_base[n] as Vector2) * (1.0 - 0.35 * k)
	# the joining line ends at the dock's center
	var dirv: Vector2 = _dock_in["dir"]
	for i in $Skeleton.get_point_count():
		var lp: Vector2 = $Skeleton.get_point_position(i)
		var over: float = (position + lp - (_dock_in["mouth"] as Vector2)).dot(dirv) - float(_dock_in["depth"])
		if over > 0.0:
			$Skeleton.set_point_position(i, lp - dirv * over)
	var last: Node2D = parts[parts.size() - 1] as Node2D
	if not _gone_sent and (last == null or _dock_depth(last.position) >= 1.0):
		_gone_sent = true
		remove_agent.emit(agent_id)

# --- crashes, taps ------------------------------------------------------------------------------------------------------------

func mark_hit():
	was_hit = true
	var node_to_shake = $Head
	var tween_color = MainGlobals.make_tween().bind_node(self)
	tween_color.tween_property(self, "modulate", Color(0.7, 0.7, 0.7, 0.2), 0.3)
	tween_color.tween_property(self, "modulate", Color(0.7, 0.7, 0.7, 0.8), 0.3)
	tween_color.tween_property(self, "modulate", Color(0.7, 0.7, 0.7, 0.2), 0.3)
	var tween_scale = MainGlobals.make_tween().bind_node(self)
	var oldscale = node_to_shake.scale
	tween_scale.tween_property(node_to_shake, "scale", oldscale * 3.0, 0.3)
	oldscale = scale
	tween_scale.tween_property(self, "scale", oldscale * 0.1, 0.6)
	tween_scale.tween_callback(func(): remove_agent.emit(agent_id))

# THE CAPSULE'S OUTLINE on the board (level.check_agent_collisions): its drawn canister (capsule_art.gd), a rounded-end
# 2 LEN x 2 RAD shape along the way it points, as squashed.
func outline() -> PackedVector2Array:
	var hl: float = PneumoCapsuleArt.LEN * $Head.scale.x
	var hw: float = PneumoCapsuleArt.RAD * $Head.scale.y
	var rr: float = minf(hw, hl)
	var pts: PackedVector2Array = PackedVector2Array()
	for end_i in 2:
		var sx: float = 1.0 if end_i == 0 else -1.0
		var c: Vector2 = Vector2(sx * (hl - rr), 0.0)
		for k in 9:
			var a: float = -PI * 0.5 + PI * float(k) / 8.0
			pts.append(c + Vector2(cos(a) * sx * rr, sin(a) * sx * hw))
	var xf: Transform2D = Transform2D($Head.rotation, position)
	return xf * pts

static func polygon_area(poly: PackedVector2Array) -> float:
	var area2: float = 0.0
	for i in poly.size():
		area2 += poly[i].cross(poly[(i + 1) % poly.size()])
	return absf(area2) * 0.5

func distance_to_point(p):
	var d = (position - p).length()
	for body in bodies:
		if body.visible:
			d = min(d, (position + body.position).distance_to(p))
	return d

func distance_to(a):
	var d = a.distance_to_point(position)
	for body in bodies:
		if body.visible:
			d = min(d, a.distance_to_point(position + body.position))
	return d

func _on_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if event.is_action_pressed("lclick"):
		agent_pressed.emit(transaction_id, board_pos)

func _on_body_input_event() -> void:
	agent_pressed.emit(transaction_id, board_pos)

func _on_area_entered(_area: Area2D) -> void:
	pass
