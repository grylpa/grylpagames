extends CanvasLayer

enum Dirs {right=0,down=1,left=2,up=3}
const DirArray = [Vector2i(1,0), Vector2i(0,1), Vector2i(-1,0), Vector2i(0,-1)]

var rng = RandomNumberGenerator.new()		

var game: GenericGameUtil

class OneCell:
	var ispipe := false
	var has_agent := false
	var room_id := -1
	var color_idx := -1
	var color = null
	var pipe = null
	var agent = null
	var is_corridor = false
	var is_field = false
	var is_outside = false

	func clear():
		ispipe = false
		has_agent = false
		room_id = -1
		color_idx = -1
		color = null
		pipe = null
		agent = null
		is_corridor = false
		is_field = false
		is_outside = false

	func is_fillable() -> bool:
		return ispipe && !has_agent && pipe.can_fill()

	var fences:Array: get = get_fences

	func get_fences() -> Array:
		return pipe.fences if pipe != null else [false,false,false,false]
	
var times_to_answer := []
# var _round_start_ms := 0
var _dist_to_scare := 2

var _cfg: Dictionary = {}
var board: Array
var agents = []
var pipes = []
var empties = []
var outsides = []
var farm_openings = []
var farm_openings_outside = []
var agent_start_positions = []
var agent_start_directions = []
var time_started_level_ms = 0
var time_increased_difficulty_ms = 0
var level: int = 0
var num_more_packets = 0
var num_rooms := 4
var player = null
# MORE THAN ONE DOG (2026-11-13): a level may have up to three ("dogs" in level_config.gd, default 1).
# `player` is the dog being handled at the moment -- every per-dog step sets it and loops over `players`
# -- and between those it is the first dog (the keyboard's, and the tutorial's). A swipe goes to the dog
# nearest where it starts (_on_path_drawn).
var players: Array = []
const MAX_DOGS: int = 3
const SWIPE_REACH_MANY: float = 4.0     # with several dogs, a swipe further than this from all of them is ignored
# the ACTIVE dog: the one the keyboard drives -- the last one swiped, or picked with TAB (Space stops
# it). Marked by a gold contour (beast_art.gd) when there is more than one.
var active_dog: int = 0

func _active_dog():
	if players.is_empty():
		return null
	return players[clampi(active_dog, 0, players.size() - 1)]

func set_active_dog(i: int) -> void:
	if players.is_empty():
		return
	active_dog = posmod(i, players.size())
	for k in players.size():
		if is_instance_valid(players[k]):
			players[k].active = players.size() > 1 and k == active_dog
	player = _active_dog()
var player_max_speed_scale = 1.7
var agent_max_speed_scale = 1.0
var time_to_hide := 0
var play_start_sound := true
var pct_sheep_to_add := 0.3
var num_bricks_per_room := 2
var num_bricks_in_farm := 4
var MAX_POSSIBLE_ROOMS := 1
var MAX_COLORS_TO_USE := 12
var last_level_was_a_win := true

# The size of the flock when the level began. The gate is the share of it still inside at the end,
# so it has to be measured once the board exists and not inferred from the config: pct_sheep fills
# each room by AREA, and how many that comes to depends on the maze that was generated.
var _sheep_at_level_start: int = 0
# What the score was when this level began; a level that misses the gate goes back to it.
var _score_at_level_start: int = 0
var _rollback_score_on_next_level: bool = false
var in_answring_mode := false
@export var pipe_scene: PackedScene = load("res://wolves/scenes/pipe.tscn")
@export var empty_scene: PackedScene = load("res://wolves/scenes/empty_space.tscn")
@export var agent_scene: PackedScene = load("res://wolves/scenes/agent.tscn")
@export var player_scene: PackedScene = load("res://wolves/scenes/player.tscn")

var ambient_audio := preload("res://art/sounds/wolves_ambient.ogg")
# the sheepdog trotting: paw pats in pairs and a collar tag (devtools/make_action_sounds.py; was a
# Kenney grass footstep)
var feet_audio: AudioStream = preload("res://art/sounds/wolves_steps.ogg")
# `start` is a shepherd's two-note whistle (devtools/make_action_sounds.py; it was a click).
var start_audio := preload("res://art/sounds/wolves_start.ogg")

var sheep_audios := [
	preload("res://wolves/art/audio/freesound_community-sheep-2-106164.mp3"),
	preload("res://wolves/art/audio/freesound_community-sheep-3-89230.mp3"),
	preload("res://wolves/art/audio/stu9-sheep-352668.mp3"),
	preload("res://wolves/art/audio/universfield-sheep-122256.mp3"),
]

var dog_audios := [
	preload("res://wolves/art/audio/dragon-studio-dog-bark-382732.mp3"),
	preload("res://wolves/art/audio/dragon-studio-free-dog-bark-419014.mp3"),
]

var wolf_audios := [
	preload("res://wolves/art/audio/dragon-studio-spooky-wolf-howl-410547.mp3"),
	preload("res://wolves/art/audio/freesound_community-wolf-howl-6310.mp3"),
	preload("res://wolves/art/audio/dragon-studio-wolf-howl-2-359870.mp3"),
]

signal started_playing
signal sig_level_is_done(didwin:bool)
signal update_score(score:int)

func _ready() -> void:
	game = WolvesG.game
	game.sig_time_over.connect(on_time_over)
	game.sig_lives_depleted.connect(on_lives_depleted)
	level = WolvesG.starting_level
	_apply_level()

	game.add_sound(self, "ambient", ambient_audio, true)
	game.set_sound_volume("ambient", -6.0)
	game.add_sound(self, "feet", feet_audio, true)
	game.add_sound(self, "start", start_audio)

	game.add_sound(self, "sheep", sheep_audios)
	game.add_sound(self, "bark", dog_audios)
	game.add_sound(self, "wolf", wolf_audios)

	MAX_COLORS_TO_USE = min(MAX_COLORS_TO_USE, game.colors.size())
	if not MainGlobals.sig_game_popup_closed.is_connected(_on_game_popup_closed):
		MainGlobals.sig_game_popup_closed.connect(_on_game_popup_closed)
	if not MainGlobals.sig_level_done_popup_closed.is_connected(_on_level_done_popup_closed):
		MainGlobals.sig_level_done_popup_closed.connect(_on_level_done_popup_closed)
	MainGlobals.sig_path_drawn.connect(_on_path_drawn)  
	_fit_ground_to_board()
	
func reset():
	_dogs_running = 0
	time_to_hide = 0
	play_start_sound = true

	for d in players:
		if is_instance_valid(d):
			d.queue_free()
	players.clear()
	player = null
	# player_cam = null

	if game_cam != null:
		game_cam.queue_free()
		game_cam = null

	for c in pipes:
		c.queue_free()
	for c in agents:
		c.queue_free()
	for c in empties:
		c.queue_free()
	pipes.clear()
	empties.clear()
	agents.clear()

	agent_start_positions = []
	agent_start_directions = []
	time_started_level_ms = 0
	num_more_packets = 0

func new_game(from_scratch=true):
	reset()
	$BuildingLabel.hide()
	if from_scratch:
		level = WolvesG.starting_level
		game.time_scale = 0.5

	# The failed level's points go back HERE, on Continue, so the summary card was still read
	# against the score the player had while playing it.
	if _rollback_score_on_next_level:
		_rollback_score_on_next_level = false
		game.score = _score_at_level_start
	_score_at_level_start = game.score
	_advance_if_needed()
	game.level_label_changed("Level %d" % level)
	_load_cfg()
	game.need_to_increase_level = false
	in_answring_mode = false
	$TextureRect.modulate = Color(0.7,0.6,0.3,1)
	create_board()
	time_started_level_ms = MainGlobals.timems()
	time_increased_difficulty_ms = time_started_level_ms
	started_playing.emit()
	BE.upsert_game_state("Wolves",
		{"state":"new","level": level})

func bcell(p:Vector2i, margin=0) -> OneCell:
	if !game.in_board(p, margin):
		return null
	else:
		return board[p.y][p.x]

func _input(event) -> void:
	if MainGlobals.ignore_keyboard_actions:
		return
	if event.is_action_pressed("new_board"):
		# Not during a tutorial: there N restarts the lesson (main.gd), and docking a point for it
		# would be penalising the coach's own board.
		if not game.tutorial_mode:
			update_score.emit(-1)
	# elif event.is_action_pressed("clue"):
	# 	show_clue()
	elif event.is_action_pressed("right") or event.is_action_pressed("ui_right"):
		move_dir(0)
	elif event.is_action_pressed("down") or event.is_action_pressed("ui_down"):
		move_dir(1)
	elif event.is_action_pressed("left") or event.is_action_pressed("ui_left"):
		move_dir(2)
	elif event.is_action_pressed("up") or event.is_action_pressed("ui_up"):
		move_dir(3)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		# TAB switches the active dog (the one the arrows drive); Space stays STOP, as it always was
		if players.size() > 1:
			set_active_dog(active_dog + 1)
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("stop"):
		if player != null:
			player.path.clear()
			if player.is_moving:
				player.need_to_stop = true

func move_dir(dir):
	if player == null:
		return
	if !player.reached_target_pos and player.direction == dir:
	# if player.velocity.length() > 1e-3 and player.direction == dir:
		return
	player.path.clear()
	player.need_to_move = true
	player.need_to_stop = false
	if !game.level_is_ready:
		return
	player.next_dir = dir
	player.is_moving = true
	if abs(dir - player.direction) == 2:
		player.last_major_tick_ms = 0
		tick(true)

func _start_playing():
	if play_start_sound:
		play_start_sound = false
		game.play_sound("start")
		game.play_sound("ambient")
		for d in players:
			if is_instance_valid(d):
				d.play()

