extends Area2D

var board_pos: Vector2i
var direction: int
var target_position: Vector2
var starting_position: Vector2
var time_from_start_to_target_ms: float = 0.0
var set_target_once: bool = false
var can_move: bool = true
var time_created: int = MainGlobals.timems()

var nbody_parts = 0
var bodies = []
var time_back_positions = []
var back_total_len = 0
var body_dist = 32
var head_dist = 28
var tail_dist_back = body_dist
var angles = []
var body_ids = [1,2,3]

var color
var isready = false

func _ready() -> void:
	color = DeliveremG.game.next_color()
	$Head.set_modulate(color)
	$Head.rotation = PI/2
	$Tail.modulate = color
	$Tail.play("TailWheels")
	$Head.play("HeadEyes")
	$Skeleton.add_point(Vector2.ZERO)
	angles.append(0)
	angles.append(0)
	nbody_parts = body_ids.size()
	tail_dist_back = body_dist * nbody_parts + head_dist
	$Tail.hide()
	z_index = 10
	$Head.z_index = z_index
	$Skeleton.z_index = -10
	$Tail.z_index = z_index-nbody_parts-1
	var cargo_order: Array = range(CargoTrainArt.CARGO_KINDS)
	for i in nbody_parts:
		# A flatbed cart with its load; the loads are dealt round so neighbors differ.
		if i % cargo_order.size() == 0:
			cargo_order.shuffle()
		var body: CargoTrainArt = CargoTrainArt.new(CargoTrainArt.Kind.WAGON, color,
			cargo_order[i % cargo_order.size()])
		body.z_index = z_index-i-1
		add_child(body)
		bodies.append(body)
		body.hide()
		angles.append(0)
	time_created = MainGlobals.timems()
	_build_art()
	isready = true

# The drawn vehicle (scripts/cargo_train_art.gd): an engine where the head is, a van where the
# tail is, and the drawbar between them in the train's color. The head and tail sprites stay -- they are what
# moves and turns -- but are made invisible by the art that follows them.
var _head_art: CargoTrainArt = null
var _tail_art: CargoTrainArt = null

func _build_art() -> void:
	_head_art = CargoTrainArt.new(CargoTrainArt.Kind.ENGINE, color)
	add_child(_head_art)
	_head_art.set_follow($Head, false)
	_head_art.rotation = $Head.rotation
	_tail_art = CargoTrainArt.new(CargoTrainArt.Kind.VAN, color)
	add_child(_tail_art)
	_tail_art.set_follow($Tail, false)
	$Skeleton.modulate = Color.WHITE
	$Skeleton.default_color = CargoTrainArt.link_color(color)
	$Skeleton.width = 4.0
	$SkeletonBK.width = 6.5
	$SkeletonBK.default_color = Color(0.0, 0.0, 0.0, 0.6)

func set_pos(p, dir):
	direction = dir
	if !isready:
		return
	position = p
			
var time_set_target_pos: int = MainGlobals.timems()

func set_target_pos(p):
	# CHAINED STEPS (2026-12-06, the author: actors "not very responsive" -- Gorilla's and Wolves' fix): a step that
	# follows on from the last one starts at that one's end point and END TIME (the level's clock is chained the same
	# way, level.gd tick); it started when the level got round to it, a frame or more late -- a held frame at every cell.
	var now_ms: int = MainGlobals.timems()
	var prev_end: int = time_set_target_pos + int(time_from_start_to_target_ms * DeliveremG.game.time_scale)
	if set_target_once and now_ms >= prev_end and now_ms - prev_end < 100:
		position = target_position
		time_set_target_pos = prev_end
	else:
		time_set_target_pos = now_ms
	target_position = p
	starting_position = position
	time_from_start_to_target_ms = DeliveremG.game.major_tick_time_ms
	set_target_once = true
	
var _last_process_ms: int = MainGlobals.timems()

