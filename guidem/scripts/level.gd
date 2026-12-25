extends CanvasLayer

enum Dirs {right=0,down=1,left=2,up=3}
enum DoorTypes {open=0, backslash=1, slash=2}

var game: GenericGameUtil

class OneCell:
	var ispipe := false
	var door_type := -1
	var has_agent := false
	var istarget := false
	var isreceiver := false
	
var times_to_answer := []

var start_dispatch := false
var time_between_dispatches_ms = 5000
var board: Array
var agents = []
var targets = []
var target_positions = []
var target_lobbies = []
var pipes = []
var empties = []
var doors = []
var agent_start_positions = []
var time_started_level_ms = 0
var time_increased_difficulty_ms = 0
var level := 0
var num_more_packets = 0
var max_speed_scale = 1.0
# THE CRASH ALLOWANCE (2026-12-06): crashes the level can still take; the one that brings it to 0 fails the level
# (main.gd ends the play, like the clock running out). Shown in the top strip. A crash used to cost only a point and
# 10 s of the 5-minute clock, which no one noticed, and a level could be passed by doing nothing.
var crashes_left: int = 3
@export var pipe_scene: PackedScene = load("res://guidem/scenes/pipe.tscn")
@export var empty_scene: PackedScene = load("res://guidem/scenes/empty_space.tscn")
@export var agent_scene: PackedScene = load("res://guidem/scenes/agent.tscn")
@export var door_scene: PackedScene = load("res://guidem/scenes/door.tscn")
@export var target_scene: PackedScene = load("res://guidem/scenes/target.tscn")

# Made for this game (devtools/make_action_sounds.py): a soft two-tone bell for a new delivery, a
# thud and a ding for one delivered, a short clack for a junction turned, a soft bonk for
# two cars crashing. The engine recording stays. They replaced a heavy bell,
# an arcade coin, a door creak and a car crash.
var dispatch_audio := preload("res://art/sounds/guidem_call.ogg")
var delivery_audio := preload("res://art/sounds/guidem_deliver.ogg")
var door_audio := preload("res://art/sounds/guidem_gate.ogg")
# the ambient, still called "motor" in code: a parking garage: engines idling in a concrete echo, a car door now and then (devtools/make_ambient_sounds.py; it was a
# stock engine recording)
var motor_audio: AudioStream = preload("res://art/sounds/guidem_ambient.ogg")
var explosion_audio := preload("res://art/sounds/guidem_bump.ogg")

# signal game_over(didwin:bool)
signal started_playing
signal sig_level_is_done(didwin:bool)
signal delivered_one
signal collision
signal sig_crashes_used_up

func _ready() -> void:
	game = GuidemG.game
	game.sig_time_over.connect(on_time_over)
	level = GuidemG.starting_level
	increase_difficulty(false)

	game.add_sound(self, "door", door_audio, false)
	game.add_sound(self, "motor", motor_audio, true)
	game.set_sound_volume("motor", -6.0)

	game.add_sound(self, "dispatch", dispatch_audio, false)
	game.add_sound(self, "delivery", delivery_audio, false)
	game.add_sound(self, "explosion", explosion_audio, false)
	_fit_ground_to_board()
	
func new_game(from_scratch=true):
	game.level_is_ready = false
	if from_scratch:
		level = GuidemG.starting_level
	increase_difficulty(game.need_to_increase_level)
	game.need_to_increase_level = false
	time_last_dispatch = -10000
	pos_last_dispatch = Vector2i(-1,-1)
	create_board()
	time_started_level_ms = MainGlobals.timems()
	time_increased_difficulty_ms = time_started_level_ms
	# $HUD.new_game()	
	started_playing.emit()
	BE.upsert_game_state("Guidem", 
		{"state":"new","starting_level": level, "num_packets": GuidemG.num_packets})

