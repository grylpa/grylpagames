extends CanvasLayer

enum Dirs {right=0,down=1,left=2,up=3}
enum DoorTypes {open=0, backslash=1, slash=2}
const DirArray = [Vector2i(1,0), Vector2i(0,1), Vector2i(-1,0), Vector2i(0,-1)]

var rng = RandomNumberGenerator.new()		

var game: GenericGameUtil

# score rules:
# success: +10
# bomb (bomb or wall bomb): -1
# new game: -1
# timeout: -1
# clue: -1

# each level 3 times before increasing difficulty

class OneCell:
	var ispipe: bool = false
	var door_type: int = -1
	var has_agent: bool = false
	var istarget: bool = false
	
var rounds_per_level: int = 3
var start_dispatch: bool = false
var time_between_dispatches_ms = 5000
var board: Array
var agents = []
var targets = []
var target_positions = []
var target_lobbies = []
var pipes = []
var empties = []
var doors = []
var transaction_ids = []
var next_transaction_id_idx = 0
var agent_start_positions = []
var agent_start_directions = []
var time_started_level_ms = 0
var time_increased_difficulty_ms = 0
var level: int = 0
var round_in_level: int = 0

# Set when the level's last round has been judged, so the next new_game() knows it is
# starting a LEVEL and not just the next round.
var _level_is_over: bool = false
# What the score was when this level began; a level that misses the gate goes back to it.
var _score_at_level_start: int = 0
var _rollback_score_on_next_level: bool = false
var num_more_packets = 0
var player = null
var max_speed_scale = 1.0
var next_player_dir = -1
var time_to_hide: int = 0
var lights_are_off: bool = false
var play_start_sound: bool = true
var last_level_was_a_win: bool = true
var times_to_answer: Array = []
var _round_start_ms: float = 0.0

var num_bomb_agents_to_add: int = 3

# --- tutorial staging (all inert outside tutorial_mode) ---------------------
# The lights normally go out on a 5-second timer. During a tutorial the coach decides when: a
# player still reading the first caption must not be plunged into the dark mid-sentence.
var tutorial_hold_lights: bool = false
# Whether the board currently on screen was built FOR a tutorial. Captured when the board is made,
# not read at call time: the win is reported from the player's arrival animation callback, which
# lands after the coach has finished and tutorial_mode has already gone false — so a
# `if game.tutorial_mode` guard there is checked too late and the round-complete popup gets
# through anyway. (mmm taught us this one.)
var _tutorial_board: bool = false
# Bombs already walked into during a lesson, so the bang and the flash happen once each rather
# than on every tick the player spends standing beside one.
var _tutorial_bombs_hit: Dictionary = {}
var _shown_bomb: Variant = null          # the bomb the coach points at
@export var pipe_scene: PackedScene = load("res://lightsout/scenes/pipe.tscn")
@export var empty_scene: PackedScene = load("res://lightsout/scenes/empty_space.tscn")
@export var agent_scene: PackedScene = load("res://lightsout/scenes/agent.tscn")
@export var door_scene: PackedScene = load("res://lightsout/scenes/door.tscn")
@export var target_scene: PackedScene = load("res://lightsout/scenes/target.tscn")
@export var player_scene: PackedScene = load("res://lightsout/scenes/player.tscn")

# Made for this game (devtools/make_action_sounds.py, make_ambient_sounds.py), names in code kept:
# `motor` the ambient, a quiet night -- a slow harp ostinato in minor, a low reed, crickets (was a car
# engine, then a low hum); `feet` steps on stone (were on grass), `delivered` the lights coming on
# (was an arcade coin), `explosion` a big explosion with debris (was a car crash), `start` a soft
# switch click. The ambient plays on between rounds and stops at the main menu (main.gd).
var explosion_audio = preload("res://art/sounds/lightsout_boom.ogg")
var motor_audio = preload("res://art/sounds/lightsout_ambient.ogg")
var feet_audio = preload("res://art/sounds/lightsout_steps.ogg")
var delivered_audio = preload("res://art/sounds/lightsout_lights.ogg")
var start_audio = preload("res://art/sounds/lightsout_start.ogg")

signal started_playing
signal sig_level_is_done(didwin:bool)
signal delivered_one
signal collision
signal update_score(score:int)

func _ready() -> void:
	game = LightsG.game
	game.sig_time_over.connect(on_time_over)
	game.sig_lives_depleted.connect(on_lives_depleted)
	level = LightsG.starting_level
	round_in_level = 0
	_apply_level()
	game.add_sound(self, "explosion", explosion_audio, false)
	game.add_sound(self, "delivered", delivered_audio, false)
	game.add_sound(self, "start", start_audio, false)
	
	game.add_sound(self, "motor", motor_audio, true)
	game.set_sound_volume("motor", -6.0)

	feet_audio.loop = true
	game.add_sound(self, "feet", feet_audio, true)

	if not MainGlobals.sig_game_popup_closed.is_connected(_on_game_popup_closed):
		MainGlobals.sig_game_popup_closed.connect(_on_game_popup_closed)
	if not MainGlobals.sig_level_done_popup_closed.is_connected(_on_level_done_popup_closed):
		MainGlobals.sig_level_done_popup_closed.connect(_on_level_done_popup_closed)
	_fit_ground_to_board()
	
func reset():
	start_dispatch = false
	next_player_dir = -1
	time_to_hide = 0
	lights_are_off = false
	# A FADE STILL RUNNING FROM THE LAST BOARD STOPS HERE (2026-11-12): the lights going off starts a
	# half-second fade (_dim_tw); the menu opened within it PAUSED it, and resumed after a new board
	# was built it darkened the NEW paths -- the next board started dark, and when its countdown ended
	# turn_lights_off restarted the fade from lit: a flash of light, then dark again.
	if _dim_tw != null and _dim_tw.is_valid():
		_dim_tw.kill()
	_dim_tw = null
	if _rock != null:
		_rock.modulate = Color.WHITE
	play_start_sound = true

	if player != null:
		player.queue_free()
		player = null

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

	transaction_ids = []
	next_transaction_id_idx = 0
	agent_start_positions = []
	agent_start_directions = []
	time_started_level_ms = 0
	num_more_packets = 0

