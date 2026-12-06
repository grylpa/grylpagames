extends Area2D

signal remove_player(arrived:bool)
signal player_pressed(_transaction_id, _board_pos)
signal sig_is_really_moving(is_really_moving)

var board_pos: Vector2i
var direction: int
var target_position: Vector2
var starting_position: Vector2
var time_from_start_to_target_ms:float = 0
# var abs_time_supposed_to_reach_target_ms := 0
var set_target_once: bool = false
var arrived: bool = false
var was_hit: bool = false
var last_major_tick_ms: int = -10000
var speed_scale: float = 1.0
var is_moving: bool = false
var transaction_id: int = -1
var reached_target_pos: bool = true
var is_really_moving: bool = false

var angles = []

var color = Color(1,1,1,1)
var isready = false
var _pending_speed_scale_to_use = -1.0;

var game:GenericGameUtil

func _ready() -> void:
	game = LightsG.game
	$Head.set_modulate(color)
	$Head.rotation = PI/2
	$Head.play("HeadEyes")
	$Head.speed_scale = 0.5
	angles.append(0)
	z_index = 10
	$Head.z_index = z_index
	isready = true

func play():
	# $Head.play("PlayerHeadEyes")
	$Head.play("circular")

func reset():
	reached_target_pos = true
	# abs_time_supposed_to_reach_target_ms = 0
	_pending_speed_scale_to_use = -1

func set_color(_color):
	color = _color
	$Head.set_modulate(color)

func set_pos(p, dir):
	direction = dir
	angles[0] = dir * PI/2
	if not _head_angle_set:
		# The heading it is BORN with is not a turn either.
		_head_angle = angles[0]
		_head_angle_set = true
	set_rots()
	if !isready:
		return
	position = p

var time_set_target_pos = MainGlobals.timems()

func set_target_pos(p):
	if reached_target_pos and _pending_speed_scale_to_use > 0:
		game.time_scale = _pending_speed_scale_to_use
		_pending_speed_scale_to_use = -1.0
	# CHAINED STEPS (2026-12-06, Gorilla's fix; the user: actors "not very responsive"): a step that follows on from
	# the last one starts where and WHEN that one ended -- its cell's center, its end time -- so a run is one even
	# glide. It started when the level got round to it, from wherever the player then was: a pause at every cell.
	var now_ms: int = MainGlobals.timems()
	var prev_end: int = time_set_target_pos + int(time_from_start_to_target_ms / speed_scale)
	var chained: bool = set_target_once and now_ms >= prev_end and now_ms - prev_end < 100 and not was_hit
	if chained:
		position = target_position
		time_set_target_pos = prev_end
	else:
		time_set_target_pos = now_ms
	target_position = p
	starting_position = position
	time_from_start_to_target_ms = game.major_tick_time_ms * game.time_scale * \
	 	p.distance_to(position) / LightsG.game.tile_size
	# already under way: where the step puts it NOW, not a frame behind
	if chained and time_from_start_to_target_ms > 0.0:
		position = starting_position + (p - starting_position) * clampf(float(now_ms - time_set_target_pos) \
			/ (time_from_start_to_target_ms / speed_scale), 0.0, 1.0)
	# abs_time_supposed_to_reach_target_ms = time_set_target_pos + time_from_start_to_target_ms
	set_target_once = true
	reached_target_pos = false
	return time_from_start_to_target_ms

# func get_time_to_reach_target_sec():
# 	if is_moving and not reached_target_pos and set_target_once:
# 		var now = MainGlobals.timems()
# 		var dt = abs_time_supposed_to_reach_target_ms - now
# 		Log.dbg("dt " + str(dt))
# 		return max(0, dt) / 1000.0
# 	else:
# 		return 0

func set_new_speed_scale(new_scale):
	_pending_speed_scale_to_use = new_scale

var time_to_turn_feet_off: int = 0

func _process(delta: float) -> void:
	_ease_head_angle(delta)
	$Head.rotation = _head_angle
	if time_to_turn_feet_off > 0 and MainGlobals.timems() > time_to_turn_feet_off and is_really_moving:
		is_really_moving = false
		# print("is_really_moving " + str(is_really_moving))
		sig_is_really_moving.emit(false)

	if set_target_once and is_moving:
		var dv = target_position - starting_position
		var now = MainGlobals.timems()
		var dt = now - time_set_target_pos
		var should_halt = dt > time_from_start_to_target_ms / speed_scale or was_hit
		if should_halt:
			if not reached_target_pos and not was_hit:
				position = target_position      # the step ends ON the cell (it stopped up to a frame's walk short)
			reached_target_pos = true
			if not was_hit and not _dock_legs.is_empty():
				position = target_position
				_next_dock_leg()
			if is_really_moving:
				if time_to_turn_feet_off == 0:
					time_to_turn_feet_off = MainGlobals.timems() + 100				
		else:
			time_to_turn_feet_off = 0
			if !is_really_moving:
				is_really_moving = true
				# print("is_really_moving " + str(is_really_moving))
				sig_is_really_moving.emit(true)
			var sf = dt / float(time_from_start_to_target_ms / speed_scale)
			var v = dv * sf
			var last = position
			# var speed = v.length() / _delta
			# print("speed %f" % speed)
			position = starting_position + v
			var dpos = position - target_position
			if dpos.length() < 1:
				reached_target_pos = true
			angles[0] = last.angle_to_point(position)
			set_rots()
	if not _dock_in.is_empty():
		_fade_into_dock()

func set_rots():
	$Head.rotation = _head_angle if _head_angle_set else angles[0]