func _process(_delta: float) -> void:
	# a delivered cart's gap closes even while the truck stands (_detach_body)
	if _gap_left > 0.0:
		_pose_art()
	if !DeliveremG.game.playing or !can_move:
		return
	# The truck slides between tiles on a hand-rolled interpolation against the WALL clock, not a
	# Tween, so nothing stops it when the game pauses: it would keep gliding through a help screen,
	# a popup or a tutorial caption — straight past the dock the caption is talking about. Pushing
	# the move's start time forward by the paused duration suspends it mid-tile and resumes it
	# without the jump a naive early-return would cause.
	var now_ms: int = MainGlobals.timems()
	if DeliveremG.game.paused():
		time_set_target_pos += now_ms - _last_process_ms
		_last_process_ms = now_ms
		return
	_last_process_ms = now_ms
	if set_target_once:
		var dv = target_position - starting_position
		# if dv.length() < 1e-3:
		# 	return
		var now = MainGlobals.timems()
		var dt = now - time_set_target_pos
		var should_halt = (dt > time_from_start_to_target_ms * DeliveremG.game.time_scale and position == target_position)
		if !should_halt:
			var sf = minf(1.0, dt / float(time_from_start_to_target_ms * DeliveremG.game.time_scale))   # the last frame lands ON the cell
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
			# drop the oldest stretch only while enough trail remains for the whole truck (the long
			# seeded stretch back into the depot must not go in one piece while parts still need it)
			while time_back_positions.size() > 2 and back_total_len \
					- (time_back_positions[1] - time_back_positions[0]).length() > (tail_dist_back + _gap_left) * 1.5:
				back_total_len -= (time_back_positions[1] - time_back_positions[0]).length()
				time_back_positions.pop_front()
			var trail_pos
			#for i in range(nbody_parts-1,-1,-1):
			for i in bodies.size():
				trail_pos = pos_back_along_trail(i * body_dist + head_dist)
				if trail_pos != null:
					last = bodies[i].position
					bodies[i].position = trail_pos - position
					bodies[i].show()
					while $Skeleton.get_point_count() < i+2:
						$Skeleton.add_point(Vector2.ZERO)
					$Skeleton.set_point_position(i+1, bodies[i].position)
					angles[i+1] = $Skeleton.get_point_position(i+1).angle_to_point($Skeleton.get_point_position(i))
			
			if bodies.size() == nbody_parts:
				trail_pos = pos_back_along_trail(tail_dist_back)
				if trail_pos != null:
					while $Skeleton.get_point_count() < bodies.size()+2:
						$Skeleton.add_point(Vector2.ZERO)
					last = $Tail.position
					$Tail.position = trail_pos - position
					while $Skeleton.get_point_count() < nbody_parts+2:
						$Skeleton.add_point(Vector2.ZERO)
					$Skeleton.set_point_position(nbody_parts+1, $Tail.position)
					$Tail.show()

			if $Skeleton.get_point_count() > nbody_parts+1:
				angles[-1] = $Skeleton.get_point_position(nbody_parts+1).angle_to_point($Skeleton.get_point_position(nbody_parts))
				
			set_rots()
		# The leg ended between two frames, so the head is parked a fraction of a tile short
		# until the board hands it the next one. Finish the tile instead of standing still:
		# it can only ever move forward, and by less than one frame of travel.
		else:
			position = target_position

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
			
# --- Smooth turns (drawing only) ---------------------------------------------------------------
#
# The truck's logical path is tile center to tile center, so every turn is a right-angle corner,
# and parts parked ON that path swung round on the spot. The DRAWN parts are posed off the same
# trail, but smoothed: each cart sits at the average of the trail over a short window around its
# place and points along the chord across that window, so it rounds the corner on an arc and turns
# as it goes; the engine keeps its true position and points along the chord to a point behind it.
# Nothing the game reads (position, the Tail node, body_ids) changes.
const POSE_HALF: float = 12.0
const HEAD_CHORD: float = 18.0
# A truck that reverses at a dead end flips its chord by half a turn in one frame; the drawn parts
# swing round at no more than this instead. Fast enough that an ordinary corner never hits it.
const ART_TURN_RATE: float = 12.0     # rad/s
var _posed: bool = false

func _turn_toward(part: Node2D, target: float) -> void:
	# a part's first heading, or the first since it came into view, is not a turn
	if not _posed or not part.visible:
		part.rotation = target
		return
	var step: float = ART_TURN_RATE * get_process_delta_time()
	part.rotation += clampf(wrapf(target - part.rotation, -PI, PI), -step, step)

func _trail_at(d: float) -> Vector2:
	if d <= 0.0:
		return position
	var p = pos_back_along_trail(d)
	if p == null:
		return time_back_positions[0] if not time_back_positions.is_empty() else position
	return p