func new_game(from_scratch=true):
	_tutorial_board = game.tutorial_mode
	_tutorial_bombs_hit.clear()
	_shown_bomb = null
	reset()
	if from_scratch:
		level = LightsG.starting_level
		round_in_level = 0
		# The first level of a session starts clean and stamps its own starting score; every later
		# level does the same from _advance_if_needed().
		_level_is_over = false
		_rollback_score_on_next_level = false
		game.corrects = 0
		game.mistakes = 0
		_score_at_level_start = game.score
		game.time_scale = 0.5

	_advance_if_needed()
	game.need_to_increase_level = false
	time_last_dispatch = -10000
	pos_last_dispatch = Vector2i(-1,-1)
	create_board()
	time_started_level_ms = MainGlobals.timems()
	time_increased_difficulty_ms = time_started_level_ms
	started_playing.emit()
	if not game.tutorial_mode:
		BE.upsert_game_state("Lightsout",
			{"state":"new","level": level, "round_in_level": round_in_level,
			"num_packets": LightsG.num_packets})

func _input(event) -> void:
	if MainGlobals.ignore_keyboard_actions:
		return
	if event.is_action_pressed("new_board"):
		# Not during a tutorial: there N restarts the lesson (main.gd), and docking a point for it
		# would be penalising the coach's own board.
		if not game.tutorial_mode:
			update_score.emit(-1)
	elif event.is_action_pressed("clue"):
		show_clue()
	elif event.is_action_pressed("right") or event.is_action_pressed("ui_right"):
		move_dir(0)
	elif event.is_action_pressed("down") or event.is_action_pressed("ui_down"):
		move_dir(1)
	elif event.is_action_pressed("left") or event.is_action_pressed("ui_left"):
		move_dir(2)
	elif event.is_action_pressed("up") or event.is_action_pressed("ui_up"):
		move_dir(3)

func move_dir(dir):
	if player == null or !game.level_is_ready:
		return
	if tutorial_hold_lights and !lights_are_off:
		# The coach has not put the lights out yet, so a stray swipe must not do it for them.
		return
	game.tutorial_notify("player_moved")
	if !lights_are_off:
		_start_playing()
		MainGlobals.global_start_countdown(-1)
	if lights_are_off:
		next_player_dir = dir
		if player != null:
			player.is_moving = true
		if abs(dir - player.direction) == 2:
			player.last_major_tick_ms = 0
			tick(true)

func _start_playing():
	game.tutorial_notify("lights_off")   # no-op outside tutorial mode
	if play_start_sound:
		play_start_sound = false
		if true:
			game.play_sound("start")
		if player != null:
			player.play()
	turn_lights_off()

func _process(_delta: float) -> void:
	if player != null and !player.was_hit:
		if time_to_hide > 0 and MainGlobals.timems() >= time_to_hide:
			_start_playing()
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
	
func add_target(p, id, show_id=false):
	board[p.y][p.x].istarget = true
	var target = target_scene.instantiate()
	target.position = game.board_to_px(p)
	target.board_pos = p
	target.set_id(id, show_id)
	target.z_index = 100
	add_child(target)
	# target.target_pressed.connect(on_clicked_target)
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
	if !board[q.y][q.x].ispipe:
		add_pipe(q)
	return q

func dist_from_agents(p):
	var mind = 1e6
	for a in agents:
		var d = (p - a.board_pos).length()
		if d < mind:
			mind = d
	return mind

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

var agent_cam = null

# THE GROUND IS ONE PICTURE (2026-12-06; the author: "all games need to be fast on phones, too, and certainly on intels"):
# the garden's lawn (GrassField, with what lies on it) or the mine's rock never changes while a board is played, but was drawn again every frame -- the lawn alone is a quarter of a
# million blades and more. scripts/still_ground.gd draws it once per board, after the camera is set (and again if the
# view or a part of it changes), and shows the picture; everything else stays live, above it.
var _still: StillGround = null

func _bake_ground() -> void:
	if not is_inside_tree():
		return
	if _still == null or not is_instance_valid(_still):
		_still = StillGround.attach(self)
	var nodes: Array = []
	for n: Node in [get_node_or_null("GrassField"), _rock]:
		if n != null and is_instance_valid(n):
			nodes.append(n)
	_still.bake(nodes)

func create_camera(camscale):
	if agent_cam == null:
		agent_cam = Camera2D.new()
		add_child(agent_cam)
	agent_cam.make_current()
	agent_cam.zoom = Vector2(camscale,camscale)
	# agent_cam.position_smoothing_enabled = true
	# agent_cam.position_smoothing_speed = 10
	agent_cam.enabled = true
	agent_cam.set_anchor_mode(Camera2D.ANCHOR_MODE_DRAG_CENTER)
	# agent_cam.set_offset(MainGlobals.screen_size/2)
	agent_cam.set_offset(game.board_to_px(game.get_board_center()))
	
# Where the mine's rock stands, for its shader and the tunnel floor's: a texel a cell -- rock, a dock, or floor.
func _tell_cells() -> void:
	var n: Vector2i = game.board_size
	var img: Image = Image.create(n.x, n.y, false, Image.FORMAT_L8)
	for y in n.y:
		for x in n.x:
			var k: float = 1.0 if board[y][x].ispipe else (0.5 if board[y][x].istarget else 0.0)
			img.set_pixel(x, y, Color(k, k, k))
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	var grid0: Vector2 = Vector2(game.board_to_px(Vector2i.ZERO)) - Vector2(20.0, 20.0)
	for pipe in pipes:
		pipe.set_cells(tex, Vector2(n), grid0)
	if _rock != null:
		var m: ShaderMaterial = _rock.material
		m.set_shader_parameter("cells", tex)
		m.set_shader_parameter("cells_n", Vector2(n))
		m.set_shader_parameter("grid0", grid0)
		m.set_shader_parameter("origin", _rock.position)