func _input(event) -> void:
	if MainGlobals.ignore_keyboard_actions:
		return
	if event.is_action_pressed("mainmenu") and not MainGlobals.is_screen_visible("main_menu"):
		game.stop_sound("motor")

func _process(_delta: float) -> void:
	check_agent_collisions()
	
func add_pipe(p):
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
	
func add_target(p, id, show_id=false, destination_type=0):
	board[p.y][p.x].istarget = true
	board[p.y][p.x].isreceiver = destination_type > 0
	var target = target_scene.instantiate()
	target.position = game.board_to_px(p)
	target.set_id(id, show_id, destination_type)
	target.z_index = 100
	add_child(target)
	targets.append(target)
	target_positions.append(p)
	var q = p
	if p.x == 0: q.x += 1
	if p.x == game.board_size.x - 1: 
		q.x -= 1
		target.set_img_rot(PI)
	if p.y == 0: 
		q.y += 1
		target.set_img_rot(PI/2.0)
	if p.y == game.board_size.y - 1: 
		q.y -= 1
		target.set_img_rot(-PI/2.0)
	if destination_type == 0:
		target_lobbies.append(q)
	if destination_type == 0:
		agent_start_positions.append(p)
		# agent_start_positions.append(q)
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
	GuidemG.settle_look()          # the theme, or for Random a pick for this board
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
	agent_start_positions.clear()

	var dest_y = ceili(game.board_size.y / 2)
	var dest_x = ceili(game.board_size.x / 2)
	var targetid = 1
	for row in range(2,game.board_size.y-1,2):
		targetid += 1
		add_target(Vector2i(0,row), targetid, false, 0)
		targetid += 1
		add_target(Vector2i(game.board_size.x-1,row), targetid, false, 1 if row > dest_y else 0)
	for col in range(2,game.board_size.x-1,2):
		targetid += 1
		add_target(Vector2i(col,0), targetid, false, 0)
		targetid += 1
		add_target(Vector2i(col,game.board_size.y-1), targetid, false, 1 if col > dest_x else 0)

	for row in range(1,game.board_size.y-1):
		for col in range(1,game.board_size.x-1):
			if row % 2 == 0 or col % 2 == 0:
				add_pipe(Vector2i(col,row))
	
	for row in game.board_size.y:
		for col in game.board_size.x:
			if !board[row][col].ispipe:
				add_empty(Vector2i(col,row))
	show_hide_walls()
	LawnScatter.scatter(self, board, game, 14)     # a few small things on the lawn
	_place_weather()                # streetlights at night, rain in the rain
				
	for pipe in pipes:
		pipe.set_rot(board)

	var rng = RandomNumberGenerator.new()		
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
						door_type = rng.randi_range(0,2)
						
					board[p.y][p.x].door_type = door_type
					door = door_scene.instantiate()
					door.position = game.board_to_px(p)
					door.set_board_pos(p)
					#door.rotate(door_type * PI/4.0)
					add_child(door)
					door.set_rot(door_type)
					door.door_pressed.connect(on_clicked_door)
					doors.append(door)					
					
	start_dispatch = true
	create_camera(min(2.0, 1.0 / game.get_board_part_of_width()))
	_bake_ground.call_deferred()
	game.level_is_ready = true
		
var next_agent_id := 1
# How long it took, from its setting off (game time: a pause does not count). Every one counts: over 60 s was thrown away
# until 2026-12-24, so the slower a player was, the more of their times were missing and the FASTER they looked.
func _record_answer_time(agent: Object) -> void:
	var t: int = roundi(float(game.game_time) - float(agent.get_meta("out_ms", game.game_time)))
	if t > 0:
		times_to_answer.append(t)

func mean_time_to_answer_ms() -> int:
	if times_to_answer.is_empty(): return 9999
	var s := 0
	for t in times_to_answer: s += t
	return roundi(float(s) / times_to_answer.size())