func _smoothed_at(d: float) -> Vector2:
	var sum: Vector2 = Vector2.ZERO
	for k in 5:
		sum += _trail_at(d + POSE_HALF * (float(k) - 2.0) * 0.5)
	return sum / 5.0

func _chord_angle(d_front: float, d_back: float, fallback: float) -> float:
	var v: Vector2 = _trail_at(d_front) - _trail_at(d_back)
	return v.angle() if v.length() > 1.0 else fallback

func _pose_art() -> void:
	if _head_art == null:
		return
	_turn_toward(_head_art, _chord_angle(0.0, HEAD_CHORD, _head_art.rotation))
	var npts: int = $Skeleton.get_point_count()
	# the gap a delivered cart left closes over GAP_CLOSE_S, not in one frame (_detach_body); by the wall
	# clock, so being posed twice in a frame (moving, and _close_gap) does not close it twice as fast
	var now_g: int = MainGlobals.timems()
	if _gap_left > 0.0:
		_gap_left = maxf(0.0, _gap_left - float(body_dist) / GAP_CLOSE_S * float(now_g - _gap_last_ms) / 1000.0)
	_gap_last_ms = now_g
	var prev_pt: Vector2 = Vector2.ZERO
	for i in bodies.size():
		var d: float = i * body_dist + head_dist + _gap_left
		var on_trail: Vector2 = _smoothed_at(d) - position
		var pt: Vector2 = on_trail
		if _flying.has(bodies[i]):
			# a delivered cart gliding into its dock (remove_body): the drawbar skips it
			pt = prev_pt
		else:
			bodies[i].position = on_trail
			_turn_toward(bodies[i], _chord_angle(d - POSE_HALF, d + POSE_HALF, bodies[i].rotation))
		if i + 1 < npts:
			$Skeleton.set_point_position(i + 1, pt)
		prev_pt = pt
	var td: float = tail_dist_back + _gap_left
	_tail_art.position = _smoothed_at(td) - position
	_turn_toward(_tail_art, _chord_angle(td - POSE_HALF, td + POSE_HALF, _tail_art.rotation))
	if npts > bodies.size() + 1:
		$Skeleton.set_point_position(bodies.size() + 1, _tail_art.position)
	_hide_in_dock()
	_posed = true

# THE WHOLE TRUCK EXISTS FROM THE START, coiled back inside its depot (2026-11-12, after Detour): the
# trail is laid straight back from the engine through the depot at spawn (seed_in_dock), so every cart
# and the van have their places and headings from the first move and slide out of the depot in turn; a
# part still behind the depot's center waits there, hidden. Before, a cart only appeared once the
# engine had driven far enough to lay a trail for it -- a gap, then the cart popping in with its link.
# The waiting stops for good once the whole truck has come out (_out_of_dock), so a truck later passing
# the depot's edge line is never counted as back inside (Detour's bug).
var _dock_center: Vector2 = Vector2.INF
var _out_dir: Vector2 = Vector2.ZERO
var _out_of_dock: bool = false

func seed_in_dock(dock_px: Vector2, out_dir: Vector2) -> void:
	_dock_center = dock_px
	_out_dir = out_dir
	var back: float = float(tail_dist_back) * 1.5 + float(DeliveremG.game.tile_size)
	time_back_positions = [position - out_dir * back, position]
	back_total_len = back
	# posed in there at once: for its first frame the whole train lay in a heap in the dock, facing the wrong way (2026-12-26)
	_posed = false
	_pose_art()
	modulate.a = 0.0                   # and it comes in a moment, not in one frame
	MainGlobals.make_tween().bind_node(self).tween_property(self, "modulate:a", 1.0, 0.18)
	_tail_art.visible = $Tail.visible

func _behind_dock(local_p: Vector2) -> bool:
	return (position + local_p - _dock_center).dot(_out_dir) < 0.0

func _hide_in_dock() -> void:
	if _out_of_dock or _dock_center == Vector2.INF:
		return
	# out for good once the van is a tile clear of the depot's center
	if (position + _tail_art.position - _dock_center).dot(_out_dir) > float(DeliveremG.game.tile_size) * 0.9:
		_out_of_dock = true
		return
	var parked: Vector2 = _dock_center - position
	for i in bodies.size():
		var inside: bool = _behind_dock(bodies[i].position)
		bodies[i].visible = not inside
		if inside:
			bodies[i].position = parked
			if i + 1 < $Skeleton.get_point_count():
				$Skeleton.set_point_position(i + 1, parked)
	var tail_in: bool = _behind_dock(_tail_art.position)
	$Tail.visible = not tail_in        # the van's drawing follows its sprite's visibility
	if tail_in:
		_tail_art.position = parked
		if bodies.size() + 1 < $Skeleton.get_point_count():
			$Skeleton.set_point_position(bodies.size() + 1, parked)