func create_board() -> void:
	LightsG.settle_look()          # the theme, or for Random a pick for this board
	# the camera first: the ground reaches as far as it shows. Set after it, a play's first board stood on ground that stopped
	# short of a phone's top and foot (2026-12-26)
	create_camera(min(2.0, 1.0 / game.get_board_part_of_width(), 1.0 / game.get_board_part_of_height()))
	_fit_ground_to_board()
	start_dispatch = false
	board.clear()
	for row_index in game.board_size.y:
		var row: Array[OneCell]
		row.resize(game.board_size.x)
		for col_index in game.board_size.x:
			row[col_index] = OneCell.new()
		board.append(row)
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

	transaction_ids = range(1, ntargets+1)
	transaction_ids.shuffle()

	for row in range(1,game.board_size.y-1):
		for col in range(1,game.board_size.x-1):
			if row % 2 == 0 or col % 2 == 0:
				if !board[row][col].ispipe:
					add_pipe(Vector2i(col,row))
	
	for row in game.board_size.y:
		for col in game.board_size.x:
			if !board[row][col].ispipe:
				add_empty(Vector2i(col,row))
				
	show_hide_walls()
	# the garden: bushes and trees on the lawn (a night garden, not the countryside), and its lamps
	if LightsG.look != LightsoutLevelConfig.LOOK_MINE:
		LawnScatter.scatter(self, board, game, 15, 1.4, 1.0, true)
	_place_lamps()
				
	for pipe in pipes:
		pipe.set_rot(board)
	if LightsG.look == LightsoutLevelConfig.LOOK_MINE:
		_tell_cells()

	if false:
		# add doors			
		var door
		for row in game.board_size.y:
			for col in game.board_size.x:
				var p = Vector2i(col,row)
				if board[p.y][p.x].ispipe:
					var nbranches = 0
					for d in DirArray:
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

	add_player()				

	var ntarget_bombs: int = 0
	var ntries: int = 0
	while ntarget_bombs < 1 and ntries < 100:
		ntries += 1
		for target in targets:
			if target.transaction_id != player.transaction_id:
				var r = randi_range(0,3)
				if r == 0:
					ntarget_bombs += 1
					target.set_bomb(Color(0.8,0.1,0.1))
	# start_dispatch = true

	add_random_static_agents()

	if game.tutorial_mode:
		# No countdown and no auto-hide: the coach shows the board, names what is on it, and only
		# then turns the lights out.
		tutorial_hold_lights = true
		time_to_hide = 0
	else:
		time_to_hide = MainGlobals.timems() + 5000
		MainGlobals.global_start_countdown(5)

	_bake_ground.call_deferred()
	game.level_is_ready = true
		
func find_path_to_target():
	var p0:Vector2i = player.board_pos
	var p1:Vector2i
	#make sure board is not istarget or has_agent
	for t in targets:		
		if t.is_receiver and t.transaction_id == player.transaction_id:
			p1 = t.board_pos
	
	var astar = AStarGrid2D.new()
	astar.region = Rect2i(Vector2i.ZERO, game.board_size)
	astar.cell_size = Vector2(1, 1)
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	# (Optional) if you want step cost to be something else:
	# astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER

	astar.update()
	for y in astar.region.size.y:
		for x in astar.region.size.x:
			if board[y][x].istarget or board[y][x].has_agent or !board[y][x].ispipe:
				astar.set_point_solid(Vector2i(x, y), true)

	var start = p0
	var goal = p1

	astar.set_point_solid(start, false)
	astar.set_point_solid(goal, false)

	var path = astar.get_id_path(start, goal)
	# var path = astar.get_point_path(start, goal)

	# print(path)
	return path

	
func add_random_static_agents():
	if game.tutorial_mode:
		# The lesson is about the lights, the target and the bombs. Other movers are never
		# mentioned, and one wandering into the player kills them — a hazard the player was not
		# taught, ending a step that is waiting for them to walk somewhere.
		return
	var n = num_bomb_agents_to_add
	# var n := int((game.board_size.x - 7) / 2)
	var retries: int = 1000
	for i in n:
		var allocated: bool = false
		while !allocated and retries > 0:
			retries -= 1
			var p = Vector2i(randi_range(3,game.board_size.x-3), randi_range(2,game.board_size.y-3))
			if !board[p.y][p.x].has_agent:
				var t = find_closest_target(p)
				if t.transaction_id == player.transaction_id and t.is_receiver:
					var dboard = t.board_pos - p
					if dboard.length() <= 2.1:
						continue
				if board[p.y][p.x].ispipe:
					var d_to_player = (p - player.board_pos).length()
					var d_to_agents = dist_from_agents(p)
					if d_to_player > 2 and d_to_agents > 2:
						board[p.y][p.x].has_agent = true
						var path = find_path_to_target()
						if path.size() == 0:
							board[p.y][p.x].has_agent = false
						else:
							add_agent_at(p, 0)
							allocated = true

func find_closest_target(p):
	var d = 100
	var target
	for t in targets:
		var this_d = t.board_pos.distance_to(p)
		if this_d < d:
			d = this_d
			target = t
	return target

func find_farthest_target(p:Vector2i):
	var max_t_p = Vector2i.ZERO
	for t in targets:
		max_t_p.x = max(max_t_p.x, t.board_pos.x)
		max_t_p.y = max(max_t_p.y, t.board_pos.y)
	var candidates = []
	if p.x == 1:
		#target will be on the right vertical wall
		for t in targets:
			if t.board_pos.x == max_t_p.x:
				candidates.append(t)
				if t.board_pos.y > 1 or t.board_pos.y < max_t_p.y - 2:
					candidates.append(t)
	elif p.x == max_t_p.x-1:
		#target will be on the left vertical wall
		for t in targets:
			if t.board_pos.x == 0:
				candidates.append(t)
				if t.board_pos.y > 1 or t.board_pos.y < max_t_p.y - 2:
					candidates.append(t)
	elif p.y == 1:
		#target will be on the bottom horizontal wall
		for t in targets:
			if t.board_pos.y == max_t_p.y:
				candidates.append(t)
				if t.board_pos.x > 1 or t.board_pos.x < max_t_p.x - 2:
					candidates.append(t)
	elif p.y == max_t_p.y-1:
		#target will be on the top horizontal wall
		for t in targets:
			if t.board_pos.y == 0:
				candidates.append(t)
				if t.board_pos.x > 1 or t.board_pos.x < max_t_p.x - 2:
					candidates.append(t)
	# NEVER A STRAIGHT RUN (2026-12-09, the author): the paths are a regular grid, so a goal on the opposite wall IN LINE
	# with the start was reached by walking straight across -- nothing to remember. Such goals are left out (there is
	# always another on that wall); every other goal takes at least two turns.
	var off_line: Array = candidates.filter(func(t) -> bool:
		return t.board_pos.x != p.x and t.board_pos.y != p.y)
	if not off_line.is_empty():
		candidates = off_line
	candidates.shuffle()
	return candidates[0]
	# var d = 0
	# var target
	# for t in targets:
	# 	var this_d = t.board_pos.distance_to(p) * get_target_preference(t)
	# 	if this_d > d:
	# 		d = this_d
	# 		target = t
	# return target

