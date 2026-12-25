extends CanvasLayer

var game: GenericGameUtil

class OneCell:
	var ispipe: bool = false
	var has_agent: bool = false
	var istarget: bool = false
	
var times_to_answer: Array = []
var _round_start_ms: float = 0.0

var halt: bool = false
var start_dispatch: bool = false
var time_between_dispatches_ms = 5000
var board: Array
var ntargets: int = 7
var agents = []
var targets = []
var target_positions = []
var target_lobbies = []
var pipes = []
var empties = []
var agent_positions = []
var num_more_packets = 0
var time_started_level = 0
var level: int = 1
var player

# --- tutorial staging (all inert outside tutorial_mode) ---------------------
# The coach decides when the camera drops onto the truck, so the memorisation window is not a
# 5-second timer running under a caption the player is still reading.
var tutorial_hold_camera: bool = false
var tutorial_hud: Node = null
var _tutorial_countdown_running: bool = false
var _tutorial_countdown_seen: bool = false

@export var player_scene: PackedScene = load("res://delemfp/scenes/player.tscn")
@export var pipe_scene: PackedScene = load("res://delemfp/scenes/pipe.tscn")
@export var empty_scene: PackedScene = load("res://delemfp/scenes/empty_space.tscn")
@export var agent_scene: PackedScene = load("res://delemfp/scenes/agent.tscn")
@export var target_scene: PackedScene = load("res://delemfp/scenes/target.tscn")

# Made for this game (devtools/make_action_sounds.py): a soft two-tone bell for a new delivery, a
# thud and a ding for one delivered. The engine recording stays. They replaced a heavy bell,
# an arcade coin.
var dispatch_audio = preload("res://art/sounds/delemfp_call.ogg")
var delivery_audio = preload("res://art/sounds/delemfp_deliver.ogg")
# the ambient, still called "motor" in code: a night road: cars sweeping past, crickets (devtools/make_ambient_sounds.py; it was a
# stock engine recording)
var motor_audio: AudioStream = preload("res://art/sounds/delemfp_ambient.ogg")

signal game_over(didwin:bool)
signal started_playing
signal new_packet_message(text, isdispatch)
signal show_reminder(text)
signal sig_level_is_done(didwin:bool)

# A round is one board. The level is `rounds_per_level` of them, from the level's config.
var rounds_per_level: int = 5
var round_in_level: int = 0
signal update_score_time(add_score, add_time)

func _ready() -> void:
	game = DelemfpG.game
	DelemfpG.freeze = true
	game.sig_time_over.connect(on_time_over)
	level = DelemfpG.starting_level
	increase_difficulty(false)	
	player = player_scene.instantiate()
	add_child(player)

	game.add_sound(self, "motor", motor_audio, true)
	game.set_sound_volume("motor", -6.0)

	game.add_sound(self, "dispatch", dispatch_audio, false)
	game.add_sound(self, "delivery", delivery_audio, false)

	MainGlobals.sig_level_done_popup_closed.connect(_on_level_done_popup_closed)
	_fit_ground_to_board()
	
func new_game(from_scratch: bool):
	if from_scratch:
		level = DelemfpG.starting_level
		round_in_level = 0
	if game.tutorial_mode:
		_tutorial_setup()
	time_to_start_camera = -1
	increase_difficulty(false)
	halt = false
	time_last_dispatch = -10000
	player.reset()
	create_board()
	time_started_level = MainGlobals.timems()
	started_playing.emit()
	if game.tutorial_mode:
		tutorial_dispatch_now()
	if not game.tutorial_mode:
		BE.upsert_game_state("Delemfp", 
			{"state":"new","level": level, "num_packets": DelemfpG.num_packets})

