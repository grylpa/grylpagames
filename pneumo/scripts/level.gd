extends CanvasLayer

enum Dirs {right=0,down=1,left=2,up=3}
enum DoorTypes {open=0, backslash=1, slash=2}

var rng = RandomNumberGenerator.new()		

var game: GenericGameUtil

class OneCell:
	var ispipe: bool = false
	var door_type: int = -1
	var has_agent: bool = false
	var istarget: bool = false
	
var start_dispatch: bool = false

# --- tutorial staging (all inert outside tutorial_mode) ---------------------
# Whether the board on screen was built FOR a tutorial. Captured at board-creation time: a win can
# be reported after the coach has finished, when tutorial_mode has already gone false.
var _tutorial_board: bool = false
# Holds the dispatcher, so a second capsule does not arrive behind a caption about the first — and
# cannot collide with it while the player is still being told what a collision costs.
var tutorial_hold_dispatch: bool = false
# Stops the capsules dead. The door steps are ACTION steps, so the game is unpaused and a capsule
# would glide on — off the very door the coach is pointing at — while the player looks for it.
var tutorial_hold_capsules: bool = false
var time_between_dispatches_ms = 5000
var board: Array
var agents = []
var targets = []
var target_positions = []
var target_lobbies = []
var pipes = []
var empties = []
var doors = []
# Transaction ids are handed out from a counter that only ever goes up, and is deliberately NOT
# reset between levels. They used to come from a shuffled pool of `ntargets` ids cycled by index,
# which meant an id could be live twice at once -- and `reset_sender_receiver(id)` clears EVERY
# target holding that id, two seconds after a delivery. A capsule still in flight could therefore
# have its receiver wiped by someone else's delivery, after which the freed target was picked up by
# the next transaction and changed color while the original capsule was still on the board.
var next_transaction_id: int = 1
var agent_start_positions = []
var agent_start_directions = []
var time_started_level_ms = 0
var time_increased_difficulty_ms = 0
var level: int = 0
var num_more_packets = 0
var max_speed_scale = 1.0
@export var pipe_scene: PackedScene = load("res://pneumo/scenes/pipe.tscn")
@export var empty_scene: PackedScene = load("res://pneumo/scenes/empty_space.tscn")
@export var agent_scene: PackedScene = load("res://pneumo/scenes/agent.tscn")
@export var door_scene: PackedScene = load("res://pneumo/scenes/door.tscn")
@export var target_scene: PackedScene = load("res://pneumo/scenes/target.tscn")

# SOUNDS made for this game (devtools/make_pneumo_sounds.py), for a PNEUMATIC TUBE system -- the old
# set was a car engine, a car crash, a door creak, a bell and an arcade coin. Names in code are the
# old ones: `motor` the system running (a compressor hum, air in the pipes), `dispatch` a capsule
# loaded, `swoosh` a capsule setting off, `door` a junction valve turned (a short clack -- it is the
# player's every move), `delivery` a capsule arriving (whoosh, thud, ding), `explosion` two capsules
# colliding (a hollow metal clang).
var dispatch_audio = preload("res://art/sounds/pneumo_load.ogg")
var delivery_audio = preload("res://art/sounds/pneumo_arrive.ogg")
var door_audio = preload("res://art/sounds/pneumo_valve.ogg")
var motor_audio = preload("res://art/sounds/pneumo_ambient.ogg")
var explosion_audio = preload("res://art/sounds/pneumo_clang.ogg")
var swoosh_audio = preload("res://art/sounds/pneumo_launch.ogg")

signal started_playing
signal sig_level_is_done(didwin:bool)
signal delivered_one
signal collision
# Counted for the session record as well as for the pass test: deliveries per door-turn is the
# efficiency figure, and collisions are the cost of routing two capsules into each other.

func _ready() -> void:
	game = PneumoG.game
	game.sig_time_over.connect(on_time_over)
	level = PneumoG.starting_level
	increase_difficulty(false)

	game.add_sound(self, "door", door_audio, false)
	game.add_sound(self, "motor", motor_audio, true)

	game.add_sound(self, "dispatch", dispatch_audio, false)
	game.add_sound(self, "delivery", delivery_audio, false)
	game.add_sound(self, "explosion", explosion_audio, false)
	game.add_sound(self, "swoosh", swoosh_audio, false)
	for vol: Array in [["motor", -6.0], ["dispatch", -5.0], ["swoosh", -6.0], ["door", -4.0], ["delivery", -3.0]]:
		game.set_sound_volume(vol[0], vol[1])
	_fit_ground_to_board()

func new_game(from_scratch=true):
	_tutorial_board = game.tutorial_mode
	game.level_is_ready = false
	if from_scratch:
		level = PneumoG.starting_level
	increase_difficulty(game.need_to_increase_level)
	game.need_to_increase_level = false
	# The failed level's points go back HERE, on Continue, so the summary card was still read
	# against the score the player had while playing it.
	if _rollback_score_on_next_level:
		_rollback_score_on_next_level = false
		game.score = _score_at_level_start
	_score_at_level_start = game.score
	time_last_dispatch = -10000
	pos_last_dispatch = Vector2i(-1,-1)
	_deliveries = 0
	create_board()
	time_started_level_ms = MainGlobals.timems()
	time_increased_difficulty_ms = time_started_level_ms
	# $HUD.new_game()
	started_playing.emit()
	if not game.tutorial_mode:
		BE.upsert_game_state("Pneumo", 
			{"state":"new","starting_level": level, "num_packets": PneumoG.num_packets})
	if !game.is_sound_playing("motor"):
		game.play_sound("motor")

