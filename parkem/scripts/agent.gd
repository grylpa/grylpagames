extends Area2D

# signal hit(id)
signal remove_agent(id, arrived)
signal agent_pressed(_transaction_id, _board_pos)
signal sig_agent_started_moving(_transaction_id)
signal sig_agent_timeout(agent)

var life_time_ms = 10000
var board_pos: Vector2i
var direction: int
var target_position: Vector2
var starting_position: Vector2
var time_from_start_to_target_ms: int = 0
var set_target_once: bool = false
var arrived: bool = false
var was_hit: bool = false
var agent_type: int = 1
var agent_id: int = 0
var last_major_tick_ms: int = -10000
var speed_scale: float = 1.0
var is_moving: bool = false
var transaction_id: int = -1
var time_created_ms: int = 0
var signalled_timeout: bool = false

var path:Array[Vector2i] = []
var nbody_parts = 0
var bodies = []
var time_back_positions = []
var back_total_len = 0
var body_dist = 34
var head_dist = 34
var tail_dist_back = body_dist
var angles = []
var body_ids = [1,2,3]
var body_scene: PackedScene = load("res://parkem/scenes/tube_animation.tscn")

var color = Color(1,1,1,1)
var isready = false

var game:GenericGameUtil

func _ready() -> void:
	game = ParkemG.game
	# color = game.next_color()
	set_type(agent_type)
	$Head.set_modulate(color)
	$Head.rotation = PI/2
	$Head.play("Enemy")#("HeadEyes")
	$Head.speed_scale = 0.5
	$Skeleton.modulate = color.darkened(0.1)
	$Skeleton.add_point(Vector2.ZERO)
	angles.append(0)
	angles.append(0)
	nbody_parts = body_ids.size()
	tail_dist_back = body_dist * nbody_parts + head_dist
	z_index = 10
	$Head.z_index = z_index
	$Skeleton.z_index = -10
	# var dsc = (1.0 - 0.4) / nbody_parts
	for i in nbody_parts:
		var body = body_scene.instantiate()
		var anim = body.get_node("animation")
		body.mouse_click.connect(_on_body_input_event)
		anim.play("EnemyBody")
		anim.frame = (i+2)%3
		body.scale = Vector2(0.25,0.25)
		# anim.speed_scale = 1.0 - dsc * (i + 1)
		anim.speed_scale = 0.5
		body.modulate = color
		body.z_index = z_index-i-1
		add_child(body)
		bodies.append(body)
		body.hide()
		angles.append(0)
	isready = true
	time_created_ms = MainGlobals.timems()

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
	# var coloridx = agent_type-1
	# if speed_scale < 1.8:
	# 	coloridx = 0
	# elif speed_scale < 2.6:
	# 	coloridx = 1
	# else:
	# 	coloridx = 2
	# color = game.color_by_index(coloridx)
	# set_color(color)
	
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
	_seed_trail(p, dir)

# THE WHOLE CREATURE EXISTS FROM THE START, coiled back inside its dispatcher: the trail is laid
# straight back from the head into the dispatcher at spawn, so every body part has its place and
# heading from the first frame. A part still inside the dispatcher is parked at its center, under it
# (the dock draws above the creature), and shows as it comes out. Before, a part only appeared once
# the head had driven far enough to lay a trail for it -- a gap, then the part popping in with its
# link -- and started at a wrong angle that it then corrected.
var _dock_center: Vector2 = Vector2.ZERO
var _out_dir: Vector2 = Vector2.RIGHT

func _seed_trail(p: Vector2, dir: int) -> void:
	_out_dir = Vector2.RIGHT.rotated(dir * PI / 2.0)
	_dock_center = p - _out_dir * float(game.tile_size)
	time_back_positions.clear()
	var back: float = float(tail_dist_back) * 1.5 + float(game.tile_size)
	time_back_positions.push_back(p - _out_dir * back)
	time_back_positions.push_back(p)
	back_total_len = back
	_place_bodies()

# Whether the whole creature is clear of its dispatcher: its LAST part has passed the dispatcher's
# outer edge (half a tile beyond its center) and a little more.
func is_clear_of_dock() -> bool:
	if _out_of_dock:
		return true
	if bodies.is_empty():
		return (position - _dock_center).dot(_out_dir) > float(game.tile_size)
	var last_pos = pos_back_along_trail((bodies.size() - 1) * body_dist + head_dist)
	if last_pos == null:
		return false
	return (last_pos - _dock_center).dot(_out_dir) > float(game.tile_size) * 0.9