func _input(event):
	if MainGlobals.ignore_keyboard_actions:
		return
	if event.is_action_pressed("reminder") or event.is_action_pressed("clue"):
		display_reminder()
	elif event.is_action_pressed("stop"):
		if game.playing and start_dispatch:
			halt_or_resume()
	elif event.is_action_pressed("zoom"):
		update_score_time.emit(-2, -10)
		zoom_unzoom()
	elif event.is_action_pressed("mainmenu") and not MainGlobals.is_screen_visible("main_menu"):
		game.stop_sound("motor")		
	elif !DelemfpG.freeze:
		if event.is_action_pressed("right") or event.is_action_pressed("ui_right"):
			move_dir(0)
		elif event.is_action_pressed("down") or event.is_action_pressed("ui_down"):
			move_dir(1)
		elif event.is_action_pressed("left") or event.is_action_pressed("ui_left"):
			move_dir(2)
		elif event.is_action_pressed("up") or event.is_action_pressed("ui_up"):
			move_dir(3)
	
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
	
func add_target(p, id):
	board[p.y][p.x].istarget = true
	var target = target_scene.instantiate()
	target.position = game.board_to_px(p)
	target.set_id(id)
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
	target_lobbies.append(q)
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
	DelemfpG.settle_look()          # the theme, or for Random a pick for this board
	_fit_ground_to_board()
	start_dispatch = false
	DelemfpG.freeze = true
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
	for c in targets:
		c.queue_free()
	for c in empties:
		c.queue_free()
	pipes.clear()
	empties.clear()
	agents.clear()
	targets.clear()
	target_positions.clear()
	target_lobbies.clear()
	agent_positions.clear()
	add_pipe(player.board_pos)
	# drawn as a DOCK cell by its neighbors' curbs and rims (scripts/road_corners.gd): the depot
	# stands on it, and the road runs square up under it like every other dock
	board[player.board_pos.y][player.board_pos.x].set_meta("under_dock", true)
	var rng = RandomNumberGenerator.new()
	var wall = rng.randi_range(0,3)
	for i in ntargets:
		var target_pos = Vector2i.ZERO
		var added_target = false
		while not added_target:
			if wall == 0 or wall == 2:
				for _i in 20:
					target_pos = Vector2i(int(wall / 2)*(game.board_size.x-1), \
						rng.randi_range(2, game.board_size.y-3) & ~1)
					if dist_from_array(target_pos, target_positions) > 1 and \
						!game.is_corner(target_pos):
						added_target = true
						break
			elif wall == 1:
				for _i in 20:
					target_pos = Vector2i(rng.randi_range(2, game.board_size.x-3) & ~1, \
						game.board_size.y-1)
					if dist_from_array(target_pos, target_positions) > 1 and \
						!game.is_corner(target_pos):
						added_target = true
						break
			else:
				for _i in 20:
					target_pos = Vector2i(rng.randi_range(2, game.board_size.x-3) & ~1, 0)
					if dist_from_array(target_pos, target_positions) > 1 and \
						(target_pos - player.board_pos).length() > 3 and \
						!game.is_corner(target_pos):
						added_target = true
						break
			wall = (wall + 1) % 4
		var lobby_pos = add_target(target_pos, i+1)
				
		var from = player.board_pos		
		var to = lobby_pos
		var done = false
		var count = 0
		var q
		var p
		from += Vector2i(0,1)
		add_pipe(from)
		from += Vector2i(0,1)
		add_pipe(from)
		var stack = [from]
		p = from
		while not done and count < 50000:
			count += 1
			var add_idx = rng.randi_range(0,3)
			var add_v = game.DirArray[add_idx]
			q = p + add_v
			var qidx = stack.find(q)
			if qidx >= 0:
				while stack.size() > qidx+1:	# remove loop
					stack.pop_back()
				p = q
			elif game.in_board(q, 2) and \
				(q.x % 2 == 0 or q.y % 2 == 0):# and \
				#(not game.on_border(q, 2) or q == to):
				stack.push_back(q)
				p = q
				if abs((q-to).length() - 1) < 1e-03:
					done = true
		if done:
			for ppos in stack:
				if !board[ppos.y][ppos.x].ispipe:
					add_pipe(ppos)				
	
	for row in game.board_size.y:
		for col in game.board_size.x:
			if !board[row][col].ispipe:
				add_empty(Vector2i(col,row))

	var mx = roundi(game.board_size.x/2)
	var my = roundi(game.board_size.y/2)
	for row in range(1,my+1):
		for col in range(-mx, game.board_size.x + mx + 1):
			add_empty(Vector2i(col,-row))
			add_empty(Vector2i(col,game.board_size.y+row-1))
	for row in range(-my, game.board_size.y + my + 1):
		for col in range(1,mx+1):
			add_empty(Vector2i(-col,row))
			add_empty(Vector2i(game.board_size.x+col-1,row))
	
	show_hide_walls()
	LawnScatter.scatter(self, board, game, 11)     # a few small things on the lawn
	_place_weather()                # streetlights at night, rain in the rain

	for pipe in pipes:
		pipe.set_rot(board)
		if pipe.board_pos == player.board_pos:
			pipe.hide_surface()     # the depot stands on it
				
	for _i in DelemfpG.num_agents:
		# var p = game.get_agent_start_pos()
		var p = game.get_player_start_pos() + Vector2i(0, 1)
		agent_positions.append(p)

	start_dispatch = true
	_bake_ground.call_deferred()