func _input(event) -> void:
	if MainGlobals.ignore_keyboard_actions:
		return
	if event.is_action_pressed("mainmenu") and not MainGlobals.is_screen_visible("main_menu"):
		game.stop_sound("motor")

func _process(_delta: float) -> void:
	check_agent_collisions()
	
func add_pipe(p):
	# A dock's lobby cell is added by add_target() AND again by the grid loop when it lies on a
	# grid line; a second tube there drew its glass twice, so the lobbies came out lighter.
	if board[p.y][p.x].ispipe:
		return
	board[p.y][p.x].ispipe = true
	var pipe = pipe_scene.instantiate()
	pipe.board_pos = p
	pipe.position = game.board_to_px(p)
	add_child(pipe)
	pipes.append(pipe)

func add_empty(p):
	var e = empty_scene.instantiate()
	e.board_pos = p
	e.position = game.board_to_px(p)
	add_child(e)
	empties.append(e)
	
func add_target(p, id, show_id=false):
	board[p.y][p.x].istarget = true
	var target = target_scene.instantiate()
	target.position = game.board_to_px(p)
	target.board_pos = p
	target.set_id(id, show_id)
	target.z_index = 100
	add_child(target)
	target.target_pressed.connect(on_clicked_target)
	targets.append(target)
	target_positions.append(p)
	var q = p
	var dir: int = 0
	if p.x == 0: q.x += 1
	if p.x == game.board_size.x - 1: 
		q.x -= 1
		dir = 2
	if p.y == 0: 
		q.y += 1
		dir = 1
	if p.y == game.board_size.y - 1: 
		q.y -= 1
		dir = 3
	target_lobbies.append(q)
	# agent_start_positions.append(p)
	agent_start_positions.append(q)
	target.set_img_rot(dir * PI/2.0)
	agent_start_directions.append(dir)
	add_pipe(q)
	return q

func dist_from_array(p, arr):
	var mind = 1e6
	for a in arr:
		var d = (p - a).length()
		if d < mind:
			mind = d
	return mind
	
func show_hide_walls():
	for e in empties:
		e.show_hide_walls(board)
			
func create_board() -> void:
	_fit_ground_to_board()
	start_dispatch = false
	board.clear()
	for row_index in game.board_size.y:
		var row: Array[OneCell]
		row.resize(game.board_size.x)
		for col_index in game.board_size.x:
			row[col_index] = OneCell.new()
		board.append(row)
	for c in pipes:
		c.queue_free()
	for c in agents:
		c.queue_free()
	for c in doors:
		c.queue_free()
	for c in targets:
		c.queue_free()
	for c in empties:
		c.queue_free()
	pipes.clear()
	empties.clear()
	agents.clear()
	doors.clear()
	targets.clear()
	target_positions.clear()
	target_lobbies.clear()

	agent_start_positions = []
	agent_start_directions = []

	var target_rows = range(2,game.board_size.y-1,2)
	var target_cols = range(2,game.board_size.x-1,2)
	var ntargets = target_rows.size() * 2 + target_cols.size() * 2
	var targetids = range(1, ntargets+1)
	targetids.shuffle()
	var targetidx = 0
	var show_ids = false
	for row in target_rows:
		add_target(Vector2i(0,row), targetids[targetidx], show_ids)
		targetidx += 1
		add_target(Vector2i(game.board_size.x-1,row), targetids[targetidx], show_ids)
		targetidx += 1
	for col in target_cols:
		add_target(Vector2i(col,0), targetids[targetidx], show_ids)
		targetidx += 1
		add_target(Vector2i(col,game.board_size.y-1), targetids[targetidx], show_ids)
		targetidx += 1


	for row in range(1,game.board_size.y-1):
		for col in range(1,game.board_size.x-1):
			if row % 2 == 0 or col % 2 == 0:
				add_pipe(Vector2i(col,row))
	
	for row in game.board_size.y:
		for col in game.board_size.x:
			if !board[row][col].ispipe:
				add_empty(Vector2i(col,row))
	show_hide_walls()
	var floor_node: CanvasItem = get_node_or_null("GrassField") as CanvasItem
	if floor_node != null:
		floor_node.queue_redraw()        # the plain plates under the tubes follow the new board
				
	for pipe in pipes:
		pipe.set_rot(board)

	# add doors			
	var door
	for row in game.board_size.y:
		for col in game.board_size.x:
			var p = Vector2i(col,row)
			if board[p.y][p.x].ispipe:
				var nbranches = 0
				for d in game.DirArray:
					var q = p+d
					if game.in_board(q) and board[q.y][q.x].ispipe:
						nbranches += 1
				if nbranches > 2:
					var door_type
					if !game.in_board(p,2) or game.is_corner(p,3):
						door_type = 0
					else:
						door_type = 0#rng.randi_range(0,2)
						
					board[p.y][p.x].door_type = door_type
					door = door_scene.instantiate()
					door.position = game.board_to_px(p)
					door.set_board_pos(p)
					#door.rotate(door_type * PI/4.0)
					add_child(door)
					door.set_rot(door_type)
					door.door_pressed.connect(on_clicked_door)
					doors.append(door)					
					
	if game.tutorial_mode:
		_tutorial_setup()
	start_dispatch = true
	game.create_fill_screen_camera(self)
	_bake_ground.call_deferred()
	game.level_is_ready = true