# Every body part on the trail; one still behind the dispatcher's center waits there, hidden.
# ONLY UNTIL THE WHOLE CREATURE HAS COME OUT (2026-11-12): "behind" is measured across the dispatcher's
# whole edge line, so a creature going into a receiver on the SAME edge (into the dock, now that
# arrivals drive in) had every part counted as back inside the dispatcher -- snapped to its center,
# the joining line stretched from the tail right across the board to where it started.
var _out_of_dock: bool = false

func _place_bodies() -> void:
	if not _out_of_dock and is_clear_of_dock():
		_out_of_dock = true
	for i in bodies.size():
		var trail_pos = pos_back_along_trail(i * body_dist + head_dist)
		if trail_pos == null:
			continue
		var inside: bool = not _out_of_dock and (trail_pos - _dock_center).dot(_out_dir) < 0.0
		if inside:
			trail_pos = _dock_center
		bodies[i].position = trail_pos - position
		bodies[i].visible = not inside
		while $Skeleton.get_point_count() < i + 2:
			$Skeleton.add_point(Vector2.ZERO)
		$Skeleton.set_point_position(i + 1, bodies[i].position)
		angles[i + 1] = _out_dir.angle() if inside else \
			$Skeleton.get_point_position(i + 1).angle_to_point($Skeleton.get_point_position(i))
	set_rots()
			
var time_set_target_pos = MainGlobals.timems()

func set_target_pos(p):
	# CHAINED STEPS (2026-12-06, the user: actors "not very responsive" -- Gorilla's and Wolves' fix): a step that
	# follows on from the last one starts at that one's end point and END TIME, and the next is due a step after that
	# (last_major_tick_ms); it started when the level got round to it, a frame or more late -- a held frame at every cell.
	var now_ms: int = MainGlobals.timems()
	var prev_end: int = time_set_target_pos + int(time_from_start_to_target_ms * game.time_scale / speed_scale)
	if set_target_once and now_ms >= prev_end and now_ms - prev_end < 100 and not was_hit:
		position = target_position
		time_set_target_pos = prev_end
		last_major_tick_ms = prev_end
	else:
		time_set_target_pos = now_ms
	target_position = p
	starting_position = position
	time_from_start_to_target_ms = game.major_tick_time_ms
	set_target_once = true
	# time_created_ms = MainGlobals.timems()
	
# Held still by the coach for a step that is about something ELSE — the hatches. Behaves exactly
# like a pause for this creature: every clock is suspended, so nothing ages while it waits.
var tutorial_hold: bool = false
var _last_process_ms: int = MainGlobals.timems()

func _process(delta: float) -> void:
	# EVERY clock in here is the wall clock: the give-up timer, the auto-start delay and the
	# tile-to-tile interpolation. None of them stop when the game pauses, so a creature kept
	# ticking through a help screen, a popup or a tutorial caption — and gave up and vanished
	# while the player was still reading about it, taking its parking spot and its hatch (both
	# looked up FROM the creature) off the screen with it.
	#
	# Pushing all three baselines forward by the paused duration suspends the creature exactly
	# where it is and resumes it without a jump.
	var now_ms: int = MainGlobals.timems()
	if tutorial_hold or (game != null and game.paused()):
		var paused_for: int = now_ms - _last_process_ms
		time_created_ms += paused_for
		time_set_target_pos += paused_for
		_last_process_ms = now_ms
		return
	_last_process_ms = now_ms
	_ease_head_angle(delta)
	$Head.rotation = _head_angle
	var now = MainGlobals.timems()
	if !signalled_timeout and not arrived and now >= time_created_ms + life_time_ms:   # not while going into its dock
		mark_timeout()
		signalled_timeout = true
	if !is_moving and now - time_created_ms > game.time_to_auto_start_moving_ms:
		is_moving = true
		sig_agent_started_moving.emit(transaction_id)
	if set_target_once and is_moving:
		var dv = target_position - starting_position
		var dt = now - time_set_target_pos
		var should_halt = (dt > time_from_start_to_target_ms * game.time_scale / speed_scale and position == target_position) or was_hit
		if !should_halt:
			var sf = minf(1.0, dt / float(time_from_start_to_target_ms * game.time_scale / speed_scale))   # the last frame lands ON the cell
			var v = dv * sf
			var last = position
			position = starting_position + v
			angles[0] = last.angle_to_point(position)
			if Vector2i(target_position) != Vector2i(starting_position):
				time_back_positions.push_back(position)   # raw: rounding the trail to whole pixels
				# makes the segment lengths alternate and the followers wobble half a pixel a frame
				# Only count a segment when one was actually appended. Adding this every frame
				# inflated the running total on frames with no new sample, which over-trimmed
				# the trail from the front and made the followers lurch.
				if time_back_positions.size() > 1:
					back_total_len += (time_back_positions[-1] - time_back_positions[-2]).length()
			# drop the oldest stretch only while enough trail remains for the whole body (the long
			# seeded stretch into the dispatcher must not go in one piece while parts still need it)
			while time_back_positions.size() > 2 and back_total_len \
					- (time_back_positions[1] - time_back_positions[0]).length() > tail_dist_back * 1.5:
				back_total_len -= (time_back_positions[1] - time_back_positions[0]).length()
				time_back_positions.pop_front()
			_place_bodies()
		# The leg ended between two frames, so the head is parked a fraction of a tile short
		# until the board hands it the next one. Finish the tile instead of standing still:
		# it can only ever move forward, and by less than one frame of travel.
		elif not was_hit:
			position = target_position
			if not _dock_legs.is_empty():
				_next_dock_leg()
	if not _dock_in.is_empty():
		_fade_into_dock()