var time_to_remove_compund_fence:float = 0
var time_to_remove_farm_fence:float = 0
var time_to_next_wolf:float = 0
var time_to_play_wolf:float = 0

func _process(_delta: float) -> void:
	if player != null and !player.was_hit:
		if time_to_hide > 0 and MainGlobals.timems() >= time_to_hide:
			_start_playing()

	if game.playing and game.level_is_ready:
		var now = game.game_time
		if now >= time_to_remove_compund_fence:
			if rooms.size() > 0 and remove_one_compund_fence(rooms[0]):
				var interval = _cfg.get("compund_fence_interval", 5000)
				time_to_remove_compund_fence = now + interval + rng.randi_range(-500, 500)

		if now >= time_to_remove_farm_fence:
			if remove_one_farm_fence():
				var interval = _cfg.get("farm_fence_interval", 8000)
				time_to_remove_farm_fence = now + interval + rng.randi_range(-500, 500)

		if now >= time_to_next_wolf:			
			var interval = _cfg.get("wolves_interval", 8000)
			time_to_next_wolf = now + interval + rng.randi_range(-500, 500)
			dispatch_new_wolf()
		
		if now >= time_to_play_wolf:
			if time_to_play_wolf > 1:
				game.play_sound("wolf")
			time_to_play_wolf = now + 10000 + rng.randi_range(-3000,3000)
	
func add_pipe(p, room_id := -1):
	var cell = board[p.y][p.x]	
	if cell.ispipe:
		if room_id >= 0:
			cell.room_id = room_id
		return
	cell.ispipe = true
	var pipe = pipe_scene.instantiate()
	cell.pipe = pipe
	pipe.board_pos = p
	pipe.position = game.board_to_px(p)
	cell.room_id = room_id
	if room_id >= 0:
		board[p.y][p.x].color_idx = _cfg.get("color_idx",-1)
		board[p.y][p.x].color = _cfg.get("color",null)
	add_child(pipe)
	pipes.append(pipe)
	pipe.pipe_pressed.connect(_on_pipe_pressed)

func _on_pipe_pressed(_board_pos):
	pass		

func add_empty(p):
	var e = empty_scene.instantiate()
	e.board_pos = p
	e.position = game.board_to_px(p)
	add_child(e)
	empties.append(e)

func dist_from_agents_and_player(p):
	var d = dist_from_agents(p)
	return min(d, dist_to_player(p))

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
	_redraw_fences()

# THE FENCES (2026-11-12): wooden POST-AND-RAIL, drawn from the cells' fence flags -- a post at each end of
# every fenced edge, two rails between, lit from the top left on a soft shadow. A piece that BREAKS
# (_note_broken, from the two remove_*_fence functions) is a FALLEN piece of fence -- the openings are the
# game, where sheep get out and wolves get in. The pen's fence is white. They were thin dotted yellow bars on the cells next to the fence.
var _fence_node: Node2D = null
var _broken: Array = []          # [edge middle, along, out] of every broken piece on this board
const FENCE_DIRS: Array = [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]

func _note_broken(p: Vector2i, dir: int) -> void:
	var t: float = float(game.tile_size)
	var n: Vector2 = FENCE_DIRS[dir]
	var c = bcell(p)
	_broken.append([game.board_to_px(p) + n * t * 0.5, Vector2(-n.y, n.x), n, c != null and c.room_id >= 0])

func _redraw_fences() -> void:
	if _fence_node == null or not is_instance_valid(_fence_node):
		_fence_node = Node2D.new()
		# ABOVE the tiles, below the animals (z 10): made once, so on a rebuilt board (after a level, or
		# "Oh no!") the new tiles came after it in the tree and were drawn over the fences
		_fence_node.z_index = 1
		_fence_node.draw.connect(_draw_fences.bind(_fence_node))
		add_child(_fence_node)
	_fence_node.queue_redraw()

const HEAP: GDScript = preload("res://scripts/shape_heap.gd")      # (460 draws a frame, now one)

func _draw_fences(node: Node2D) -> void:
	var t: float = float(game.tile_size)
	var heap: RefCounted = HEAP.new()
	var seen: Dictionary = {}
	var edges: Array = []
	for y in board.size():
		for x in board[y].size():
			var cell = board[y][x]
			if cell == null or not cell.ispipe or cell.pipe == null:
				continue
			for dir in 4:
				if not cell.pipe.fences[dir]:
					continue
				var n: Vector2 = FENCE_DIRS[dir]
				var mid: Vector2 = game.board_to_px(Vector2i(x, y)) + n * t * 0.5
				var key: Vector2i = Vector2i(roundi(mid.x * 2.0), roundi(mid.y * 2.0))
				if seen.has(key):
					continue
				seen[key] = true
				edges.append([mid, Vector2(-n.y, n.x), cell.room_id >= 0])
	var wood: Color = Color(0.56, 0.40, 0.24)
	var wood_l: Color = Color(0.72, 0.55, 0.34)
	var wood_d: Color = Color(0.34, 0.23, 0.13)
	var sh: Color = Color(0, 0, 0, 0.30)
	var so: Vector2 = Vector2(2.5, 3.5)
	# shadows first, then the rails, then the posts over them
	for e: Array in edges:
		var a: Vector2 = Vector2(e[0]) + Vector2(e[1]) * t * 0.5
		var b: Vector2 = Vector2(e[0]) - Vector2(e[1]) * t * 0.5
		heap.draw_line(a + so, b + so, sh, 5.0)
	# the PEN's fence is painted WHITE (natural wood on its brown earth all but vanished); the farm's is wood
	for e2: Array in edges:
		var along: Vector2 = e2[1]
		var acr: Vector2 = Vector2(-along.y, along.x)
		var a2: Vector2 = Vector2(e2[0]) + along * t * 0.5
		var b2: Vector2 = Vector2(e2[0]) - along * t * 0.5
		var pen: bool = e2[2]
		for off in [-1.9, 1.9]:
			heap.draw_line(a2 + acr * off, b2 + acr * off, Color(0.55, 0.53, 0.50) if pen else wood_d, 3.2)
			heap.draw_line(a2 + acr * off - Vector2(0.4, 0.5), b2 + acr * off - Vector2(0.4, 0.5), Color(0.96, 0.95, 0.92) if pen else wood_l, 1.6 if pen else 1.2)
	for e3: Array in edges:
		var pen2: bool = e3[2]
		for sgn in [1.0, -1.0]:
			var pc: Vector2 = Vector2(e3[0]) + Vector2(e3[1]) * t * 0.5 * sgn
			heap.draw_rect(Rect2(pc - Vector2(3.5, 3.5) + so, Vector2(7, 7)), sh)
			heap.draw_rect(Rect2(pc - Vector2(3.5, 3.5), Vector2(7, 7)), Color(0.90, 0.89, 0.86) if pen2 else wood)
			heap.draw_rect(Rect2(pc - Vector2(3.5, 3.5), Vector2(7, 2)), Color(1.0, 1.0, 0.98) if pen2 else wood_l)
			heap.draw_rect(Rect2(pc - Vector2(3.5, 3.5), Vector2(7, 7)), wood_d, false, 1.0)
	# every OPENING is a piece of FENCE THAT HAS FALLEN DOWN: nothing stands between its posts -- not even a
	# stub on a post -- and two broken pieces lie loose in the grass, off the line and CLEAR OF BOTH POSTS.
	# Any wood that met a post read as a small gate standing open; rails laid tidy along the line read worse. The pen's are white.
	for bk: Array in _broken:
		var m: Vector2 = bk[0]
		var al: Vector2 = bk[1]
		var out_v: Vector2 = bk[2]
		var pen3: bool = bk[3] if bk.size() > 3 else false
		var top: Color = Color(0.82, 0.81, 0.78) if pen3 else wood_l.darkened(0.12)
		var body: Color = Color(0.50, 0.49, 0.46) if pen3 else wood_d
		for sgn2 in [1.0, -1.0]:
			var pc2: Vector2 = m + al * t * 0.5 * sgn2
			heap.draw_rect(Rect2(pc2 - Vector2(3.5, 3.5) + so, Vector2(7, 7)), sh)
			heap.draw_rect(Rect2(pc2 - Vector2(3.5, 3.5), Vector2(7, 7)), Color(0.90, 0.89, 0.86) if pen3 else wood)
			heap.draw_rect(Rect2(pc2 - Vector2(3.5, 3.5), Vector2(7, 7)), wood_d, false, 1.0)
		var h: float = fposmod(sin(m.x * 0.13 + m.y * 0.71) * 43758.5453, 1.0)
		var flip: float = 1.0 if h > 0.5 else -1.0
		# [center along the gap, off the line, angle, half length] -- ends stay 9+ units from the posts
		var pieces: Array = [[-0.12, 8.0, 0.30, 0.15], [0.16, -7.5, -0.40, 0.12]]
		for pd: Array in pieces:
			var c0: Vector2 = m + al * t * float(pd[0]) * flip + out_v * float(pd[1]) * flip
			var dirv: Vector2 = al.rotated(float(pd[2]) + (h - 0.5) * 0.3)
			var e0: Vector2 = c0 - dirv * t * float(pd[3])
			var e1: Vector2 = c0 + dirv * t * float(pd[3])
			heap.draw_line(e0 + Vector2(1.0, 1.5), e1 + Vector2(1.0, 1.5), Color(0, 0, 0, 0.28), 3.4)
			heap.draw_line(e0, e1, body, 3.0)
			heap.draw_line(e0 - Vector2(0.3, 0.4), e1 - Vector2(0.3, 0.4), top, 1.0)
			var sv: Vector2 = Vector2(-dirv.y, dirv.x)
			heap.draw_line(e1, e1 + dirv * 3.0 + sv * 1.3, body, 1.2)
			heap.draw_line(e1, e1 + dirv * 2.2 - sv * 1.2, body, 1.0)
	heap.send(node)