var time_to_start_camera: int = -1

func _process(_delta: float) -> void:
	if time_to_start_camera > 0 and MainGlobals.timems() >= time_to_start_camera:
		time_to_start_camera = -1
		create_camera()
	_tutorial_watch_countdown()

# Zoom in when the countdown the PLAYER can see reaches zero.
#
# MainGlobals.sig_global_countdown_finished cannot be used for this. Two HUDs listen to the global
# countdown: this game's, and the spare GenericGameHUD in the app root. The root's has no `game`
# reference, so its `if game and game.paused()` guard never fires and it keeps counting in real
# time under a tutorial caption — reaching zero, and emitting the finished signal, while the
# visible countdown is still frozen at 5. That is what zoomed the camera in mid-caption and then
# left the truck driving with the countdown still ticking down on screen.
#
# The visible label is the source of truth: the HUD hides it exactly when it hits zero.
func _tutorial_watch_countdown() -> void:
	if not _tutorial_countdown_running:
		return
	if tutorial_countdown_label() != null:
		_tutorial_countdown_seen = true
		return
	if not _tutorial_countdown_seen:
		return   # not shown yet; do not mistake "not started" for "finished"
	_tutorial_countdown_running = false
	halt = false
	if agent_cam == null:
		create_camera()

# AN ORDER ERROR (2026-12-03): the truck came to a stop it carries a packet for, but not the one due
# next. Nothing comes off -- the game's one rule -- and nothing used to be recorded either. Counted
# once per truck and stop (it stands beside the dock for a tick or two).
func _note_stop_visit(agent, stop_id: int) -> void:
	if not agent.body_ids.has(stop_id) or int(agent.body_ids[0]) == stop_id:
		return
	var key: String = "%d:%d" % [int(agent.get_instance_id()), stop_id]
	if _order_errors_seen.has(key):
		return
	_order_errors_seen[key] = true
	game.record_count("order_errors")
	game.record_trial({"kind": "out_of_order", "due": int(agent.body_ids[0]), "at": stop_id,
		"place": agent.body_ids.find(stop_id)})

var _order_errors_seen: Dictionary = {}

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