# Returns the point exactly `dist` back along the recorded trail, interpolating inside the segment
# it lands in, or null when the trail is not yet that long.
#
# This used to return the index of the first recorded sample at least `dist` back, and the caller
# parked the follower on that sample. Between index steps the sample is fixed while the head drives
# on, so the follower slid backwards, then jumped a whole sample forward when the index finally
# stepped -- a sawtooth as large as the distance covered per frame.
func pos_back_along_trail(dist):
	if time_back_positions.is_empty():
		return null
	# Measure from where the head is RIGHT NOW, not from the newest recorded sample. A sample is
	# only appended when the tile target changes, so on the frames in between the newest sample is
	# stale and every follower comes out at the wrong offset, snapping back the next frame. That
	# showed up as the lead tube's gap breathing between 33.5 and 34.0 px while the head advanced
	# smoothly -- a sub-pixel jerk backwards every few frames.
	var sum: float = 0.0
	var b: Vector2 = position
	for i in range(time_back_positions.size()-1, -1, -1):
		var a: Vector2 = time_back_positions[i]
		var seg: float = (a - b).length()
		if sum + seg >= dist:
			var t: float = 0.0 if seg <= 0.0001 else (dist - sum) / seg
			return b.lerp(a, t)
		sum += seg
		b = a
	return null
			
func set_rots():
	$Head.rotation = _head_angle if _head_angle_set else angles[0]
	# EACH BODY PART TURNS, at the head's TURN_SPEED (2026-11-12): they were set straight to their angles,
	# so when a creature turned back only its head turned and every part behind flipped round in one
	# frame. A part just come into view takes its heading at once.
	var step: float = TURN_SPEED * get_process_delta_time()
	for i in nbody_parts:
		var b: Node2D = bodies[i]
		var target: float = angles[i+1]
		if not b.visible or not b.has_meta("turned"):
			b.rotation = target
			if b.visible:
				b.set_meta("turned", true)
		else:
			b.rotation += clampf(wrapf(target - b.rotation, -PI, PI), -step, step)
	
func add_body(_id):
	pass
	
func remove_body_if_first(id):
	var idx = body_ids.find(id)
	return remove_body(id) if idx == 0 else false
		
var _pending_remove_ids: Dictionary = {}
func remove_body(id):
	if id in _pending_remove_ids:
		return
	_pending_remove_ids[id] = true
	var idx = body_ids.find(id)
	if idx >= 0:
		var body = bodies[idx]
		var tween_color = MainGlobals.make_tween().bind_node(self)
		tween_color.tween_property(body, "modulate", color.darkened(0.4), 0.45)
		var tween_scale = MainGlobals.make_tween().bind_node(self)
		var oldscale = body.scale
		tween_scale.tween_property(body, "scale", oldscale * 2, 0.2)
		tween_scale.tween_property(body, "scale", Vector2(0.0,0.0), 0.3)
		tween_scale.tween_callback(func(): final_remove_body(id))
		return true
	return false
		
func final_remove_body(id):
	var idx = body_ids.find(id)
	if idx >= 0:
		nbody_parts -= 1
		body_ids.remove_at(idx)
		var body = bodies[idx]
		for iidx in range(bodies.size()-1, idx, -1):
			bodies[iidx].position = bodies[iidx-1].position
			bodies[iidx].rotation = bodies[iidx-1].rotation
		bodies.remove_at(idx)
		if $Skeleton.get_point_count() > 0:
			$Skeleton.remove_point($Skeleton.get_point_count()-1)
		tail_dist_back = body_dist * nbody_parts + head_dist
		angles.pop_back()
		body.queue_free()		
		set_rots()
		_pending_remove_ids.erase(id)
		return true
	return false