var board_margin = 3

#region create_rooms

func _carve_room(pos: Vector2i, sz: Vector2i, room_id:int) -> void:
	for y in range(pos.y, pos.y + sz.y):
		for x in range(pos.x, pos.x + sz.x):
			var p := Vector2i(x,y)
			add_pipe(p, room_id)
			var c = bcell(p)
			if x == pos.x:
				c.pipe.fences[2] = true
				room_outsizes.append(p + Vector2i(-1,0))
			if y == pos.y + sz.y-1:
				c.pipe.fences[1] = true
				room_outsizes.append(p + Vector2i(0,1))
			if x == pos.x + sz.x-1:
				c.pipe.fences[0] = true
				room_outsizes.append(p + Vector2i(1,0))
			if y == pos.y:
				c.pipe.fences[3] = true
				room_outsizes.append(p + Vector2i(0,-1))
	room_outsizes.append(Vector2i(pos.x-1,pos.y-1))
	room_outsizes.append(Vector2i(pos.x-1,pos.y+sz.y))
	room_outsizes.append(Vector2i(pos.x+sz.x,pos.y-1))
	room_outsizes.append(Vector2i(pos.x+sz.x,pos.y+sz.y))

var rooms:Array[Rect2i] = []
var rooms_checked_connections = {}
var visited_rooms = {}
var answered_rooms = {}
var room_outsizes:Array[Vector2i] = []

func did_visit_all_rooms() -> bool:
	for rid in rooms.size():
		if not visited_rooms.has(rid):
			return false
	return true

func create_rooms(_nrooms := 4, margin := 5, RD := 5, _PAD := 3) -> void:
	# RD: how "spread" placements can be around an anchor (bigger = looser)
	# PAD: minimum gap between rooms (1 = one tile gap; 0 = can touch)
	var center = game.board_size / 2

	rooms.clear()
	room_outsizes.clear()
	rooms_checked_connections.clear()
	visited_rooms.clear()
	answered_rooms.clear()

	var w0 = _cfg.get("w", 9)
	var h0 = _cfg.get("h", w0)
	var p0 = center - Vector2i(w0 / 2, h0 / 2)

	# Clamp room 0 into bounds
	p0.x = clamp(p0.x, margin, game.board_size.x - margin - w0)
	p0.y = clamp(p0.y, margin, game.board_size.y - margin - h0)

	var next_room_id = 0
	rooms.append(Rect2i(p0, Vector2i(w0, h0)))
	_carve_room(p0, Vector2i(w0, h0), next_room_id)

	next_room_id += 1

	RD = clamp(RD, 2, 5)

	#region create more rooms
	# for k in range(1, nrooms):
	# 	var placed = false

	# 	for attempt in range(900):
	# 		var rw = (rng.randi_range(room_min_size, room_max_size) | 1)
	# 		var rh = (rng.randi_range(room_min_size, room_max_size) | 1)
	# 		var rsize = Vector2i(rw, rh)

	# 		# --- Pick an anchor room to cluster around ---
	# 		# Early attempts prefer lower IDs (usually nearer center); later attempts allow any
	# 		var anchor_idx = 0
	# 		if rooms.size() > 1:
	# 			if attempt < 350:
	# 				anchor_idx = rng.randi_range(0, min(rooms.size() - 1, 1))
	# 			elif attempt < 700:
	# 				anchor_idx = rng.randi_range(0, min(rooms.size() - 1, 2))
	# 			else:
	# 				anchor_idx = rng.randi_range(0, rooms.size() - 1)

	# 		var anchor = rooms[anchor_idx]
	# 		var apos: Vector2i = anchor.position
	# 		var asz: Vector2i = anchor.size

	# 		# --- Place near a side of the anchor, with small jitter ---
	# 		var side = rng.randi_range(0, 3) # 0=up,1=right,2=down,3=left

	# 		# Gap keeps rooms close; PAD prevents touching
	# 		var gap = PAD + rng.randi_range(0, RD)

	# 		var rpos = Vector2i.ZERO
	# 		if side == 0: # above
	# 			rpos.x = (apos.x + asz.x / 2) - rsize.x / 2 + rng.randi_range(-RD, RD)
	# 			rpos.y = apos.y - gap - rsize.y
	# 		elif side == 2: # below
	# 			rpos.x = (apos.x + asz.x / 2) - rsize.x / 2 + rng.randi_range(-RD, RD)
	# 			rpos.y = apos.y + asz.y + gap
	# 		elif side == 1: # right
	# 			rpos.x = apos.x + asz.x + gap
	# 			rpos.y = (apos.y + asz.y / 2) - rsize.y / 2 + rng.randi_range(-RD, RD)
	# 		else: # left
	# 			rpos.x = apos.x - gap - rsize.x
	# 			rpos.y = (apos.y + asz.y / 2) - rsize.y / 2 + rng.randi_range(-RD, RD)

	# 		# Clamp into bounds
	# 		rpos.x = clamp(rpos.x, margin, game.board_size.x - margin - rsize.x)
	# 		rpos.y = clamp(rpos.y, margin, game.board_size.y - margin - rsize.y)

	# 		if not game.rect_in_board(rpos, rsize, margin):
	# 			continue

	# 		# Enforce minimal spacing (PAD), not big RD
	# 		var ok = true
	# 		for r in rooms:
	# 			if Rect2i(rpos, rsize).grow(PAD).intersects(r.grow(PAD)):
	# 				ok = false
	# 				break
	# 		if not ok:
	# 			continue

	# 		rooms.append(Rect2i(rpos, rsize))
	# 		_carve_room(rpos, rsize, next_room_id)
	# 		next_room_id += 1

	# 		placed = true
	# 		break

	# 	if not placed:
	# 		break
	#endregion create more rooms

#endregion create_rooms

var farm_borders:Array = [[],[],[],[]]

func clear_board_array():
	if board.size() == game.board_size.y and board[0].size() == game.board_size.x:
		for y in game.board_size.y:
			for x in game.board_size.x:
				board[y][x].clear()
	else:
		board.clear()
		for row_index in game.board_size.y:
			var row: Array[OneCell]
			row.resize(game.board_size.x)
			for col_index in game.board_size.x:
				row[col_index] = OneCell.new()
			board.append(row)

func create_board() -> void:
	_broken.clear()
	_fit_ground_to_board()
	clear_board_array()

	zoom_camera(false)

	time_to_remove_compund_fence = game.game_time + 2000
	time_to_remove_farm_fence = game.game_time + 10000
	# the wolves' clocks too: game_time starts again at 0 on a new board, and these were left from the last
	# one -- after a lost level ("Oh no!") the next wolf was due 37 s into the replay (2026-11-13)
	time_to_next_wolf = game.game_time
	time_to_play_wolf = game.game_time + 10000

	create_rooms(num_rooms, board_margin)
	
	outsides = []
	farm_openings = []
	farm_openings_outside = []
	farm_borders = [[],[],[],[]]
	for y in range(board_margin,game.board_size.y-board_margin):
		for x in range(board_margin,game.board_size.x-board_margin):
			var p = Vector2i(x,y)
			var c = bcell(p)
			if !c.ispipe:
				c.is_field = true
				add_pipe(Vector2i(x,y), -1)
				if x == board_margin:
					c.pipe.fences[2] = true
					farm_borders[2].append(p)
					outsides.append(Vector2i(x-1,y))
				if y == game.board_size.y-board_margin - 1:
					c.pipe.fences[1] = true
					farm_borders[1].append(p)
					outsides.append(Vector2i(x,y+1))
				if x == game.board_size.x-board_margin - 1:
					c.pipe.fences[0] = true
					farm_borders[0].append(p)
					outsides.append(Vector2i(x+1,y))
				if y == board_margin:
					c.pipe.fences[3] = true
					farm_borders[3].append(p)
					outsides.append(Vector2i(x,y-1))
	outsides.append(Vector2i(board_margin-1,board_margin-1))
	outsides.append(Vector2i(game.board_size.x-board_margin,board_margin-1))
	outsides.append(Vector2i(board_margin-1,game.board_size.y-board_margin))
	outsides.append(Vector2i(game.board_size.x-board_margin,game.board_size.y-board_margin))
		
	for p in outsides:
		bcell(p).is_outside = true
		if !bcell(p).pipe:
			add_pipe(p, -1)
			bcell(p).pipe.modulate = Color(1,0,0,0)

	for p in outsides + room_outsizes:
		if !bcell(p).ispipe:
			add_pipe(p, -1)
			bcell(p).pipe.modulate = Color(1,0,0,0)
		add_empty(p)

	# for y in board_margin-1:
	# 	for x in game.board_size.x:
	# 		if !board[y][x].ispipe:
	# 			add_pipe(Vector2i(x,y), -1)
	# 		if !board[game.board_size.y-y-1][x].ispipe:
	# 			add_pipe(Vector2i(x,game.board_size.y-y-1), -1)
	# for y in game.board_size.y:
	# 	for x in board_margin-1:
	# 		if !board[y][x].ispipe:
	# 			add_pipe(Vector2i(x,y), -1)
	# 		if !board[y][game.board_size.x-x-1].ispipe:
	# 			add_pipe(Vector2i(game.board_size.x-x-1,y), -1)


	# 		if !board[y][x].ispipe || board[y][x].is_field || board[y][x].is_outside:
	# 			if !board[y][x].ispipe:
	# 				add_pipe(Vector2i(x,y), -1)
	# 				# board[y][x].pipe.modulate = Color(1,0,0,0.4)
	# 			add_empty(Vector2i(x,y))
				
	show_hide_walls()
				
	for pipe in pipes:
		pipe.set_rot(board)

	await get_tree().process_frame
	await get_tree().process_frame

	add_player()
	# zoom_camera(true)
	# zoom_camera(false)

	add_bricks()
	add_sheep()
	# Measured HERE, not in new_game(): create_board() awaits, so a caller that does not await it
	# reaches its next line while the flock is still empty.
	_sheep_at_level_start = get_num_sheep_left()

	$BuildingLabel.hide()
	game.level_is_ready = true	
	_start_playing()
	MainGlobals.draw_path_mode = true
	if game.tutorial_mode:
		_tutorial_setup()