func add_agent_at(p: Vector2i, direction: int):
	var agent = agent_scene.instantiate()
	agent.direction = direction
	agent.board_pos = p
	var possibles = range(1, ntargets+1)
	possibles.shuffle()
	agent.body_ids = possibles.slice(0, mini(DelemfpG.num_packets + num_more_packets, DelemfpLevelConfig.MAX_ORDER))
	var text = "Deliver to " + ",".join(agent.body_ids)	
	new_packet_message.emit(text, true)
	add_child(agent)
	agents.append(agent)
	agent.set_pos(game.board_to_px(p), direction)
	# the truck starts coiled inside the depot above it and comes out of it, part by part
	agent.seed_in_dock(game.board_to_px(p) - Vector2(0.0, float(game.tile_size)), Vector2.DOWN)
	if not game.is_sound_playing("dispatch"):
		game.play_sound("dispatch")
	if not game.is_sound_playing("motor"):
		MainGlobals.do_after(0.5, func(): game.play_sound("motor", false))
	game.tutorial_notify("agent_dispatched")   # no-op outside tutorial mode
	if tutorial_hold_camera:
		# No 5-second countdown and no zoom yet: the coach shows the board, names the list, and
		# only then hands over the controls.
		return
	time_to_start_camera = MainGlobals.timems() + 5000
	MainGlobals.global_start_countdown(5)
	# once only: every dispatch reaches here, and connecting again errored
	if not MainGlobals.sig_global_countdown_finished.is_connected(_on_sig_global_countdown_finished):
		MainGlobals.sig_global_countdown_finished.connect(_on_sig_global_countdown_finished)
	# await MainGlobals.sleep(5)
	# create_camera()
	
func _on_sig_global_countdown_finished():
	halt = false

func display_reminder():
	game.tutorial_notify("reminder_shown")
	var text = ""
	for agent in agents:
		text += ",".join(agent.body_ids)# + "\n"
	text = text.strip_edges()
	show_reminder.emit(text)
		
func can_go_to(p):
	var cond = game.in_board(p) and board[p.y][p.x].ispipe
	cond = cond and !board[p.y][p.x].istarget
	#cond = cond and !board[p.y][p.x].has_agent
	cond = cond and p != player.board_pos
	return cond
	
func all_agents_done():
	if !game.playing:
		return false
	if agents.size() == 0:
		return false
	for agent in agents:
		if agent.body_ids.size() > 0:
			return false
	return true
	
var last_major_tick_ms = -10000.0
func tick():
	if game.level_is_done:
		return
	var t = MainGlobals.timems()
	if t - last_major_tick_ms < game.major_tick_time_ms * game.time_scale:
		return
	last_major_tick_ms = t
	if all_agents_done():
		if game.tutorial_mode:
			return
		level_is_done(true)
		return
	if DelemfpG.freeze:
		return
	for agent in agents:
		var p = agent.board_pos
		var adj_tar_id = get_adjacent_target_id(p)
		var _removed_body_part = false
		if adj_tar_id >= 0:
			_note_stop_visit(agent, adj_tar_id)
			_removed_body_part = agent.remove_body_if_first(adj_tar_id, game.board_to_px(_target_pos_of(adj_tar_id)), game.board_to_px(p))
			if _removed_body_part:
				game.play_sound("delivery")
				game.delivered_one()
				game.tutorial_notify("packet_delivered")
				game.record_count("deliveries")
				if agent.body_ids.is_empty():
					_record_answer_time()
			elif not agent.body_ids.is_empty():
				# Drove past a dock and nothing came off it: either it is not on the list at all,
				# or it is not first yet. The one rule of the game, seen from the wrong side.
				game.tutorial_notify("passed_dock")
		if !halt && game.in_board(p):
			var dir = next_agent_dir if next_agent_dir >= 0 else agent.direction
			var vdir = game.DirArray[dir]
			var q = p + vdir
			if !can_go_to(q) and next_agent_dir >= 0:
				dir = agent.direction
				vdir = game.DirArray[dir]
				q = p + vdir
			if !can_go_to(q):
				var nextdir1 = (dir + 1) % 4
				var nextvdir1 = game.DirArray[nextdir1]
				var q1 = p + nextvdir1
				var nextdir2 = (dir + 3) % 4
				var nextvdir2 = game.DirArray[nextdir2]
				var q2 = p + nextvdir2
				if can_go_to(q1) and !can_go_to(q2):
					q = q1
					dir = nextdir1
				elif can_go_to(q2) and !can_go_to(q1):
					q = q2
					dir = nextdir2
				else:
					break
			vdir = game.DirArray[dir]
			q = p + vdir
			if can_go_to(q):
				agent.direction = dir
				var new_agent_pos = game.board_to_px(q)
				var actual_tick_time = agent.set_target_pos(new_agent_pos)
				last_major_tick_ms = t + actual_tick_time - game.major_tick_time_ms * game.time_scale
				agent.board_pos = q
				board[q.y][q.x].has_agent = true
				board[p.y][p.x].has_agent = false
				if next_agent_dir == dir:
					next_agent_dir = -1