func set_rots():
	$Head.rotation = angles[0]
	$Tail.rotation = angles[-1]
	# (the carts are NOT snapped to their angles here: _pose_art turns them at ART_TURN_RATE, and setting
	# them first left it nothing to turn -- when the train turned back, only the engine and the van turned
	# and every cart between flipped round in one frame; 2026-11-12)
	_pose_art()

func add_body(_id):
	pass
	
func remove_body_if_first(id, dock_px = null, lobby_px = null):
	var idx = body_ids.find(id)
	return remove_body(id, dock_px, lobby_px) if idx == 0 else false
		
var _pending_remove_ids: Dictionary = {}		
# A DELIVERED CART GOES INTO ITS DOCK (2026-11-12). The moment the delivery counts -- the ENGINE alongside
# the dock -- the cart leaves the train and CURVES in: on along the road toward the lobby cell (passing
# under the engine; carts are drawn below it) and round into the dock's center, fading and shrinking as it
# goes in, while the truck drives on or stands (_pose_art leaves a flying cart alone). Two versions before
# it: sent straight at the dock from where it was, it cut diagonally across from a cell short of it; held
# aboard until it was itself level with the dock, it waited for the truck -- one turning back at a dead
# end, or a steered truck that stopped at the receiver -- and then appeared to jump in, long after.
# `dock_px` is the dock's center in the truck's parent's coords; `lobby_px` the cell the engine is in.
const CART_FLY_S: float = 0.70
const CART_LIFT: float = 1.35       # how much bigger it is drawn at the top of its lift
const CART_Z: int = 300             # drawn over everything while it is delivered (the engine, the docks)
const GAP_CLOSE_S: float = 0.35
var _flying: Dictionary = {}     # cart -> true while it glides into a dock
var _gap_left: float = 0.0       # trail distance the carts behind a delivered one still have to close
var _gap_last_ms: int = 0

func remove_body(id, dock_px = null, lobby_px = null):
	if id in _pending_remove_ids:
		return
	_pending_remove_ids[id] = true
	var idx = body_ids.find(id)
	if idx >= 0 and dock_px is Vector2 and lobby_px is Vector2:
		_send_cart_in(bodies[idx], id, dock_px, lobby_px)
		return true
	if idx >= 0:
		if body_ids.size() == 1:
			can_move = false
		var body = bodies[idx]
		var tween_color = MainGlobals.make_tween().bind_node(self)
		tween_color.tween_property(body, "modulate", Color(0.6, 0.6, 0.6), 0.45)
		var tween_scale = MainGlobals.make_tween().bind_node(self)
		var oldscale = body.scale
		tween_scale.tween_property(body, "scale", oldscale * 2, 0.2)
		tween_scale.tween_property(body, "scale", Vector2(0.0,0.0), 0.3)
		tween_scale.tween_callback(func(): final_remove_body(id))
		return true
	return false