func add_agent_at(p: Vector2i, direction: int, agent_type: int = 1):
	var agent = agent_scene.instantiate()
	agent.set_meta("out_ms", game.game_time)
	agent.direction = direction
	agent.board_pos = p
	agent.body_ids = range(1, GuidemG.num_packets+1+num_more_packets)
	var rng = RandomNumberGenerator.new()
	agent.speed_scale = rng.randf_range(0.8, max_speed_scale)
	agent.set_id(next_agent_id)
	next_agent_id += 1
	add_child(agent)
	agent.set_type(agent_type)
	# agent.hit.connect(on_agent_hit)
	agent.remove_agent.connect(on_agent_remove_agent)
	agents.append(agent)
	game.tutorial_notify("walker_dispatched")   # no-op outside tutorial mode
	agent.set_pos(game.board_to_px(p), direction)
	# the train starts coiled inside this dock and comes out of it, part by part (agent.seed_in_dock)
	agent.seed_in_dock(game.board_to_px(p), Vector2(_dock_out_dir(p)))
	if not game.is_sound_playing("dispatch"):
		game.play_sound("dispatch")
	if not game.is_sound_playing("motor"):
		MainGlobals.do_after(0.5, func(): game.play_sound("motor", false))
			
# The way out of a dock on the board's edge: toward the board.
func _dock_out_dir(p: Vector2i) -> Vector2i:
	if p.x == 0:
		return Vector2i.RIGHT
	if p.x == game.board_size.x - 1:
		return Vector2i.LEFT
	if p.y == 0:
		return Vector2i.DOWN
	return Vector2i.UP

func on_clicked_door(pos: Vector2i):
	# A DOOR TURNS WHENEVER IT IS TAPPED (2026-11-12). It used to refuse while anything was in or
	# entering its cell (scripts/door_guard.gd), and a steady stream of trains could keep the one door
	# that mattered locked, leaving a round unsolvable. Now a train COMMITS to the door's setting as it
	# enters the cell (the "door_at" / "door_type" metas, set in tick()) and leaves by it, so turning the door under a
	# train no longer re-routes it mid-cell: only the trains that enter afterwards take the new way.
	# (The carts follow the engine's trail, so only the engine ever reads a door.)
	for i in doors.size():
		var door = doors[i]
		if door.board_pos == pos:
			var current = door.rot_idx
			var newdir = (current + 1) % 3
			door.set_rot(newdir)
			#door.rotate(PI/4.0)
			board[pos.y][pos.x].door_type = newdir
			game.stop_sound("door")
			game.play_sound("door")
			game.record_count("door_actions")
			game.tutorial_notify("door_turned")   # no-op outside tutorial mode
			break

func can_go_to(p):
	if !game.in_board(p):
		return false
	var cond = board[p.y][p.x].ispipe
	cond = cond and !board[p.y][p.x].istarget
	# if board[p.y][p.x].isreceiver:
	# 	cond = true
	# cond = cond and !(p in target_lobbies)
	return cond
		