# The board cell of the target with this id (the dock a delivered cart goes into).
func _target_pos_of(target_id: int) -> Vector2i:
	for i in targets.size():
		if targets[i].id == target_id:
			return target_positions[i]
	return Vector2i.ZERO

func get_adjacent_target_id(q):
	for i in target_positions.size():
		var p = target_positions[i]
		var d = (p-q).length()
		if abs(d-1) < 1e-3:
			var target = targets[i]
			var target_id = target.id
			return target_id
	return -1
			
func level_is_done(didwin: bool):
	game.level_is_done = true
	game.stop_sound("motor")
	if game.tutorial_mode:
		# the lesson's yard is done: the coach has the last word. (The level card came up over the closing caption.)
		start_dispatch = false
		return
	BE.send_event("level_done", "Delemfp", {
		"level": level,
		"didwin": int(didwin),
		"num_packets": DelemfpG.num_packets
	})
	start_dispatch = false
	if agent_cam and agent_cam.enabled:
		agent_cam.enabled = false
		DelemfpG.freeze = true
	if didwin:
		# A round is one board; a LEVEL is `rounds_per_level` of them. Every won board used to
		# advance the level on its own, which made the `rounds` column in the config dead text and
		# meant the board grew under the player every single time they finished one.
		round_in_level += 1
		if round_in_level >= rounds_per_level:
			round_in_level = 0
			MainGlobals.global_level_is_done(true)
			game.emit_sig_level_is_done(true)      # its record
			if not MainGlobals.sig_level_done_popup_closed.is_connected(_on_level_done_popup_closed):
				MainGlobals.sig_level_done_popup_closed.connect(_on_level_done_popup_closed)
			game.show_level_done_popup(self, "","", level)
			increase_difficulty()
		else:
			if not MainGlobals.sig_game_popup_closed.is_connected(_on_game_popup_closed):
				MainGlobals.sig_game_popup_closed.connect(_on_game_popup_closed)
			game.show_game_popup(self, "Well done!", "Round %d\nof\nLevel %d\n\ncompleted" % [round_in_level, level])
	else:
		game_over.emit(false)

# sig_game_popup_closed is a GLOBAL signal — the instructions card closing reaches it too — so this
# only acts when a round is actually waiting on it.
func _on_game_popup_closed() -> void:
	if game.level_is_done:
		sig_level_is_done.emit(true)
	
func _on_level_done_popup_closed():
	sig_level_is_done.emit(true)

func increase_difficulty(increase=true):
	if increase:
		level += 1
	var cfg: Dictionary = game.endless_cfg(DelemfpLevelConfig.get_level(level), DelemfpLevelConfig.LEVELS, DelemfpLevelConfig.ENDLESS)
	var s: int = int(cfg["board_size"])
	game.max_board_size = Vector2i(s,s)
	num_more_packets = int(cfg["num_more_packets"])
	if not game.tutorial_mode:          # the tutorial keeps its own small yard of 4
		ntargets = int(cfg.get("docks", 7))
	rounds_per_level = int(cfg["rounds"])
	# MainGlobals.screen_size already stops above the app's button bar; GenericGameUtil's own
	# buttons_height (40) took it off a second time, costing the board rows it had room for
	game.buttons_height = 0
	game.init_sizes_odd()     # odd sides: the docks on every edge line up with the roads