# A route the dog could ACTUALLY walk, in screen coordinates, for the tutorial's drag demo.
#
# The first version drew a hand-written zig-zag of fixed offsets from the dog. It was wrong twice
# over: it took no account of the board, so it happily pointed straight through the farm fence, and
# being three equal straight segments it looked nothing like a finger drag. This asks the game's
# own pathfinder for a real route to a real reachable cell, so what is demonstrated is a route the
# dog would genuinely take.
func tutorial_demo_route() -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	if player == null or not is_instance_valid(player):
		return out
	var start: Vector2i = player.board_pos
	# Prefer a destination that is off both axes, so the route bends instead of running ruler
	# straight — a straight line does not read as something a finger drew.
	var best: Array = []
	for radius in [4, 3, 5, 2]:
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if absi(dx) + absi(dy) != radius or dx == 0 or dy == 0:
					continue
				var q: Vector2i = start + Vector2i(dx, dy)
				var c: OneCell = bcell(q)
				if c == null or not c.ispipe or c.has_agent:
					continue
				var path: Array = game.astar(start, q,
					Callable(self, "calc_cost_to_move_player_to"), 0, start)
				if path.size() >= 3:
					best = path
					break
			if not best.is_empty():
				break
		if not best.is_empty():
			break
	if best.is_empty():
		return out
	# Board cells -> world pixels -> SCREEN. Everything on the board shares the player's parent
	# space, so the player's own canvas transform converts all of them.
	var to_screen: Transform2D = player.get_global_transform_with_canvas() \
		* player.get_global_transform().affine_inverse()
	for cell in best:
		out.append(to_screen * game.board_to_px(cell))
	return _smoothed_demo(out)

# Round the corners off, so the trail curves the way a finger does rather than turning square
# corners on the grid.
func _smoothed_demo(pts: PackedVector2Array) -> PackedVector2Array:
	if pts.size() < 3:
		return pts
	var out: PackedVector2Array = PackedVector2Array()
	out.append(pts[0])
	for i in range(1, pts.size() - 1):
		var a: Vector2 = pts[i - 1]
		var b: Vector2 = pts[i]
		var c: Vector2 = pts[i + 1]
		out.append(a.lerp(b, 0.75))
		out.append(b.lerp(c, 0.25))
	out.append(pts[pts.size() - 1])
	return out

# The tutorial asks the player to startle a stray back into the compound, so there has to BE a
# stray. At the start of a level every sheep is still safely inside and the fence has only just
# begun to fail, which would leave the player staring at an intact flock waiting for one to
# wander out. Move a single sheep onto the open field so the lesson has a subject.
func _tutorial_setup() -> void:
	for agent in agents:
		if agent.agent_type != 0 or agent.was_removed:
			continue
		var spot: Vector2i = _tutorial_field_spot(agent.board_pos)
		if spot.x < 0:
			continue
		var from: OneCell = bcell(agent.board_pos)
		if from != null:
			from.has_agent = false
			from.agent = null
		agent.board_pos = spot
		agent.position = game.board_to_px(spot)
		agent.path.clear()
		var to: OneCell = bcell(spot)
		to.has_agent = true
		to.agent = agent
		return

# An empty, walkable field cell OUTSIDE any room, as near the sheep's own pen as possible so the
# stray reads as "one got out here" rather than as a sheep teleported across the map.
func _tutorial_field_spot(near: Vector2i) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var best_d: int = 1 << 30
	for y in board.size():
		for x in board[y].size():
			var c: OneCell = board[y][x]
			if c == null or not c.is_field or c.room_id >= 0 or c.has_agent:
				continue
			if not c.is_fillable():
				continue
			var d: int = (Vector2i(x, y) - near).length_squared()
			if d < best_d:
				best_d = d
				best = Vector2i(x, y)
	return best

func close_to_corridor(p:Vector2i, dist:int):
	for add_r in range(-dist,dist+1):
		for add_c in range(-dist,dist+1):
			var q = p + Vector2i(add_c,add_r)
			if game.in_board(q) and board[q.y][q.x].is_corridor:
				return true
	return false

func add_bricks():
	var brick0 = game.rng.randi_range(0,2)
	for r in rooms:
		brick0 += 1
		var p:Vector2i
		for nb in range(num_bricks_per_room):
			p = MainGlobals.pick_one_cell(r.position.x+1, r.position.y+1, r.end.x-2, r.end.y-2, 
				func(x,y):
					var cell = board[y][x]
					if cell.is_fillable(): 
						var d_to_player = dist_to_player(Vector2i(x,y))
						var d_to_agents = dist_from_agents(Vector2i(x,y))
						if d_to_player >= 1 and d_to_agents >= 1:
							return true
					return false)

			if p.x >= 0:
				var cell = board[p.y][p.x]
				cell.pipe.has_brick = brick0
				cell.pipe.set_rot(board)
	
	brick0 += 1
	for nb in range(num_bricks_in_farm):
		var p = MainGlobals.pick_one_cell(board_margin + 2, board_margin + 2, game.board_size.x - board_margin - 2, game.board_size.y - board_margin - 2,
			func(x,y):
				var cell = board[y][x]
				if cell.is_fillable() and cell.is_field and !adjacent_to_room(Vector2i(x,y)): 
					var d_to_player = dist_to_player(Vector2i(x,y))
					var d_to_agents = dist_from_agents(Vector2i(x,y))
					if d_to_player >= 1 and d_to_agents >= 1:
						return true
				return false)

		if p.x >= 0:
			var cell = board[p.y][p.x]
			cell.pipe.has_brick = brick0
			cell.pipe.set_rot(board)

func adjacent_to_room(p: Vector2i) -> bool:
	for dir in DirArray:
		var q = p + dir
		if game.in_board(q) and bcell(q).room_id >= 0:
			return true
	return false
	
# var player_cam = null
var game_cam = null

func zoom_camera(zoom_in: bool):
	# var current_cam_scale = player_cam.zoom.x if player_cam != null else 1.0

	game.zoomed_in = zoom_in
	for pipe in pipes:
		pipe.set_rot(board)

	if zoom_in:
		pass
		# var player_camscale = game.get_tiles_in_screen_width() / float(room_max_size+2)
		# if player_cam != null:
		# 	player_cam.zoom = Vector2(player_camscale,player_camscale)
		# 	player_cam.enabled = true
		# 	if game_cam != null:
		# 		game_cam.enabled = false
		# 	return
		# else:
		# 	create_player_camera(player_camscale)
	else:
		var game_camscale = min(game.get_tiles_in_screen_width() / float(game.board_size.x-4), game.get_tiles_in_screen_height() / float(game.board_size.y-5))
		# on a phone: the farm and a cell and a half all round it, where the wolves walk (the ring just
		# outside the fence) -- the tall board fitted as above left only half a cell above and below
		if MainGlobals.is_mobile():
			var farm_w: float = float(game.board_size.x - 2 * board_margin)
			var farm_h: float = float(game.board_size.y - 2 * board_margin)
			game_camscale = min(game.get_tiles_in_screen_width() / (farm_w + 3.0), game.get_tiles_in_screen_height() / (farm_h + 3.0))
		var game_center = game.get_viewport_center()# game.board_to_px(game.get_board_center())# - Vector2(game.tile_size / 2,game.tile_size / 2)
		if !MainGlobals.is_mobile():
			game_center -= Vector2(0,30)		# to account for level # label
		if game_cam != null:
			game_cam.zoom = Vector2(game_camscale,game_camscale)
			game_cam.position = game_center
			game_cam.enabled = true
			# if player_cam != null:
			# 	player_cam.enabled = false
		else:
			create_game_camera(game_camscale, game_center)
		# the lawn has to reach as far as the zoomed-out camera sees, down behind the button bar
		_fit_ground_to_board()
		_bake_ground.call_deferred()
	

# THE LAWN IS ONE PICTURE (2026-12-06; the author: "all games need to be fast on phones, too, and certainly on intels"):
# the lawn (GrassField: a quarter of a million blades and more, and what lies on it) and the woods round the farm never changes while a board is
# played, but was drawn again every frame -- 8.4 ms of 19 of GPU time a frame on a laptop's Intel graphics. scripts/still_ground.gd
# draws it once per board, after the camera is set, and shows the picture; everything else stays live, above it.
var _still: StillGround = null

func _bake_ground() -> void:
	if not is_inside_tree():
		return
	if _still == null or not is_instance_valid(_still):
		_still = StillGround.attach(self)
	var nodes: Array = []
	for n: Node in [get_node_or_null("GrassField"), _forest, _trees]:
		if n != null and is_instance_valid(n):
			nodes.append(n)
	for pipe: Variant in pipes:
		if is_instance_valid(pipe):
			nodes.append_array(pipe.still_parts())       # the field and the pen, tile by tile: 640 draws a frame (2026-12-24)
	_still.bake(nodes)

func create_game_camera(game_camscale, game_center):
	game_cam = Camera2D.new()
	add_child(game_cam)
	game_cam.zoom = Vector2(game_camscale,game_camscale)
	game_cam.position_smoothing_enabled = false
	# game_cam.position_smoothing_speed = 10
	game_cam.position = game_center
	game_cam.enabled = true
	# if player_cam != null:
	# 	player_cam.enabled = false