var last_major_tick_ms = -10000.0
func tick():
	if game.level_is_done:
		return
	var now = MainGlobals.timems()
	# if now - last_major_tick_ms < game.major_tick_time_ms * game.time_scale:
	# 	return
	last_major_tick_ms = now
	if !game.level_is_ready:
		return

	var removed_agents = []
	for agent in agents:
		if agent.need_to_major_tick():
			agent.set_major_tick_now()
			var p = agent.board_pos
			if agent.arrived or agent.was_hit:
				continue
			var adj_tar_id = get_adjacent_target_id(p, agent.agent_type)
			if adj_tar_id >= 0:
				game.dec_packet()
				agent.drive_into_dock(game.board_to_px(p), game.board_to_px(_target_pos_of(adj_tar_id)))
				game.tutorial_notify("delivered")
				delivered_one.emit()
				if !game.is_sound_playing("delivery"):
					game.play_sound("delivery")
				# every car, not only the level's last (2026-12-24)
				_record_answer_time(agent)
				game.record_count("cars_parked")
				if game.packets_left == 0:
					level_is_done(true)
					return
				# removed_agents.append(iagent)
				continue
			# var _removed_body_part = false
			# if adj_tar_id >= 0:
			# 	_removed_body_part = agent.remove_body_if_first(adj_tar_id)
			if game.in_board(p):
				var dir = agent.direction
				var origdir = dir
				var vdir = game.DirArray[dir]
				var door_type = board[p.y][p.x].door_type
				# the setting this train entered the cell by, not the door's setting now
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
					dir = (origdir + 2) % 4
					vdir = game.DirArray[dir]
					q = p + vdir
				agent.direction = dir
				var new_agent_pos = game.board_to_px(q)
				var cell = board[q.y][q.x]
				var d = int(game.tile_size/4.0)
				if cell.door_type == 1:
					if dir == 0 or dir == 3:
						new_agent_pos += Vector2(-d,d)
					elif dir == 2 or dir == 1:
						new_agent_pos += Vector2(d,-d)
				elif cell.door_type == 2:
					if dir == 0 or dir == 1:
						new_agent_pos += Vector2(-d,-d)
					elif dir == 2 or dir == 3:
						new_agent_pos += Vector2(d,d)
				agent.set_target_pos(new_agent_pos)
				# entering a door's cell, the train is held to the setting it sees now (on_clicked_door)
				agent.set_meta("door_at", q)
				agent.set_meta("door_type", cell.door_type)
				agent.board_pos = q
				board[q.y][q.x].has_agent = true
				board[p.y][p.x].has_agent = false			

	for iremove in removed_agents.size():
		agents[iremove].queue_free()
		agents.remove_at(iremove)
		delivered_one.emit()

# The board cell of the target with this id (the dock an arriving train drives into).
func _target_pos_of(target_id: int) -> Vector2i:
	for i in targets.size():
		if targets[i].id == target_id:
			return target_positions[i]
	return Vector2i.ZERO

func get_adjacent_target_id(q, agent_type):
	for i in target_positions.size():
		var target = targets[i]
		if target.destination_type > 0:
			var p = target_positions[i]
			var d = (p-q).length()
			if abs(d-1) < 1e-3:
				if agent_type == target.destination_type:
					var target_id = target.id
					return target_id
				else:
					break
	return -1
			
func _on_level_done_popup_closed():
	sig_level_is_done.emit(true)

func level_is_done(didwin: bool):
	game.level_is_done = true
	game.level_is_ready = false	
	game.stop_sound("motor")
	BE.send_event("level_done", "Guidem", {
		"level": level,
		"didwin": int(didwin),
	})
	start_dispatch = false
	if didwin:
		game.need_to_increase_level = true
		MainGlobals.global_level_is_done(true)
		game.emit_sig_level_is_done(true)      # its record
		if not MainGlobals.sig_level_done_popup_closed.is_connected(_on_level_done_popup_closed):
			MainGlobals.sig_level_done_popup_closed.connect(_on_level_done_popup_closed)
		game.show_level_done_popup(self, "","", level)
	else:
		# MainGlobals.sleep(1.0)
		sig_level_is_done.emit(didwin)

func increase_difficulty(increase=true):
	if game == null:
		return
	if increase:
		level += 1
		# MainGlobals.global_level_is_done(true)
		game.add_life()
	var cfg: Dictionary = game.endless_cfg(GuidemLevelConfig.get_level(level), GuidemLevelConfig.LEVELS, GuidemLevelConfig.ENDLESS)
	time_between_dispatches_ms = int(cfg["dispatch_ms"])
	num_more_packets = int(cfg["num_more_packets"])
	max_speed_scale = float(cfg["max_speed_scale"])
	game.set_num_packets(int(cfg["cars_to_park"]))
	crashes_left = int(cfg["allowed_crashes"])
	_fit_board_to_screen(int(cfg["board_size"]))