var time_last_dispatch = -10000
func _on_agent_dispatch_timer_timeout() -> void:
	if start_dispatch and !game.paused():
		var tm = MainGlobals.timems()
		if tm - time_last_dispatch >= time_between_dispatches_ms and agents.size() < agent_positions.size():
			time_last_dispatch = tm
			var p = agent_positions[agents.size()]
			add_agent_at(p, 1)
			if agents.size() == agent_positions.size():
				start_dispatch = false

func halt_or_resume():
	halt = !halt

var next_agent_dir = -1
func move_dir(dir):
	if halt:
		return
	game.tutorial_notify("steered")
	next_agent_dir = dir
	if agents.size() > 0:
		var agent = agents[0]
		if abs(dir - agent.direction) == 2:
			last_major_tick_ms = 0
			tick()

var agent_cam = null
func create_camera():
	_round_start_ms = game.game_time
	if agents.size() == 0:
		return
	agent_cam = Camera2D.new()
	var agent = agents[0]
	agent.add_child(agent_cam)
	agent_cam.zoom = Vector2(2,2)
	agent_cam.position_smoothing_enabled = true
	agent_cam.position_smoothing_speed = 10
	DelemfpG.freeze = false
	game.tutorial_notify("zoomed_in")   # no-op outside tutorial mode

func zoom_unzoom():
	game.tutorial_notify("unzoomed")
	if agent_cam:
		if agent_cam.enabled:
			agent_cam.enabled = false
			DelemfpG.freeze = true
			# show_reminder.emit("")
			await MainGlobals.sleep(4)
			# show_reminder.emit("")
		DelemfpG.freeze = false
		if agent_cam:
			agent_cam.enabled = true

func on_time_over():
	game.stop_sound("motor")

# --- tutorial staging -------------------------------------------------------

func _tutorial_setup() -> void:
	# A smaller yard than the real level 1: four docks instead of seven, so the maze the player is
	# asked to read in one look is a yard rather than a wall of pipes.
	ntargets = 4
	tutorial_hold_camera = true

# _on_agent_dispatch_timer_timeout() only dispatches while the game is unpaused, and a coached
# tutorial is paused for every caption — so left to the timer the truck would not appear until the
# first step that hands control back, four captions after the coach starts pointing at it.
func tutorial_dispatch_now() -> void:
	if not agents.is_empty() or agent_positions.is_empty():
		return
	add_agent_at(agent_positions[0], 1)
	start_dispatch = false

# Run the real dispatch sequence: whole map and delivery order visible, a five-second countdown,
# and only when it reaches zero does the camera drop onto the truck and the controls unlock. The
# HUD's countdown timer skips a tick while game.paused(), so a caption holds it frozen at 5 — which
# is how the coach can point at it and explain it before it starts running.
#
# The camera is taken off the countdown-finished signal rather than off `time_to_start_camera`,
# whose wall-clock comparison in _process is NOT pause-aware and would zoom in mid-caption.
func tutorial_start_countdown() -> void:
	_tutorial_countdown_running = true
	_tutorial_countdown_seen = false
	MainGlobals.global_start_countdown(5)

# --- step timing, for steps that demonstrate themselves if the player cannot ----------------
# A tutorial step must never be a dead end. These two are the only ones that depend on a control
# OUTSIDE the game's own scene (the app's bottom bar), which is the one thing a game's tutorial
# cannot fully account for. If the press does not come, the coach performs it instead and the
# lesson still lands — the player sees what the button does and the tutorial moves on.
var _tutorial_step_started_ms: int = 0

func tutorial_mark_step() -> void:
	_tutorial_step_started_ms = MainGlobals.timems()