# THE BOARD IS ONE PICTURE (2026-12-06; the user: "all games need to be fast on phones, too, and certainly on intels").
# The lawn, the glass tubes and the empty cells never change while a board is played, but were drawn again every frame:
# with the doors, ~14,000 draws a frame at level 6, the game at ~32 fps on a laptop's Intel graphics, and a capsule's
# bounce (a few frames of squash) fell between frames. scripts/still_ground.gd draws them once per board and shows the
# picture; the doors (each a single quad now, scripts/door_art.gd), gates and capsules stay live above. Baked with the
# board, every door tap rebuilt the picture: two slow frames a tap.
var _still: StillGround = null

func _bake_ground() -> void:
	if not is_inside_tree():
		return
	if _still == null or not is_instance_valid(_still):
		_still = StillGround.attach(self)
	var nodes: Array = []
	for n in [get_node_or_null("GrassField")] + pipes + empties:
		if n != null and is_instance_valid(n):
			nodes.append(n)
	_still.bake(nodes)
		
# The closest target to `p`. With only_free the search skips targets that are already the sender
# or receiver of a live transaction.
#
# Dispatch MUST use only_free. It used to take simply the closest target as the new sender, which
# could be the live RECEIVER of a capsule still in flight: set_sender() then overwrote that
# target's transaction id and marking, so the capsule's id matched no receiver any more and it
# could never be delivered, and the gate fell back to plain unassigned once the new transaction
# ended. That is a blue capsule watching its receiver go orange while it is still on the board.
func find_closest_target(p, only_free: bool = false):
	var d = 100
	var target
	for t in targets:
		if only_free and (t.is_sender or t.is_receiver):
			continue
		var this_d = t.board_pos.distance_to(p)
		if this_d < d:
			d = this_d
			target = t
	return target

var next_agent_id: int = 1
func add_agent_at(p: Vector2i, direction: int, agent_type: int = 1):
	var agent = agent_scene.instantiate()
	agent.body_ids = range(1, PneumoG.num_packets+1+num_more_packets)
	agent.direction = direction
	agent.board_pos = p
	# var rng = RandomNumberGenerator.new()
	agent.speed_scale = rng.randf_range(0.8, max_speed_scale)
	add_child(agent)
	agent.set_type(agent_type)
	agent.set_id(next_agent_id)
	next_agent_id += 1
	agent.agent_pressed.connect(on_agent_pressed)
	agent.sig_agent_started_moving.connect(on_agent_started_moving)
	agent.sig_leg_done.connect(_on_agent_leg_done)
	board[p.y][p.x].has_agent = true
	# agent.hit.connect(on_agent_hit)
	agent.remove_agent.connect(on_agent_remove_agent)
	agents.append(agent)
	# At the cell's center, on the board — where the capsule is mostly OUT of the gate with just
	# its tail overlapping. The agent draws itself behind the gates until it is clear (see
	# Z_IN_GATE), so that tail is hidden by the gate rather than drawn on top of it. Dispatching it
	# half a tile further back was tried, to buy the first turn more run-up: it put most of the
	# capsule inside the gate, which is not what a capsule about to be thrown should look like.
	agent.set_pos(game.board_to_px(p), direction)
	agent.cells.clear()
	agent.cells.append(p)
	# the capsule starts coiled inside the dispatcher behind it and comes out tube by tube
	var out_v: Vector2 = Vector2(game.DirArray[direction])
	agent.seed_in_dock(game.board_to_px(p) - out_v * float(game.tile_size), out_v)
	var sender = find_closest_target(p, true)
	var receiver = null
	var taridxs = range(0, targets.size())
	taridxs.shuffle()
	for i in taridxs:
		var t = targets[i]
		if t.board_pos != sender.board_pos and !t.is_receiver and !t.is_sender:
			receiver = t
	if receiver != null and sender != null:
		var color = game.next_color()
		var transaction_id = next_transaction_id
		next_transaction_id += 1
		receiver.set_receiver(true, color, transaction_id)
		sender.set_sender(true, color, transaction_id)
		sender.modulate = Color(1,1,1,1)
		receiver.modulate = Color(1,1,1,1)
		agent.transaction_id = transaction_id
		agent.set_color(color)
	if !game.is_sound_playing("dispatch"):
		game.play_sound("dispatch")
			
	game.tutorial_notify("capsule_sent")   # no-op outside tutorial mode

func reset_sender_receiver(transaction_id):
	for t in targets:
		if t.transaction_id == transaction_id:
			t.reset_sender_receiver()

func on_clicked_door(pos: Vector2i):
	# A DOOR TURNS WHENEVER IT IS TAPPED (2026-11-12, as in Valet). It used to refuse while anything
	# was in or entering its cell (scripts/door_guard.gd), and a steady stream could keep the one door
	# that mattered locked, leaving a round unsolvable. Now an actor COMMITS to the door's setting as it
	# enters the cell (the "door_at" / "door_type" metas, set in tick()) and leaves by it, so turning
	# the door under it no longer re-routes it mid-cell: only those that enter afterwards take the new way.
	# Door turns per capsule is the look-ahead measure: it climbs when planning turns into
	# firefighting, well before the delivery count itself suffers.
	game.record_count("door_actions")
	for i in doors.size():
		var door = doors[i]
		if door.board_pos == pos:
			var current = door.rot_idx
			var newdir = (current + 1) % 3
			door.set_rot(newdir)
			board[pos.y][pos.x].door_type = newdir
			game.stop_sound("door")
			game.play_sound("door")
			game.tutorial_notify("door_turned")   # no-op outside tutorial mode
			break