# The level's board, capped by the screen -- and the cap made ODD. The roads run on the even rows and
# columns, so an odd board ends every side on a row of short stubs with the docks beyond them. The
# desktop screen holds 16 rows: from level 5 (17 and up) the board was cut to 16, and the bottom
# docks sat right against the last full road, unlike the other three sides.
func _fit_board_to_screen(size_wanted: int) -> void:
	# MainGlobals.screen_size already stops above the app's button bar; GenericGameUtil's own
	# buttons_height (40) took it off a second time, costing the board rows it had room for
	game.buttons_height = 0
	game.max_board_size = Vector2i(size_wanted, size_wanted)
	game.init_sizes()
	var fitted: Vector2i = game.board_size
	if fitted.x % 2 == 0 or fitted.y % 2 == 0:
		game.max_board_size = Vector2i(fitted.x - (1 - fitted.x % 2), fitted.y - (1 - fitted.y % 2))
		game.init_sizes()

var time_last_dispatch = -10000
var pos_last_dispatch = Vector2i(-1,-1)
func _on_agent_dispatch_timer_timeout() -> void:
	if start_dispatch and !game.paused():
		var tm = MainGlobals.timems()
		if tm - time_last_dispatch >= time_between_dispatches_ms:
			time_last_dispatch = tm
			var rng = RandomNumberGenerator.new()
			var p
			while true:
				var idx = rng.randi_range(0,agent_start_positions.size()-1)
				p = agent_start_positions[idx]
				if time_between_dispatches_ms > 3000 or (pos_last_dispatch - p).length() > 4:
					break
			pos_last_dispatch = p
			add_agent_at(p, 1)
		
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
							a1.mark_hit()
							a2.mark_hit()
							game.play_sound("explosion")
							# counted first, so the strip the collision updates shows the new count; the level ends after
							var used_up: bool = _count_crash()
							collision.emit()
							if used_up:
								sig_crashes_used_up.emit()
				
# The tutorial teaches with crashes allowed; a level whose allowance is gone stops at once (no more cars sent).
func _count_crash() -> bool:
	if game.tutorial_mode or game.level_is_done or crashes_left <= 0:
		return false
	crashes_left -= 1
	if crashes_left <= 0:
		game.level_is_done = true
		game.level_is_ready = false
		start_dispatch = false
		game.stop_sound("motor")
		return true
	return false

func on_time_over():
	game.stop_sound("motor")

var agent_cam = null

# THE GROUND IS ONE PICTURE (2026-12-06; the user: "all games need to be fast on phones, too, and certainly on intels"):
# the lawn (GrassField, with what lies on it) never changes while a board is played, but was drawn again every frame -- the lawn alone is a quarter of a
# million blades and more. scripts/still_ground.gd draws it once per board, after the camera is set (and again if the
# view or a part of it changes), and shows the picture; everything else stays live, above it.
var _still: StillGround = null

func _bake_ground() -> void:
	if not is_inside_tree():
		return
	if _still == null or not is_instance_valid(_still):
		_still = StillGround.attach(self)
	var nodes: Array = []
	var parts: Array = [get_node_or_null("GrassField")]
	for e in empties:
		parts.append(e)
	for pipe in pipes:
		if is_instance_valid(pipe):
			parts.append_array(pipe.still_parts())     # the roads tile by tile were thousands of draws a frame (2026-12-24)
	for n: Variant in parts:
		if n != null and is_instance_valid(n):
			nodes.append(n)
	_still.bake(nodes)

func create_camera(camscale):
	follow_viewport_enabled = true
	if agent_cam == null:
		agent_cam = Camera2D.new()
		add_child(agent_cam)
	agent_cam.make_current()
	agent_cam.zoom = Vector2(camscale,camscale)
	agent_cam.enabled = true
	agent_cam.set_anchor_mode(Camera2D.ANCHOR_MODE_DRAG_CENTER)
	agent_cam.set_offset(game.board_to_px(game.get_board_center()))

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
	var field: Control = GrassField.fit(self, get_node_or_null("TextureRect") as CanvasItem, game, 14)
	_tint_lawn(field)