func tutorial_step_elapsed_sec() -> float:
	return float(MainGlobals.timems() - _tutorial_step_started_ms) / 1000.0

# End a zoom-out immediately instead of waiting out zoom_unzoom()'s 4-second sleep.
#
# That sleep holds DelemfpG.freeze true — movement is refused while zoomed out, by design. A step
# that says "now steer" can arrive inside those 4 seconds, and then the controls genuinely do
# nothing for a moment, which is exactly what a player reads as a broken game. The coroutine will
# set both of these again when it resumes; doing it early is harmless.
func tutorial_end_zoom_out() -> void:
	if agent_cam != null and is_instance_valid(agent_cam):
		agent_cam.enabled = true
	DelemfpG.freeze = false

# Park the truck. Between the zoom and the "take it to dock N" step the game is UNPAUSED (those
# steps wait on a button press), so the truck would drive off on its own — and if it happened to
# roll past the right dock it would deliver a packet the coach was not waiting for. The runner
# holds one pending event, so a delivery spent there is a delivery the last step waits for forever.
# `halt` is the game's own mechanism for this: it stops the truck and blocks move_dir.
func tutorial_hold_truck(hold: bool) -> void:
	halt = hold

# --- things for the coach to point at (all in SCREEN coordinates) -----------

func tutorial_agent():
	for a in agents:
		if is_instance_valid(a):
			return a
	return null

func tutorial_agent_pos() -> Vector2:
	var a = tutorial_agent()
	if a == null:
		return Vector2.ZERO
	return (a as Node2D).get_global_transform_with_canvas().origin

# The dock number the truck must visit NEXT — the head of the queue, and the only one that will
# accept anything.
# Skips ids that are mid-removal, for the same reason tutorial_packets_left() subtracts them:
# body_ids does not shrink until final_remove_body runs from a tween callback ~0.5s after the
# delivery. Reading body_ids[0] in that window names the dock the player has JUST served, so the
# coach sent them back to the one they had already done.
func tutorial_next_dock_id() -> int:
	var a = tutorial_agent()
	if a == null:
		return -1
	for id in a.body_ids:
		if not (id in a._pending_remove_ids):
			return int(id)
	return -1

# body_ids does NOT shrink when a packet is delivered: remove_body() starts a shrink tween and the
# id is only dropped in final_remove_body, ~0.5s later from the tween callback. Reading the raw
# size right after a delivery therefore still counts the packet just handed over — which is how the
# coach came to say "one down, 2 to go" on a two-packet run. _pending_remove_ids holds exactly the
# ones in flight.
func tutorial_packets_left() -> int:
	var a = tutorial_agent()
	if a == null:
		return 0
	return maxi(0, a.body_ids.size() - a._pending_remove_ids.size())

func tutorial_dock_pos(dock_id: int) -> Vector2:
	for i in targets.size():
		if is_instance_valid(targets[i]) and int(targets[i].id) == dock_id:
			return (targets[i] as Node2D).get_global_transform_with_canvas().origin
	return Vector2.ZERO

func tutorial_next_dock_pos() -> Vector2:
	return tutorial_dock_pos(tutorial_next_dock_id())

# All the docks at once, for "these are the loading docks".
func tutorial_all_docks_rect() -> Rect2:
	var res: Rect2 = Rect2()
	for t in targets:
		if not is_instance_valid(t):
			continue
		var c: Vector2 = (t as Node2D).get_global_transform_with_canvas().origin
		var r: Rect2 = Rect2(c - Vector2(26, 26), Vector2(52, 52))
		res = r if res.size.x <= 0.0 else res.merge(r)
	return res

# A button on the app's bottom bar, so the coach can point at the control it is talking about
# rather than describing where it is. Lives in the root scene, not in this game's tree.
func tutorial_bottom_button(node_name: String) -> Control:
	var b = get_tree().root.find_child(node_name, true, false)
	return b if b is Control and (b as Control).is_visible_in_tree() else null