func can_go_to(p):
	if !game.in_board(p):
		return false
	var cond = board[p.y][p.x].ispipe
	cond = cond and !board[p.y][p.x].istarget
	return cond
	
func all_agents_done():
	if agents.size() == 0:
		return false
	for agent in agents:
		if !agent.arrived:
			return false
	return true
	
var last_major_tick_ms = -10000.0
func tick():
	if game.level_is_done:
		return
	if tutorial_hold_capsules:
		return
	var now = MainGlobals.timems()
	# if now - last_major_tick_ms < game.major_tick_time_ms * game.time_scale:
	# 	return
	last_major_tick_ms = now
	# if now - time_increased_difficulty_ms > PneumoG.time_to_increase_difficulty_s * 1000:
	# 	increase_difficulty()
	# 	time_increased_difficulty_ms = now

	# if all_agents_done():
	# 	level_is_done(true)
	# 	return

	if !game.level_is_ready:
		return

	var removed_agents = []
	for agent in agents:
		if agent.need_to_major_tick():
			agent.set_major_tick_now()
			var p = agent.board_pos
			if agent.arrived or agent.was_hit:
				continue
			var adj_tar_id = get_adjacent_target_id(p, agent)
			if adj_tar_id >= 0:
				# A delivery is what the player is HERE for, and it pays (delivered_one), but it does
				# not touch the crash allowance and does not end the level — the clock does that.
				_deliveries += 1
				game.record_count("deliveries")
				delivered_transaction(agent.transaction_id)
				var aid = agent.transaction_id
				MainGlobals.do_after(2, func(): reset_sender_receiver(aid))
				agent.drive_into_dock(game.board_to_px(p), game.board_to_px(_target_pos_of(adj_tar_id)))
				if !game.is_sound_playing("delivery"):
					game.play_sound("delivery")
				game.tutorial_notify("delivered")
				delivered_one.emit()
				continue
			# var _removed_body_part = false
			# if adj_tar_id >= 0:
			# 	_removed_body_part = agent.remove_body_if_first(adj_tar_id)
			# backing up, its last tube about to meet its own dispatcher's face within this leg: it bounces
			# off it (agent.start_tail_bounce, the wave running tail to head) and goes forward again, by the
			# ordinary rules below (it used to slide into the dispatcher)
			# (or whose next cell back IS the dispatcher: one that came out at an angle is off its line until then)
			# Within half a cell of the face (a leg backing up stops AT the face, agent._rev_leg_len): within a whole cell it
			# could still be on a door's curve, and the bounce slid it straight off the curve
			if game.in_board(p) and agent.reversed and (agent.room_to_sender() < float(game.tile_size) * 0.5 \
					or (agent.cells.size() >= 2 and not can_go_to(agent.cells[-2]))):
				agent.start_tail_bounce()
				agent.reversed = false
				agent.direction = (agent.direction + 2) % 4
			if game.in_board(p) and agent.reversed and agent.cells.size() >= 2:
				# BACKING UP after a bounce (2026-11-12): the capsule goes back through the cells it
				# came by, its last tube leading and its nose still to the wall -- no door is read, the
				# train follows its own track (agent.gd, "NO TURN AT A BOUNCE").
				var back_q: Vector2i = agent.cells[-2]
				agent.cells.pop_back()
				agent.direction = game.dt_to_dir(back_q - p)
				agent.set_target_pos(game.board_to_px(back_q))
				agent.board_pos = back_q
				board[back_q.y][back_q.x].has_agent = true
				board[p.y][p.x].has_agent = false
				if agent.cells.size() == 1:
					agent.back_at_dispatcher()
				continue
			if game.in_board(p):
				var dir = agent.direction
				var origdir = dir
				var vdir = game.DirArray[dir]
				var door_type = board[p.y][p.x].door_type
				# the setting this capsule entered the cell by, not the door's setting now
				if door_type >= 0 and agent.has_meta("door_at") and agent.get_meta("door_at") == p:
					door_type = int(agent.get_meta("door_type"))
				var q = p + vdir
				if door_type >= 0:
					if door_type == 1:
						if dir == 0 or dir == 2:
							dir += 1
						elif dir == 1 or dir == 3:
							dir = (dir + 3) % 4
					elif door_type == 2:
						if dir == 0 or dir == 2:
							dir = (dir + 3) % 4						
						elif dir == 1 or dir == 3:
							dir = (dir + 1) % 4
				else:		# if not a door
					if !can_go_to(q):
						for diradd in [1,3]:
							var nextdir = (dir + diradd) % 4
							var nextvdir = game.DirArray[nextdir]
							q = p + nextvdir
							if can_go_to(q):
								dir = nextdir
								break
				vdir = game.DirArray[dir]
				q = p + vdir
				if !can_go_to(q):
					# Nowhere to go — a wrong receiver, or a wall. It comes back the way it came,
					# and takes the impact: the agent compresses along the axis it was traveling
					# and springs out again rather than simply turning round on the spot.
					var hit_axis: Vector2 = Vector2(game.DirArray[dir])    # the way it was going: a door's cell, the way it turned it
					dir = (origdir + 2) % 4
					vdir = game.DirArray[dir]
					q = p + vdir
					# it does not turn round: it bounces off the face elastically and backs up the way it
					# came (see the branch above); one backing up into its own dispatcher simply comes
					# out forward again, no bounce
					if agent.reversed:
						agent.reversed = false
					elif agent.cells.size() >= 2:
						agent.start_bounce(hit_axis)
						agent.reversed = true
						if can_go_to(q):
							agent.cells.pop_back()      # q is the cell before this one
						else:
							# the cell behind it is its own dispatcher (it bounced right outside it): it backs up no
							# further than here, and next tick its last tube bounces off the dispatcher (above). It used
							# to back into the dispatcher, to its center (the user, 2026-12-06)
							q = p
				agent.direction = dir
				# Tile CENTERS, with no diagonal offset. The old ±tile/4 nudge at a door put the
				# capsule off the row it was traveling along, so it ran at odd angles between
				# doors and every corner became three joints instead of one.
				var new_agent_pos = game.board_to_px(q)
				var cell = board[q.y][q.x]
				# What the door in q will do to this capsule when it arrives, worked out HERE so
				# the agent can take the whole corner as one arc through the door tile instead of
				# turning on the spot. Same rules as the deflection above, applied to `dir` — the
				# direction it will be traveling in when it gets there.
				var turn_dir: int = -1
				if cell.door_type == 1:
					turn_dir = (dir + 1) % 4 if (dir == 0 or dir == 2) else (dir + 3) % 4
				elif cell.door_type == 2:
					turn_dir = (dir + 3) % 4 if (dir == 0 or dir == 2) else (dir + 1) % 4
				# Only if it can actually leave that way; otherwise it will bounce, and a rounded
				# corner into a wall would just be a wrong prediction drawn on screen.
				# The door turns it toward a DEAD END -- a shut side, or one cell before a wall or a gate that is not
				# its receiver: its flap knocks the capsule round TIGHT, in the door's own cell (agent.set_target_pos,
				# `knock`), so it runs level into what it bounces off. The wide turn became level only at the next
				# cell's center, just as it bounced there, and it bounced back still tilted (the user, 2026-12-06).
				var knock: bool = false
				if turn_dir >= 0:
					var t_v: Vector2i = Vector2i(game.DirArray[turn_dir])
					if not can_go_to(q + t_v):
						knock = true
				agent.set_target_pos(new_agent_pos, turn_dir, knock)
				# entering a door's cell, the capsule is held to the setting it sees now -- the corner
				# it plans just above (turn_dir) is then always the one it takes (on_clicked_door)
				agent.set_meta("door_at", q)
				agent.set_meta("door_type", cell.door_type)
				if not agent.reversed:
					agent.cells.append(q)
				agent.board_pos = q
				if q != p:
					board[q.y][q.x].has_agent = true
					board[p.y][p.x].has_agent = false

	for iremove in removed_agents.size():
		agents[iremove].queue_free()
		agents.remove_at(iremove)
		delivered_one.emit()