# func create_player_camera(player_camscale):
# 	if player == null:
# 		return
# 	player_cam = Camera2D.new()
# 	player.add_child(player_cam)

# 	player_cam.zoom = Vector2(player_camscale,player_camscale)
# 	player_cam.position_smoothing_enabled = false
# 	# player_cam.position_smoothing_speed = 10
# 	player_cam.enabled = true
# 	player_cam.limit_left = game.board_to_px(Vector2i(0,0)).x
# 	player_cam.limit_top = game.board_to_px(Vector2i(0,0)).y
# 	player_cam.limit_right = game.board_to_px(Vector2i(game.board_size.x-1,0)).x
# 	player_cam.limit_bottom = game.board_to_px(Vector2i(0,game.board_size.y-1)).y
# 	if game_cam != null:
# 		game_cam.enabled = false

func find_sorted_farm_openings(p, inside:bool = true):
	var openings = farm_openings if inside else farm_openings_outside
	var sorted := openings.duplicate()
	sorted.sort_custom(func(a, b):
		return (a - p).length_squared() < (b - p).length_squared()
	)	
	return sorted

func find_closest_free_sheep(p):
	var maxd = 1000000
	var closest_p:Vector2i = Vector2i(-1,-1)
	for a in agents:
		if a.agent_type == 0:
			var q = a.board_pos
			var cell = bcell(q)
			if cell.room_id < 0:
				var d = (q - p).length()
				if d < maxd:
					maxd = d
					closest_p = q
	return closest_p

func num_wolves():
	var n = 0
	for a in agents:
		if a.agent_type == 1:
			n += 1
	return n

func find_path_to_closest_opening(agent, inside:bool, ignore_closest:bool):
	var p = agent.board_pos
	var sorted = find_sorted_farm_openings(p, inside)
	if sorted.size() == 0:
		return false

	# var npopped = 0
	if ignore_closest:
		sorted.pop_front()
		# npopped += 1
	while sorted.size() > 0:
		var target = sorted.pop_front()
		# npopped += 1
		if target.x >= 0:
			var pstart = p
			var pend = target
			var path = game.astar(pstart, pend, Callable(self, "calc_cost_to_move_wolf_to"), agent.agent_id, pstart)
			while path.size() > 0 and path[0] == pstart:
				path.pop_front()
			if path.size() > 0:
				agent.path = path
				draw_path(agent.path)
				# if npopped > 1:
				# 	print("popped %d paths" % npopped)
				return true
	return false

func dispatch_new_wolf():
	if farm_openings.size() == 0:
		return
	if num_wolves() >= _cfg.get("max_wolves", 5):
		return	
	for i in range(1000):
		outsides.shuffle()
		var p = outsides[0]
		var c = bcell(p)
		if c.is_fillable():
			var agent = add_agent_at(p, rng.randi_range(0,3), 1)
			agent.trying_to_enter = true
			return

# A wolf chased off the farm walks some way off and keeps away for the level's `wolf_away_ms` before it tries again.
# (2026-12-24: it turned round at the fence and made straight for the next opening, so chasing it bought nothing.)
func _send_wolf_away(agent) -> void:
	agent.trying_to_enter = false
	agent.to_sheep = false
	agent.path.clear()
	agent.away_until_ms = game.game_time + float(_cfg.get("wolf_away_ms", 6000))
	var p: Vector2i = agent.board_pos
	for _i in 12:
		var q: Vector2i = outsides[game.rng.randi_range(0, outsides.size() - 1)]
		var far: int = absi(q.x - p.x) + absi(q.y - p.y)
		if far < 4 or far > 9 or not bcell(q).is_fillable():
			continue
		var path: Array = game.astar(p, q, Callable(self, "calc_cost_to_move_wolf_to"), agent.agent_id, p)
		while path.size() > 0 and path[0] == p:
			path.pop_front()
		if path.size() > 0:
			agent.path.assign(path)
			return

func find_path_to_free_sheep(agent):
	var p = agent.board_pos
	var target = find_closest_free_sheep(p)
	if target.x >= 0:
		var pstart = p
		var pend = target
		var path = game.astar(pstart, pend, Callable(self, "calc_cost_to_move_wolf_to"), agent.agent_id, pstart)
		while path.size() > 0 and path[0] == pstart:
			path.pop_front()
		if path.size() > 0:
			agent.path = path
			draw_path(agent.path)
			return true
	return false

# to the NEAREST dog
func dist_to_player(p):
	var best: float = 1e9
	for d in players:
		if is_instance_valid(d):
			best = minf(best, (Vector2(p) - Vector2(d.board_pos)).length())
	return best

func _is_dog(a) -> bool:
	return a != null and players.has(a)

func calc_cost_to_move_wolf_to(prev_pos: Vector2i, from: Vector2i, to:Vector2i, _id: int, goal: Vector2i):
	var isgoal = to == goal
	if !game.in_board(to, board_margin-1) and not isgoal:
		return -1

	var tocell = bcell(to)
	if !tocell.ispipe and not isgoal:
		return -1
	if tocell.has_agent and (_is_dog(tocell.agent) or tocell.agent.agent_type == 1):
		return -1
	if tocell.ispipe and tocell.pipe.has_brick >= 0:
		return -1
	
	if is_wall_between(from,to):
		return -1

	var fromcell = bcell(from)
	if fromcell.is_outside and !tocell.is_outside and !isgoal:
		return -1
	
	if !fromcell.is_outside and dist_to_player(to) < 3:
		return 10
	
	var dir_prev = from - prev_pos
	var dir = to - from	
	if dir != dir_prev:
		return 20
	return 1

func remove_one_compund_fence(room) -> bool:
	for i in range(1000):
		var wall = game.rng.randi_range(0,3)
		if wall == 0:
			var x = room.position.x
			var y = game.rng.randi_range(room.position.y, room.end.y-1)
			if board[y][x].pipe.fences[2]:
				_note_broken(Vector2i(x, y), 2)
				board[y][x].pipe.fences[2] = false
				show_hide_walls()
				return true
		if wall == 2:
			var x = room.end.x-1
			var y = game.rng.randi_range(room.position.y, room.end.y-1)
			if board[y][x].pipe.fences[0]:
				_note_broken(Vector2i(x, y), 0)
				board[y][x].pipe.fences[0] = false
				show_hide_walls()
				return true
		if wall == 1:
			var y = room.position.y
			var x = game.rng.randi_range(room.position.x, room.end.x-1)
			if board[y][x].pipe.fences[3]:
				_note_broken(Vector2i(x, y), 3)
				board[y][x].pipe.fences[3] = false
				show_hide_walls()
				return true
		if wall == 3:
			var y = room.end.y-1
			var x = game.rng.randi_range(room.position.x, room.end.x-1)
			if board[y][x].pipe.fences[1]:
				_note_broken(Vector2i(x, y), 1)
				board[y][x].pipe.fences[1] = false
				show_hide_walls()
				return true
	return false

var next_farm_wall_to_remove:Array = []

func remove_one_farm_fence() -> bool:
	if next_farm_wall_to_remove.size() == 0:
		next_farm_wall_to_remove = range(4)
		next_farm_wall_to_remove.shuffle()
	for i in range(1000):
		var wall = next_farm_wall_to_remove.pop_front()
		if next_farm_wall_to_remove.size() == 0:
			next_farm_wall_to_remove = range(4)
			next_farm_wall_to_remove.shuffle()
		var v = farm_borders[wall]
		if v.size() > 0:
			v.shuffle()
			var p = v.pop_front()
			var c = bcell(p)
			_note_broken(p, wall)
			c.fences[wall] = false
			farm_openings.append(p)
			if wall == 1:
				p.y += 1
			elif wall == 3:
				p.y -= 1 
			elif wall == 0:
				p.x += 1
			elif wall == 2:
				p.x -= 1 
			farm_openings_outside.append(p)
			show_hide_walls()
			return true
	return false	

func add_sheep():
	var n = 0
	var _pct = _cfg.get("pct_sheep", pct_sheep_to_add)
	for r in rooms:
		var n_in_room = 0
		var roomsz = r.get_area()
		var num_sheep = int(roomsz * _pct)
		# num_sheep = 1
		var nloops = num_sheep * 10
		for i in range(nloops):
			var p = MainGlobals.pick_one_cell(r.position.x, r.position.y, r.end.x-1, r.end.y-1,
				func(x,y): return board[y][x].is_fillable() and board[y][x].room_id >= 0)
				# func(x,y): return board[y][x].is_fillable() and board[y][x].room_id >= 0 and dist_from_agents_and_player(Vector2i(x,y)) >= 1)
			if p.x >= 0:
				board[p.y][p.x].has_agent = true
				board[p.y][p.x].agent = add_agent_at(p, rng.randi_range(0,3), 0)
				n_in_room += 1
				if n_in_room >= num_sheep:
					break
		n += n_in_room
	game.lives_left = n
	MainGlobals.global_update_hud()

var next_agent_id := 1
func add_agent_at(p: Vector2i, direction: int, agent_type: int = 1):
	var agent = agent_scene.instantiate()
	agent.direction = direction
	agent.board_pos = p
	if agent_type != 0:
		agent.speed_scale = min(agent_max_speed_scale * rng.randf_range(0.8, 2.0), player.speed_scale - 0.1)
	else:
		agent.speed_scale = min(agent_max_speed_scale * rng.randf_range(0.8, 2.0) * _cfg.get("sheep_speed", 0.2), player.speed_scale - 0.2)
	agent.set_type(agent_type)
	add_child(agent)
	agent.set_id(next_agent_id)
	if agent_type == 1:
		# agent.set_color_idx(next_agent_id)
		agent.set_color(Color("#ffe119"))
	next_agent_id += 1
	# agent.agent_pressed.connect(on_agent_pressed)
	board[p.y][p.x].has_agent = true
	board[p.y][p.x].agent = agent
	# agent.hit.connect(on_agent_hit)
	agent.remove_agent.connect(on_agent_remove_agent)
	agents.append(agent)
	agent.set_pos(game.board_to_px(p), direction)
		
	return agent
			