# The big number the countdown draws, so the coach can point at it instead of describing where it
# is. Lives in the shared HUD, not in this game's tree.
func tutorial_countdown_label() -> Control:
	if tutorial_hud == null or not is_instance_valid(tutorial_hud):
		return null
	var lbl = tutorial_hud.get_node_or_null("CountdownLabel")
	return lbl if lbl is Control and (lbl as Control).is_visible_in_tree() else null

func tutorial_hide_dispatch() -> void:
	var lbl = tutorial_dispatch_label()
	if lbl != null:
		lbl.hide()

# WHERE THE ORDER LINE GOES (2026-12-09; the user: on a small board the order, at the screen's top, was too far from
# the board to be noticed): just above the board's top edge as the whole board is shown at a dispatch (no camera yet),
# in screen units; the HUD keeps it under the counters. -1 while zoomed onto the truck (the board's edge is off screen).
func dispatch_line_y() -> float:
	if agent_cam != null and is_instance_valid(agent_cam) and agent_cam.enabled:
		return -1.0
	var t: float = float(game.tile_size)
	var top_world: Vector2 = game.board_to_px(Vector2i(0, 0)) - Vector2(t, t) * 0.5
	var top_screen: Vector2 = get_final_transform() * top_world
	return top_screen.y - DISPATCH_LINE_H - 8.0

const DISPATCH_LINE_H: float = 50.0

# The HUD line the dispatcher wrote the order on ("Deliver to 3,1"). Set by main.start_tutorial;
# the level has no HUD of its own.
func tutorial_dispatch_label() -> Control:
	if tutorial_hud == null or not is_instance_valid(tutorial_hud):
		return null
	var lbl = tutorial_hud.get_node_or_null("Dispatch")
	return lbl if lbl is Control and (lbl as Control).is_visible_in_tree() else null

# THE ROADS, DRAWN ONCE (2026-12-24): tile by tile, with their curbs and rounded corners, they were ~1,300 draws a frame. The
# camera follows the truck, so they are kept as world tiles (scripts/still_ground.gd bake_world), made as it nears them.
var _still: StillGround = null
var _still_home: Node2D = null           # the pictures hang beside it, in the board's own space

func _bake_ground() -> void:
	if not is_inside_tree():
		return
	if _still == null or not is_instance_valid(_still):
		_still = StillGround.attach(self)
		_still_home = Node2D.new()
		add_child(_still_home)
	var nodes: Array = [_still_home]
	var area: Rect2 = Rect2()
	for e: Variant in empties:
		if is_instance_valid(e):
			nodes.append(e)
	for pipe: Variant in pipes:
		if is_instance_valid(pipe):
			nodes.append_array(pipe.still_parts())
			var cell: Rect2 = Rect2((pipe as Node2D).position, Vector2.ZERO).grow(float(game.tile_size))
			area = cell if not area.has_area() else area.merge(cell)
	_still.bake_world(nodes, area, 400.0)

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
	var field: Control = GrassField.fit(get_node_or_null("BgLayer"), get_node_or_null("BgLayer/TextureRect") as CanvasItem, game, 11)
	_tint_lawn(field)

# --- THE THEME: night and rain (2026-11-12) ----------------------------------------------------------
# DelemfpLevelConfig.THEMES. The lawn is tinted for the hour and the weather (_fit_ground_to_board), the asphalt has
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
	if DelemfpG.look == DelemfpLevelConfig.LOOK_NIGHT:
		_place_streetlights()
	elif DelemfpG.look == DelemfpLevelConfig.LOOK_RAIN:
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
	if DelemfpG.look == DelemfpLevelConfig.LOOK_NIGHT:
		field.modulate = NIGHT_LAWN
	elif DelemfpG.look == DelemfpLevelConfig.LOOK_RAIN:
		field.modulate = RAIN_LAWN
	else:
		field.modulate = Color.WHITE