func delivered_transaction(transaction_id):
	for t in targets:
		if t.transaction_id == transaction_id:
			if t.is_receiver:
				t.set_receiver(false, Color.WHITE, transaction_id)
			elif t.is_sender:
				t.set_sender(false, Color.WHITE, transaction_id)
				
# The board cell of the target with this id (the receiver an arriving capsule goes into).
func _target_pos_of(target_id: int) -> Vector2i:
	for i in targets.size():
		if targets[i].id == target_id:
			return target_positions[i]
	return Vector2i.ZERO

func get_adjacent_target_id(q, agent):
	for i in target_positions.size():
		var target = targets[i]
		if target.transaction_id >= 0 and target.is_receiver:
			var p = target_positions[i]
			var d = (p-q).length()
			if abs(d-1) < 1e-3:
				if agent.transaction_id == target.transaction_id:
					var target_id = target.id
					return target_id
				else:
					break
	return -1
			
func _on_level_done_popup_closed():
	sig_level_is_done.emit(true)

func level_is_done(didwin: bool):
	game.level_is_done = true
	game.stop_sound("motor")	
	if game.tutorial_mode or _tutorial_board:
		# A level-done popup landing on (or just after) the coach's closing caption is the failure
		# mmm taught us to guard against; _tutorial_board is what makes it hold once the coach has
		# finished and tutorial_mode has gone false.
		return
	BE.send_event("level_done", "Pneumo", {
		"level": level,
		"didwin": int(didwin),
	})
	start_dispatch = false
	if didwin:
		var cfg: Dictionary = game.endless_cfg(PneumoLevelConfig.get_level(level), PneumoLevelConfig.LEVELS, PneumoLevelConfig.ENDLESS)
		var allowed: int = int(cfg["allowed_collisions"])
		var need: int = int(cfg["min_deliveries"])
		# Lasting the level is not the same as PASSING it. Reaching the end of the clock is what ends
		# the level; landing `min_deliveries` capsules is what earns the next one. Without the second
		# half, standing back and touching nothing crashed nothing and promoted the player — the
		# level advanced without a single capsule delivered.
		var passed: bool = _deliveries >= need
		game.need_to_increase_level = passed
		_rollback_score_on_next_level = not passed
		# No fanfare over a level that was not passed.
		MainGlobals.global_level_is_done(passed)
		if not MainGlobals.sig_level_done_popup_closed.is_connected(_on_level_done_popup_closed):
			MainGlobals.sig_level_done_popup_closed.connect(_on_level_done_popup_closed)
		# The two numbers the level was played against. The crash row is the count ALONE — the
		# allowance is not a bar the player has to reach, it is one they have to stay under, and it
		# is already on screen the whole level.
		var textadd: String = "\n\nDelivered: %d of %d\nCrashes: %d of %d\n\n%s" % [
			_deliveries, need, allowed - game.packets_left, allowed, _progress_line(passed, need)]
		game.show_level_done_popup(self, "", "", level, textadd, passed)
	else:
		# MainGlobals.sleep(1.0)
		sig_level_is_done.emit(didwin)