var _dogs_running: int = 0
func on_player_is_really_moving(is_moving: bool):
	_dogs_running = maxi(0, _dogs_running + (1 if is_moving else -1))
	if _dogs_running > 0:
		game.play_sound("feet", false)
	else:
		game.stop_sound("feet")

func is_wall_between(p, q, also_check_brick:bool = true):
	var to = bcell(q)
	var from = bcell(p)

	if !to.ispipe || !from.ispipe:
		return true

	if also_check_brick and (to.pipe.has_brick >= 0 || from.pipe.has_brick >= 0):
		return true

	var qfences = to.pipe.fences
	var pfences = from.pipe.fences

	return (q.x < p.x and (qfences[0] || pfences[2])) or (q.x > p.x and (qfences[2] || pfences[0])) or \
		(q.y < p.y and (qfences[1] || pfences[3])) or (q.y > p.y and (qfences[3] || pfences[1]))

func cell_has_partial_agent(p: Vector2i, agent_to_ignore):
	var c = bcell(p)
	if c.has_agent:
		return true
	var topx = game.board_to_px(p)
	var th = game.tile_size * game.tile_size / 4.0
	for a in agents:
		if a != agent_to_ignore and (topx - a.position).length_squared() < th:
			return true
	return false

func can_player_go_to(p):
	if !game.in_board(p, board_margin):
		return false
	if (player.board_pos - p).length_squared() > 1.1:
		return false
	var cell = bcell(p)
	# never into (or onto) another dog
	var topx: Vector2 = game.board_to_px(p)
	for d in players:
		if d != player and is_instance_valid(d) and (d.board_pos == p or (Vector2(d.position) - topx).length() < game.tile_size * 0.9):
			return false
	return cell.is_field && cell.room_id < 0 && !is_wall_between(player.board_pos, p) && !cell_has_partial_agent(p, player)

func can_agent_go_to(agent,q):
	var mar = max(0, board_margin - 2)
	if !game.in_board(q, mar):
		return false
	if (agent.board_pos - q).length_squared() > 1.1:
		return false
	var to = bcell(q)
	if !to.ispipe || to.pipe.has_brick >= 0:
		return false
	if cell_has_partial_agent(q,agent) or is_wall_between(agent.board_pos,q):
		return false
	if agent.agent_type == 1 and to.room_id >= 0:
		return false

	return true

func all_agents_done():
	if agents.size() == 0:
		return false
	for agent in agents:
		if !agent.arrived:
			return false
	return true
	
func move_player_on_tick(force: bool):
	if players.is_empty():
		return
	for d in players:
		if is_instance_valid(d):
			player = d
			_move_dog(force)
	player = _active_dog()

# THE DOG'S NEXT STEP, the moment it is on its cell (player.gd, as it arrives): see step_agent_now
func step_player_now(dog) -> void:
	if game.level_is_done or !game.level_is_ready or not game.playing or game.paused():
		return
	player = dog
	_move_dog(false)
	player = _active_dog()

# one dog's turn (`player`): barking at whatever is near it, and its next step
func _move_dog(force: bool) -> void:
	if player == null:
		return

	for agent in agents:
		var c = bcell(agent.board_pos)
		# A sheep out of its room is a call for attention that has not been answered yet. Stamped
		# on the way out and read when the player finally reaches it.
		if agent.agent_type == 0 and not agent.was_removed:
			if c.room_id < 0:
				if agent.strayed_ms == 0:
					agent.strayed_ms = MainGlobals.timems()
			else:
				agent.strayed_ms = 0
		if (player.position - agent.position).length() < game.tile_size * _dist_to_scare and !agent.scared:
			if (agent.agent_type == 1 and !c.is_outside) or (agent.agent_type == 0 and c.room_id < 0):
				game.play_sound("sheep" if agent.agent_type == 0 else "bark")
				player.bark_towards(agent.position)
				agent.mark_scared()
				if agent.agent_type == 0 and agent.strayed_ms > 0:
					_record_response_ms(MainGlobals.timems() - agent.strayed_ms)
					agent.strayed_ms = 0
				# No-ops outside tutorial mode.
				game.tutorial_notify("scared_wolf" if agent.agent_type == 1 else "scared_sheep")
				game.tutorial_notify("scared_one")
				if agent.agent_type == 1:
					agent.to_sheep = false
					agent.trying_to_enter = false
				agent.path.clear()

	var p = player.board_pos
	if player.path.size() > 0:
		if player.is_moving and !player.need_to_major_tick():
			return
		var q = player.path[0]
		if !can_player_go_to(q):
			return
			# player.path.clear()
		else:
			q = player.path.pop_front()
			player.need_to_move = true
			player.need_to_stop = player.path.size() == 0
			player.is_moving = true
			player.last_major_tick_ms = 0
			var vdir = q - p
			var dir = game.dt_to_dir(vdir)
			player.direction = dir
			var new_player_pos = game.board_to_px(q)
			var actual_tick_time = player.set_target_pos(new_player_pos)
			player.next_dir = dir
			player.last_major_tick_ms = MainGlobals.timems() + actual_tick_time - game.major_tick_time_ms * game.time_scale
			player.board_pos = q
			board[q.y][q.x].agent = player
			board[q.y][q.x].has_agent = true
			board[p.y][p.x].has_agent = false
			return

	if !player.is_moving || (!player.reached_target_pos and !force) || !player.need_to_major_tick():
		return

	player.set_major_tick_now()

	# if player.need_to_stop:
	# 	player.need_to_stop = false
	# 	player.is_moving = false

	if player.arrived or player.was_hit:
		return	

	if player.need_to_stop and !player.need_to_move:
		return

	if game.in_board(p):
		player.need_to_move = false
		var used_next_dir = player.next_dir >= 0
		var dir = player.next_dir if player.next_dir >= 0 else player.direction
		var vdir = DirArray[dir]
		var q = p + vdir
		if !can_player_go_to(q):
			player.need_to_stop = true
			return
		player.direction = dir
		var new_player_pos = game.board_to_px(q)
		var actual_tick_time = player.set_target_pos(new_player_pos)
		if used_next_dir:
			player.next_dir = -1
		player.last_major_tick_ms = MainGlobals.timems() + actual_tick_time - game.major_tick_time_ms * game.time_scale
		player.board_pos = q
		mark_visited_room(board[q.y][q.x].room_id)
		board[q.y][q.x].agent = player
		board[q.y][q.x].has_agent = true
		board[p.y][p.x].has_agent = false

# var last_major_tick_ms = -10000.0
func tick(force: bool = false):
	if game.level_is_done or !game.level_is_ready:
		return
	
	move_player_on_tick(force)

	for agent in agents.duplicate():
		if agent.can_set_target_pos():
			_step_agent(agent)

# ONE ANIMAL'S NEXT CELL, the moment it is on its cell: from tick() every frame, and from the animal's own
# move as it arrives (agent.gd _move) so it goes straight on in the same frame -- given it a frame later,
# it stopped short at every cell and made the distance up in the next: a hitch at every cell.
func step_agent_now(agent) -> void:
	if game.level_is_done or !game.level_is_ready or not game.playing or game.paused():
		return
	_step_agent(agent)

func _step_agent(agent) -> void:
	# tick runs every frame: an animal that found nowhere to go at this cell tries again 50 ms on,
	# not every frame (the path searches)
	var now_ms: int = MainGlobals.timems()
	if agent.idle_cell == agent.board_pos and now_ms < agent.idle_until_ms:
		return
	agent.idle_cell = agent.board_pos
	agent.idle_until_ms = now_ms + 50
	var acell = bcell(agent.board_pos)
	if agent.scared and (agent.agent_type == 0 and acell.room_id >= 0 or agent.agent_type == 1 and acell.is_outside):
		agent.mark_scared(false)
		game.add_score_and_time(10,0)
		if agent.agent_type == 1:
			_send_wolf_away(agent)
	if agent.agent_type == 1 and agent.trying_to_enter and !acell.is_outside:
		agent.trying_to_enter = false
		agent.to_sheep = true
		agent.path.clear()

	if !game.level_is_done and check_if_sheep_is_lost(agent):
		if !game.level_is_done:
			agent.mark_removed()
			game.add_score_and_time(-1,0)
		return
	if agent.was_removed:
		return
	var p = agent.board_pos
	if game.in_board(p):
		var dir = agent.direction
		var vdir = DirArray[dir]
		var q = p + vdir

		if agent.agent_type == 1:
			check_if_near_sheep(agent)
			if agent.path.size() > 0:
				q = agent.path.pop_front()
				if !can_agent_go_to(agent,q):
					agent.path.clear()
					return
				vdir = q - p
				dir = game.dt_to_dir(vdir)
			else:
				if !agent.scared and game.game_time < agent.away_until_ms:
					return
				if !agent.scared and !agent.trying_to_enter and !agent.to_sheep:
					var cell = bcell(p)
					if cell.is_outside:
						agent.trying_to_enter = true
						# print("wolf had no mode. set to trying_to_enter")
					else:
						agent.to_sheep = true
						# print("wolf had no mode. set to to_sheep")

				if agent.scared:
					if !find_path_to_closest_opening(agent, false, false):
						return
				elif agent.trying_to_enter:
					if !find_path_to_closest_opening(agent, true, false):
						return
				elif agent.to_sheep:
					if !find_path_to_free_sheep(agent):
						return
				else:
					return

				q = agent.path.pop_front()
				vdir = q - p
				dir = game.dt_to_dir(vdir)
				if !can_agent_go_to(agent,q):
					agent.path.clear()
					return

		elif agent.agent_type == 0:
			if agent.path.size() > 0:
				q = agent.path.pop_front()
				if !can_agent_go_to(agent,q):
					agent.path.clear()
					return
				vdir = q - p
				dir = game.dt_to_dir(vdir)
			elif agent.scared:
				var pstart = p
				var pend = rooms[0].get_center()
				var pprev = p - vdir
				var path = game.astar(pstart, pend, Callable(self, "calc_cost_to_move_sheep_to"), 0, pprev)#, path_bounding_rect)
				while path.size() > 0 and path[0] == pstart:
					path.pop_front()
				if path.size() > 0:
					agent.path = path
					q = agent.path.pop_front()
					vdir = q - p
					dir = game.dt_to_dir(vdir)
					draw_path(agent.path)
				else:
					return
				vdir = q - p
				dir = game.dt_to_dir(vdir)
				if !can_agent_go_to(agent,q):
					agent.path.clear()
					return					

		if !can_agent_go_to(agent,q):
			var turn_dirs = [1,3,2]
			for diradd in turn_dirs:
				var nextdir = (agent.direction + diradd) % 4
				var nextvdir = DirArray[nextdir]
				q = p + nextvdir
				if can_agent_go_to(agent,q):
					dir = nextdir
					break
		agent.direction = dir
		if can_agent_go_to(agent, q):
			# var new_agent_pos = game.board_to_px(q)
			agent.board_pos = q
			board[q.y][q.x].agent = agent
			board[q.y][q.x].has_agent = true
			board[p.y][p.x].has_agent = false
		