# INTO THE DOCK, NOT FADED IN PLACE (2026-11-12, as in Valet): on arriving -- its head in the cell
# before its dock -- the player goes on at twice its speed to the center of the cell it is in and then
# straight into the dock and on; every part follows the trail as always, and each fades (and shrinks
# a little) only as it crosses the dock's mouth, the line joining the parts cut off there too. It is
# removed once its last part is in. It used to stop dead and shrink and fade where it stood. An arrived
# player is never counted in a crash.
const DOCK_SPEED_K: float = 2.0
var _dock_in: Dictionary = {}     # {mouth, dir, depth} (parent coords)
var _dock_legs: Array = []        # the points still to drive to
var _dock_base: Dictionary = {}   # each part's own scale before the drive-in

func drive_into_dock(cell_px: Vector2, dock_px: Vector2) -> void:
	arrived = true
	var tile: float = float(game.tile_size)
	var dirv: Vector2 = (dock_px - cell_px).normalized()
	_dock_in = {"mouth": dock_px - dirv * tile * 0.5, "dir": dirv, "depth": tile * 0.5}
	_dock_legs = []
	if position.distance_to(cell_px) > 1.0:
		_dock_legs.append(cell_px)
	# far enough past the mouth that the last part is in too
	_dock_legs.append(dock_px + dirv * (0.0 + tile * 0.5))
	_next_dock_leg()

func _next_dock_leg() -> void:
	var to: Vector2 = _dock_legs.pop_front()
	set_target_pos(to)
	# the player's set_target_pos already times a leg by its length; this one at DOCK_SPEED_K
	time_from_start_to_target_ms = maxi(1, int(float(time_from_start_to_target_ms) / DOCK_SPEED_K))

# A part's share of the way through the dock's mouth (0 outside .. 1 at the dock's center).
func _dock_depth(local_p: Vector2) -> float:
	var gp: Vector2 = position + local_p
	return clampf((gp - (_dock_in["mouth"] as Vector2)).dot(_dock_in["dir"]) / float(_dock_in["depth"]), 0.0, 1.0)

func _dock_parts() -> Array:
	return [$Head]

func _fade_into_dock() -> void:
	var parts: Array = _dock_parts()
	for part in parts:
		if part == null or not is_instance_valid(part):
			continue
		var n: Node2D = part as Node2D
		if not _dock_base.has(n):
			_dock_base[n] = n.scale
		var k: float = _dock_depth(n.position)
		n.modulate.a = 1.0 - k
		n.scale = (_dock_base[n] as Vector2) * (1.0 - 0.35 * k)
	pass
	var last: Node2D = parts[-1] as Node2D
	if _dock_legs.is_empty() and (last == null or _dock_depth(last.position) >= 1.0):
		_dock_in = {}
		remove_player.emit(true)

func mark_hit():
	# set_color(Color(0,0,0))
	was_hit = true
	var node_to_shake = $Head
	var tween_color = MainGlobals.make_tween().bind_node(self)
	# tween_color.tween_property(self, "modulate", Color(1,1,1,0.4), 0.65)
	tween_color.tween_property(self, "modulate", Color(0.7,0.7,0.7,0.2), 0.3)
	tween_color.tween_property(self, "modulate", Color(0.7,0.7,0.7,0.8), 0.3)
	tween_color.tween_property(self, "modulate", Color(0.7,0.7,0.7,0.2), 0.3)
	var tween_scale = MainGlobals.make_tween().bind_node(self)
	var oldscale = node_to_shake.scale
	tween_scale.tween_property(node_to_shake, "scale", oldscale * 3.0, 0.3)
	oldscale = scale
	tween_scale.tween_property(self, "scale", oldscale * 0.1, 0.6)
	tween_scale.tween_callback(func(): remove_player.emit(false))

func distance_to_point(p):
	var d = (position - p).length()
	return d

func distance_to(a):
	var d = a.distance_to_point(position)
	return d

func set_major_tick_now():
	last_major_tick_ms = MainGlobals.timems()

func need_to_major_tick():
	var target_pos = game.board_to_px(board_pos)
	if (target_pos - position).length() < game.tile_size / 10:
		return true
	var t = MainGlobals.timems()
	return t - last_major_tick_ms >= game.major_tick_time_ms * game.time_scale / speed_scale and is_moving

func _on_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if event.is_action_pressed("lclick"):
		player_pressed.emit(transaction_id, board_pos)

# --- Turning ---------------------------------------------------------------------------------
#
# `angles[0]` is the LOGICAL heading, recomputed every frame from the direction of travel — and at
# a corner that direction changes between one frame and the next, so drawing the head straight off
# it made it snap round in a single frame. `_head_angle` is what the head is DRAWN at: it chases
# the logical heading at a constant rate, so a corner reads as a turn. The body segments are
# unaffected; they trail off `angles`, not off this.
#
# The rate is taxi's: a right angle in 0.12 s. Constant rather than proportional, because a
# proportional ease takes a share of the remaining angle per frame and so swallows the whole turn
# at once when a frame runs long.
const TURN_SPEED: float = PI * 0.5 / 0.12

var _head_angle: float = 0.0
var _head_angle_set: bool = false

func _ease_head_angle(delta: float) -> void:
	if not _head_angle_set:
		# The first heading of its life is not a turn — face that way, do not spin into it.
		_head_angle = angles[0]
		_head_angle_set = true
		return
	# Shortest way round, so a right turn from "up" does not unwind three quarters of a circle.
	var diff: float = wrapf(angles[0] - _head_angle, -PI, PI)
	var step: float = TURN_SPEED * delta
	if absf(diff) <= step:
		_head_angle = angles[0]
	else:
		_head_angle += signf(diff) * step