# What the player gets next, in words. A count of deliveries alone does not say whether they are
# moving on, which is the only thing they want to know at that moment.
func _progress_line(passed: bool, need: int) -> String:
	if not passed:
		return "You need to deliver at least %d capsules to pass to the next level." % need
	return "Level passed. On to level %d." % (level + 1)

func increase_difficulty(increase=true):
	if game == null:
		return
	if increase:
		level += 1
		# MainGlobals.global_level_is_done(true)
		game.add_life()
	var s = 9 + level * 2
	game.max_board_size = Vector2i(s,s)
	var cfg: Dictionary = game.endless_cfg(PneumoLevelConfig.get_level(level), PneumoLevelConfig.LEVELS, PneumoLevelConfig.ENDLESS)
	time_between_dispatches_ms = int(cfg["time_between_dispatches_ms"])
	num_more_packets = int(cfg["num_more_packets"])
	max_speed_scale = float(cfg["max_speed_scale"])
	# The counter at the top of the screen is an ALLOWANCE of crashes, not a delivery quota. It
	# ticks DOWN with every collision, and the session is over when it runs out.
	game.set_num_packets(int(cfg["allowed_collisions"]))
	# The clock is per LEVEL, not per session: surviving it is what passing this level means.
	game.set_reset_time_left(int(cfg["level_time"]))
	game.reset_time_left()
	if MainGlobals.is_mobile():
		var bsh = 2
		var bsv = 2
		game.max_board_size -= Vector2i(bsh,bsv)
	# MainGlobals.screen_size already stops above the app's button bar; GenericGameUtil's own
	# buttons_height (40) took it off a second time, costing the board rows it had room for
	game.buttons_height = 0
	game.init_sizes_odd()     # odd sides: every edge ends in dock bays

# How many capsules the player has landed in this level. It does not END the level — the clock does
# that — but it is what PASSES it: see level_is_done().
var _deliveries: int = 0
# What the score was when this level began; a level that misses min_deliveries goes back to it.
var _score_at_level_start: int = 0
var _rollback_score_on_next_level: bool = false

var time_last_dispatch = -10000
var pos_last_dispatch = Vector2i(-1,-1)
func _on_agent_dispatch_timer_timeout() -> void:
	if tutorial_hold_dispatch:
		return
	if PneumoLevelConfig.ONE_CAPSULE_AT_A_TIME and not agents.is_empty():
		return
	if start_dispatch and !game.paused():
		var tm = MainGlobals.timems()
		if tm - time_last_dispatch >= time_between_dispatches_ms:
			time_last_dispatch = tm
			var p
			var dir
			var got_p = false
			var shuffled_idx = range(0, agent_start_positions.size())
			shuffled_idx.shuffle()
			for idx in shuffled_idx:
				# var idx = rng.randi_range(0,agent_start_positions.size()-1)
				p = agent_start_positions[idx]
				dir = agent_start_directions[idx]
				if board[p.y][p.x].has_agent:
					continue
				if (pos_last_dispatch - p).length() > 4:
					var t = find_closest_target(p)
					if t.is_receiver or t.is_sender:
						continue
					got_p = true
					break
			if got_p:
				pos_last_dispatch = p
				add_agent_at(p, dir, 1)
		
func on_agent_remove_agent(agent_id):
	for i in agents.size():
		if agents[i].agent_id == agent_id:
			board[agents[i].board_pos.y][agents[i].board_pos.x].has_agent = false
			agents[i].queue_free()
			agents.remove_at(i)
			break

# func on_agent_hit(agent_id):
# 	var ref_agent
# 	var ref_pos
# 	for agent in agents:
# 		if agent.agent_id == agent_id:
# 			ref_agent = agent
# 			ref_pos = ref_agent.board_pos
# 			break	
# 	for agent in agents:
# 		if agent.agent_id != agent_id:
# 			var d = (ref_pos - agent.board_pos).length()
# 			if d < 1e-3:
# 				print("agent %d hit %d" % [agent_id, agent.agent_id])
# 				agent.mark_hit()
# 				ref_agent.mark_hit()
# 				break
	