var next_agent_id: int = 1
# How long it took, from its setting off (game time: a pause does not count). Every one counts: over 60 s was thrown away
# until 2026-12-24, so the slower a player was, the more of their times were missing and the FASTER they looked.
func _record_answer_time() -> void:
	var t: int = roundi(float(game.game_time) - _round_start_ms)
	if t > 0:
		times_to_answer.append(t)

func mean_time_to_answer_ms() -> int:
	if times_to_answer.is_empty(): return 9999
	var s: int = 0
	for t in times_to_answer: s += t
	return roundi(float(s) / times_to_answer.size())

func add_agent_at(p: Vector2i, direction: int, agent_type: int = 1):
	_round_start_ms = game.game_time
	var agent = agent_scene.instantiate()
	agent.direction = direction
	agent.board_pos = p
	# var rng = RandomNumberGenerator.new()
	agent.speed_scale = rng.randf_range(0.8, max_speed_scale)
	add_child(agent)
	agent.set_type(agent_type)
	agent.set_id(next_agent_id)
	next_agent_id += 1
	# agent.agent_pressed.connect(on_agent_pressed)
	board[p.y][p.x].has_agent = true
	# agent.hit.connect(on_agent_hit)
	agent.remove_agent.connect(on_agent_remove_agent)
	agents.append(agent)
	agent.set_pos(game.board_to_px(p), direction)
	var sender = find_closest_target(p)
	var receiver = null
	var taridxs = range(0, targets.size())
	taridxs.shuffle()
	for i in taridxs:
		var t = targets[i]
		if t.board_pos != sender.board_pos and !t.is_receiver and !t.is_sender:
			receiver = t
	if receiver != null:
		var color = game.next_color()
		var transaction_id = transaction_ids[next_transaction_id_idx]
		next_transaction_id_idx = (next_transaction_id_idx + 1) % transaction_ids.size()
		# receiver.set_receiver(true, color, transaction_id)
		# sender.set_sender(true, color, transaction_id)
		agent.transaction_id = transaction_id
		agent.set_color(color)

	if not game.is_sound_playing("motor"):
		game.play_sound("motor")
		
	return agent
			
func on_player_is_really_moving(is_moving: bool):
	if is_moving:
		if not game.is_sound_playing("feet"):
			game.play_sound("feet")
	else:
		game.stop_sound("feet")

func on_clicked_door(pos: Vector2i):
	# A DOOR TURNS WHENEVER IT IS TAPPED (2026-11-12, as in the other door games). It used to refuse
	# while the player or anything else was in its cell (scripts/door_guard.gd). Here nothing that
	# moves reads a door -- the bombs stand still and the player is steered -- so there is nothing to
	# commit to.
	for i in doors.size():
		var door = doors[i]
		if door.board_pos == pos:
			var current = door.rot_idx
			var newdir = (current + 1) % 3
			door.set_rot(newdir)
			board[pos.y][pos.x].door_type = newdir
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
	
func check_player_on_target(q):
	for i in target_positions.size():
		var target = targets[i]
		var p = target_positions[i]
		var d = (p-q).length()
		if abs(d-1) < 1e-3:
			if player.transaction_id == target.transaction_id and target.is_receiver:
				time_to_hide = 0
				turn_lights_on()
				game.play_sound("delivered")
				player.drive_into_dock(game.board_to_px(q), game.board_to_px(p))
				_record_answer_time()
				game.record_count("reached_goal")
				game.record_trial({"outcome": "goal"})
				game.tutorial_notify("delivered")
				delivered_one.emit()
				return true
			elif !target.is_receiver and !target.is_sender and target.is_bomb:
				time_to_hide = 0
				if not game.tutorial_mode:
					turn_lights_on()
				if game.tutorial_mode:
					# In a real round a bomb ends it: mark_hit() starts an animation whose callback
					# FREES the player, stranding whatever step waits on them. So the lesson lets
					# them walk on.
					#
					# It must return FALSE, not true: move_player_on_tick() treats true as "stop
					# here", and since the player is still standing beside the bomb it would get
					# true again on every following tick — the player could never move again.
					if not _tutorial_bombs_hit.has(target):
						_tutorial_bombs_hit[target] = true
						game.tutorial_notify("hit_bomb")
						game.play_sound("explosion")
						player.BLAST.at(player, player.BLAST.BOMB)
						# A FLASH, not a reveal. In a real round the lights come up because the run
						# is over; here it continues, so leaving them on would hand the player the
						# whole board and end the memory task.
						turn_lights_on()
						MainGlobals.do_after(0.35, turn_lights_off)
					return false
				game.tutorial_notify("hit_bomb")
				game.play_sound("explosion")
				# WHICH part of the remembered scene failed (2026-12-03): a bomb marker on the edge
				# (where things are) against an obstacle in the maze (what stands on the way).
				game.record_count("hit_marker")
				game.record_trial({"outcome": "marker"})
				collision.emit()
				player.mark_hit()
				return true
	return false