func check_if_near_sheep(wolf):
	if !wolf.to_sheep or wolf.eating:
		return null
	var p = wolf.board_pos
	for agent in agents:
		if agent.agent_type == 0 and !game.level_is_done:
			if bcell(agent.board_pos).room_id < 0 and (p - agent.board_pos).length_squared() < 1.1 and !is_wall_between(p, agent.board_pos) and !agent.eaten:
				wolf.mark_eating(agent.position)        # where the sheep IS (it may be between cells)
				game.tutorial_notify("sheep_eaten")
				game.play_sound("sheep")
				agent.mark_eaten(game.board_to_px(p))
				game.add_score_and_time(-5,0)
				wolf.path.clear()
				return agent
	return null

var allow_show_path = false
func draw_path(path):
	if !allow_show_path:
		return
	for p in path:
		if board[p.y][p.x].ispipe:
			board[p.y][p.x].pipe.show_path(1000)

func calc_cost_to_move_sheep_to(prev_pos: Vector2i, from: Vector2i, to:Vector2i, _id: int, goal: Vector2i):
	var isgoal = to == goal
	if !game.in_board(to, board_margin) and not isgoal:
		return -1

	var tocell = bcell(to)
	if !tocell.ispipe and not isgoal:
		return -1
	if tocell.has_agent:
		if _is_dog(tocell.agent) || tocell.agent.agent_type == 1:
			return -1
		if tocell.agent.agent_type == 0 and tocell.agent.scared and tocell.agent.path.size() == 0:
			return -1
	if tocell.ispipe and tocell.pipe.has_brick >= 0 and tocell.room_id < 0:
		return -1
	
	if is_wall_between(from,to, tocell.room_id < 0):
		return -1
	
	var dir_prev = from - prev_pos
	var dir = to - from	
	if dir != dir_prev:
		return 20
	return 1

# How long a stray sheep waited before the player got to it. NOT capped: a sheep that wandered
# unnoticed for most of the level is the finding, not an outlier to be thrown away, and
# SessionStats already reports the far-slower ones separately as lapses.
func _record_response_ms(ms: int) -> void:
	if ms <= 0:
		return
	times_to_answer.append(float(ms))

func get_num_sheep_left():
	var n = 0
	for agent in agents:
		if agent.agent_type == 0 and !agent.was_removed:
			n += 1
	return n

func check_if_no_sheep_left():
	var n = get_num_sheep_left()
	game.lives_left = n
	MainGlobals.global_update_hud()
			
	if n == 0:
		level_is_done(false)

# return true if sheep is lost
func check_if_sheep_is_lost(agent):
	if agent.agent_type != 0 || agent.was_removed:
		return false
	var c = bcell(agent.board_pos)
	var is_lost: bool = c == null or (!c.is_field and c.room_id < 0)
	return is_lost

func _on_level_done_popup_closed():
	sig_level_is_done.emit(true)

func _on_game_popup_closed():
	sig_level_is_done.emit(last_level_was_a_win)

func level_is_done(didwin: bool):
	last_level_was_a_win = didwin
	game.level_is_done = true
	game.stop_sound("ambient")
	game.stop_sound("feet")
	BE.send_event("level_done", "Wolves", {
		"level": level,
		"didwin": int(didwin),
	})
	if didwin:
		# var time_from_start_s = (MainGlobals.timems() - time_started_level_ms) / 1000
		game.add_score_and_time(50, 0)
		# Lasting the level is not the same as passing it: what counts is how much of the FLOCK is
		# still inside at the end. Below the level's own bar the same level comes round again.
		# Before this, need_to_increase_level was set unconditionally here — surviving the clock
		# with one sheep left promoted the player exactly as fast as keeping all of them, and the
		# "Sheep saved" line on the card decided nothing.
		var saved: int = get_num_sheep_left()
		var pct: int = _pct_flock_kept(saved)
		var need: int = WolvesLevelConfig.pass_pct_for(level)
		var is_last: bool = level >= WolvesLevelConfig.LEVELS.size()
		var passed: bool = pct >= need
		game.need_to_increase_level = passed and not is_last
		_rollback_score_on_next_level = not passed
		# No fanfare over a level that was not passed.
		MainGlobals.global_level_is_done(passed)
		game.emit_sig_level_is_done(passed, -1 if passed else _score_at_level_start)      # its record
		var text: String = "Sheep saved: %d of %d\nFlock kept: %d%%\nTotal score: %d\n\n%s" % [
			saved, _sheep_at_level_start, pct, game.score, _progress_line(passed, need, is_last)]
		game.show_level_done_popup(self, "", text, level, "", passed)
		return
	else:
		# The flock is gone, which is the same failure the gate catches — it just happened early.
		game.need_to_increase_level = false
		_rollback_score_on_next_level = true
		# the verdict goes on the level's record like any other (2026-12-06: this path never reported one, so a
		# level lost with its whole flock was saved with no pass or fail -- found by the Wolves bot player)
		MainGlobals.global_level_is_done(false)
		game.emit_sig_level_is_done(false, _score_at_level_start)
		game.show_game_popup(self, "Oh no!", "Level %d\n\nnot completed" % [level])
		return

# The share of the flock still inside, for the session record. The level already computes it to
# decide whether the player moves on; it just never travelled with the score, so this game stored
# nothing but a level number and its Summary tab had not one row in it.
func pct_flock_kept_now() -> int:
	return _pct_flock_kept(get_num_sheep_left())

func _pct_flock_kept(saved: int) -> int:
	if _sheep_at_level_start <= 0:
		return 0
	return int(round(100.0 * float(saved) / float(_sheep_at_level_start)))

# What the player gets next, in words. A count of sheep alone does not say whether they are moving
# on, which is the only thing they want to know at that moment.
func _progress_line(passed: bool, need: int, is_last: bool) -> String:
	if not passed:
		return "You need to keep at least %d%% of the flock to pass to the next level." % need
	if is_last:
		return "Level passed. This is the top level: the next one is a step harder."
	return "Level passed. On to level %d." % (level + 1)

func _advance_if_needed() -> void:
	if game == null:
		return
	if game.need_to_increase_level:
		var n_levels: int = WolvesLevelConfig.LEVELS.size()
		level = min(level + 1, n_levels)
		game.add_life()
	_apply_level()

func _apply_level() -> void:
	if game == null:
		return
	var n_levels: int = WolvesLevelConfig.LEVELS.size()
	var clamped_level: int = min(level, n_levels)
	var s: int = 25
	num_rooms = min(MAX_POSSIBLE_ROOMS, MAX_COLORS_TO_USE, clamped_level)
	game.forced_board_size = Vector2i(s, s)
	# A PORTRAIT BOARD ON A PHONE (2026-11-13): the screen is tall, and a square board fitted to its width
	# left every cell about 32 units across with a third of the screen forest -- the animals were tiny.
	# 19 x 29: a farm of 13 x 23 (against 19 x 19), shown with a cell and a half round it (zoom_camera).
	if MainGlobals.is_mobile():
		game.forced_board_size = Vector2i(19, 29)
	num_more_packets = 0
	player_max_speed_scale = 1.7
	agent_max_speed_scale = min(0.4 + 0.2 * (clamped_level - 1), 2)
	num_bricks_per_room = 2
	num_bricks_in_farm = 4
	game.init_sizes()

# start from zoom out and stay at zoom out

func add_player_at(p: Vector2i, direction: int):
	player = player_scene.instantiate()
	add_child(player)
	players.append(player)
	player.reset()
	player.direction = direction
	player.board_pos = p
	# player.speed_scale = rng.randf_range(0.8, player_max_speed_scale)
	player.speed_scale = player_max_speed_scale
	# player.player_pressed.connect(on_agent_pressed)
	player.sig_is_really_moving.connect(on_player_is_really_moving)
	board[p.y][p.x].has_agent = true
	board[p.y][p.x].agent = player
	# agent.hit.connect(on_agent_hit)
	player.set_pos(game.board_to_px(p), direction)
	mark_visited_room(board[p.y][p.x].room_id)

	var color = Color(0.1,0.5,0.99) #game.next_color()
	player.set_color(color)