func check_agent_collisions():
	for i in agents.size():
		var a1 = agents[i]
		if !a1.was_hit and !a1.arrived:
			for j in agents.size():
				if i != j:
					var a2 = agents[j]
					if !a2.was_hit and !a2.arrived:
						var d = a1.distance_to(a2)
						if d < game.tile_size/4.0:
							# print("agent %d hit %d" % [a1.agent_id, a2.agent_id])
							var tid1 = a1.transaction_id
							var tid2 = a2.transaction_id
							a1.mark_hit()
							a2.mark_hit()
							if !game.is_sound_playing("explosion"):
								game.play_sound("explosion")
							game.tutorial_notify("capsules_collided")
							game.record_count("collisions")
							collision.emit()
							# One of the allowance is spent. dec_packet() emits sig_no_more_packets when it
							# reaches zero, which is where main.gd ends the session — so a crash under the
							# coach's supervision must not cost anything, or a fumbled lesson ends the game
							# mid-caption. (It does: the tutorial's own text names a collision as a thing
							# that happens here.)
							if not (game.tutorial_mode or _tutorial_board):
								game.dec_packet()
							MainGlobals.do_after(2, func(): 
								reset_sender_receiver(tid1)
								reset_sender_receiver(tid2)
							)

# A capsule finished its leg: hand out the next one now, not on the next 50 ms tick (agent.gd,
# "NO STOP BETWEEN TILES"). Same guard as main.gd's tick.
func _on_agent_leg_done() -> void:
	if game.playing and not game.paused():
		tick()

func on_agent_started_moving(transaction_id):	
	activate_transaction(transaction_id)
	
func activate_transaction(transaction_id):
	game.play_sound("swoosh")
	var receiver = null
	var sender = null
	for t in targets:
		if t.transaction_id == transaction_id:
			if t.is_receiver:
				receiver = t
			if t.is_sender:
				sender = t
	if receiver:
		receiver.flash()
	if sender:
		sender.flash()
		var tween_color = MainGlobals.make_tween().bind_node(sender)
		# DIMMED, NOT SEE-THROUGH (2026-11-12): faded to 40% alpha, the gate's drawing (scripts/dock_art.gd,
		# overlapping shapes) showed its inner parts through itself -- a block at the mouth that sat there
		# long after the capsule had gone. A darker, opaque gate says "spent" just as well.
		tween_color.tween_property(sender, "modulate", Color(0.5, 0.5, 0.5, 1.0), 1.7)
		# tween_color.tween_callback(func(): sender.hide())
	for agent in agents:
		if agent.transaction_id == transaction_id:
			agent.is_moving = true
			break

func on_agent_pressed(transaction_id, _agent_board_pos):
	activate_transaction(transaction_id)

func on_clicked_target(target_id, _target_board_pos):
	var target = null
	for t in targets:
		if t.id == target_id:
			target = t
			break
	if target:
		activate_transaction(target.transaction_id)

# Running the clock out is how this level is WON: there is no quota to finish, only capsules to
# keep from crashing for as long as the level lasts. The guards matter because the HUD re-emits
# sig_time_over on every tick while the clock sits at zero (main.gd turns off
# game_over_on_time_out), and because a tutorial can easily outlast a level's time.
func on_time_over():
	if game.level_is_done or game.tutorial_mode or _tutorial_board:
		return
	game.stop_sound("motor")
	level_is_done(true)

# --- tutorial staging -------------------------------------------------------

func _tutorial_setup() -> void:
	tutorial_hold_dispatch = false

# Freeze every capsule where it is, including any dispatched later.
func tutorial_freeze_capsules(hold: bool) -> void:
	tutorial_hold_capsules = hold
	for a in agents:
		if is_instance_valid(a):
			a.tutorial_hold = hold

# Stop new capsules arriving while the coach is talking about the one already in the tubes.
func tutorial_hold_new_capsules(hold: bool) -> void:
	tutorial_hold_dispatch = hold

# --- things for the coach to point at (all in SCREEN coordinates) -----------

func _screen_of(n) -> Vector2:
	if n == null or not is_instance_valid(n):
		return Vector2.ZERO
	return (n as Node2D).get_global_transform_with_canvas().origin

func tutorial_capsule():
	for a in agents:
		if is_instance_valid(a) and not a.arrived and not a.was_hit:
			return a
	return null

func tutorial_capsule_pos() -> Vector2:
	return _screen_of(tutorial_capsule())

func tutorial_has_capsule() -> bool:
	return tutorial_capsule() != null

# The receiver this capsule is FOR — matched by transaction_id, read off the board so the caption
# cannot disagree with where it actually has to go.
func tutorial_receiver():
	var a = tutorial_capsule()
	if a == null:
		return null
	for t in targets:
		if is_instance_valid(t) and t.is_receiver and t.transaction_id == a.transaction_id:
			return t
	return null

func tutorial_receiver_pos() -> Vector2:
	return _screen_of(tutorial_receiver())

# The next door along the capsule's current heading — the one worth turning. Falls back to the
# nearest, so the coach always has something real to point at.
func tutorial_next_door_pos() -> Vector2:
	var a = tutorial_capsule()
	if a == null or doors.is_empty():
		return Vector2.ZERO
	var p: Vector2i = a.board_pos
	var step: Vector2i = Vector2i(game.DirArray[int(a.direction)])
	for _i in 40:
		p += step
		if not game.in_board(p):
			break
		for d in doors:
			if is_instance_valid(d) and d.board_pos == p:
				return _screen_of(d)
	var best = null
	var best_d: float = 1e9
	for d2 in doors:
		if not is_instance_valid(d2):
			continue
		var dist: float = Vector2(d2.board_pos - a.board_pos).length()
		if dist < best_d:
			best_d = dist
			best = d2
	return _screen_of(best)