func move_player_on_tick(force: bool):
	if player == null or !player.is_moving:
		return
	if !player.reached_target_pos and !force:
		return
	# if next_player_dir < 0:
	# 	return
	if !player.need_to_major_tick():
		return
	player.set_major_tick_now()
	var p = player.board_pos
	if player.arrived or player.was_hit:
		return	
	var stop_at_target = check_player_on_target(p)
	if stop_at_target:
		return
	# var adj_tar_id = get_adjacent_target_id(p, player)
	# if adj_tar_id >= 0:
	# 	# delivered_transaction(player.transaction_id)
	# 	player.mark_arrived()
	# 	delivered_one.emit()
	# 	# MainGlobals.do_after(2, func(): level_is_done(true))
	# 	return
	if game.in_board(p):
		var used_next_dir = next_player_dir >= 0
		var dir = next_player_dir if next_player_dir >= 0 else player.direction
		var vdir = DirArray[dir]
		var q = p + vdir
		if !can_go_to(q) and next_player_dir >= 0:
			dir = player.direction
			vdir = DirArray[dir]
			q = p + vdir
			used_next_dir = false
		if !can_go_to(q):
			var nextdir1 = (dir + 1) % 4
			var nextvdir1 = DirArray[nextdir1]
			var q1 = p + nextvdir1
			var nextdir2 = (dir + 3) % 4
			var nextvdir2 = DirArray[nextdir2]
			var q2 = p + nextvdir2
			if can_go_to(q1) and !can_go_to(q2):
				q = q1
				dir = nextdir1
			elif can_go_to(q2) and !can_go_to(q1):
				q = q2
				dir = nextdir2
			else:
				return
		vdir = DirArray[dir]
		q = p + vdir
		if can_go_to(q):
			player.direction = dir
			var new_player_pos = game.board_to_px(q)
			var actual_tick_time = player.set_target_pos(new_player_pos)
			if used_next_dir:
				next_player_dir = -1
			player.last_major_tick_ms = MainGlobals.timems() + actual_tick_time - game.major_tick_time_ms * game.time_scale
			player.board_pos = q
			board[q.y][q.x].has_agent = true
			board[p.y][p.x].has_agent = false
			# if next_player_dir == dir and player.is_moving:
			# 	next_player_dir = -1
			# 	player.is_moving = false

# var last_major_tick_ms = -10000.0
func tick(force: bool = false):
	if game.level_is_done or !game.level_is_ready:
		return
	# var now = MainGlobals.timems()
	# if now - last_major_tick_ms < game.major_tick_time_ms * game.time_scale:
	# 	return
	# last_major_tick_ms = now
	# if now - time_increased_difficulty_ms > game.time_to_increase_difficulty_s * 1000:
	# 	increase_difficulty()
	# 	time_increased_difficulty_ms = now

	# if all_agents_done():
	# 	level_is_done(true)
	# 	return
	
	move_player_on_tick(force)

	var removed_agents = []
	for iagent in agents.size():
		var agent = agents[iagent]
		if agent.need_to_major_tick():
			agent.set_major_tick_now()
			var p = agent.board_pos
			if agent.arrived or agent.was_hit:
				continue
			var adj_tar_id = get_adjacent_target_id(p, agent)
			if adj_tar_id >= 0:
				delivered_transaction(agent.transaction_id)
				agent.mark_arrived()
				delivered_one.emit()
				# removed_agents.append(iagent)
				continue
			# var _removed_body_part = false
			# if adj_tar_id >= 0:
			# 	_removed_body_part = agent.remove_body_if_first(adj_tar_id)
			if game.in_board(p):
				var dir = agent.direction
				var origdir = dir
				var vdir = DirArray[dir]
				var door_type = board[p.y][p.x].door_type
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
							var nextvdir = DirArray[nextdir]
							q = p + nextvdir
							if can_go_to(q):
								dir = nextdir
								break
				vdir = DirArray[dir]
				q = p + vdir
				if !can_go_to(q):
					dir = (origdir + 2) % 4
					vdir = DirArray[dir]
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
				agent.board_pos = q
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
				
# func get_adjacent_target_id(q):
# 	for i in target_positions.size():
# 		var p = target_positions[i]
# 		var d = (p-q).length()
# 		if abs(d-1) < 1e-3:
# 			var target = targets[i]
# 			var target_id = target.id
# 			return target_id
# 	return -1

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

func _on_game_popup_closed():
	sig_level_is_done.emit(last_level_was_a_win)

func _on_level_done_popup_closed():
	sig_level_is_done.emit(true)

func level_is_done(didwin: bool):
	last_level_was_a_win = didwin
	game.level_is_done = true
	game.stop_sound("feet")
	if game.tutorial_mode or _tutorial_board:
		# "Round 1 of Level 1 completed" landing on (or just after) the coach's closing caption is
		# the failure mmm taught us to guard against. _tutorial_board is what makes this hold: the
		# win arrives from a tween callback, by which time tutorial_mode is already false.
		return
	BE.send_event("level_done", "Lightsout", {
		"level": level,
		"round_in_level": round_in_level,
		"didwin": int(didwin),
	})
	start_dispatch = false
	# EVERY round counts toward the level now, won or lost. Before this, round_in_level only
	# moved when need_to_increase_level had been set, which happened on a WIN — so a lost
	# round did not count at all and a level could be postponed forever but never failed.
	game.add_correct_or_mistake(1 if didwin else 0, 0 if didwin else 1)
	round_in_level += 1
	# The GAME is over (the last life lost, or the clock): the HUD's game-over banner is up, and no
	# round or level card belongs on top of it. The player is removed a moment after the hit that
	# ended the game, so this used to open "level not passed" over "Game Over".
	if (game.count_lives and game.lives_left <= 0) or (game.game_over_on_time_out and game.did_time_run_out()):
		return
	if round_in_level >= rounds_per_level:
		_finish_level()
		return
	if didwin:
		# (the board stays behind the card, as it does after a lost round; new_game() clears it. Cleared here, all of it vanished in
		# one frame and the card came up over bare ground -- 2026-12-26)
		game.show_game_popup(self, "Well done!", "Round %d\nof\nLevel %d\n\ncompleted" % [round_in_level, level])
	else:
		game.show_game_popup(self, "Oh no!", "Round %d\nof\nLevel %d\n\nnot completed" % [round_in_level, level])