func mark_visited_room(room_id):
	visited_rooms[room_id] = true

func add_player():
	for d in players:
		if is_instance_valid(d):
			d.queue_free()
	players.clear()
	# the first dog at the top of the farm facing down; a second at the bottom facing up; a third at the
	# left facing right -- each on the nearest free field cell to its spot
	var n: int = clampi(int(_cfg.get("dogs", 1)), 1, MAX_DOGS)
	var c: Vector2i = game.get_board_center()
	var spots: Array = [[Vector2i(c.x, board_margin), 1], [Vector2i(c.x, game.board_size.y - board_margin - 1), 3],
		[Vector2i(board_margin, c.y), 0]]
	for i in n:
		var p: Vector2i = _free_field_cell_near(spots[i][0])
		add_player_at(p, int(spots[i][1]))
	set_active_dog(0)

func _free_field_cell_near(p0: Vector2i) -> Vector2i:
	for r in 6:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var q: Vector2i = p0 + Vector2i(dx, dy)
				var cell = bcell(q)
				if cell != null and cell.is_field and cell.room_id < 0 and not cell.has_agent \
						and (not cell.ispipe or cell.pipe == null or cell.pipe.has_brick < 0):
					return q
	return p0

func on_agent_remove_agent(agent_id, _good_remove: bool):
	for i in agents.size():
		if agents[i].agent_id == agent_id and !game.level_is_done:
			var p = agents[i].board_pos
			bcell(p).has_agent = false
			bcell(p).agent = null
			agents[i].queue_free()
			agents.remove_at(i)
			break
	check_if_no_sheep_left()

func on_time_over():
	level_is_done(true)

func on_lives_depleted():
	pass

var popup:PopupPanel = null

func _unhandled_input(event: InputEvent) -> void:
	if popup == null or not is_instance_valid(popup) or not popup.visible:
		return

	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()

func _load_cfg() -> void:
	var n_levels: int = WolvesLevelConfig.LEVELS.size()
	var clamped_level: int = min(level, n_levels)
	_cfg = game.endless_cfg(WolvesLevelConfig.LEVELS[clamped_level - 1], WolvesLevelConfig.LEVELS, WolvesLevelConfig.ENDLESS)
	_dist_to_scare = _cfg.get("dist_to_scare", 3)
	var _level_time = _cfg.get("level_time", 300)
	game.set_reset_time_left(_level_time)
	game.reset_time_left()

func _on_path_drawn(_path: Array[Vector2i]) -> void: 
	if players.is_empty() or _path.is_empty():
		return
	# the dog nearest where the swipe starts takes it; with several dogs, none if it starts too far from
	# all of them (one dog keeps its old reach of 9 cells)
	var dog = null
	var best: float = 1e9
	for d in players:
		if is_instance_valid(d) and not d.was_hit:
			var dd: float = (Vector2(d.board_pos) - Vector2(_path[0])).length()
			if dd < best:
				best = dd
				dog = d
	if dog == null or (players.size() > 1 and best > SWIPE_REACH_MANY):
		return
	player = dog
	var path = game.get_player_path(player, _path, 9, Callable(self, "calc_cost_to_move_player_to"))
	if path.size() > 0:
		player.path = path.duplicate()
		game.tutorial_notify("path_drawn")
		set_active_dog(players.find(dog))
	player = _active_dog()

func calc_cost_to_move_player_to(prev_pos: Vector2i, from: Vector2i, to:Vector2i, _id: int, goal: Vector2i):
	var isgoal = to == goal
	if !game.in_board(to, board_margin-1) and not isgoal:
		return -1

	var tocell = bcell(to)
	if !tocell.ispipe and not isgoal:
		return -1
	if tocell.ispipe and tocell.pipe.has_brick >= 0:
		return -1	
	if is_wall_between(from,to):
		return -1
	if tocell.is_outside or tocell.room_id >= 0:
		return -1
	
	var dir_prev = from - prev_pos
	var dir = to - from	
	if dir != dir_prev:
		return 20
	return 1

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
	var field: Control = GrassField.fit(self, get_node_or_null("TextureRect") as CanvasItem, game, 21, game_cam)
	_plant_forest(field)

# THE WOODS ROUND THE FARM (2026-11-13, forest.gdshader), where the wolves come from: the lawn runs on past
# the fence and darkens into the trees' shade, the canopy closing in further out. Just over the lawn and
# under everything else (the animals are at z 10), so a wolf out there is never hidden. Round tree crowns
# were tried first: on a phone, with the long margins above and below the farm, a children's playground.
var _forest: TextureRect = null
var _forest_vp: SubViewport = null

func _plant_forest(field: Control) -> void:
	if field == null:
		return
	if _forest != null and is_instance_valid(_forest):
		_forest.queue_free()
	if _forest_vp != null and is_instance_valid(_forest_vp):
		_forest_vp.queue_free()
	var t: float = float(game.tile_size)
	var lo: Vector2 = game.board_to_px(Vector2i(board_margin, board_margin)) - Vector2(t, t) * 0.5
	var hi: Vector2 = game.board_to_px(game.board_size - Vector2i(board_margin + 1, board_margin + 1)) + Vector2(t, t) * 0.5
	# RENDERED ONCE, at a third of the resolution, into a texture: the shader is many noise lookups a pixel,
	# and run over the whole screen every frame it cost a phone its frame rate (the dog, timed by the
	# clock, then jumped). It is soft anyway, so the lower resolution does not show.
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = preload("res://wolves/scripts/forest.gdshader")
	mat.set_shader_parameter("area_size", field.size)
	mat.set_shader_parameter("farm", Vector4(lo.x - field.position.x, lo.y - field.position.y, hi.x - lo.x, hi.y - lo.y))
	mat.set_shader_parameter("tile", t)
	_forest_vp = SubViewport.new()
	_forest_vp.transparent_bg = true
	_forest_vp.disable_3d = true
	_forest_vp.size = Vector2i(maxi(1, ceili(field.size.x / 3.0)), maxi(1, ceili(field.size.y / 3.0)))
	_forest_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var painter: ColorRect = ColorRect.new()
	painter.size = Vector2(_forest_vp.size)
	painter.material = mat
	_forest_vp.add_child(painter)
	add_child(_forest_vp)
	_forest = TextureRect.new()
	_forest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_forest.texture = _forest_vp.get_texture()
	_forest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_forest.stretch_mode = TextureRect.STRETCH_SCALE
	_forest.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_forest.position = field.position
	_forest.size = field.size
	var blend: CanvasItemMaterial = CanvasItemMaterial.new()
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA      # a transparent viewport stores premultiplied color
	_forest.material = blend
	add_child(_forest)
	move_child(_forest, field.get_index() + 1)
	if _trees == null or not is_instance_valid(_trees):
		_trees = Wood.new()
		add_child(_trees)
	_trees.plant(Rect2(field.position, field.size), Rect2(lo, hi - lo), t)
	move_child(_trees, _forest.get_index() + 1)

# THE TREES THEMSELVES (2026-12-28): firs and broad crowns seen from above, the app's own sculpted ones (scripts/nature.gd), standing close
# from a tile and a half out, smaller and lighter where the wood begins, bigger and sunk in the dark behind; the far ones first, every
# shadow under every tree. The woods were a dark blur ("soft irregular masses"): the plain round crowns tried before that had looked like a
# playground, which leaf-by-leaf ones in the shade do not. Part of the still ground.
var _trees: Wood = null

class Wood extends Node2D:
	const NATURE: GDScript = preload("res://scripts/nature.gd")
	const RELIEF: GDScript = preload("res://scripts/relief.gd")
	var _all: Array = []          # [how far out, place, radius, fir, which, turn, shade]

	func _init() -> void:
		name = "Wood"
		RELIEF.skin(self)

	func plant(area: Rect2, farm: Rect2, tile: float) -> void:
		_all.clear()
		var dice: RandomNumberGenerator = RandomNumberGenerator.new()
		dice.seed = 77
		var gap: float = tile * 0.84
		var row: int = 0
		var y: float = area.position.y - gap
		while y < area.end.y + gap:
			var x: float = area.position.x - gap * (1.0 if row % 2 == 0 else 0.5)
			while x < area.end.x + gap:
				var at: Vector2 = Vector2(x, y) + Vector2(dice.randf_range(-0.34, 0.34), dice.randf_range(-0.34, 0.34)) * gap
				var roll: float = dice.randf()
				var out: float = _outside(at, farm) / tile
				var r: float = tile * lerpf(0.42, 0.86, clampf((out - 1.4) / 3.0, 0.0, 1.0)) * dice.randf_range(0.82, 1.18)
				# the wood's edge is ragged; nothing within a tile of the fence, so a wolf at it is always in the open
				var starts: float = 1.55 + 0.9 * sin(x / 83.0 + 1.3) * sin(y / 71.0 + 0.4) + dice.randf_range(-0.2, 0.5)
				if out - r / tile > 0.75 and out > starts:
					var dark: float = lerpf(0.74, 0.34, clampf((out - 1.5) / 4.0, 0.0, 1.0)) * dice.randf_range(0.9, 1.1)
					_all.append([out, at, r, roll < 0.62, dice.randi_range(0, 11), dice.randf() * TAU, dark])
				x += gap
			y += gap * 0.86
			row += 1
		_all.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
		queue_redraw()

	func _outside(p: Vector2, farm: Rect2) -> float:
		var q: Vector2 = (p - farm.get_center()).abs() - farm.size * 0.5
		return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0)

	func _draw() -> void:
		for part in [1, 2]:
			for w: Array in _all:
				var k: float = w[6]
				NATURE.put(self, NATURE.CONIFER if bool(w[3]) else NATURE.CROWN, w[4], w[1], w[2], w[5],
					Color(k * 0.86, k, k * 0.92), 0.34, part)