func _send_cart_in(cart: Node2D, id, dock_px: Vector2, lobby_px: Vector2) -> void:
	# the last packet: the truck has done its round and stops now, its van behind it
	if body_ids.size() == 1:
		can_move = false
	_flying[cart] = true
	var from_p: Vector2 = position + cart.position
	var base: Vector2 = cart.scale
	var rot0: float = cart.rotation
	# A DELIVERY IS AN EVENT (2026-11-12, "as if the package is delivered below everything else"): the
	# cart is lifted OFF the train -- over everything, growing as it rises -- carried along the road and
	# round into the dock, and set down in it, shrinking and fading, while a ring in the truck's color
	# pulses out from the dock (_DeliveryRing). It was drawn under the engine and the docks.
	cart.z_as_relative = false
	cart.z_index = CART_Z
	var ring_sent: Array = [false]
	var fly: Tween = MainGlobals.make_tween().bind_node(self)
	fly.tween_method(func(t: float) -> void:
		var e: float = t * t * (3.0 - 2.0 * t)
		# a curve through the lobby: along the road first, then round into the dock
		var a1: Vector2 = from_p.lerp(lobby_px, e)
		var a2: Vector2 = lobby_px.lerp(dock_px, e)
		var at: Vector2 = a1.lerp(a2, e)
		var tangent: Vector2 = a2 - a1
		cart.position = at - position
		if tangent.length() > 0.5:
			cart.rotation = lerp_angle(rot0, tangent.angle(), clampf(e * 1.5, 0.0, 1.0))
		# up in the first fifth, held, set down over the last third, fading as it goes in
		var up: float = clampf(t / 0.2, 0.0, 1.0)
		var down: float = clampf((t - 0.67) / 0.33, 0.0, 1.0)
		var lift: float = sin(up * PI * 0.5) * (1.0 - down)
		cart.scale = base * (1.0 + (CART_LIFT - 1.0) * lift) * (1.0 - 0.45 * down)
		cart.modulate.a = 1.0 - down * down
		if down > 0.0 and not ring_sent[0]:
			ring_sent[0] = true
			_DeliveryRing.burst(get_parent(), dock_px, color), 0.0, 1.0, CART_FLY_S)
	fly.tween_callback(func() -> void:
		_flying.erase(cart)
		cart.queue_free())
	# THE CART LEAVES THE TRAIN AT ONCE (2026-11-12): it is out of `bodies` from the moment it is lifted,
	# so the links join up straight away and the carts behind close up into its place along the track
	# (_gap_left) -- whether the truck drives on or stands. It used to leave an empty place with the link
	# drawn across it until it landed, and the gap closed only while the truck moved.
	_detach_body(id, false)

# The ring a delivery sends out from its dock as the cart is set down: two rings in the truck's color,
# one after the other, growing and fading.
class _DeliveryRing extends Node2D:
	var col: Color = Color.WHITE
	var t: float = 0.0
	const DUR: float = 0.55
	static func burst(host: Node, at: Vector2, c: Color) -> void:
		if host == null:
			return
		var r: _DeliveryRing = _DeliveryRing.new()
		r.col = c if c is Color else Color.WHITE
		r.position = at
		r.z_as_relative = false
		r.z_index = 299
		host.add_child(r)
	func _process(delta: float) -> void:
		t += delta
		if t >= DUR:
			queue_free()
			return
		queue_redraw()
	func _draw() -> void:
		for k in 2:
			var u: float = clampf((t - 0.12 * float(k)) / (DUR - 0.12), 0.0, 1.0)
			if u <= 0.0:
				continue
			var e: float = 1.0 - pow(1.0 - u, 3.0)
			draw_arc(Vector2.ZERO, 6.0 + 26.0 * e, 0.0, TAU, 32, Color(col.lerp(Color.WHITE, 0.5), (1.0 - u) * 0.95), 4.0 * (1.0 - u) + 1.0, true)

# A truck with nothing left to bring fades off the road once its last cart is in its dock: the others drive through that cell.
var _leaving: bool = false

func leave() -> void:
	if _leaving:
		return
	_leaving = true
	var off: Tween = MainGlobals.make_tween().bind_node(self)
	off.tween_interval(CART_FLY_S + 0.25)
	off.tween_property(self, "modulate:a", 0.0, 0.6)
	off.tween_callback(hide)

func final_remove_body(id):
	return _detach_body(id, true)

# Takes cart `id` out of the train: the carts behind (and the van) stay where they are and close up over
# GAP_CLOSE_S (_close_gap, _pose_art) -- they used to be moved up a whole place in one frame. `free_it`:
# the cart is gone at once (false: it is still flying into its dock and frees itself there).
func _detach_body(id, free_it: bool) -> bool:
	var idx = body_ids.find(id)
	if idx < 0:
		return false
	nbody_parts -= 1
	body_ids.remove_at(idx)
	var body = bodies[idx]
	bodies.remove_at(idx)
	if $Skeleton.get_point_count() > 0:
		$Skeleton.remove_point($Skeleton.get_point_count()-1)
	tail_dist_back = body_dist * nbody_parts + head_dist
	_gap_left += float(body_dist)
	angles.pop_back()
	if free_it:
		body.queue_free()
	_gap_last_ms = MainGlobals.timems()
	set_rots()
	_pending_remove_ids.erase(id)
	return true