# A level is `rounds_per_level` rounds, and it is PASSED on the share of them won.
func _finish_level() -> void:
	var need: int = LightsoutLevelConfig.pass_pct_for(level)
	var pct: int = game.session_pct_correct()
	var passed: bool = pct >= need
	var is_last: bool = level >= LightsoutLevelConfig.LEVELS.size()
	game.need_to_increase_level = passed and not is_last
	_rollback_score_on_next_level = not passed
	_level_is_over = true
	# No fanfare over a level that was not passed.
	MainGlobals.global_level_is_done(passed)
	game.emit_sig_level_is_done(passed, -1 if passed else _score_at_level_start)      # its record
	var textadd: String = "\n\nRounds won: %d of %d\nAccuracy: %d%%\n\n%s" % [
		game.corrects, rounds_per_level, pct, _progress_line(passed, need, is_last)]
	game.show_level_done_popup(self, "", "", level, textadd, passed)

# What the player gets next, in words. An accuracy figure alone does not say whether they are
# moving on, which is the only thing they want to know at that moment.
func _progress_line(passed: bool, need: int, is_last: bool) -> String:
	if not passed:
		return "You need to win at least %d%% of the rounds to pass to the next level." % need
	if is_last:
		return "Level passed. This is the top level: the next one is a step harder."
	return "Level passed. On to level %d." % (level + 1)

# Counting the rounds is level_is_done's job now; this only acts on the gate's verdict, and
# only at a level boundary.
func _advance_if_needed() -> void:
	if game == null:
		return
	if _level_is_over:
		_level_is_over = false
		round_in_level = 0
		# A replay has to be a FRESH attempt: the gate reads these, so a retry that inherited
		# the losses which failed the level could not pass it even played perfectly.
		game.corrects = 0
		game.mistakes = 0
		# The failed level's points go back HERE, on Continue, so the summary card was still
		# read against the score the player had while playing it.
		if _rollback_score_on_next_level:
			_rollback_score_on_next_level = false
			game.score = _score_at_level_start
		_score_at_level_start = game.score
		if game.need_to_increase_level:
			level += 1
			game.add_life()
	_apply_level()

func _apply_level() -> void:
	if game == null:
		return
	var cfg: Dictionary = game.endless_cfg(LightsoutLevelConfig.LEVELS[min(level, LightsoutLevelConfig.LEVELS.size()) - 1], LightsoutLevelConfig.LEVELS, LightsoutLevelConfig.ENDLESS)
	# How many rounds this level is judged over — the gate reads it, so it has to come from the
	# config rather than staying at whatever the member was initialised to.
	rounds_per_level = int(cfg.get("rounds", rounds_per_level))
	var s: int = cfg.get("board_size", 9)
	game.max_board_size = Vector2i(s, s)
	game.forced_board_size = game.max_board_size
	num_bomb_agents_to_add = cfg.get("num_bombs", 2)
	time_between_dispatches_ms = cfg.get("dispatch_ms", 5000)
	num_more_packets = 0
	max_speed_scale = 1.0
	# MainGlobals.screen_size already stops above the app's button bar; GenericGameUtil's own
	# buttons_height (40) took it off a second time, costing the board rows it had room for
	game.buttons_height = 0
	game.init_sizes_odd()     # odd sides: every edge ends in dock bays

func add_player_at(p: Vector2i, direction: int):
	if player != null:
		player.queue_free()
	player = player_scene.instantiate()
	add_child(player)
	player.reset()
	player.direction = direction
	player.board_pos = p
	player.speed_scale = rng.randf_range(0.8, max_speed_scale)
	# player.player_pressed.connect(on_agent_pressed)
	player.sig_is_really_moving.connect(on_player_is_really_moving)
	board[p.y][p.x].has_agent = true
	# agent.hit.connect(on_agent_hit)
	player.remove_player.connect(on_player_remove_player)
	player.set_pos(game.board_to_px(p), direction)
	var sender = find_closest_target(p)
	var receiver = find_farthest_target(p)

	var color = Color(0.1,0.5,0.99) #game.next_color()
	var transaction_id = transaction_ids[next_transaction_id_idx]
	next_transaction_id_idx = (next_transaction_id_idx + 1) % transaction_ids.size()
	receiver.set_receiver(true, color, transaction_id)
	sender.set_sender(true, color, transaction_id)
	player.transaction_id = transaction_id
	player.set_color(color)

func add_player():
	var shuffled_idx = range(0, agent_start_positions.size())
	var ntries_center: int = 3
	for i in range(ntries_center):
		shuffled_idx.shuffle()
		var idx = shuffled_idx[0]
		var p = agent_start_positions[idx]
		if i == ntries_center-1 or abs(p.x - game.board_size.x/2) <= 2 or abs(p.y - game.board_size.y/2) <= 2:
			var dir = agent_start_directions[idx]
			add_player_at(p, dir)
			return

var time_last_dispatch = -10000
var pos_last_dispatch = Vector2i(-1,-1)
func _on_agent_dispatch_timer_timeout() -> void:
	if start_dispatch and game.playing and not game.paused():
		var tm = MainGlobals.timems()
		if tm - time_last_dispatch >= time_between_dispatches_ms:
			time_last_dispatch = tm
			var p
			var dir
			var got_p = false
			var shuffled_idx = range(0, agent_start_positions.size())
			shuffled_idx.shuffle()
			for idx in shuffled_idx:
				if start_dispatch and game.playing and not game.paused():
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
				else:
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

func on_player_remove_player(arrived: bool):		
	if player != null:
		player.queue_free()
		player = null
	level_is_done(arrived)
	# MainGlobals.do_after(2, func(): level_is_done(true))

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
		var d_p_to_a = (a1.board_pos - player.board_pos).length()
		if d_p_to_a < 0.5:
			turn_lights_on()
			a1.mark_hit()
			if game.tutorial_mode:
				# Same reason as the bomb: player.mark_hit() starts an animation whose callback
				# FREES the player, stranding whatever step is waiting on them.
				game.tutorial_notify("hit_agent")
				return
			# always from the start: the explosion rings for seconds, and guarded by "if not already
			# playing", a hit soon after another (the last of a run into bombs) made no sound at all
			game.play_sound("explosion")
			game.record_count("hit_obstacle")
			game.record_trial({"outcome": "obstacle"})
			collision.emit()
			player.mark_hit()
			return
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
							collision.emit()