# --- THE THEME: night and rain (2026-11-12) ----------------------------------------------------------
# GuidemLevelConfig.THEMES. The lawn is tinted for the hour and the weather (_fit_ground_to_board), the asphalt has
# its own (pipe.gd, asphalt.gdshader `weather`), and here: STREETLIGHTS at night, RAIN in the rain.
# MOBILE CONTRAST (2026-11-12, measured at phone size, path cells against the cells round them): the
# lawn darker and the roads dimmed less than first set -- night measured 1.4-2.0 and rain 1.4-2.1.
const NIGHT_LAWN: Color = Color(0.22, 0.28, 0.38)
const RAIN_LAWN: Color = Color(0.40, 0.45, 0.49)      # overcast, and dark enough that the wet roads stand out
const LAMP_EVERY: int = 26          # about one streetlight per this many lawn cells
var _weather_nodes: Array = []

func _place_weather() -> void:
	for n in _weather_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_weather_nodes.clear()
	if GuidemG.look == GuidemLevelConfig.LOOK_NIGHT:
		_place_streetlights()
	elif GuidemG.look == GuidemLevelConfig.LOOK_RAIN:
		var rain: RainFX = RainFX.new()
		for p in pipes:
			if is_instance_valid(p):
				rain.roads.append((p as Node2D).position)
		add_child(rain)
		_weather_nodes.append(rain)

func _place_streetlights() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 9100 + game.board_size.x * 31 + game.board_size.y
	var spots: Array = []
	for row in range(1, game.board_size.y - 1):
		for col in range(1, game.board_size.x - 1):
			var c = board[row][col]
			if c.ispipe or c.istarget:
				continue
			for dv in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
				var q: Vector2i = Vector2i(col, row) + dv
				if board[q.y][q.x].ispipe:
					spots.append(Vector2i(col, row))
					break
	var want: int = maxi(2, (game.board_size.x * game.board_size.y) / LAMP_EVERY / 2)
	var taken: Array = []
	var order: Array = range(spots.size())
	for i in range(order.size() - 1, 0, -1):          # a seeded shuffle, the same board the same way
		var j: int = rng.randi_range(0, i)
		var t = order[i]
		order[i] = order[j]
		order[j] = t
	for k in order:
		if taken.size() >= want:
			break
		var sp: Vector2i = spots[k]
		var near: bool = false
		for t2 in taken:
			if ((t2 as Vector2i) - sp).length() < 4.5:
				near = true
				break
		if near:
			continue
		taken.append(sp)
		var lamp: StreetLamp = StreetLamp.new()
		lamp.position = game.board_to_px(sp)
		add_child(lamp)
		_weather_nodes.append(lamp)

# A streetlight seen from above: a dark round lamp head on its post, a warm glass, and a smooth pool of
# light ADDED to the road and lawn round it (one radial gradient: stacked circles show as rings). No
# shadow: it is the light.
class StreetLamp extends Node2D:
	var _glow: Node2D = null
	static var _pool: GradientTexture2D = null
	static func _pool_tex() -> GradientTexture2D:
		if _pool == null:
			var g: Gradient = Gradient.new()
			g.set_color(0, Color(1, 1, 1, 1))
			g.set_color(1, Color(1, 1, 1, 0))
			g.add_point(0.35, Color(1, 1, 1, 0.55))
			g.add_point(0.65, Color(1, 1, 1, 0.16))
			_pool = GradientTexture2D.new()
			_pool.gradient = g
			_pool.fill = GradientTexture2D.FILL_RADIAL
			_pool.fill_from = Vector2(0.5, 0.5)
			_pool.fill_to = Vector2(1.0, 0.5)
			_pool.width = 128
			_pool.height = 128
		return _pool
	func _ready() -> void:
		z_index = 2
		_glow = Node2D.new()
		var m: CanvasItemMaterial = CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_glow.material = m
		_glow.show_behind_parent = true
		_glow.draw.connect(func() -> void:
			_glow.draw_texture_rect(_pool_tex(), Rect2(-58, -58, 116, 116), false, Color(0.62, 0.48, 0.24, 0.85)))
		add_child(_glow)
	func _draw() -> void:
		draw_circle(Vector2.ZERO, 7.5, Color(0.14, 0.15, 0.17))
		draw_circle(Vector2.ZERO, 5.0, Color(1.0, 0.90, 0.62))
		draw_circle(Vector2(-1.4, -1.4), 1.6, Color(1, 1, 1, 0.85))