# INTO THE DOCK, NOT FADED IN PLACE (2026-11-12, as in Valet): on arriving -- its head in the cell
# before its dock -- the creature goes on at twice its speed to the center of the cell it is in and then
# straight into the dock and on; every part follows the trail as always, and each fades (and shrinks
# a little) only as it crosses the dock's mouth, the line joining the parts cut off there too. It is
# removed once its last part is in. It used to stop dead and shrink and fade where it stood. An arrived
# creature is never counted in a crash.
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
	_dock_legs.append(dock_px + dirv * (tail_dist_back + tile * 0.5))
	_next_dock_leg()

func _next_dock_leg() -> void:
	var to: Vector2 = _dock_legs.pop_front()
	var tile: float = float(game.tile_size)
	set_target_pos(to)
	# set_target_pos times a leg as one tile; this one is as long as it is, at DOCK_SPEED_K
	time_from_start_to_target_ms = maxi(1, int(float(game.major_tick_time_ms) * position.distance_to(to) / tile / DOCK_SPEED_K))

# A part's share of the way through the dock's mouth (0 outside .. 1 at the dock's center).
func _dock_depth(local_p: Vector2) -> float:
	var gp: Vector2 = position + local_p
	return clampf((gp - (_dock_in["mouth"] as Vector2)).dot(_dock_in["dir"]) / float(_dock_in["depth"]), 0.0, 1.0)

func _dock_parts() -> Array:
	return [$Head] + bodies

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
	# the joining line ends at the dock's center: none runs on past the parts that have gone
	var dirv: Vector2 = _dock_in["dir"]
	for i in $Skeleton.get_point_count():
		var lp: Vector2 = $Skeleton.get_point_position(i)
		var over: float = (position + lp - (_dock_in["mouth"] as Vector2)).dot(dirv) - float(_dock_in["depth"])
		if over > 0.0:
			$Skeleton.set_point_position(i, lp - dirv * over)
	var last: Node2D = parts[-1] as Node2D
	if _dock_legs.is_empty() and (last == null or _dock_depth(last.position) >= 1.0):
		_dock_in = {}
		remove_agent.emit(agent_id, true)

func mark_hit():
	# set_color(Color(0,0,0))
	was_hit = true
	var node_to_shake = $Head
	var tween_color = MainGlobals.make_tween().bind_node(self)
	tween_color.tween_property(self, "modulate", Color(0.7,0.7,0.7,0.2), 0.3)
	tween_color.tween_property(self, "modulate", Color(0.7,0.7,0.7,0.8), 0.3)
	tween_color.tween_property(self, "modulate", Color(0.7,0.7,0.7,0.2), 0.3)
	var tween_scale = MainGlobals.make_tween().bind_node(self)
	var oldscale = node_to_shake.scale
	tween_scale.tween_property(node_to_shake, "scale", oldscale * 3.0, 0.3)
	oldscale = scale
	tween_scale.tween_property(self, "scale", oldscale * 0.1, 0.6)
	tween_scale.tween_callback(func(): remove_agent.emit(agent_id, false))

func mark_timeout():
	var tween_color = MainGlobals.make_tween().bind_node(self)
	tween_color.tween_property(self, "modulate", Color(0.7,0.7,0.7,0.7), 2.0)
	var tween_scale = MainGlobals.make_tween().bind_node(self)
	var oldscale = scale
	tween_scale.tween_property(self, "scale", oldscale * 0.4, 1.5)
	tween_scale.tween_callback(end_agent_timeout)

func end_agent_timeout():
	sig_agent_timeout.emit(self)
	remove_agent.emit(agent_id, false)

func distance_to_point(p):
	var d = (position - p).length()
	for body in bodies:
		d = min(d, (position + body.position).distance_to(p))
	return d

func distance_to(a):
	var d = a.distance_to_point(position)
	for body in bodies:
		d = min(d, a.distance_to_point(position + body.position))
	return d

func set_major_tick_now():
	last_major_tick_ms = MainGlobals.timems()

func need_to_major_tick():
	var t = MainGlobals.timems()
	return t - last_major_tick_ms >= game.major_tick_time_ms * game.time_scale / speed_scale and is_moving

func _on_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if event.is_action_pressed("lclick"):
		agent_pressed.emit(transaction_id, board_pos)

func _on_body_input_event() -> void:
	agent_pressed.emit(transaction_id, board_pos)

# --- Turning ---------------------------------------------------------------------------------
#
# `angles[0]` is the LOGICAL heading, recomputed every frame from the direction of travel — and at
# a corner the direction of travel changes between one frame and the next, so drawing the head
# straight off it made it snap round in a single frame. `_head_angle` is what the head is DRAWN at:
# it chases the logical heading at a constant rate, so a corner reads as a turn. The body segments
# are unaffected; they trail off `angles`, not off this.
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