# func activate_transaction(transaction_id):
# 	var receiver = null
# 	var sender = null
# 	for t in targets:
# 		if t.transaction_id == transaction_id:
# 			if t.is_receiver:
# 				receiver = t
# 			if t.is_sender:
# 				sender = t
# 	if receiver:
# 		receiver.flash()
# 	if sender:
# 		sender.flash()
# 	for agent in agents:
# 		if agent != null and agent.transaction_id == transaction_id:
# 			agent.is_moving = true
# 			if not game.is_sound_playing("motor"):
# 				game.play_sound("motor")
# 			break

# func on_agent_pressed(transaction_id, _agent_board_pos):
# 	activate_transaction(transaction_id)

# func on_clicked_target(target_id, _target_board_pos):
# 	var target = null
# 	for t in targets:
# 		if t.id == target_id:
# 			target = t
# 			break
# 	if target:
# 		activate_transaction(target.transaction_id)

const PATHS_DARK: Color = Color(0.50, 0.56, 0.70)     # the paths with the lights off
# the mine with the lanterns out: the tunnels dim LESS than the rock, so they stay readable on a phone
# (at 0.42 / 0.40 the two were nearly the same and the tunnels all but vanished on a phone's screen)
const PATHS_DARK_MINE: Color = Color(0.86, 0.82, 0.80)     # (0.62 measured 1.7 on a phone)
const ROCK_DARK_MINE: Color = Color(0.26, 0.25, 0.25)
var _dim_tw: Tween = null

func _set_path_tone(k: float) -> void:
	var dark: Color = PATHS_DARK_MINE if LightsG.look == LightsoutLevelConfig.LOOK_MINE else PATHS_DARK
	var c: Color = Color.WHITE.lerp(dark, k)
	for pipe in pipes:
		if is_instance_valid(pipe):
			pipe.set_modulate(c)
	# in the mine the ROCK goes dark with the tunnels (left lit, it stood brighter than the tunnels)
	if _rock != null:
		_rock.modulate = Color.WHITE.lerp(ROCK_DARK_MINE, k)

# WHAT STANDS ON THE BOARD GOES WITH THE LIGHT (2026-12-26): it sinks into the dark in a moment; all of it used to vanish in one frame
const THINGS_GO_S: float = 0.18

func _set_things_seen(k: float) -> void:
	for thing: Variant in targets + doors + agents:
		if is_instance_valid(thing):
			(thing as CanvasItem).modulate.a = k if k > 0.0 else 1.0
			(thing as CanvasItem).visible = k > 0.0

func turn_lights_off():
	time_to_hide = 0
	# THE STONES LOSE THEIR LIGHT (2026-11-12): they fade over half a second to a dim, cold moonlight
	# tone and stay solid. They used to turn 70% see-through at once, which only let the dark lawn
	# show through the flagstones.
	if _dim_tw != null and _dim_tw.is_valid():
		_dim_tw.kill()
	_dim_tw = create_tween()
	_dim_tw.tween_method(_set_path_tone, 0.0, 1.0, 0.5)
	_dim_tw.parallel().tween_method(_set_things_seen, 1.0, 0.0, THINGS_GO_S)
	for empty in empties:
		empty.set_modulate(Color(1,1,1,0.3))
	_lamps_on(false)
	lights_are_off = true

func show_clue():
	game.tutorial_notify("clue_used")
	turn_lights_on()
	MainGlobals.do_after(0.1, turn_lights_off)
	update_score.emit(-1)

func turn_lights_on():
	lights_are_off = false
	time_to_hide = 0
	if _dim_tw != null and _dim_tw.is_valid():
		_dim_tw.kill()
	_set_things_seen(1.0)
	_set_path_tone(0.0)                  # at once: a clue's flash is a tenth of a second
	for empty in empties:
		empty.set_modulate(Color(1,1,1,1))
	_lamps_on(true)

func on_time_over():
	turn_lights_on()

func on_lives_depleted():
	turn_lights_on()

# --- tutorial staging -------------------------------------------------------

# Put the lights out on the coach's word rather than on the 5-second timer.
func tutorial_lights_out() -> void:
	tutorial_hold_lights = false
	if not lights_are_off:
		_start_playing()

# True once the player has walked into a bomb during this lesson, so the coach can say so instead
# of leaving them to wonder why nothing happened.
func tutorial_bomb_was_hit() -> bool:
	return not _tutorial_bombs_hit.is_empty()

func tutorial_lights_are_off() -> bool:
	return lights_are_off

# --- things for the coach to point at (all in SCREEN coordinates) -----------

func _screen_of(n) -> Vector2:
	if n == null or not is_instance_valid(n):
		return Vector2.ZERO
	return (n as Node2D).get_global_transform_with_canvas().origin

func tutorial_player_pos() -> Vector2:
	return _screen_of(player)

func tutorial_has_player() -> bool:
	return player != null and is_instance_valid(player)

# The one target this run is FOR: the receiver carrying the player's transaction.
func tutorial_goal_target():
	if player == null or not is_instance_valid(player):
		return null
	for t in targets:
		if is_instance_valid(t) and t.is_receiver and t.transaction_id == player.transaction_id:
			return t
	return null

func tutorial_goal_pos() -> Vector2:
	return _screen_of(tutorial_goal_target())

# One bomb for the coach to point at, rather than describing them: the one most nearly level with the player or with the target, so that the three
# leave a free band for the caption (the nearest to the player lay at a height of its own, and the caption covered one of the three). Kept once picked.
func tutorial_bomb_pos() -> Vector2:
	if _shown_bomb != null and is_instance_valid(_shown_bomb):
		return _screen_of(_shown_bomb)
	_shown_bomb = null
	var goal: Variant = tutorial_goal_target()
	if goal == null:
		return Vector2.ZERO
	var best: float = INF
	for t in targets:
		if not is_instance_valid(t) or not t.is_bomb:
			continue
		var off: float = minf(absf(t.board_pos.y - player.board_pos.y), absf(t.board_pos.y - goal.board_pos.y))
		off += 0.01 * Vector2(t.board_pos - player.board_pos).length()
		if off < best:
			best = off
			_shown_bomb = t
	return _screen_of(_shown_bomb)

func tutorial_has_bomb() -> bool:
	return tutorial_bomb_pos() != Vector2.ZERO