func tutorial_has_door() -> bool:
	return tutorial_next_door_pos() != Vector2.ZERO

# The lawn: ONE continuous field over the whole board (scripts/grass_field.gd), with the per-cell
# grass sprites hidden. Tiling — plain, rotated or drawn — is a mosaic of one image however it is
# arranged, and this game's cells were half of it.
#
# Called from _ready() once the board's geometry exists, and again at the START of create_board()
# so a level that changes the board size has its lawn before the cells go down. GrassField.fit()
# only re-sows when that size actually changed.
# The ground node is looked up with get_node_or_null because this script is not only on the
# level scene: storm's blackout.tscn carries a copy of it too, and a hard $ path there throws.
func _fit_ground_to_board() -> void:
	var f: Control = GrassField.fit(self, get_node_or_null("TextureRect") as CanvasItem, game, 17)
	if f == null:
		return
	# NOT A LAWN: the field is the shared ground node (so its sizing, its place behind the board and
	# probe_lawn all hold), but it draws a PLANT-ROOM FLOOR -- dark steel plates with seams and corner
	# rivets, a faint brushed sheen -- the ground a pneumatic system is bolted to. A lawn under glass
	# tubes was "not the most appropriate background for a pneumatic system" (user, 2026-10-25).
	for c in f.draw.get_connections():
		f.draw.disconnect(c["callable"])
	var blades: Node = f.get_node_or_null("Blades")      # the grass blades, a MultiMesh child
	if blades != null:
		(blades as CanvasItem).hide()
	f.draw.connect(func() -> void: _draw_plant_floor(f))
	f.queue_redraw()

const FLOOR_STEEL: Color = Color(0.20, 0.23, 0.27)
const FLOOR_SEAM: Color = Color(0.09, 0.10, 0.12)
const FLOOR_LIT: Color = Color(0.36, 0.40, 0.46)
const FLOOR_PLATE: float = 80.0

func _draw_plant_floor(f: Control) -> void:
	var sz: Vector2 = f.size
	f.draw_rect(Rect2(Vector2.ZERO, sz), FLOOR_STEEL, true)
	var floor_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	floor_rng.seed = 17
	var y: float = 0.0
	var row: int = 0
	while y < sz.y:
		var x: float = -FLOOR_PLATE * 0.5 * float(row % 2)
		while x < sz.x:
			var r: Rect2 = Rect2(x, y, FLOOR_PLATE, FLOOR_PLATE)
			# each plate a shade lighter or darker, and lit along its top-left edge
			var k: float = floor_rng.randf_range(-0.035, 0.035)
			f.draw_rect(r.grow(-1.0), Color(FLOOR_STEEL.r + k, FLOOR_STEEL.g + k, FLOOR_STEEL.b + k), true)
			f.draw_line(r.position + Vector2(2, 2), r.position + Vector2(FLOOR_PLATE - 2, 2), Color(FLOOR_LIT, 0.35), 1.0)
			f.draw_line(r.position + Vector2(2, 2), r.position + Vector2(2, FLOOR_PLATE - 2), Color(FLOOR_LIT, 0.25), 1.0)
			f.draw_rect(r, FLOOR_SEAM, false, 1.5)
			for c2: Vector2 in [Vector2(7, 7), Vector2(FLOOR_PLATE - 7, 7), Vector2(7, FLOOR_PLATE - 7), Vector2(FLOOR_PLATE - 7, FLOOR_PLATE - 7)]:
				f.draw_circle(r.position + c2 + Vector2(0.6, 0.8), 2.0, Color(0, 0, 0, 0.45), true, -1.0, true)
				f.draw_circle(r.position + c2, 2.0, FLOOR_LIT, true, -1.0, true)
			x += FLOOR_PLATE
		y += FLOOR_PLATE
		row += 1
	# NO SEAMS INSIDE THE DUCTS: under every tube cell the floor is one plain plate, so the glass shows
	# clean steel through it -- plate lines and rivets crossing the transparent tubes read as
	# cross-sections inside them, which was confusing. The plating shows only in the gaps.
	var tsz: float = float(game.tile_size)
	for by in board.size():
		for bx in board[by].size():
			if board[by][bx].ispipe or board[by][bx].istarget:
				var c: Vector2 = game.board_to_px(Vector2i(bx, by)) - f.position
				f.draw_rect(Rect2(c - Vector2(tsz, tsz) * 0.5, Vector2(tsz, tsz)).grow(0.5), FLOOR_STEEL, true)
				# and under the bit a rounded inside corner adds to the tube (pipe.gd)
				if board[by][bx].ispipe:
					for ci: int in PneumoPipe.fillet_corners(board, Vector2i(bx, by)):
						var poly: PackedVector2Array = PneumoPipe.fillet_polygon(ci, tsz * 0.5 + 0.5)
						for k in poly.size():
							poly[k] += c
						f.draw_colored_polygon(poly, FLOOR_STEEL)
	# a faint brushed sheen across the floor, from the top left
	var steps: int = 24
	for k2 in steps:
		var t: float = float(k2) / float(steps)
		f.draw_line(Vector2(sz.x * t * 2.0 - sz.x, 0.0), Vector2(sz.x * t * 2.0, sz.y), Color(1, 1, 1, 0.012), 18.0)