# Rain over whatever part of the board is on screen: thin slanted streaks falling, and now and then a
# ripple ring spreading on a road. Above the board (z), under the HUD (that is another layer).
class RainFX extends Node2D:
	var roads: Array = []
	var _drops: Array = []
	var _rings: Array = []
	var _t: float = 0.0
	var _spawn: float = 0.0
	const N: int = 150
	const DIR: Vector2 = Vector2(-0.28, 1.0)
	func _ready() -> void:
		z_index = 60
		for i in N:
			_drops.append(Vector3(randf(), randf(), randf_range(0.7, 1.3)))
	func _view() -> Rect2:
		var inv: Transform2D = get_canvas_transform().affine_inverse()
		return inv * Rect2(Vector2.ZERO, get_viewport_rect().size)
	func _process(delta: float) -> void:
		_t += delta
		var v: Rect2 = _view()
		var sp: float = 1.6 / maxf(1.0, v.size.y / 400.0)
		for i in _drops.size():
			var d: Vector3 = _drops[i]
			d.y += delta * sp * d.z
			d.x += delta * sp * d.z * DIR.x * v.size.y / maxf(1.0, v.size.x)
			if d.y > 1.0:
				d.y -= 1.0
				d.x = randf()
			d.x = fposmod(d.x, 1.0)
			_drops[i] = d
		_spawn -= delta
		if _spawn <= 0.0 and not roads.is_empty():
			_spawn = randf_range(0.04, 0.10)
			var at: Vector2 = roads[randi() % roads.size()] + Vector2(randf_range(-14, 14), randf_range(-14, 14))
			if v.has_point(at):
				_rings.append(Vector3(at.x, at.y, 0.0))
		for i in range(_rings.size() - 1, -1, -1):
			var r: Vector3 = _rings[i]
			r.z += delta / 0.55
			if r.z >= 1.0:
				_rings.remove_at(i)
			else:
				_rings[i] = r
		queue_redraw()
	func _draw() -> void:
		var v: Rect2 = _view()
		var L: float = v.size.y * 0.035
		for d in _drops:
			var p: Vector2 = v.position + Vector2(d.x * v.size.x, d.y * v.size.y)
			draw_line(p, p + DIR.normalized() * L * d.z, Color(0.80, 0.86, 0.95, 0.28), 1.2, true)
		for r in _rings:
			var a: float = 1.0 - r.z
			draw_arc(Vector2(r.x, r.y), 2.0 + 9.0 * r.z, 0.0, TAU, 20, Color(0.85, 0.90, 1.0, 0.45 * a), 1.2, true)

# the lawn in the theme's light (the things on it are drawn under it and follow)
func _tint_lawn(field: Control) -> void:
	if field == null:
		return
	if GuidemG.look == GuidemLevelConfig.LOOK_NIGHT:
		field.modulate = NIGHT_LAWN
	elif GuidemG.look == GuidemLevelConfig.LOOK_RAIN:
		field.modulate = RAIN_LAWN
	else:
		field.modulate = Color.WHITE