func tutorial_bottom_button(node_name: String) -> Control:
	var b = get_tree().root.find_child(node_name, true, false)
	return b if b is Control and (b as Control).is_visible_in_tree() else null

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
	var field: Control = GrassField.fit(self, get_node_or_null("TextureRect") as CanvasItem, game, 15, null,
		LightsG.look == LightsoutLevelConfig.LOOK_MINE)
	if field == null:
		return
	if LightsG.look == LightsoutLevelConfig.LOOK_MINE:
		# THE MINE: solid rock where the lawn was (mine_rock.gdshader), over the same area
		field.visible = false
		field.modulate = Color.WHITE
		if _rock == null:
			_rock = ColorRect.new()
			_rock.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var m: ShaderMaterial = ShaderMaterial.new()
			m.shader = preload("res://lightsout/scripts/mine_rock.gdshader")
			_rock.material = m
			add_child(_rock)
		move_child(_rock, field.get_index() + 1)
		_rock.position = field.position
		_rock.size = field.size
		_rock.show()
	else:
		# (the theme can be switched in the menu: the lawn comes back and the rock goes)
		field.visible = true
		if _rock != null:
			_rock.hide()
		field.modulate = NIGHT_LAWN      # (the things on the lawn are drawn under it, so they darken too)

# A GARDEN AT NIGHT (2026-11-12): the shared daytime lawn, tinted dark and cool -- moonlight -- with the
# garden's bushes and trees on it (LawnScatter's garden mode), pale flagstone paths (pipe.gd,
# garden_path.gdshader) and a few GARDEN LAMPS beside them that glow while the lights are on and go out
# with them (_place_lamps, GardenLamp). It was the vehicle games' asphalt road on the daytime lawn.
const NIGHT_LAWN: Color = Color(0.40, 0.50, 0.62)
var _rock: ColorRect = null          # the mine's rock (LOOK_MINE)
const LAMP_EVERY: int = 28           # about one lamp per this many lawn cells
var _lamps: Array = []

func _place_lamps() -> void:
	for l in _lamps:
		if is_instance_valid(l):
			l.queue_free()
	_lamps.clear()
	var lamp_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	lamp_rng.seed = 7000 + game.board_size.x * 31 + game.board_size.y
	# lawn cells beside a path (not a dock, not on the board's edge), far apart from each other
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
	spots.shuffle()
	var want: int = maxi(2, (game.board_size.x * game.board_size.y) / LAMP_EVERY / 2)
	var taken: Array = []
	for sp in spots:
		if taken.size() >= want:
			break
		var near: bool = false
		for t in taken:
			if ((t as Vector2i) - (sp as Vector2i)).length() < 4.5:
				near = true
				break
		if near:
			continue
		taken.append(sp)
		var lamp: GardenLamp = GardenLamp.new()
		lamp.position = game.board_to_px(sp)
		lamp.phase = lamp_rng.randf() * TAU
		lamp.mine = LightsG.look == LightsoutLevelConfig.LOOK_MINE
		add_child(lamp)
		_lamps.append(lamp)

func _lamps_on(on: bool) -> void:
	for l in _lamps:
		if is_instance_valid(l):
			(l as GardenLamp).set_on(on)

# A garden lamp, seen from above: a dark post with a lantern on it and, while it is lit, a warm pool of
# light round it that spills onto the path, breathing a little. It goes out over half a second when the
# lights go off and is lit at once when they come back (a clue's flash included).
# In the mine it is a miner's LANTERN hung on the rock beside the tunnel: the same, warmer, and FLICKERING.
class GardenLamp extends Node2D:
	var phase: float = 0.0
	var mine: bool = false
	var _light: float = 1.0
	var _tw: Tween = null
	var _glow: Node2D = null
	func _ready() -> void:
		z_index = 2
		# the pool of light, ADDED to what is under it, so it lights the path and the lawn round it
		_glow = Node2D.new()
		var m: CanvasItemMaterial = CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_glow.material = m
		_glow.show_behind_parent = true
		_glow.draw.connect(_draw_glow)
		add_child(_glow)
	# ONE SMOOTH RADIAL GRADIENT (2026-11-12): it was eight stacked circles, which showed as rings.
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
	func _draw_glow() -> void:
		if _light <= 0.01:
			return
		var breath: float = 1.0 + 0.05 * sin(phase * 1.7)
		var glow_c: Color = Color(0.55, 0.40, 0.18, 0.75 * _light)
		if mine:
			# a flame's flicker: two quick wobbles and a slower one, never quite still
			breath = 1.0 + 0.06 * sin(phase * 9.0) * sin(phase * 2.3) + 0.04 * sin(phase * 17.0 + 1.0)
			glow_c = Color(0.65, 0.38, 0.12, 0.95 * _light)
		# (stronger and wider than the first gradient's 0.40 / 0.50 over 48 px, which was too weak)
		var r: float = 56.0 * breath
		_glow.draw_texture_rect(_pool_tex(), Rect2(-r, -r, 2.0 * r, 2.0 * r), false, glow_c)
	func set_on(on: bool) -> void:
		if _tw != null and _tw.is_valid():
			_tw.kill()
		if on:
			_light = 1.0
		else:
			_tw = create_tween()
			_tw.tween_property(self, "_light", 0.0, 0.5)
	func _process(delta: float) -> void:
		phase += delta
		queue_redraw()
		_glow.queue_redraw()
	func _draw() -> void:
		# (no shadow: the lamp IS the light here -- a shadow off to one side, as the other drawings
		# have, made no sense on it)
		draw_circle(Vector2.ZERO, 8.0, Color(0.12, 0.12, 0.14))              # the lantern's dark frame
		var glass: Color = Color(0.30, 0.28, 0.25).lerp(Color(1.0, 0.86, 0.55), _light)
		draw_circle(Vector2.ZERO, 5.5, glass)
		for k in 4:                                                          # the frame's four bars
			var a: float = PI * 0.25 + PI * 0.5 * float(k)
			draw_line(Vector2.from_angle(a) * 2.0, Vector2.from_angle(a) * 6.5, Color(0.12, 0.12, 0.14), 1.5)
		if _light > 0.01:
			draw_circle(Vector2(-1.5, -1.5), 1.8, Color(1, 1, 1, 0.85 * _light))
