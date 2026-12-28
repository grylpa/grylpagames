extends CanvasLayer

enum Dirs {right=0,down=1,left=2,up=3}
enum DoorTypes {open=0, backslash=1, slash=2}
const DirArray = [Vector2i(1,0), Vector2i(0,1), Vector2i(-1,0), Vector2i(0,-1)]

var rng = RandomNumberGenerator.new()		

var game: GenericGameUtil

class OneCell:
	var ispipe := false
	var door_type := -1
	var has_agent := false
	var room_id := -1
	var color_idx := -1
	var pipe = null
	var is_corridor = false
	var action:CAction

	func is_fillable() -> bool:
		return ispipe && door_type < 0 && !has_agent && pipe.can_fill()

class CAction:
	var name:String
	var id:int
	var level:float
	var overflow_level:float

	func _init(_name:String, _id:int, _level:float = 0, _overflow_level:float = 1):
		name = _name
		id = _id
		level = _level
		overflow_level = _overflow_level

var available_actions = [
	CAction.new("bucket",0),
]

var action_textures = {
	"bucket":[preload("res://storm/art/bucket.png"), preload("res://storm/art/bucket_mask.png")],
	"rag":[preload("res://storm/art/rag.png"), preload("res://storm/art/rag_mask.png") ],
	"fix":[preload("res://storm/art/fix.png"), preload("res://storm/art/fix.png")],
	"cup":[preload("res://storm/art/cup.png"), preload("res://storm/art/cup_mask.png")],
	"plate":[preload("res://storm/art/plate.png"), preload("res://storm/art/plate_mask.png") ],
	"drain":[preload("res://storm/art/drain.png")],
	# "pickup":[preload("res://storm/art/drain.png")],
}

var furniture = {
	"flower": [preload("res://storm/art/flower.png"), 5, Color(1,0.3,0.3,0.3)],
	"screen": [preload("res://storm/art/screen.png"), 20, Color(1,1,1,0.3)],
	"rug": [preload("res://storm/art/rug.png"), 5, Color(0.7,0.2,0.1,0.3)],
}
	
var rounds_per_level: int = 3
# A ROUND IS LOST WHEN A ROOM IS RUINED, and won by getting through the storm without that. A room
# is ruined when the level's room_ruin of its floor is covered -- each tile counting as covered once it holds
# FILM of water, and in part below that, the same measure the water is drawn by -- and with several
# rooms, one ruined room loses the round. _check_floods() runs every major tick.
#
# It replaced two rules. "More than 30% of the room tiles overflowed" stopped firing once water
# leveled out instead of piling up, because a tile now rarely fills to the brim. And the "rain
# caught" bar -- a share of leaked water that had to be kept off the floor -- existed only so that
# an empty house would lose; it does now anyway, by flooding a room, and one rule is easier to say
# and to show. The share is still worked out (rain_stats) and shown on the round card.
var _ruined_room: int = -1
var _fill_rate: float = 1.0
# Each room's covered share as of the last check, indexed like `rooms` -- read by main.gd's HUD line.
var room_shares: Array = []
var board: Array
var pipes = []
var doors = []
var time_started_level_ms = 0
var level: int = 0
var round_in_level: int = 0
var num_rooms := 4
var player = null
var player_max_speed_scale = 1.5
var next_player_dir = -1
var _start_player_once: bool = true
var num_bricks_per_room := 2
var MAX_POSSIBLE_ROOMS := 12
var last_level_was_a_win := true
var last_time_added_leak := 0.0
var next_duration_for_leak_ms := 1000.0
var last_time_showed_blackout := 0.0
var next_blackout_duration_s := 10.0
var last_time_played_water_drop := 0.0
var next_water_drop_duration_s := 5.0
var storm_duration_s := 60.0 * 2.0
var started_sounds := false
var round_items_lost: int = 0

@export var pipe_scene: PackedScene = load("res://storm/scenes/pipe.tscn")
@export var agent_scene: PackedScene = load("res://storm/scenes/agent.tscn")
@export var player_scene: PackedScene = load("res://storm/scenes/player.tscn")
@export var door_scene: PackedScene = load("res://storm/scenes/door.tscn")

var action_scene: PackedScene = load("res://storm/scenes/action_panel.tscn")

# SOUNDS. The rain, the thunder and the water pour are recordings and stay; the drips, a new leak,
# the footsteps and a tool being set down are made for this game (devtools/make_storm_sounds.py).
# They replaced retro arcade "blops" for the drips, a swoosh for a leak, footsteps on GRASS indoors
# and a generic tap. A car crash that was registered and never played is gone, and so (2026-11-01) are
# a coin, a bell and a bump that were registered for code paths that never ran, and the click at the
# start of a level, a leftover of the route games that marked nothing here.
# THE RAIN AND THE THUNDER ARE LEVELED (devtools/level_storm_recordings.py): one of the four rain
# loops is picked per session, and they were 15 dB apart, so the rain was loud one session and nearly
# gone the next; one thunder was 7 dB above the rest.
var feet_audio := preload("res://art/sounds/storm_steps.ogg")
var tap_audio := preload("res://art/sounds/storm_set.ogg")
var swoosh_audio := preload("res://art/sounds/storm_leak.ogg")      # a new leak breaking through
var water_pour_audio := preload("res://art/sounds/water_pour_3.ogg")
var water_drop_audio := [
	preload("res://art/sounds/storm_drip_1.ogg"),
	preload("res://art/sounds/storm_drip_2.ogg"),
	preload("res://art/sounds/storm_drip_3.ogg"),
	preload("res://art/sounds/storm_drip_4.ogg") ]
var rain_audio := [
	preload("res://art/sounds/rain_1.ogg"),
	preload("res://art/sounds/rain_2.ogg"),
	preload("res://art/sounds/rain_3.ogg"),
	preload("res://art/sounds/rain_4.ogg"),
]
var thunder_audio := [
	preload("res://art/sounds/thunder_1.ogg"),
	preload("res://art/sounds/thunder_2.ogg"),
	preload("res://art/sounds/thunder_3.ogg"),
	preload("res://art/sounds/thunder_4.ogg"),
]


signal started_playing
signal sig_level_is_done(didwin:bool)
signal update_score(score:int)
signal sig_blackout

func _ready() -> void:
	game = StormG.game
	# After the player each frame (a parent's _process otherwise runs before its children's): the
	# camera then frames where the player IS, and a corridor step (_process) sees the player arrive in
	# the same frame, not one late.
	process_priority = 1
	game.sig_time_over.connect(on_time_over)
	game.sig_card_shown.connect(close_inventory)
	# Blue arrows at the screen's edge toward new leaks out of view (multi-room levels).
	_arrows = StormLeakArrows.new()
	add_child(_arrows)
	visibility_changed.connect(func() -> void: _arrows.visible = visible)
	MainGlobals.sig_need_to_close_info_popups.connect(close_inventory)
	visibility_changed.connect(func() -> void:
		if not visible:
			close_inventory())
	game.sig_lives_depleted.connect(on_lives_depleted)
	level = StormG.starting_level
	round_in_level = 0
	_apply_level()

	game.add_sound(self, "feet", feet_audio, true)
	game.add_sound(self, "swoosh", swoosh_audio)
	game.add_sound(self, "water_drop", water_drop_audio)
	game.add_sound(self, "rain", rain_audio, true)
	# two thunder players, used in turn (main.gd on_show_blackout): with one, a blackout that came
	# while the last roll was still rumbling cut it off mid-sound -- a "break in the thunder"
	game.add_sound(self, "thunder", thunder_audio)
	game.add_sound(self, "thunder2", thunder_audio)
	game.add_sound(self, "tap", tap_audio)
	game.add_sound(self, "water_pour", water_pour_audio)
	game.set_sound_volume("water_drop", -6.0)
	game.set_sound_volume("feet", -8.0)
	game.set_sound_volume("swoosh", -2.0)

	MainGlobals.sig_path_drawn.connect(_on_path_drawn)  
	_fit_ground_to_board()
	
func reset():
	close_inventory()
	if _arrows != null:
		_arrows.clear()
	_preview_round += 1      # any countdown still running belongs to a round that is gone
	# Every one of these is a baseline in game_time, and game_time RESTARTS at zero on each round
	# (main.gd -> game.reset() -> _game_start_ms = now). Carried over from the round before, they
	# sit far in the future: "now - last_time_added_leak" stays negative for the whole round, so
	# no leak, blackout or water drop ever fires again. That is the "no new leaks after the first
	# round" bug.
	last_time_added_leak = 0.0
	next_duration_for_leak_ms = 1000.0
	last_time_showed_blackout = 0.0
	next_blackout_duration_s = 10.0
	last_time_played_water_drop = 0.0
	next_water_drop_duration_s = 5.0
	last_major_tick_ms = -10000.0
	_last_soak_ms = -1.0

	round_items_lost = 0
	_ruined_room = -1
	next_player_dir = -1
	_start_player_once = true
	started_sounds = true

	if player != null:
		player.queue_free()
		player = null
	player_cam = null

	if game_cam != null:
		game_cam.queue_free()
		game_cam = null
	_play_zoom = -1.0      # the next board has its own largest room

	for c in pipes:
		c.queue_free()
	for c in doors:
		c.queue_free()
	pipes.clear()
	_leaking.clear()
	doors.clear()
	# The last board's walls, their shade and its water go WITH its tiles (2026-11-12). They were only
	# replaced at the end of the next build, so on every level after the first the old walls stood over
	# the new rooms going up, then jumped to the new layout ("the walls show in a delay").
	if _yard != null and is_instance_valid(_yard):
		_yard.release()
	for n in [_house_walls, _house_shadow, _house_windows, _wall_shade, _flood, _floors, _garden]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_floors = null
	_house_walls = null
	_house_shadow = null
	_house_windows = null
	_window_list = []
	_wall_shade = null
	_flood = null
	_garden = null

	time_started_level_ms = 0

# THE BRIEFING GOES UP AT ONCE, HELD, WHILE THE BOARD IS BUILT BEHIND IT. It shows only "Building
# world" and no Start button (game_popup.hold()), laid out at its final size with the real text hidden
# underneath, so nothing moves when the text comes in. The card keeps its usual dim background, not an
# opaque one: the mansion goes up behind it, room by room (see _frame_build()). When the board is ready -- and at least
# BRIEF_HOLD_MS after the card went up, so the hold never flickers past as a glitch -- the real text,
# with the rooms the board actually got, and the Start button appear (_release_brief()).
#
# Before this, a yellow "Building level" notice flashed up on its own while the board was made, and
# then the card said how many rooms there were from the plan and corrected itself once the board
# existed, since create_rooms() can place fewer than planned.
const BRIEF_HOLD_MS: int = 450
var _board_ready: bool = false
var _brief = null
var _brief_shown_ms: int = 0

func _brief_text(n_rooms: int) -> String:
	var roomsstr: String = "one room" if n_rooms == 1 else "%d rooms" % n_rooms
	# The ruin line is per level (StormLevelConfig "room_ruin"), so the briefing says it.
	return "You have %s to protect.\n\nStorm lasts: %s\nA room is lost at: %d%% under water" % [roomsstr,
		MainGlobals.round_duration_str(storm_duration_s), int(round(room_ruin() * 100.0))]

func new_game(from_scratch=true):
	while _building:
		await get_tree().process_frame
	_wind_phase = randf() * TAU          # each storm's wind starts from its own side
	# Claimed HERE, the moment the wait is over -- not when create_board() starts. There are two
	# awaited frames between the two (for the briefing card to draw), and a second new_game() in them
	# found the flag down, went on, and reset() the board a build was still filling: two builds shared
	# one board, which crashed on a freed tile and read cells past the edge of a board of another size.
	_building = true
	game.pause(true)
	reset()
	# Not in reset(): a won round calls that before its card, and the parts are read after it.
	round_points = {}
	_board_ready = false
	if from_scratch:
		level = StormG.starting_level
		round_in_level = 0
		game.time_scale = 0.5

	_advance_if_needed()
	game.need_to_increase_level = false
	if from_scratch or level != _points_level:
		_level_points = 0
		_points_level = level
	if not game.tutorial_mode:
		# Each card is followed through ITS OWN `closed` signal. The app-wide "a card closed" signal
		# cannot tell this briefing from the round card, or either from a card left over from before.
		# Laid out with the planned count: the same lines as the real text, so the card is already
		# its final size, and hidden until released.
		var brief = game.show_game_popup(self, "Level %d" % level, _brief_text(num_rooms))
		brief.hold("Building world", false)
		brief.closed.connect(_on_closed_intro_popup)
		_brief = brief
		_brief_shown_ms = Time.get_ticks_msec()
	# Let the card draw before the board is built behind it.
	await get_tree().process_frame
	await get_tree().process_frame
	create_board()
	time_started_level_ms = game.game_time
	started_playing.emit()
	BE.upsert_game_state("Storm",
		{"state":"new","level": level, "round_in_level": round_in_level})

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
	elif event.is_action_pressed("right", true) or event.is_action_pressed("ui_right", true):
		move_dir(0)
	elif event.is_action_pressed("down", true) or event.is_action_pressed("ui_down", true):
		move_dir(1)
	elif event.is_action_pressed("left", true) or event.is_action_pressed("ui_left", true):
		move_dir(2)
	elif event.is_action_pressed("up", true) or event.is_action_pressed("ui_up", true):
		move_dir(3)
	elif event.is_action_pressed("stop"):
		if player != null:
			player.path.clear()

func move_dir(dir):
	if player == null or !game.level_is_ready:
		return
	player.path.clear()
	
	next_player_dir = dir
	if abs(dir - player.direction) == 2:
		player.last_major_tick_ms = 0
		tick()

func _start_playing():
	time_started_level_ms = game.game_time
	if _start_player_once:
		_start_player_once = false
		if player != null:
			player.play()
		game.set_time_left(0,0,storm_duration_s)
		game.pause(false)

func _process(delta: float) -> void:
	_follow_player_room(delta)
	if _house_windows != null and is_instance_valid(_house_windows):
		var lit: float = _lightning_flash()
		if lit != _windows_lit:
			_windows_lit = lit
			_house_windows.queue_redraw()
	if _rain_mat != null and game.playing and not game.paused():
		_rain_mat.set_shader_parameter("t", game.game_time / 1000.0)
		_rain_mat.set_shader_parameter("wind", _wind_at(game.game_time / 1000.0))
		_rain_mat.set_shader_parameter("flash", _lightning_flash())
	# The next step is taken the frame the player arrives, not at the next 50 ms game tick: at a run, waiting for the
	# tick was a third of every step, and running came out only 1.3x as fast as walking. Rooms kept the tick's pace
	# until 2026-12-06 (the author: the actors' motion "not very responsive"): there a step that ended between two ticks
	# stood still until the next (1.6% of the moving frames held); now rooms step on any frame too, a little quicker.
	if player != null and game.playing and not game.paused() and game.level_is_ready \
			and not game.level_is_done:
		move_player_on_tick()

func _in_corridor(p: Vector2i) -> bool:
	var cell: OneCell = bcell(p)
	return cell != null and cell.ispipe and cell.room_id < 0
	
# A ROOM'S FLOOR (room_looks.gd): [kind, checker, tint] for room `rid`, the same for all its tiles, a
# different house room on each board. pipe.gd paints with it; the path overlay is told the same tint.
const ROOM_LOOKS: Script = preload("res://storm/scripts/room_looks.gd")
var _room_looks: Array = []

func room_look(rid: int) -> Array:
	var order: Array = _room_looks if not _room_looks.is_empty() else range(ROOM_LOOKS.LOOKS.size())
	var look: Array = ROOM_LOOKS.LOOKS[int(order[posmod(rid, order.size())])]
	return [int(look[1]), float(look[2]), look[3]]

# The color under a board cell, for the drawn-path overlay: the room's floor tint, as pipe.gd paints it,
# so the path picks black or white against it -- a fixed orange line vanished over the warmer rooms.
func path_color_at(bp: Vector2i) -> Color:
	if bp.x < 0 or bp.y < 0 or bp.y >= board.size() or bp.x >= board[bp.y].size():
		return Color(1, 1, 1)
	var rid: int = board[bp.y][bp.x].room_id
	if rid < 0:
		return Color(1, 1, 1)
	return room_look(rid)[2]

func add_pipe(p, room_id := -1):
	if board[p.y][p.x].ispipe:
		if room_id >= 0:
			board[p.y][p.x].room_id = room_id
		return
	board[p.y][p.x].ispipe = true
	if _pipe_mask.size() == game.board_size.x * game.board_size.y:
		_pipe_mask[p.x + p.y * game.board_size.x] = 1
	var pipe = pipe_scene.instantiate()
	board[p.y][p.x].pipe = pipe
	pipe.board_pos = p
	pipe.position = game.board_to_px(p)
	pipe.water_rate_factor = pipe.BASE_WATER_RATE * _fill_rate
	board[p.y][p.x].room_id = room_id
	add_child(pipe)
	pipes.append(pipe)
	pipe.pipe_pressed.connect(_on_pipe_pressed)
	# Its look at once, as the build is watched: a tile's look is its own (room color or corridor),
	# not its neighbors', so this is already the final one. create_board() sets it again at the end.
	pipe.set_rot(board)
	# While rooms are still being placed there is no frame for them yet (_frame_build()).
	pipe.visible = _build_framed
	# once the rooms are shown, the walls grow with the corridors (one redraw a frame, however many tiles)
	if _build_framed:
		_redraw_house()


func _on_pipe_pressed(_board_pos):	
	# The board is built across several frames now (see _breathe), and taps are taken in between.
	if not _board_ready:
		return
	var cell = bcell(_board_pos)
	if !cell.ispipe or cell.pipe.has_brick >= 0:
		return
	if cell.room_id >= 0:
		create_actions_popup(_board_pos)
			

func dist_from_array(p, arr):
	var mind = 1e6
	for a in arr:
		var d = (p - a).length()
		if d < mind:
			mind = d
	return mind
	
var room_min_size = 9
var room_max_size = 12

# NO 13-WIDE ROOM ON A PHONE. A room fills the screen's width (_frame_for()), so its side sets the
# size of a tile -- and of a slot in the tool menu, which is one tile. 9..12 made odd gives 9, 11 or 13;
# on a phone 13 comes out at about 5.4 mm a tile, under a comfortable touch target, where 11 is about
# 6.2 mm and 9 about 7.5 mm. On a phone a room's side is capped at MOBILE_MAX_ROOM_SIDE.
const MOBILE_MAX_ROOM_SIDE: int = 11

# One side of a new room: the level's range, made odd, capped on a phone.
func _room_side() -> int:
	var side: int = rng.randi_range(room_min_size, room_max_size) | 1
	if MainGlobals.is_mobile():
		side = mini(side, MOBILE_MAX_ROOM_SIDE)
	return side
var board_margin = 5

#region create_rooms

func _carve_room(pos: Vector2i, sz: Vector2i, room_id:int) -> void:
	for y in range(pos.y, pos.y + sz.y):
		for x in range(pos.x, pos.x + sz.x):
			add_pipe(Vector2i(x, y), room_id)

var rooms:Array[Rect2i] = []
var rooms_checked_connections = {}
var visited_rooms = {}

func did_visit_all_rooms() -> bool:
	for rid in rooms.size():
		if not visited_rooms.has(rid):
			return false
	return true

func create_rooms(nrooms := 4, margin := 5, RD := 5, PAD := 3) -> void:
	# RD: how "spread" placements can be around an anchor (bigger = looser)
	# PAD: minimum gap between rooms (1 = one tile gap; 0 = can touch)
	var center = game.board_size / 2

	rooms.clear()
	rooms_checked_connections.clear()
	visited_rooms.clear()

	var w0: int = _room_side()
	var h0: int = _room_side()
	var p0 = center - Vector2i(w0 / 2, h0 / 2)

	# Clamp room 0 into bounds
	p0.x = clamp(p0.x, margin, game.board_size.x - margin - w0)
	p0.y = clamp(p0.y, margin, game.board_size.y - margin - h0)

	var next_room_id = 0
	rooms.append(Rect2i(p0, Vector2i(w0, h0)))
	_carve_room(p0, Vector2i(w0, h0), next_room_id)
	next_room_id += 1

	RD = clamp(RD, 2, 5)

	for k in range(1, nrooms):
		var placed = false

		for attempt in range(900):
			await _breathe()
			var rw: int = _room_side()
			var rh: int = _room_side()
			var rsize = Vector2i(rw, rh)

			# --- Pick an anchor room to cluster around ---
			# Early attempts prefer lower IDs (usually nearer center); later attempts allow any
			var anchor_idx = 0
			if rooms.size() > 1:
				if attempt < 350:
					anchor_idx = rng.randi_range(0, min(rooms.size() - 1, 1))
				elif attempt < 700:
					anchor_idx = rng.randi_range(0, min(rooms.size() - 1, 2))
				else:
					anchor_idx = rng.randi_range(0, rooms.size() - 1)

			var anchor = rooms[anchor_idx]
			var apos: Vector2i = anchor.position
			var asz: Vector2i = anchor.size

			# --- Place near a side of the anchor, with small jitter ---
			var side = rng.randi_range(0, 3) # 0=up,1=right,2=down,3=left

			# Gap keeps rooms close; PAD prevents touching
			var gap = PAD + rng.randi_range(0, RD)

			var rpos = Vector2i.ZERO
			if side == 0: # above
				rpos.x = (apos.x + asz.x / 2) - rsize.x / 2 + rng.randi_range(-RD, RD)
				rpos.y = apos.y - gap - rsize.y
			elif side == 2: # below
				rpos.x = (apos.x + asz.x / 2) - rsize.x / 2 + rng.randi_range(-RD, RD)
				rpos.y = apos.y + asz.y + gap
			elif side == 1: # right
				rpos.x = apos.x + asz.x + gap
				rpos.y = (apos.y + asz.y / 2) - rsize.y / 2 + rng.randi_range(-RD, RD)
			else: # left
				rpos.x = apos.x - gap - rsize.x
				rpos.y = (apos.y + asz.y / 2) - rsize.y / 2 + rng.randi_range(-RD, RD)

			# Clamp into bounds
			rpos.x = clamp(rpos.x, margin, game.board_size.x - margin - rsize.x)
			rpos.y = clamp(rpos.y, margin, game.board_size.y - margin - rsize.y)

			if not game.rect_in_board(rpos, rsize, margin):
				continue

			# Enforce minimal spacing (PAD), not big RD
			var ok = true
			for r in rooms:
				if Rect2i(rpos, rsize).grow(PAD).intersects(r.grow(PAD)):
					ok = false
					break
			if not ok:
				continue

			rooms.append(Rect2i(rpos, rsize))
			_carve_room(rpos, rsize, next_room_id)
			next_room_id += 1

			placed = true
			break

		if not placed:
			break
	
	# for r in rooms:
	# 	print("room ", str(r))
	_frame_build()
	await add_corridors()

# A corridor from `pstart` to `pend`, straight or with one bend, as the tiles walked IN ORDER from one
# to the other, each next to the last; [] if it would run into or alongside anything built. The
# order matters: the doors go one step back from each end (add_corridors). A straight run going up or
# left used to be listed low to high whatever its direction, so the path jumped from its start to its
# far end and back, and a door put "one step back" from that landed off the board.
func _try_corridor_L(pstart: Vector2i, pend: Vector2i, start_dir: Vector2i) -> Array:
	var d: Vector2i = pend - pstart
	if d.x != 0 and d.y != 0:
		var bend: Vector2i
		if start_dir.x != 0:
			bend = Vector2i(pend.x, pstart.y)
		else:
			bend = Vector2i(pstart.x, pend.y)
		if board[bend.y][bend.x].ispipe:
			return []
		var path_seg1: Array = _try_corridor_L(pstart, bend, start_dir)
		if path_seg1.size() == 0:
			return []
		var path_seg2: Array = _try_corridor_L(bend, pend, start_dir)
		if path_seg2.size() == 0:
			return []
		path_seg1.pop_back()        # the bend, which the second leg starts with
		path_seg1.append_array(path_seg2)
		return path_seg1
	# Straight: every tile but the last must be clear, and so must the tiles on either side of it.
	var step: Vector2i = Vector2i(signi(d.x), signi(d.y))
	var side: Vector2i = Vector2i(absi(step.y), absi(step.x))
	var path: Array = []
	var p: Vector2i = pstart
	while p != pend:
		var a: Vector2i = p - side
		var b: Vector2i = p + side
		if board[p.y][p.x].ispipe or board[a.y][a.x].ispipe or board[b.y][b.x].ispipe:
			return []
		path.append(p)
		p += step
	path.append(pend)
	return path

func find_closest_unconnected_room(room_id: int, rooms_to_check:Array) -> int:
	var min_d = 1e6
	var min_idx = -1
	var c0 = rooms[room_id].get_center()
	for i in rooms_to_check:
		if not rooms_checked_connections.has(Vector2i(room_id,i)):
			var d = c0.distance_squared_to(rooms[i].get_center())
			if d < min_d:
				min_d = d
				min_idx = i
	return min_idx

# main a list of what room is connected to what room
# first try each room to its closest room then only the other pairs
func add_corridors():
	_build_pipe_mask()
	var add_ins = [0,1,-1]
	for i in rooms.size()-1:
		add_ins.shuffle()
		var r1 = rooms[i]
		var s1 = r1.size
		var p1tl = r1.position
		var p1br = p1tl + s1
		var c1 = p1tl + s1 / 2 + Vector2i(add_ins[0], add_ins[1])
		var rooms_to_check = range(i+1,rooms.size())
		# rooms_to_check.erase(i)
		
		while rooms_to_check.size() > 0:
			await _breathe()
			var j = find_closest_unconnected_room(i, rooms_to_check)
			if j < 0:
				# j = rooms_to_check.pop_front()
				break
			else:
				rooms_to_check.erase(j)
			if rooms_checked_connections.has(Vector2i(j,i)):
				continue
			add_ins.shuffle()
			var r2 = rooms[j]
			var s2 = r2.size
			var p2tl = r2.position
			var p2br = p2tl + s2
			var c2 = p2tl + s2 / 2 + Vector2i(add_ins[0], add_ins[1])

			var exit_walls = ["L","R","T","B"]
			var entrance_walls = ["L","R","T","B"]

			var path_bounding_rect = (r1.merge(r2)).grow(CORRIDOR_REACH)
			var shortest_path = []

			# print("connecting room ", i, " to ", j)
			for ew in exit_walls:
				for iw in entrance_walls:
					var pprev = c1
					var pstart = c1
					var pend = c2
					if ew == "L":
						pstart.x = p1tl.x - 1
						pprev.x = p1tl.x
					elif ew == "R":
						pstart.x = p1br.x
						pprev.x = p1tl.x
					elif ew == "T":
						pstart.y = p1tl.y - 1
						pprev.y = p1tl.y
					else: # B
						pstart.y = p1br.y
						pprev.y = p1tl.y

					if iw == "L":
						pend.x = p2tl.x - 1
					elif iw == "R":
						pend.x = p2br.x
					elif iw == "T":
						pend.y = p2tl.y - 1
					else: # B
						pend.y = p2br.y

					var path = _try_corridor_L(pstart, pend, pstart - pprev)
					if path.size() > 0:
						shortest_path = path
						break
					# if path.size() > 0 and (shortest_path.size() == 0 or path.size() < shortest_path.size()):
					# 	shortest_path = path
				if shortest_path.size() > 0:
					break

			if shortest_path.size() == 0:
				for ew in exit_walls:
					for iw in entrance_walls:
						var pprev = c1
						var pstart = c1
						var pend = c2
						if ew == "L":
							pstart.x = p1tl.x - 1
							pprev.x = p1tl.x
						elif ew == "R":
							pstart.x = p1br.x
							pprev.x = p1tl.x
						elif ew == "T":
							pstart.y = p1tl.y - 1
							pprev.y = p1tl.y
						else: # B
							pstart.y = p1br.y
							pprev.y = p1tl.y

						if iw == "L":
							pend.x = p2tl.x - 1
						elif iw == "R":
							pend.x = p2br.x
						elif iw == "T":
							pend.y = p2tl.y - 1
						else: # B
							pend.y = p2br.y

						# it could not be shorter than the one there is (only a shorter one is taken): no need to look
						if shortest_path.size() > 0 and absi(pstart.x - pend.x) + absi(pstart.y - pend.y) + 1 >= shortest_path.size():
							continue
						await _breathe()
						var path: Array = _corridor_astar(pstart, pend, pprev, path_bounding_rect)
						if verify_corridor_astar:
							var ref: Array = game.astar(pstart, pend, Callable(self, "calc_cost_to_move_to"), 0, pprev, path_bounding_rect)
							astar_checks += 1
							if ref != path:
								astar_mismatches += 1
						if path.size() > 0 and (shortest_path.size() == 0 or path.size() < shortest_path.size()):
							shortest_path = path

			rooms_checked_connections[Vector2i(i,j)] = true
			rooms_checked_connections[Vector2i(j,i)] = true
			if shortest_path.size() > 1:
				# print("connected room ", i, " to ", j)
				add_door_at(shortest_path[0] - (shortest_path[1] - shortest_path[0]))
				add_door_at(shortest_path[-1] - (shortest_path[-2] - shortest_path[-1]))
			# else:
			# 	print("failed connecting room ", i, " to ", j)

			for p in shortest_path:
				add_pipe(p)
				board[p.y][p.x].is_corridor = true

func add_door_at(p):
	var door_type = 0
	if board[p.y][p.x].door_type >= 0:
		return
	board[p.y][p.x].door_type = door_type
	var door = door_scene.instantiate()
	door.position = game.board_to_px(p)
	door.set_board_pos(p)
	add_child(door)
	door.set_rot(door_type)
	door.hide()
	doors.append(door)					

func calc_cost_to_move_to(prev_pos: Vector2i, from: Vector2i, to:Vector2i, _id: int, goal: Vector2i):
	var isgoal = to == goal
	if !game.in_board(to, board_margin) and not isgoal:
		return -1

	var tocell = board[to.y][to.x]
	if tocell.ispipe and not isgoal:
		return -1
	
	# var _fromcell = board[from.y][from.x]
	var dir_prev = from - prev_pos
	var dir = to - from
	
	if not isgoal:
		var tdir = Vector2i(dir.y, dir.x)
		var cands = [to + tdir, to - tdir, to + dir]
		for c in cands:
			if game.in_board(c) and board[c.y][c.x].ispipe and c != goal:
				return -1
	
	if dir != dir_prev:
		return 20
	return 1

# THE CORRIDOR SEARCH, made faster, finding exactly the same paths. Placing the corridors was most of a
# big build: on level 12 about 560 searches, 85% of them finding no way through and so searching their
# whole area, 1.7 s of the phase's 2.3 s. GenericGameUtil.astar() with calc_cost_to_move_to() is the
# same algorithm, step for step: the same states (a tile and the tile it was entered from), the same
# costs, the same heap and so the same order among equal costs, the same neighbor order. What changed
# is only how it is stored and called:
#   * the cost is worked out inline, not through a Callable per neighbor;
#   * a state is the tile times 5 plus the way it was entered (4 = the start), so the costs, links and
#     closed set are flat packed arrays, not Dictionaries;
#   * "is this tile built on" reads a byte mask (_pipe_mask, kept by add_pipe()), not a OneCell;
#   * the heap is two parallel packed arrays, not an Array of [f, state] pairs.
# `verify_corridor_astar` runs the shared search beside it on every query and counts any path that
# differs (devtools/probe_storm_rebuild.gd).
var verify_corridor_astar: bool = false
var astar_checks: int = 0
var astar_mismatches: int = 0
var _pipe_mask: PackedByteArray = PackedByteArray()
const _ASTAR_DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

func _build_pipe_mask() -> void:
	var w: int = game.board_size.x
	var h: int = game.board_size.y
	_pipe_mask = PackedByteArray()
	_pipe_mask.resize(w * h)
	for y in h:
		var row: Array = board[y]
		for x in w:
			if (row[x] as OneCell).ispipe:
				_pipe_mask[x + y * w] = 1

func _pipe_at(p: Vector2i) -> bool:
	return _pipe_mask[p.x + p.y * game.board_size.x] == 1

# calc_cost_to_move_to(), inline: -1 where the step is not allowed, 20 for a turn, 1 straight on.
func _corridor_cost(prev_pos: Vector2i, from: Vector2i, to: Vector2i, goal: Vector2i) -> float:
	var w: int = game.board_size.x
	var h: int = game.board_size.y
	var isgoal: bool = to == goal
	if not isgoal and (to.x < board_margin or to.y < board_margin or to.x >= w - board_margin or to.y >= h - board_margin):
		return -1.0
	if not isgoal and _pipe_at(to):
		return -1.0
	var dir: Vector2i = to - from
	if not isgoal:
		# Nothing built beside it or straight ahead of it (three checks, unrolled: an Array here was
		# allocated on every call).
		var tdir: Vector2i = Vector2i(dir.y, dir.x)
		if _blocks(to + tdir, goal, w, h) or _blocks(to - tdir, goal, w, h) or _blocks(to + dir, goal, w, h):
			return -1.0
	if dir != from - prev_pos:
		return 20.0
	return 1.0

func _blocks(c: Vector2i, goal: Vector2i, w: int, h: int) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < w and c.y < h and _pipe_mask[c.x + c.y * w] == 1 and c != goal

func _corridor_astar(start: Vector2i, goal: Vector2i, input_prev_pos: Vector2i, bounding_rect: Rect2i) -> Array:
	var w: int = game.board_size.x
	var h: int = game.board_size.y
	var n_states: int = w * h * 5
	var g: PackedFloat64Array = PackedFloat64Array()
	g.resize(n_states)
	g.fill(INF)
	var came: PackedInt32Array = PackedInt32Array()
	came.resize(n_states)
	came.fill(-1)
	var closed: PackedByteArray = PackedByteArray()
	closed.resize(n_states)
	var hf: PackedFloat64Array = PackedFloat64Array()     # the heap: f values ...
	var hs: PackedInt32Array = PackedInt32Array()         # ... and their states, side by side

	var cost_to_initial: float = _corridor_cost(start, start, input_prev_pos, goal)
	if cost_to_initial >= 0.0:
		cost_to_initial = 500.0

	var use_rect: bool = bounding_rect.size.x != 0
	# Most searches (85% on level 12) find no way through, and only find that out by trying every
	# state in their area. A flood over a LOOSER version of the same rules settles most of them
	# first: every step the search could take, the flood can take too, so if the flood never gets to
	# the goal the search would not have either. Where it does, the search runs as it always did.
	if not _corridor_reachable(start, goal, input_prev_pos, cost_to_initial >= 0.0, bounding_rect, use_rect):
		return []

	var start_state: int = (start.x + start.y * w) * 5 + 4
	g[start_state] = 0.0
	_heap_push2(hf, hs, float(absi(start.x - goal.x) + absi(start.y - goal.y)), start_state)

	while not hs.is_empty():
		var state: int = hs[0]
		_heap_pop2(hf, hs)
		if closed[state] == 1:
			continue
		closed[state] = 1
		var cell: int = state / 5
		var cur: Vector2i = Vector2i(cell % w, cell / w)
		var entered: int = state % 5
		var prev: Vector2i = cur if entered == 4 else cur - _ASTAR_DIRS[entered]
		if cur == goal:
			var out: Array[Vector2i] = []
			var st: int = state
			while st >= 0:
				var c2: int = st / 5
				out.append(Vector2i(c2 % w, c2 / w))
				st = came[st]
			out.reverse()
			return out
		for di in 4:
			var cand: Vector2i = cur + _ASTAR_DIRS[di]
			if cand.x < 0 or cand.y < 0 or cand.x >= w or cand.y >= h:
				continue
			if use_rect and not bounding_rect.has_point(cand):
				continue
			var step_cost: float
			if input_prev_pos == cand:
				step_cost = cost_to_initial
			else:
				step_cost = _corridor_cost(prev, cur, cand, goal)
			if step_cost == -1.0:
				continue
			var next_state: int = (cand.x + cand.y * w) * 5 + di
			var gnew: float = g[state] + step_cost
			if gnew < g[next_state]:
				g[next_state] = gnew
				came[next_state] = state
				_heap_push2(hf, hs, gnew + float(absi(cand.x - goal.x) + absi(cand.y - goal.y)), next_state)
	return []

# Could the search get from `start` to `goal` at all? A flood over tiles, not states, allowing a step
# into a tile the search could enter from SOME direction: the goal; the tile the search starts from
# inside the room, where the search would allow that; or a free tile inside the margin with free tiles
# on both sides along at least one axis. The search's own rule for a step asks for free sides across
# its direction AND a free tile ahead -- stricter, so a tile it enters is always one this enters.
func _corridor_reachable(start: Vector2i, goal: Vector2i, back_tile: Vector2i, back_ok: bool,
		rect: Rect2i, use_rect: bool) -> bool:
	var w: int = game.board_size.x
	var h: int = game.board_size.y
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(w * h)
	var queue: PackedInt32Array = PackedInt32Array()
	queue.append(start.x + start.y * w)
	seen[start.x + start.y * w] = 1
	var head: int = 0
	while head < queue.size():
		var cell: int = queue[head]
		head += 1
		var cur: Vector2i = Vector2i(cell % w, cell / w)
		if cur == goal:
			return true
		for di in 4:
			var cand: Vector2i = cur + _ASTAR_DIRS[di]
			if cand.x < 0 or cand.y < 0 or cand.x >= w or cand.y >= h:
				continue
			if use_rect and not rect.has_point(cand):
				continue
			var ci: int = cand.x + cand.y * w
			if seen[ci] == 1:
				continue
			var ok: bool = cand == goal or (back_ok and cand == back_tile)
			if not ok and cand.x >= board_margin and cand.y >= board_margin \
					and cand.x < w - board_margin and cand.y < h - board_margin and _pipe_mask[ci] == 0:
				ok = (not _blocks(cand + Vector2i(0, 1), goal, w, h) and not _blocks(cand - Vector2i(0, 1), goal, w, h)) \
					or (not _blocks(cand + Vector2i(1, 0), goal, w, h) and not _blocks(cand - Vector2i(1, 0), goal, w, h))
			if ok:
				seen[ci] = 1
				queue.append(ci)
	return false

# GenericGameUtil._heap_push / _heap_pop on two parallel arrays: the same comparisons, so the same order.
func _heap_push2(hf: PackedFloat64Array, hs: PackedInt32Array, f: float, st: int) -> void:
	hf.append(f)
	hs.append(st)
	var i: int = hf.size() - 1
	while i > 0:
		var p: int = (i - 1) >> 1
		if hf[p] <= f:
			break
		hf[i] = hf[p]
		hs[i] = hs[p]
		i = p
	hf[i] = f
	hs[i] = st

func _heap_pop2(hf: PackedFloat64Array, hs: PackedInt32Array) -> void:
	var last_f: float = hf[hf.size() - 1]
	var last_s: int = hs[hs.size() - 1]
	hf.resize(hf.size() - 1)
	hs.resize(hs.size() - 1)
	var n: int = hf.size()
	if n == 0:
		return
	var i: int = 0
	while true:
		var l: int = i * 2 + 1
		if l >= n:
			break
		var r: int = l + 1
		var c: int = l
		if r < n and hf[r] < hf[l]:
			c = r
		if hf[c] >= last_f:
			break
		hf[i] = hf[c]
		hs[i] = hs[c]
		i = c
	hf[i] = last_f
	hs[i] = last_s

#endregion create_rooms


# THE BOARD IS BUILT IN SLICES. Building it in one go froze the game: the briefing card could not
# take the Start press until the build was done -- about 0.13 s on level 1 and 2.2 s on level 12 on a
# desktop (mostly placing the rooms and finding their corridors), longer on a slower machine. Every
# loop of the build now calls _breathe(), which hands the frame back once BUILD_SLICE_US of work has
# gone by, so input is taken between slices.
# (28 ms, 2026-12-25: with 14 and the picture's own share a frame just missed one refresh and waited for the next, so half the build was
# waiting; level 8 took 1.9 s and takes 1)
const BUILD_SLICE_US: int = 28000
var _slice_start: int = 0
# A build in progress, from the moment new_game() gets past waiting for the last one until the board is
# done. A new round waits for it: two builds interleaving across frames would share one board.
var _building: bool = false

func _breathe() -> void:
	if Time.get_ticks_usec() - _slice_start > BUILD_SLICE_US:
		await get_tree().process_frame
		_slice_start = Time.get_ticks_usec()

func create_board() -> void:
	_building = true      # already set by new_game(); here too for any other caller
	_slice_start = Time.get_ticks_usec()
	_fit_ground_to_board()
	# rng = RandomNumberGenerator.new()
	# rng.seed = 1110

	game.colors.shuffle()
	_room_looks = range(ROOM_LOOKS.LOOKS.size())
	_room_looks.shuffle()

	board.clear()
	for row_index in game.board_size.y:
		var row: Array[OneCell]
		row.resize(game.board_size.x)
		for col_index in game.board_size.x:
			row[col_index] = OneCell.new()
		board.append(row)
	_build_framed = false

	await get_tree().process_frame

	# if get_tree():
	# 	get_tree().reload_current_scene()

	await create_rooms(num_rooms, board_margin)
	# for row in range(board_margin,game.board_size.y-board_margin):
	# 	for col in range(board_margin,game.board_size.x-board_margin):
	# 		add_pipe(Vector2i(col,row))
	
	# (no nodes off the floor, as in Mind Palace: thousands of cells a board that drew nothing and that nothing read; and every tile's
	# look is set as it is added and again by zoom_camera() below)
	add_player()
	# Built in the whole-mansion view: that is what is shown behind the briefing and during the
	# preview, so the camera never shows one room, zooms out, and zooms back in.
	zoom_camera(false)

	add_bricks()
	add_drains()
	add_furniture()
	_add_flood_layer()
	room_shares = []

	# zoom_camera(false)
	_building = false
	_board_ready = true
	if game.tutorial_mode:
		# The tutorial teaches all of this by doing it: no briefing, straight in.
		_on_closed_intro_popup()
	else:
		_release_brief()

	game.play_sound("rain")
	started_sounds = true

# The real briefing and its Start button, once the board is built and the card has been up at least
# BRIEF_HOLD_MS. The room count is the board's own, not the plan's.
func _release_brief() -> void:
	var brief = _brief
	# Checked against the clock each frame: a timer is only looked at once a frame and let the hold
	# end a few milliseconds short.
	while Time.get_ticks_msec() - _brief_shown_ms < BRIEF_HOLD_MS:
		await get_tree().process_frame
	if brief == null or not is_instance_valid(brief) or brief != _brief:
		return      # a newer round has replaced this card
	brief.release(_brief_text(rooms.size()))

# THE WHOLE MANSION FIRST. Storm is not an exploration game: the board is built in the mansion view,
# and once Start is pressed that view stays for PREVIEW_SEC, with the HUD's countdown (the one Lights
# Out uses), and then glides into the room the player starts in. A one-room level has nothing to
# preview -- the mansion view already shows all of it -- so it is played in that view, with no
# countdown and no zoom. Nothing happens during it: level_is_ready stays false, so no leak
# starts and the player cannot move, and _start_playing() resets the storm clock afterwards. The
# tutorial goes straight in, as it always has.
const PREVIEW_SEC: int = 5
const ZOOM_IN_SEC: float = 0.7
var _preview_round: int = 0             # which round a countdown belongs to

func _on_closed_intro_popup():
	if game.tutorial_mode:
		zoom_camera(true)
		game.level_is_ready = true
		_start_playing()
		return
	# One room: nothing to preview, so no countdown -- but it is played framed like every other
	# level, glided into from the mansion view. (It used to be played in the mansion view, smaller
	# than any other level's room.)
	if rooms.size() <= 1:
		var one_round: int = _preview_round
		await _glide_to_player()
		if one_round != _preview_round or game.level_is_done:
			return
		zoom_camera(true)
		game.level_is_ready = true
		_start_playing()
		return
	_preview_round += 1
	var this_round: int = _preview_round
	# Unpaused, so the countdown runs; the round itself has not started (level_is_ready is false).
	game.pause(false)
	MainGlobals.global_start_countdown(PREVIEW_SEC)
	await MainGlobals.sig_global_countdown_finished
	if this_round != _preview_round or player == null or game.level_is_done:
		return      # the round was left or replaced during the preview
	await _glide_to_player()
	if this_round != _preview_round:
		return
	zoom_camera(true)
	game.level_is_ready = true
	_start_playing()

# From the whole mansion to the player's room: the camera glides to the frame of the player's room.
func _glide_to_player() -> void:
	if game_cam == null or player == null:
		return
	var f: Dictionary = _room_frame(maxi(_player_room(), 0))
	var tw: Tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(game_cam, "position", f["pos"], ZOOM_IN_SEC)
	tw.tween_property(game_cam, "zoom", Vector2.ONE * float(f["zoom"]), ZOOM_IN_SEC)
	await tw.finished

func close_to_corridor(p:Vector2i, dist:int):
	for add_r in range(-dist,dist+1):
		for add_c in range(-dist,dist+1):
			var q = p + Vector2i(add_c,add_r)
			if game.in_board(q) and board[q.y][q.x].is_corridor:
				return true
	return false

func dist_to_player(p:Vector2i):
	return (p - player.board_pos).length()

# furniture_per_room pieces in every room (StormLevelConfig). The kinds are dealt in a shuffled
# order, going round them again when a room wants more than there are kinds.
func add_furniture():
	var per_room: int = int(_cfg.get("furniture_per_room", 1))
	var kinds: Array = furniture.keys()
	kinds.shuffle()
	var next_kind: int = 0
	for r in rooms:
		for _i in per_room:
			var kind_name: String = kinds[next_kind % kinds.size()]
			var f = furniture[kind_name]
			next_kind += 1
			var p: Vector2i
			if WALK_OVER_FURNITURE.has(kind_name):
				p = MainGlobals.pick_one_cell(r.position.x, r.position.y, r.end.x-1, r.end.y-1,
					func(x,y): return board[y][x].is_fillable())
			else:
				# a piece the player cannot step through: off the room's edge (so it never stands in a
				# doorway or beside one) and with nothing solid around it (so it never walls a cell in),
				# as the bricks are kept off the edge
				p = MainGlobals.pick_one_cell(r.position.x+1, r.position.y+1, r.end.x-2, r.end.y-2,
					func(x,y): return board[y][x].is_fillable() and dist_to_player(Vector2i(x,y)) >= 1 \
						and not _solid_near(Vector2i(x,y)))
			if p.x >= 0:
				board[p.y][p.x].pipe.set_furniture(f[0], f[1], f[2])

# anything solid (a brick, a blocking piece) in the 8 cells round `c`
func _solid_near(c: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var q: Vector2i = c + Vector2i(dx, dy)
			var n = bcell(q)
			if n != null and n.ispipe and (n.pipe.has_brick >= 0 or _blocks_feet(n)):
				return true
	return false

func add_bricks():
	var brick0 = game.rng.randi_range(0,2)
	for r in rooms:
		brick0 += 1
		for nb in range(num_bricks_per_room):
			var p = MainGlobals.pick_one_cell(r.position.x+1, r.position.y+1, r.end.x-2, r.end.y-2, 
				func(x,y): return board[y][x].is_fillable() and dist_to_player(Vector2i(x,y)) >= 1)

			if p.x >= 0:
				var cell = board[p.y][p.x]
				cell.pipe.has_brick = brick0
				cell.pipe.set_rot(board)

var player_cam = null
var game_cam = null

# ONE CAMERA, FRAMING A ROOM. During play it shows the room the player is in, as large as it fits:
# the room's tiles plus FRAME_MARGIN of a tile on each side -- enough for the walls, which are drawn
# on the room's side of the tile ring around it (4 px of 40) -- across the screen's width, or between
# the HUD strip and the button bar if the room is too tall for that. It used to follow the player
# with a fixed 14-tile view: two tiles of margin round a small room, and a 13-wide room with its
# walls did not fit at all. Walking into another room glides the frame over (ROOM_GLIDE_SEC); in a
# corridor it follows the player at the zoom it had. Before play (zoom_in false) it frames every room
# the same way -- the mansion view, which is also the play view of a one-room level.
const FRAME_MARGIN: float = 0.25
const HUD_TOP: float = 60.0
const ROOM_GLIDE_SEC: float = 0.45
var _framed_room: int = -2
var _frame_tween: Tween = null

# ONE ZOOM FOR THE WHOLE ROUND: the one that fits the mansion's LARGEST room (_play_zoom, set when the
# camera first frames a room). Each room at its own largest size changed the zoom from room to room
# (rooms of 9 to 13 tiles: up to 1.4x), which was not nice to watch; a smaller room now sits in the
# middle of the same view. (Mind Palace, whose rooms vary more, had it first.)
var _play_zoom: float = -1.0

func _largest_room_zoom() -> float:
	var z: float = INF
	for r in rooms:
		z = minf(z, float(_frame_for(Rect2(r))["zoom"]))
	return z

# Where the camera goes, and how far in, to show `r` (in tiles) as large as it fits -- or, given
# `fixed_zoom`, at that zoom, centred the same way.
func _frame_for(r: Rect2, fixed_zoom: float = -1.0) -> Dictionary:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var bottom: float = 70.0 if MainGlobals.is_mobile() else 44.0
	var t: float = float(game.tile_size)
	var w_px: float = (r.size.x + 2.0 * FRAME_MARGIN) * t
	var h_px: float = (r.size.y + 2.0 * FRAME_MARGIN) * t
	var z: float = minf(view.x / w_px, (view.y - HUD_TOP - bottom) / h_px)
	if fixed_zoom > 0.0:
		z = fixed_zoom
	var top_left: Vector2 = game.board_to_px(Vector2i(r.position)) - Vector2(t, t) * 0.5
	var center: Vector2 = top_left + r.size * t * 0.5
	# Centred in the band between the HUD strip and the button bar, not in the whole screen.
	return {"pos": center - Vector2(0.0, (HUD_TOP - bottom) * 0.5) / z, "zoom": z}

# How far a corridor can run outside the two rooms it joins: its search is kept to their outline grown
# by this (add_corridors). So every corridor lies within the rooms' outline grown by it.
const CORRIDOR_REACH: int = 3

# EVERYTHING BUILT, in tiles: the rooms' outline grown by CORRIDOR_REACH, kept to the board. The whole
# view used to frame the rooms alone, and in most builds some corridor ran outside them -- up to 3
# tiles, in 9 of 12 Storm builds and 10 of 12 Mind Palace ones measured -- and was drawn off screen.
# The bound, not the corridors actually built: it is known before they are, so the view the build is
# shown in (Storm) is the view it ends in.
func _castle_rect() -> Rect2:
	var bbox: Rect2i = rooms[0]
	for r in rooms:
		bbox = bbox.merge(r)
	return Rect2(bbox.grow(CORRIDOR_REACH).intersection(Rect2i(Vector2i.ZERO, game.board_size)))

func _player_room() -> int:
	if player == null:
		return -1
	var p: Vector2i = player.board_pos
	if p.y < 0 or p.y >= board.size() or p.x < 0 or p.x >= (board[p.y] as Array).size():
		return -1
	return int(board[p.y][p.x].room_id)

func _room_frame(room_id: int) -> Dictionary:
	if _play_zoom <= 0.0 and not rooms.is_empty():
		_play_zoom = _largest_room_zoom()
	return _frame_for(Rect2(rooms[clampi(room_id, 0, rooms.size() - 1)]), _play_zoom)

func _set_cam(frame: Dictionary) -> void:
	# A glide still running would carry on past this and undo it.
	if _frame_tween != null and _frame_tween.is_valid():
		_frame_tween.kill()
	if game_cam == null:
		create_game_camera(float(frame["zoom"]), frame["pos"])
	game_cam.zoom = Vector2.ONE * float(frame["zoom"])
	game_cam.position = frame["pos"]
	game_cam.enabled = true
	if player_cam != null:
		player_cam.enabled = false

func zoom_camera(zoom_in: bool):
	game.zoomed_in = zoom_in
	for pipe in pipes:
		pipe.set_rot(board)
	if rooms.is_empty():
		return
	if zoom_in:
		_play_zoom = _largest_room_zoom()
		var rid: int = _player_room()
		_framed_room = rid if rid >= 0 else 0
		_set_cam(_room_frame(_framed_room))
	else:
		_framed_room = -2
		_set_cam(_frame_for(_castle_rect()))
		_fit_ground_to_board()     # the lawn and the rain reach as far as this widest view

# WHILE THE BOARD IS BUILT, behind the briefing, the camera is already on the mansion view that
# zoom_camera(false) sets at the end, so what is shown going up is what will be played on, and nothing
# zooms. That view needs the rooms, so they are placed first, unseen -- a fraction of a second: every
# room is down within a few slices of the build -- then the camera goes straight to them and they
# appear together, and the corridors and walls are drawn in live. Framing each room as it was placed
# was tried: the first room filled the screen and the view then zoomed far out, since every room is
# placed in the first few frames and the rest of the build is the corridors.
var _build_framed: bool = false

func _frame_build() -> void:
	_build_framed = true
	zoom_camera(false)
	for pipe in pipes:
		pipe.visible = true
	floors_changed()
	# the walls appear WITH the rooms, not at the end of the build
	_add_wall_shade()
	_add_house_walls()

func _redraw_house() -> void:
	for n in [_house_walls, _house_shadow, _wall_shade]:
		if n != null and is_instance_valid(n):
			n.queue_redraw()
	# (the windows follow the walls: _draw_house_walls lists them anew)

# During play: glide to the room the player has walked into; in a corridor, keep them in view.
func _follow_player_room(delta: float) -> void:
	if not game.zoomed_in or game_cam == null or player == null or rooms.is_empty():
		return
	var rid: int = _player_room()
	if rid >= 0 and rid != _framed_room:
		_framed_room = rid
		var f: Dictionary = _room_frame(rid)
		if _frame_tween != null and _frame_tween.is_valid():
			_frame_tween.kill()
		_frame_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_frame_tween.tween_property(game_cam, "position", f["pos"], ROOM_GLIDE_SEC)
		_frame_tween.tween_property(game_cam, "zoom", Vector2.ONE * float(f["zoom"]), ROOM_GLIDE_SEC)
	elif rid < 0:
		# Out of every room: the next room walked into is framed afresh, even the one just left. The
		# frame was only redone for a DIFFERENT room, so walking out into a corridor (which the camera
		# follows) and back into the same room left the view where the corridor had taken it, and the
		# player walked off the edge of the screen.
		_framed_room = -1
		if _frame_tween == null or not _frame_tween.is_running():
			game_cam.position = game_cam.position.lerp(player.global_position, clampf(delta * 6.0, 0.0, 1.0))

func create_game_camera(game_camscale, game_center):
	game_cam = Camera2D.new()
	add_child(game_cam)
	game_cam.zoom = Vector2(game_camscale,game_camscale)
	game_cam.position_smoothing_enabled = false
	# game_cam.position_smoothing_speed = 10
	game_cam.position = game_center
	game_cam.enabled = true
	if player_cam != null:
		player_cam.enabled = false

func create_player_camera(player_camscale):
	if player == null:
		return
	player_cam = Camera2D.new()
	player.add_child(player_cam)

	player_cam.zoom = Vector2(player_camscale,player_camscale)
	player_cam.position_smoothing_enabled = false
	# player_cam.position_smoothing_speed = 10
	player_cam.enabled = true
	player_cam.limit_left = game.board_to_px(Vector2i(0,0)).x
	player_cam.limit_top = game.board_to_px(Vector2i(0,0)).y
	player_cam.limit_right = game.board_to_px(Vector2i(game.board_size.x-1,0)).x
	player_cam.limit_bottom = game.board_to_px(Vector2i(0,game.board_size.y-1)).y
	if game_cam != null:
		game_cam.enabled = false

			
func on_player_is_really_moving(is_moving: bool):
	if is_moving:
		game.play_sound("feet")
	else:
		game.stop_sound("feet")

# A route the player could ACTUALLY walk, in screen coordinates, for the tutorial's drag demo.
# Asks the game's own pathfinder rather than inventing a shape, so the demonstrated route respects
# walls and furniture instead of pointing straight through them.
func tutorial_demo_route() -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	if player == null or not is_instance_valid(player):
		return out
	var start: Vector2i = player.board_pos
	var best: Array = []
	for radius in [4, 3, 5, 2]:
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if absi(dx) + absi(dy) != radius or dx == 0 or dy == 0:
					continue
				var q: Vector2i = start + Vector2i(dx, dy)
				if not can_go_to(q):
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
	var to_screen: Transform2D = player.get_global_transform_with_canvas() \
		* player.get_global_transform().affine_inverse()
	for cell in best:
		out.append(to_screen * game.board_to_px(cell))
	return _smoothed_demo(out)

# Round the grid corners off so the trail curves the way a finger does.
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

func can_go_to(p):
	if !game.in_board(p, board_margin):
		return false
	var cell = board[p.y][p.x]
	var cond = cell.ispipe && cell.pipe.has_brick < 0 && not _blocks_feet(cell)
	return cond

# WHAT CAN BE STEPPED ON (2026-11-16): a rug, a rag on the floor, a drain's grate, a tape-fixed leak; NOT
# the vase of flowers or the television, nor a bucket, cup or plate standing under a leak ("some things
# can be walked on (rug) but most should not"). The player walked through all of them. Nothing is lost:
# a tool is placed, emptied and taken back from the next cell over (create_actions_popup: distance 0 or
# 1), and the furniture that blocks never stands where it could shut a way (add_furniture).
const WALK_OVER_FURNITURE: Array = ["rug"]
const BLOCKING_TOOLS: Array = ["bucket", "cup", "plate"]

func _blocks_feet(cell) -> bool:
	if not cell.ispipe or cell.pipe == null or not is_instance_valid(cell.pipe):
		return false
	if cell.pipe.furniture_value > 0 and not WALK_OVER_FURNITURE.has(cell.pipe.furniture_kind()):
		return true
	return cell.action != null and BLOCKING_TOOLS.has(cell.action.name)
	
# THE PLAYER RUNS IN A CORRIDOR. Nothing happens there -- no leak, no tool, no furniture -- so a corridor
# is only the way from one room to the next, and walking it at room pace was dead time. Each step
# into a corridor tile is taken at the level's `corridor_run` times the walking speed
# (StormLevelConfig), each step into a room at the walking speed again -- and in a corridor the next
# step does not wait for the game tick (_process()).
func _set_player_pace(q: Vector2i) -> void:
	var run: float = float(_cfg.get("corridor_run", 1.0)) if bcell(q).room_id < 0 else 1.0
	player.speed_scale = player_max_speed_scale * run

func move_player_on_tick():
	if player == null:
		return
	if !player.need_to_major_tick():
		return

	var cell = bcell(player.board_pos)
	player.set_major_tick_now()

	var p = player.board_pos

	if player.path.size() > 0:
		var q = player.path[0]
		if !can_go_to(q):
			# blocked (a cell that became solid): drop the rest -- kept, it froze the player for good
			player.path.clear()
			next_player_dir = -1
			return
		else:
			q = player.path.pop_front()
			var vdir = q - p
			var dir = game.dt_to_dir(vdir)
			player.direction = dir
			next_player_dir = dir
			_set_player_pace(q)
			player.set_board_pos(q, board)
			if player.path.size() == 0:
				if bcell(q).room_id < 0:
					next_player_dir = dir
				else:
					next_player_dir = -1
			return

	if game.in_board(p) and next_player_dir >= 0:
		var dir = next_player_dir
		var vdir = DirArray[dir]
		var q = p + vdir
		if !can_go_to(q) and cell.room_id < 0:
			dir = (next_player_dir + 1) % 4
			vdir = DirArray[dir]
			q = p + vdir
			if !can_go_to(q):
				dir = (next_player_dir + 3) % 4
				vdir = DirArray[dir]
				q = p + vdir
		if can_go_to(q):
			player.direction = dir
			mark_visited_room(board[q.y][q.x].room_id)
			_set_player_pace(q)
			player.set_board_pos(q, board)
			if bcell(q).room_id < 0:
				next_player_dir = dir
				return
	next_player_dir = -1

var last_major_tick_ms = -10000.0
func tick():
	if game.level_is_done:
		return

	if game.game_time - last_time_showed_blackout > next_blackout_duration_s * 1000 and started_sounds:
		sig_blackout.emit()
		last_time_showed_blackout = game.game_time
		var dark: Array = _cfg.get("blackout_every_sec", [10, 20])
		next_blackout_duration_s = rng.randf_range(float(dark[0]), float(dark[1]))

	if !game.level_is_ready:
		return

	var now = game.game_time
	if now - last_time_added_leak > next_duration_for_leak_ms:
		add_leak()
		last_time_added_leak = now
	if now - last_major_tick_ms > game.major_tick_time_ms * game.time_scale:
		last_major_tick_ms = now
		_check_floods()
	_soak_towels(now)

	# if all_agents_done():
	# 	level_is_done(true)
	# 	return
	
	move_player_on_tick()

	if game.game_time - last_time_played_water_drop > next_water_drop_duration_s * 1000:
		game.play_sound("water_drop")
		last_time_played_water_drop = game.game_time
		next_water_drop_duration_s = game.rng.randf_range(2, 8)

	# if game.game_time - time_started_level_ms >= storm_duration_s * 1000:
	# 	level_is_done(true)

func add_leak():
	# Leaks appearing and leaks overflowing are the two events worth counting: the share that
	# overflowed says how well the player kept up, in a way the score cannot.
	game.record_count("leaks_appeared")
	var every: Array = _cfg.get("leak_every_ms", [2000, 4000])
	next_duration_for_leak_ms = game.rng.randf_range(float(every[0]), float(every[1]))
	for i in range(100):
		var room_id = game.rng.randi_range(0, rooms.size()-1)
		var r = rooms[room_id]
		var p = MainGlobals.pick_one_cell(r.position.x, r.position.y, r.end.x-1, r.end.y-1, func(x,y): return board[y][x].is_fillable())

		if p.x >= 0:
			var cell = board[p.y][p.x]
			# A tile already leaking can be picked again; that is not a new leak to point at.
			var is_new: bool = not cell.pipe.water_active
			cell.pipe.start_leak()
			if is_new and rooms.size() > 1 and _arrows != null:
				_arrows.track(cell.pipe, float(_cfg.get("arrow_ms", 2000)))
			game.play_sound("swoosh")
			game.tutorial_notify("leak_started")
			return

# ONLY OUR OWN CARD MOVES THE GAME ON. The game used to listen to the app-wide "a card closed"
# signals, which fire for EVERY card -- so with two cards up (see level_is_done's guard), closing
# the top one started the next round and its "Level N" briefing opened over the card still showing.
# Each card is now followed through its own `closed` signal.
func _on_round_card_closed() -> void:
	sig_level_is_done.emit(last_level_was_a_win)

# A ROUND ENDS ONCE. Nothing used to stop a second call, and there were several ways to make one:
# the HUD re-sends sig_time_over on every score change once the clock is at zero, and a WON round
# frees the board and waits a frame before its card goes up -- a countdown tick in that frame ended
# the round again and put up a second card.
func level_is_done(didwin: bool):
	if game.level_is_done:
		return
	close_inventory()
	if _arrows != null:
		_arrows.clear()
	last_level_was_a_win = didwin
	game.level_is_done = true
	game.stop_sound("rain")
	game.stop_sound("feet")
	BE.send_event("level_done", "Storm", {
		"level": level,
		"round_in_level": round_in_level,
		"didwin": int(didwin),
	})
	var time_from_start_s: float = (game.game_time - time_started_level_ms) / 1000.0
	if didwin:
		_add_points("outcome", WIN_POINTS)
		var worst_now: float = float(count_round_stats()["worst"])     # fresh, not the last tick's
		_add_points("margin", maxi(0, int(round((room_ruin() - worst_now) * 100.0))))
	else:
		_add_points("outcome", -LOSS_POINTS)
	var stats: Dictionary = count_round_stats()
	# One fact per line: the card sets them as a table, so the "  |  " and double-space packing
	# that squeezed five numbers onto two lines is no longer buying anything.
	var rain: Dictionary = rain_stats()
	# The worst room next to the line it had to stay under, so the card says how close it was.
	var stats_str: String = "\n\nWorst room: %d%% flooded\nRoom is lost at: %d%%\nRain caught: %d%%\nScore: %d\nTime: %d s\nSaved: %d\nRuined: %d" % [
		int(round(float(stats["worst"]) * 100.0)), int(round(room_ruin() * 100.0)),
		int(round(float(rain["caught"]) * 100.0)),
		game.score, int(time_from_start_s), stats["saved"], round_items_lost]
	if didwin:
		game.need_to_increase_level = true
		if need_to_increase_level():
			_file_level_score()
			MainGlobals.global_level_is_done(true)
			game.emit_sig_level_is_done(true)      # its record
			# The level summary shows the same numbers as a round card: it used to show none.
			var done_card = game.show_level_done_popup(self, "", "", level, stats_str)
			done_card.closed.connect(_on_round_card_closed)
		else:
			var cur_round: int = round_in_level + 1
			reset()
			await get_tree().process_frame
			var won_card = game.show_game_popup(self, "Well done!", "Round %d of Level %d\ncompleted%s" % [cur_round, level, stats_str])
			won_card.closed.connect(_on_round_card_closed)
	else:
		var cur_round: int = round_in_level + 1
		var why: String = "A room flooded!" if _ruined_room >= 0 else "House flooded!"
		var lost_card = game.show_game_popup(self, "Oh no!", "%s\nRound %d of Level %d%s" % [why, cur_round, level, stats_str])
		lost_card.closed.connect(_on_round_card_closed)

func need_to_increase_level() -> bool:
	return round_in_level >= rounds_per_level - 1

func _advance_if_needed() -> void:
	if game == null:
		return
	if game.need_to_increase_level:
		round_in_level += 1
		if round_in_level >= rounds_per_level:
			round_in_level = 0
			level += 1
			game.add_life()
	_apply_level()

# Each tool's capacity, in tile-fulls; how MANY of each is a level setting (StormLevelConfig "tools").
# Tape holds nothing: it stops the leak. Also the order the tools are dealt and numbered in.
const TOOL_CAPACITY: Array = [["bucket", 1.0], ["rag", 1.0], ["fix", 0.0], ["cup", 0.55], ["plate", 9.0 / 40.0]]
# This level's row of StormLevelConfig -- every difficulty setting comes from here.
var _cfg: Dictionary = {}

func _apply_level() -> void:
	if game == null:
		return
	_cfg = game.endless_cfg(StormLevelConfig.get_level(level), StormLevelConfig.LEVELS, StormLevelConfig.ENDLESS)
	var board_n: int = int(_cfg["board"])
	game.forced_board_size = Vector2i(board_n, board_n)
	num_rooms = mini(MAX_POSSIBLE_ROOMS, int(_cfg["rooms"]))
	room_min_size = int(_cfg["room_size"][0])
	room_max_size = int(_cfg["room_size"][1])
	rounds_per_level = int(_cfg["rounds"])
	player_max_speed_scale = float(_cfg["player_speed"])
	num_bricks_per_room = int(_cfg["bricks_per_room"])
	storm_duration_s = float(_cfg["storm_sec"])
	game.set_time_left(0, 0, storm_duration_s)
	available_actions = []
	var tools: Dictionary = _cfg["tools"]
	var id: int = 0
	for tc in TOOL_CAPACITY:
		for _n in range(int(tools.get(tc[0], 0))):
			id += 1
			available_actions.append(CAction.new(tc[0], id, 0, tc[1]))
	_fill_rate = float(_cfg["fill_rate"])
	game.init_sizes()

func add_player_at(p: Vector2i, direction: int):
	if player != null:
		player.queue_free()
		player_cam = null
	player = player_scene.instantiate()
	add_child(player)
	if _arrows != null:
		_arrows.set_player(player)
	player.reset()
	player.direction = direction
	player.board_pos = p
	# player.speed_scale = rng.randf_range(0.8, player_max_speed_scale)
	player.speed_scale = player_max_speed_scale
	# player.player_pressed.connect(on_agent_pressed)
	player.sig_is_really_moving.connect(on_player_is_really_moving)
	board[p.y][p.x].has_agent = true
	# agent.hit.connect(on_agent_hit)
	# player.remove_player.connect(on_player_remove_player)
	player.set_pos(game.board_to_px(p), direction)
	mark_visited_room(board[p.y][p.x].room_id)

	var color = Color(0.1,0.5,0.99) #game.next_color()
	# var color = Color(0.99,0.5,0.19) #game.next_color()
	player.set_color(color)

func mark_visited_room(room_id):
	visited_rooms[room_id] = true

func add_player():
	var p = game.get_board_center()
	add_player_at(p, 1)


var colors_for_popup: Array = []
func on_player_remove_player(_arrived: bool):		
	if _arrived:
		zoom_camera(false)
		await get_tree().process_frame
		# var n:int = min(MAX_POSSIBLE_ROOMS, rooms.size())
	else:	
		level_is_done(false)
	# if player != null:
	# 	player.queue_free()
	# 	player = null
	# 	player_cam = null
	# level_is_done(arrived)

# The water on the floor, drawn once for the whole board (see flood_layer.gd). Added after every
# tile so that, at the same z as the tiles' floors, it draws over them by tree order.
var _flood: StormFloodLayer = null

func _add_flood_layer() -> void:
	if _flood != null and is_instance_valid(_flood):
		_flood.queue_free()
	_add_wall_shade()
	_add_house_walls()
	_plant_garden.call_deferred()
	_flood = StormFloodLayer.new()
	add_child(_flood)
	var top_left: Vector2 = game.board_to_px(Vector2i.ZERO) - Vector2.ONE * float(game.tile_size) * 0.5
	_flood.setup(self, board, game.board_size, float(game.tile_size), top_left)

# THE WALLS CAST A SOFT SHADOW INTO EACH ROOM: a band along every edge where a room's floor meets
# anything that is not more of that room (the outside, a corridor, another room), fading out over
# WALL_SHADE of a tile -- except across a doorway, which is open. It makes a room an enclosed space
# lit from inside rather than a flat colored box. On the floor's own z, added just before the water,
# so the water draws over it.
# THE CORNERS ARE ROUNDED (2026-11-01). Two bands overlapping in a corner added their shade up (a dark
# corner); mitered to meet on the diagonal, the diagonal was the lightest line there and read as a
# hairline gap. Now the straight bands stop short of a corner and a small patch fills it, its shade
# from a SMOOTH minimum of the distances to the two walls, so the shade turns the corner without a
# crease; an inside corner (an L-shaped room) gets a round patch, where it used to have a notch.
const WALL_SHADE: float = 0.30
const WALL_SHADE_ALPHA: float = 0.42
const CORNER_STEPS: int = 5
var _wall_shade: Node2D = null

# THE HOUSE'S WALLS (2026-11-12): white plaster walls with a dark outline round every room and hallway --
# along each edge where floor meets anything that is not floor -- and WINDOWS in the rooms' outer walls,
# glass with rain running down it. Drawn like Mind Palace's: the plaster of EVERY wall first, then the
# lines, so a corner never loses a stretch of its line; a wall runs on past an OUTSIDE corner, stops at
# a straight joint, and its outer line stops a wall's width short at an INSIDE corner. The rooms used to
# lie on the rainy ground like rugs.
const GARDEN: GDScript = preload("res://storm/scripts/garden.gd")
var _garden: Node2D = null

# the garden, once the house stands as it will be (the windows are listed as the walls are drawn, a frame later)
func _plant_garden() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var bg: Node = get_node_or_null("BgLayer")
	var field: Control = bg.get_node_or_null("GrassField") as Control if bg != null else null
	if field == null or _rain == null or not is_inside_tree():
		return
	if _garden != null and is_instance_valid(_garden):
		_garden.queue_free()
	if _yard != null and is_instance_valid(_yard):
		_yard.release()
	_garden = GARDEN.new()
	bg.add_child(_garden)
	bg.move_child(_garden, _rain.get_index())
	var wide: float = float(game.tile_size) * 6.0
	_garden.plant(Rect2(field.position, field.size).grow(-1.0) if field.size.x > wide else Rect2(field.position, field.size),
		Vector2i(board[0].size(), board.size()), _is_house_floor, func(c: Vector2i) -> Vector2: return game.board_to_px(c), float(game.tile_size), _window_list)
	_garden.modulate.a = 0.0
	var grow: Tween = MainGlobals.make_tween().bind_node(_garden)
	grow.tween_property(_garden, "modulate:a", 1.0, 0.6)
	grow.tween_callback(_bake_yard)

# THE YARD, DRAWN ONCE (2026-12-28): the lawn and the garden under the live rain, 5 ms of a phone's frame. While the view glides between rooms it is live.
# (The house is in front of the rain, so it cannot be in the same picture.)
var _yard: StillGround = null

func _bake_yard() -> void:
	if not is_inside_tree() or _garden == null or not is_instance_valid(_garden):
		return
	if _yard == null or not is_instance_valid(_yard):
		_yard = StillGround.attach(self)
		_yard.stretch_to = 2.0
	_yard.bake([_garden.get_parent().get_node_or_null("GrassField"), _garden])

const HOUSE_WALL: float = 0.18          # thickness, in tiles (0.16 "a thin white frame", 0.24 "too thick")
var _house_walls: Node2D = null
var _house_shadow: Node2D = null
var _house_windows: Node2D = null       # the windows: their own node, redrawn when the lightning on them changes
var _windows_lit: float = 0.0
var _window_list: Array = []            # [center, along, out], filled by _draw_house_walls

const HEAP: GDScript = preload("res://scripts/shape_heap.gd")      # the walls, their shade and the windows: a draw each, not thousands

# THE FLOORS OF THE WHOLE HOUSE, one mesh (2026-12-24): a square a tile, its look in the corner colors (pipe.floor_look).
# Redrawn only as the house is built. At the tiles' own z (-1), added before the shade and the water, so it lies under both.
var _floors: Node2D = null

func floors_changed() -> void:
	if _floors == null or not is_instance_valid(_floors):
		_floors = Node2D.new()
		_floors.z_index = -1
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = preload("res://storm/scripts/room_floor.gdshader")
		mat.set_shader_parameter("origin", game.board_to_px(Vector2i.ZERO) - Vector2.ONE * float(game.tile_size) * 0.5)
		_floors.material = mat
		_floors.draw.connect(_draw_floors.bind(_floors))
		add_child(_floors)
	_floors.queue_redraw()

func _draw_floors(node: Node2D) -> void:
	if not _build_framed:
		return
	var h: float = float(game.tile_size) * 0.5
	var heap: RefCounted = HEAP.new()
	var uv: PackedVector2Array = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	for pipe in pipes:
		if is_instance_valid(pipe):
			var at: Vector2 = pipe.position
			var look: Color = pipe.floor_look
			heap.quad(PackedVector2Array([at + Vector2(-h, -h), at + Vector2(h, -h), at + Vector2(h, h), at + Vector2(-h, h)]),
				PackedColorArray([look, look, look, look]), uv)
	heap.send(node)

func _add_house_walls() -> void:
	for n in [_house_walls, _house_shadow, _house_windows]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_house_shadow = Node2D.new()
	# UNDER the floor tiles (z -1): drawn over them, the shadow fell INWARD too, a dark band across the
	# corridor and a dark square at every doorway's corner; the floor now covers whatever falls inward
	_house_shadow.z_index = -2
	_house_shadow.draw.connect(_draw_house_walls.bind(true, _house_shadow))
	add_child(_house_shadow)
	_house_walls = Node2D.new()
	_house_walls.z_index = 1
	var plaster: ShaderMaterial = ShaderMaterial.new()
	plaster.shader = preload("res://storm/scripts/house_wall.gdshader")
	_house_walls.material = plaster
	_house_walls.draw.connect(_draw_house_walls.bind(false, _house_walls))
	add_child(_house_walls)
	# the windows OVER the walls (made before them, the walls covered them)
	_house_windows = Node2D.new()
	_house_windows.z_index = 1
	_house_windows.draw.connect(_draw_house_windows.bind(_house_windows))
	add_child(_house_windows)

func _is_house_floor(q: Vector2i) -> bool:
	if q.y < 0 or q.y >= board.size() or q.x < 0 or q.x >= board[q.y].size():
		return false
	var o = board[q.y][q.x]
	return o != null and o.ispipe

# Each drawing is handed ITS OWN node (bound at connect): reading the level's variable, an old node still
# drawing once after a new level began drew onto the new one or onto null -- the crash on changing level.
func _draw_house_walls(shadow: bool, node: Node2D) -> void:
	var t: float = float(game.tile_size)
	var w: float = t * HOUSE_WALL
	var windows: Array = []
	var heap: RefCounted = HEAP.new()
	for y in board.size():
		for x in board[y].size():
			var here: Vector2i = Vector2i(x, y)
			if not _is_house_floor(here):
				continue
			var c: Vector2 = game.board_to_px(here)
			for dv: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if _is_house_floor(here + dv):
					continue
				var n: Vector2 = Vector2(dv)
				var side: Vector2 = Vector2(-n.y, n.x)
				var side_i: Vector2i = Vector2i(-dv.y, dv.x)
				var ends: Array = []
				for sgn in [1, -1]:
					var sv: Vector2i = side_i * sgn
					if not _is_house_floor(here + sv):
						ends.append([w, w])
					elif _is_house_floor(here + sv + dv):
						ends.append([0.0, -w])
					else:
						ends.append([0.0, 0.0])
				var mid: Vector2 = c + n * t * 0.5
				var a0: Vector2 = mid + side * (t * 0.5 + float(ends[0][0]))
				var a1: Vector2 = mid - side * (t * 0.5 + float(ends[1][0]))
				var quad: PackedVector2Array = PackedVector2Array([a0, a1, a1 + n * w, a0 + n * w])
				if shadow:
					var off: Vector2 = Vector2(0.08, 0.12) * t
					var sq: PackedVector2Array = PackedVector2Array()
					for p in quad:
						sq.append(p + off)
					heap.flat(sq, Color(0.0, 0.0, 0.0, 0.45))
					continue
				# its ends cut on the slant where the next wall turns away or toward us: mitered corners (house_wall.gdshader)
				var o0: Vector2 = mid + n * w + side * (t * 0.5 + float(ends[0][0]) + float(ends[0][1]) * (0.0 if float(ends[0][0]) > 0.0 else 1.0))
				var o1: Vector2 = mid + n * w - side * (t * 0.5 + float(ends[1][0]) + float(ends[1][1]) * (0.0 if float(ends[1][0]) > 0.0 else 1.0))
				var out_col: Color = Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, 0.0)
				heap.quad(PackedVector2Array([mid + side * t * 0.5, mid - side * t * 0.5, o1, o0]),
					PackedColorArray([out_col, out_col, out_col, out_col]),
					PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]))
				# a WINDOW in a room's outer wall, every third cell along it (never at a corner)
				var cell = board[y][x]
				# (and a plain wall cell on either side too: never right against a doorway)
				if cell.room_id >= 0 and _is_house_floor(here + side_i) and _is_house_floor(here - side_i) \
						and not _is_house_floor(here + side_i + dv) and not _is_house_floor(here - side_i + dv) \
						and posmod((x if dv.y != 0 else y) * 7 + (y if dv.y != 0 else x) * 3, 3) == 0:
					windows.append([mid + n * w * 0.5, side, n])
	heap.send(node)
	if shadow:
		return
	_window_list = windows
	if _house_windows != null and is_instance_valid(_house_windows):
		_house_windows.queue_redraw()

# THE WINDOWS, AND THE STORM THROUGH THEM (2026-11-12; "no storm feeling inside"): redrawn while lightning lights them.
# Each is a deep frame across the wall with a light sill on the inside, its glass the dark stormy sky
# with a sheen sliding along it, and a cool wash of daylight falling onto the floor in front of it. Every
# few seconds LIGHTNING: a double flash that lights every pane and throws a bright burst of light in
# through the windows across the floors. (The blackouts -- main.gd, the thunder with the house lights
# cut -- are a separate event and unchanged.)
# LIGHTNING: one flash in each 9 s stretch at a seeded moment, a second weaker one just after -- 0..1.
# The windows (_draw_house_windows) and the yard outside (storm_rain.gdshader `flash`, 2026-11-13) both
# read it, so they light up together: a flash seen only through the windows, with the yard staying dark,
# read as something wrong with the windows.
func _lightning_flash() -> float:
	var now: float = float(Time.get_ticks_msec()) / 1000.0
	var seg: float = floor(now / 9.0)
	var start: float = seg * 9.0 + 1.0 + 6.0 * fposmod(sin(seg * 12.9898) * 43758.5453, 1.0)
	var dt: float = now - start
	if dt >= 0.0 and dt < 0.10:
		return 1.0 - dt / 0.10
	if dt >= 0.18 and dt < 0.40:
		return 0.6 * (1.0 - (dt - 0.18) / 0.22)
	return 0.0

func _draw_house_windows(node: Node2D) -> void:
	if _window_list.is_empty() or not is_instance_valid(node):
		return
	var t: float = float(game.tile_size)
	var w: float = t * HOUSE_WALL
	var flash: float = _lightning_flash()
	var heap: RefCounted = HEAP.new()
	for wd: Array in _window_list:
		var at: Vector2 = wd[0]
		var side2: Vector2 = wd[1]
		var n2: Vector2 = wd[2]
		var half_len: float = t * 0.42
		var hw: float = w * 0.5 + 1.5
		var inner: Vector2 = at - n2 * hw
		# the light on the floor in front of it
		var reach: float = t * (1.2 + 1.3 * flash)
		var a0: float = 0.34 + 0.40 * flash
		_window_light(heap, inner, side2 * half_len, -n2, reach, Color(0.78, 0.86, 0.98, a0))
		# and the rooms' own warm light, out over the wet hedge and grass
		var outer: Vector2 = at + n2 * hw
		_window_light(heap, outer, side2 * half_len, n2, t * 1.5, Color(1.0, 0.72, 0.40, 0.30))
		# the pane, set WITHIN the wall (a dark frame standing out of it read as "strange"): pale glass the
		# color of the overcast sky, lit by the lightning, a thin frame, a mullion (a sheen sliding along it was
		# "some strange animation": the panes are still but for the lightning)
		var hw2: float = w * 0.5 - 0.5
		var glass: PackedVector2Array = PackedVector2Array([at + side2 * half_len - n2 * hw2, at - side2 * half_len - n2 * hw2,
			at - side2 * half_len + n2 * hw2, at + side2 * half_len + n2 * hw2])
		var sky: Color = Color(0.60, 0.70, 0.80).lerp(Color(0.95, 0.97, 1.0), flash)
		heap.flat(glass, sky)
		for k in 4:
			heap.line(glass[k], glass[(k + 1) % 4], Color(0.45, 0.47, 0.50), 1.0)
		heap.line(at - n2 * hw2, at + n2 * hw2, Color(0.45, 0.47, 0.50), 1.0)
	heap.send(node)

# light through a window onto what lies before it: strongest at the sill, gone at `reach`, and soft at its sides (a plain slanted square of it
# had two hard edges)
const LIGHT_ACROSS: Array = [[-1.0, 0.0], [-0.55, 0.75], [0.0, 1.0], [0.55, 0.75], [1.0, 0.0]]
const LIGHT_OUT: Array = [[0.0, 1.0], [0.35, 0.52], [0.7, 0.16], [1.0, 0.0]]

func _window_light(heap: RefCounted, sill: Vector2, half: Vector2, out: Vector2, reach: float, col: Color) -> void:
	for j in LIGHT_OUT.size() - 1:
		for i in LIGHT_ACROSS.size() - 1:
			var quad: PackedVector2Array = PackedVector2Array()
			var tone: PackedColorArray = PackedColorArray()
			for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var u: Array = LIGHT_ACROSS[i + o.x]
				var v: Array = LIGHT_OUT[j + o.y]
				quad.append(sill + half * float(u[0]) * (1.12 + 0.75 * float(v[0])) + out * reach * float(v[0]))
				tone.append(Color(col, col.a * float(u[1]) * float(v[1])))
			heap.quad(quad, tone)

func _add_wall_shade() -> void:
	if _wall_shade != null and is_instance_valid(_wall_shade):
		_wall_shade.queue_free()
	_wall_shade = Node2D.new()
	_wall_shade.z_index = -1
	_wall_shade.draw.connect(_draw_wall_shade.bind(_wall_shade))
	add_child(_wall_shade)

# THE ROOMS ARE LIT BY THEIR LAMPS (2026-12-28; every floor was one even brightness from wall to wall): a warm pool under each ceiling lamp --
# one to every seven tiles or so -- falling off toward the walls and corners. Under the water, which stays as easy to see everywhere.
func _draw_lamplight(heap: RefCounted, t: float) -> void:
	var lo: Dictionary = {}
	var hi: Dictionary = {}
	for y in board.size():
		for x in board[y].size():
			var cell: OneCell = board[y][x]
			if cell == null or not cell.ispipe or cell.room_id < 0:
				continue
			var p: Vector2i = Vector2i(x, y)
			lo[cell.room_id] = p if not lo.has(cell.room_id) else (lo[cell.room_id] as Vector2i).min(p)
			hi[cell.room_id] = p if not hi.has(cell.room_id) else (hi[cell.room_id] as Vector2i).max(p)
	var lamps: Dictionary = {}
	for id: int in lo:
		var a: Vector2 = game.board_to_px(lo[id]) - Vector2(t, t) * 0.5
		var size_px: Vector2 = game.board_to_px(hi[id]) + Vector2(t, t) * 0.5 - a
		var n: Vector2i = Vector2i(maxi(1, roundi(size_px.x / t / 7.0)), maxi(1, roundi(size_px.y / t / 7.0)))
		var each: Array = []
		for j in n.y:
			for i in n.x:
				each.append(a + size_px * Vector2((float(i) + 0.5) / float(n.x), (float(j) + 0.5) / float(n.y)))
		lamps[id] = [each, clampf(maxf(size_px.x / float(n.x), size_px.y / float(n.y)) * 0.62, t * 2.6, t * 5.0)]
	const CUT: int = 3
	for y in board.size():
		for x in board[y].size():
			var cell: OneCell = board[y][x]
			if cell == null or not cell.ispipe or cell.room_id < 0:
				continue
			var a: Vector2 = game.board_to_px(Vector2i(x, y)) - Vector2(t, t) * 0.5
			for j in CUT:
				for i in CUT:
					var quad: PackedVector2Array = PackedVector2Array()
					var tone: PackedColorArray = PackedColorArray()
					for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
						var p: Vector2 = a + Vector2(float(i + o.x), float(j + o.y)) * t / float(CUT)
						quad.append(p)
						tone.append(_lamp_tone(p, lamps[cell.room_id][0], float(lamps[cell.room_id][1])))
					heap.quad(quad, tone)

func _lamp_tone(p: Vector2, each: Array, reach: float) -> Color:
	var light: float = 0.0
	for l: Vector2 in each:
		light = maxf(light, 1.0 / (1.0 + 1.6 * p.distance_squared_to(l) / (reach * reach)))
	# from a warm lift under the lamp, through nothing, to a cool dusk in the corners
	if light > 0.72:
		return Color(1.0, 0.86, 0.58, (light - 0.72) / 0.28 * 0.20)
	return Color(0.07, 0.05, 0.14, clampf((0.72 - light) / 0.45, 0.0, 1.0) * 0.40)

func _shade_color(a: float) -> Color:
	return Color(0.0, 0.0, 0.05, WALL_SHADE_ALPHA * clampf(a, 0.0, 1.0))

func _draw_wall_shade(node: Node2D) -> void:
	var t: float = float(game.tile_size)
	var d: float = t * WALL_SHADE
	var heap: RefCounted = HEAP.new()
	var cols: PackedColorArray = PackedColorArray([_shade_color(1.0), _shade_color(1.0), _shade_color(0.0),
		_shade_color(0.0)])
	_draw_lamplight(heap, t)
	# over the board array itself, not game.board_size: during a rebuild the size changes first
	for y in board.size():
		for x in board[y].size():
			var cell: OneCell = board[y][x]
			if cell == null or not cell.ispipe or cell.room_id < 0 or cell.door_type >= 0:
				continue
			var p: Vector2i = Vector2i(x, y)
			var c: Vector2 = game.board_to_px(p)
			for dv: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if not _shade_wall(cell, p + dv):
					continue
				var n: Vector2 = Vector2(dv)
				var side: Vector2 = Vector2(-n.y, n.x)
				# stop short of a corner where the next wall turns: the corner patch covers it
				var e0: Vector2 = c + n * t * 0.5 + side * t * 0.5
				var e1: Vector2 = c + n * t * 0.5 - side * t * 0.5
				if _shade_wall(cell, p + Vector2i(side)):
					e0 -= side * d
				if _shade_wall(cell, p - Vector2i(side)):
					e1 += side * d
				heap.quad(PackedVector2Array([e0, e1, e1 - n * d, e0 - n * d]), cols)
			for sx: int in [-1, 1]:
				for sy: int in [-1, 1]:
					var wx: bool = _shade_wall(cell, p + Vector2i(sx, 0))
					var wy: bool = _shade_wall(cell, p + Vector2i(0, sy))
					if wx and wy:
						_draw_shade_corner(heap, c + Vector2(sx, sy) * t * 0.5, Vector2(sx, sy), d, false)
					elif not wx and not wy and _shade_wall(cell, p + Vector2i(sx, sy)):
						_draw_shade_corner(heap, c + Vector2(sx, sy) * t * 0.5, Vector2(sx, sy), d, true)
	heap.send(node)

# One corner patch, d x d, inward from the cell corner `at` (`dir` points out of the cell toward it), as
# a small grid with a shade per vertex. u and v are the distances from the two walls' lines. Outside
# corner: shaded by a smooth minimum of u and v (it rounds the inner edge of the shade, so the two bands
# blend). Inside corner: by the distance from the wall's corner point, a quarter circle.
func _draw_shade_corner(heap: RefCounted, at: Vector2, dir: Vector2, d: float, inside: bool) -> void:
	var k: float = d * 0.6
	var pts: Array = []
	var shades: Array = []
	for j in CORNER_STEPS + 1:
		for i in CORNER_STEPS + 1:
			var u: float = d * float(i) / float(CORNER_STEPS)
			var v: float = d * float(j) / float(CORNER_STEPS)
			var dist: float = 0.0
			if inside:
				dist = sqrt(u * u + v * v)
			else:
				var h: float = maxf(k - absf(u - v), 0.0) / k
				dist = minf(u, v) - h * h * k * 0.25
			pts.append(at - Vector2(dir.x * u, dir.y * v))
			shades.append(_shade_color(1.0 - dist / d))
	var row: int = CORNER_STEPS + 1
	for j in CORNER_STEPS:
		for i in CORNER_STEPS:
			var a: int = j * row + i
			heap.quad(PackedVector2Array([pts[a], pts[a + 1], pts[a + row + 1], pts[a + row]]),
				PackedColorArray([shades[a], shades[a + 1], shades[a + row + 1], shades[a + row]]))

# Whether the floor of `cell` meets a wall toward `q`: anything that is not more of the same room
# (the outside, a corridor, another room), except a doorway, which is open.
func _shade_wall(cell: OneCell, q: Vector2i) -> bool:
	var other: OneCell = null
	if q.y >= 0 and q.y < board.size() and q.x >= 0 and q.x < board[q.y].size():
		other = board[q.y][q.x]
	return not (other != null and (other.door_type >= 0 or (other.ispipe and other.room_id == cell.room_id)))

# EVERY LEAK MAKES ITS OWN PUDDLE: A CIRCLE THAT KEEPS GROWING. Its area is the water that leak has
# poured onto the floor (pipe.floored_total -- everything it dripped with no tool under it, or with a
# full one) spread PUDDLE_DEPTH deep, so the radius grows as the square root of time: endlessly, and
# slower and slower as the same trickle has more floor to cover. A tool or tape under the leak stops
# its circle growing. Puddles do not interact: where two meet they simply overlap. A puddle stays in
# its own room, and walls, bricks, drains and doors cut it at their tile edges.
#
# This replaced a simulation of water flowing between tiles (spill from full tiles, then leveling,
# then diagonal flow to stop it growing as a "+"). It was built one fix at a time and never did the
# one thing wanted: a leak left alone spread to about a 3x3 block and stopped, because water only
# moved while a tile held more than a film of it.
const PUDDLE_DEPTH: float = 0.3     # a tile-full of water covers 1 / PUDDLE_DEPTH tiles of floor
# A tile's floor counts as covered by how many of four sample points in it lie in its room's puddles.
const _SAMPLES: Array = [Vector2(0.25, 0.25), Vector2(0.75, 0.25), Vector2(0.25, 0.75), Vector2(0.75, 0.75)]
# Furniture is ruined when this much of its tile is under water: a leak can start right on a rug, and
# that must leave time to get a tool under it (about 12 s at level 1's rate).
const FURNITURE_RUIN: float = 0.75
# Water a leak must have put on the floor before it counts as "reached the floor" in the stats.
const PUDDLE_SEEN: float = 0.02

# A TOWEL SOAKS UP THE WATER IT IS LAID ON, not only what drips into it: each moment it takes up to
# SOAK_RATE of a puddle covering its tile's center -- its own leak's first, then the nearest -- until
# it is full. The water comes off that leak's floored_total, so the puddle visibly shrinks (and the
# round card's "rain caught" rises with it). A towel laid at the edge of a big puddle eats it back
# until the edge passes under it. A bucket, cup or saucer cannot do this: water on the floor does not
# climb into a pail.
# Tile-fulls a second: a whole towel's worth in a second, so it reads as soaking up the moment it lands.
# At 0.25 the towel stayed dry-looking for the first seconds and seemed not to soak at all.
const SOAK_RATE: float = 1.0
var _last_soak_ms: float = -1.0

func _soak_towels(now: float) -> void:
	var dt_s: float = (now - _last_soak_ms) / 1000.0 if _last_soak_ms >= 0.0 and now >= _last_soak_ms else 0.0
	_last_soak_ms = now
	if dt_s <= 0.0:
		return
	for t in pipes:
		if t == null or not is_instance_valid(t) or t.action != "rag" or t.overflow_level <= 1e-3:
			continue
		var room_left: float = t.overflow_level - t.action_level
		if room_left <= 1e-6:
			continue
		var tile_c: Vector2 = Vector2(t.board_pos) + Vector2(0.5, 0.5)
		var room: int = int(board[t.board_pos.y][t.board_pos.x].room_id)
		var src = null
		var best_d: float = INF
		for p in pipes:
			if p == null or not is_instance_valid(p) or not p.water_active or p.floored_total <= 1e-6:
				continue
			if int(board[p.board_pos.y][p.board_pos.x].room_id) != room:
				continue
			var c: Vector2 = Vector2(p.board_pos) + Vector2(0.5, 0.5) + p.drip_offset()
			var dd: float = -1.0 if p == t else tile_c.distance_to(c)
			if dd < sqrt(p.floored_total / PUDDLE_DEPTH / PI) and dd < best_d:
				best_d = dd
				src = p
		if src == null:
			continue
		var take: float = minf(SOAK_RATE * dt_s, minf(room_left, src.floored_total))
		src.floored_total -= take
		t.action_level += take

# Every puddle: {center (tiles), r (tiles), room, drip}. The one source for the drawing and the
# rules alike, so what counts is exactly what is shown.
var _leaking: Array = []          # the tiles with a leak, as each begins: the flood layer asks for the puddles every frame

func leak_started(pipe: Node) -> void:
	if not _leaking.has(pipe):
		_leaking.append(pipe)

func puddles() -> Array:
	var out: Array = []
	for p in _leaking:
		if p == null or not is_instance_valid(p) or not p.water_active or p.floored_total <= 0.0:
			continue
		var bp: Vector2i = p.board_pos
		var r: float = sqrt(p.floored_total / PUDDLE_DEPTH / PI)
		out.append({"center": Vector2(bp) + Vector2(0.5, 0.5) + p.drip_offset(), "r": r,
			"room": int(board[bp.y][bp.x].room_id), "drip": p.is_dripping()})
	return out

# Floor water can lie on: a tile of a room with nothing standing on it -- not a wall, a brick or a
# drain. A DOORWAY IS FLOOR. Its door is drawn hidden, so the tile looks like any other, and leaving it
# out left one dry tile at the mouth of every corridor. Corridors belong to no room, so a room's
# water still never runs out into one.
func _is_floor(cell) -> bool:
	return cell.ispipe and cell.pipe != null and cell.pipe.can_fill()

# How much of one floor tile the puddles in its own room cover, 0..1.
func tile_coverage(x: int, y: int, pds: Array) -> float:
	var cell = board[y][x]
	if not _is_floor(cell):
		return 0.0
	var room: int = int(cell.room_id)
	var hit: int = 0
	for sp: Vector2 in _SAMPLES:
		var pt: Vector2 = Vector2(x, y) + sp
		for pd: Dictionary in pds:
			if int(pd["room"]) == room and pt.distance_to(pd["center"]) < float(pd["r"]):
				hit += 1
				break
	return float(hit) / float(_SAMPLES.size())

func on_time_over():
	# Before the board exists, or once the round is over, "time over" means nothing here.
	if game.level_is_done or not game.level_is_ready:
		return
	# Through the storm without a ruined room: _check_floods() would already have ended it.
	level_is_done(true)

# How much of each room's floor is covered, 0..1, indexed like `rooms`. A tile counts once it
# holds FILM of water, and in part below that -- the same measure the water is drawn by. Walls,
# bricks, drains and doors are not floor and do not count either way.
func room_flood() -> Array:
	# (only where there is water: a dry room's share is 0, and a tile no puddle reaches adds nothing -- every tile of the house tried against
	# every puddle took a phone 40 ms, a stutter several times a second)
	var pools: Dictionary = {}          # room id -> its puddles: center, radius
	for pd: Dictionary in puddles():
		var id: int = int(pd["room"])
		if not pools.has(id):
			pools[id] = []
		(pools[id] as Array).append(Vector3(pd["center"].x, pd["center"].y, pd["r"]))
	var out: Array = []
	for i in rooms.size():
		if pools.is_empty():
			out.append(0.0)
			continue
		var r: Rect2i = rooms[i]
		var covered: float = 0.0
		var n: int = 0
		for row in range(r.position.y, r.end.y):
			for col in range(r.position.x, r.end.x):
				if not _is_floor(board[row][col]):
					continue
				n += 1
				var pool: Array = pools.get(int(board[row][col].room_id), [])
				if pool.is_empty():
					continue
				var mid: Vector2 = Vector2(float(col) + 0.5, float(row) + 0.5)
				var near: bool = false
				for c: Vector3 in pool:
					if mid.distance_to(Vector2(c.x, c.y)) < c.z + 0.4:
						near = true
						break
				if not near:
					continue
				for sp: Vector2 in _SAMPLES:
					var pt: Vector2 = Vector2(col, row) + sp
					for c: Vector3 in pool:
						if pt.distance_to(Vector2(c.x, c.y)) < c.z:
							covered += 1.0 / float(_SAMPLES.size())
							break
		out.append(covered / float(n) if n > 0 else 0.0)
	return out

# Furniture under water, and rooms past room_ruin(). Run every major tick while the round is live.
func _check_floods() -> void:
	var pds: Array = puddles()
	for p in pipes:
		if p == null or not is_instance_valid(p):
			continue
		# "Water reached the floor" in the stats: once per leak, when its puddle first shows.
		if p.water_active and not p.counted_on_floor and p.floored_total >= PUDDLE_SEEN:
			p.counted_on_floor = true
			game.record_count("overflows")
		if p.furniture_value > 0 and not p.furniture_ruined \
				and tile_coverage(p.board_pos.x, p.board_pos.y, pds) >= FURNITURE_RUIN:
			p.ruin_furniture()
			round_items_lost += 1
			game.record_count("items_ruined")
			_add_points("furniture", -p.furniture_value)
	var shares: Array = room_flood()
	room_shares = shares
	for i in shares.size():
		if float(shares[i]) >= room_ruin():
			_ruined_room = i
			level_is_done(false)
			return

# The share of a room's floor under water that ruins it, 0..1: this level's `room_ruin`.
func room_ruin() -> float:
	return float(_cfg.get("room_ruin", 0.4))

# The most flooded room's share, 0..1 -- the number that decides the round, shown in the HUD.
func worst_room_share() -> float:
	var worst: float = 0.0
	for sh in room_shares:
		worst = maxf(worst, float(sh))
	return worst

# caught: the share of all leaked water that did not reach the floor (a statistic, on the round
# card; it no longer decides anything).
func rain_stats() -> Dictionary:
	var leaks: Array = []
	var total: float = 0.0
	var floored: float = 0.0
	for p in pipes:
		if p == null or not is_instance_valid(p) or not p.water_active:
			continue
		leaks.append(p)
		total += p.leaked_total
		floored += p.floored_total
	if total <= 1e-9:
		return {"caught": 1.0, "leaks": 0}
	return {"caught": 1.0 - floored / total, "leaks": leaks.size()}

func on_lives_depleted():
	pass

var popup:PopupPanel = null
var _arrows: StormLeakArrows = null

func _unhandled_input(event: InputEvent) -> void:
	if popup == null or not is_instance_valid(popup) or not popup.visible:
		return

	if event.is_action_pressed("ui_cancel"):
		_close_popup()
		get_viewport().set_input_as_handled()

# 	# Mouse / touch press outside popup: close AND consume
# 	if event is InputEventMouseButton and event.pressed:
# 		if not _event_is_inside_popup(event.position):
# 			_close_popup()
# 			get_viewport().set_input_as_handled()
# 		return

# 	if event is InputEventScreenTouch and event.pressed:
# 		if not _event_is_inside_popup(event.position):
# 			_close_popup()
# 			get_viewport().set_input_as_handled()
# 		return

# 	# Important: if a drag happens while popup is open, consume it
# 	# (prevents your swipe code from seeing the motion)
# 	if event is InputEventMouseMotion:
# 		get_viewport().set_input_as_handled()
# 		return

# 	if event is InputEventScreenDrag:
# 		get_viewport().set_input_as_handled()
# 		return


# func _event_is_inside_popup(screen_pos:Vector2) -> bool:
# 	# PopupPanel is a Window in Godot 4; this works reliably:
# 	var r := Rect2(popup.position, popup.size)
# 	return r.has_point(screen_pos)

# The tool menu's possible shapes, columns x rows, smallest first; see create_actions_popup(). Taller
# than wide, to suit a portrait screen. The largest holds 34 tools.
const MENU_GRIDS: Array = [Vector2i(3, 3), Vector2i(5, 5), Vector2i(5, 7)]
const MENU_EDGE: float = 4.0

func hamming_d_to_player(p: Vector2i) -> int:
	if player == null:
		return -1

	var d = (p - player.board_pos).abs()
	return max(d.x, d.y)

var _menu_blur_layer: CanvasLayer = null

# Two frames after the menu is built, its slots are laid out: blur the union of their rects, padded
# the same on every side, with the center slot's rect left sharp.
func _fit_menu_blur(popup_node: Window, swatches: Array, center: Control, pad: float) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(popup_node) or not popup_node.visible or swatches.is_empty():
		return
	var area: Rect2 = Rect2()
	var first: bool = true
	for sw in swatches:
		if not is_instance_valid(sw):
			continue
		var r: Rect2 = (sw as Control).get_global_rect()
		area = r if first else area.merge(r)
		first = false
	if first:
		return
	var win_ofs: Vector2 = Vector2(popup_node.position)
	var rect: Rect2 = Rect2(area.position + win_ofs, area.size).grow(pad)
	var hole: Rect2 = Rect2()
	if center != null and is_instance_valid(center):
		var hr: Rect2 = center.get_global_rect()
		hole = Rect2(hr.position + win_ofs - rect.position, hr.size)
	# Held WEAKLY: popup_hide frees the layer and tree_exiting comes after it, and a lambda that
	# captured the layer itself then errored with "Lambda capture at index 0 was freed".
	var blur_ref: WeakRef = weakref(_show_menu_blur(rect, hole))
	popup_node.tree_exiting.connect(func() -> void: _free_menu_blur(blur_ref.get_ref() as CanvasLayer))
	popup_node.popup_hide.connect(func() -> void: _free_menu_blur(blur_ref.get_ref() as CanvasLayer))

func _show_menu_blur(rect: Rect2, hole: Rect2) -> CanvasLayer:
	_free_menu_blur(_menu_blur_layer)
	var blur_layer: CanvasLayer = CanvasLayer.new()
	blur_layer.layer = 90
	add_child(blur_layer)
	_menu_blur_layer = blur_layer
	var cr: ColorRect = ColorRect.new()
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cr.position = rect.position
	cr.size = rect.size
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = preload("res://storm/scenes/menu_blur.gdshader")
	mat.set_shader_parameter("rect_size", rect.size)
	mat.set_shader_parameter("hole", Vector4(hole.position.x, hole.position.y, hole.size.x, hole.size.y))
	mat.set_shader_parameter("corner", maxf(6.0, minf(hole.size.x, hole.size.y) * 0.25))
	cr.material = mat
	blur_layer.add_child(cr)
	return blur_layer

func _free_menu_blur(blur_layer: CanvasLayer) -> void:
	if blur_layer != null and is_instance_valid(blur_layer):
		blur_layer.queue_free()
	if blur_layer == _menu_blur_layer:
		_menu_blur_layer = null

func create_actions_popup(_board_pos: Vector2i) -> void:
	var d_to_player:int = hamming_d_to_player(_board_pos)
	if d_to_player < 0 or d_to_player > 1:
		# Tapping out of reach does nothing at all, which is the single most confusing thing in
		# this game. Tell a running tutorial, so it can say why rather than leaving the player
		# tapping a leak that ignores them.
		game.tutorial_notify("tapped_too_far")
		return

	var cell = board[_board_pos.y][_board_pos.x]
	if !cell.pipe.water_active and !cell.pipe.is_drain:
		return

	if cell.action != null and cell.action.name != "drain" and cell.pipe.action_full:
		game.play_sound("tap")
		cell.action.level = cell.pipe.action_level
		available_actions.append(cell.action)
		cell.action = null
		cell.pipe.set_action("", [], 0, 0)
		sort_available_actions()
		return

	var room_id = cell.room_id
	var room = rooms[room_id]
	var p0 = room.position

	var sep := 1

	var border_w = sep*4
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.TRANSPARENT		# must be transparent for the center pipe to show
	# sb.bg_color = Color(1, 1, 1, 0.5)
	# sb.bg_color = Color(0.9, 0.9, 0.4, 1.0)
	sb.set_border_width_all(border_w)
	sb.border_color = Color.TRANSPARENT     # the blurred board behind it (menu_blur) is the menu's edge

	var p0g = board[p0.y][p0.x].pipe.global_position
	var p01g = board[p0.y+1][p0.x+1].pipe.global_position
	var pcg = cell.pipe.global_position
	var p_transform = get_viewport().get_canvas_transform()
	var screen_pos: Vector2 = p_transform * pcg
	var actual_pipe_w = int((p_transform * p01g - p_transform * p0g).x)
	var box_w :int = actual_pipe_w * 1 + 4

	if popup != null and is_instance_valid(popup):
		MainGlobals.set_popup_open(false)
		popup.queue_free()
		popup = null

	popup = PopupPanel.new()
	add_child(popup)
	popup.unresizable = true
	popup.add_theme_stylebox_override("panel", sb)

	var canvas := Control.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.offset_left = 0
	canvas.offset_top = 0
	canvas.offset_right = 0
	canvas.offset_bottom = 0
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup.add_child(canvas)
	canvas.add_theme_stylebox_override("panel", sb)

	var origin := Control.new()
	origin.anchor_left = 0.5
	origin.anchor_top = 0.5
	origin.anchor_right = 0.5
	origin.anchor_bottom = 0.5
	origin.offset_left = 0
	origin.offset_top = 0
	origin.offset_right = 0
	origin.offset_bottom = 0
	origin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(origin)
	# origin.add_theme_stylebox_override("panel", sb)

	var is_on_drain:bool = cell.action != null and cell.action.name == "drain"
	var use_th = 1e-4 if is_on_drain else -1e-6
	var actions_to_use:Array = []
	for a in available_actions:
		if a.level >= use_th:
			actions_to_use.append(a)

	var swatch_color = Color(0.2, 0.7, 0.8, 1.0)
	if is_on_drain:
		swatch_color = Color(0.9, 0.4, 0.0, 1.0)
	var empty_color = swatch_color

	# THE MENU'S SHAPE: the smallest of MENU_GRIDS (columns x rows) holding every tool plus the slot
	# over the tapped tile; past the largest, the first ones in dealt order.
	var grid: Vector2i = MENU_GRIDS[MENU_GRIDS.size() - 1]
	for gsz: Vector2i in MENU_GRIDS:
		if gsz.x * gsz.y - 1 >= actions_to_use.size():
			grid = gsz
			break
	if actions_to_use.size() > grid.x * grid.y - 1:
		actions_to_use = actions_to_use.slice(0, grid.x * grid.y - 1)
	var n: int = actions_to_use.size()
	var pitch: float = float(box_w + 2 * sep)
	popup.size = Vector2i(int(grid.x * pitch) + 2 * border_w, int(grid.y * pitch) + 2 * border_w)

	# THE TAPPED TILE STAYS VISIBLE. It sits under whichever slot keeps the whole menu on screen,
	# nearest the middle of the menu, and that slot is the see-through one. The menu used to be centred
	# on the tile with its middle slot see-through, and pushed back onto the screen by however many
	# pixels it overhung -- which put a tool over the tile and the player. It moves by whole slots, so
	# the tile always sits squarely in one. It may cover the HUD and the button bar.
	var view: Vector2 = get_viewport().get_visible_rect().size
	var best: Vector2i = Vector2i((grid.x - 1) / 2, (grid.y - 1) / 2)
	var best_d: float = INF
	for slot_r in grid.y:
		for tc in grid.x:
			var tl: Vector2 = screen_pos - (Vector2(tc, slot_r) + Vector2(0.5, 0.5)) * pitch - Vector2.ONE * float(border_w)
			var fits: bool = tl.x >= MENU_EDGE and tl.y >= MENU_EDGE \
				and tl.x + popup.size.x <= view.x - MENU_EDGE and tl.y + popup.size.y <= view.y - MENU_EDGE
			var d: float = Vector2(tc - (grid.x - 1) * 0.5, slot_r - (grid.y - 1) * 0.5).length()
			if fits and d < best_d:
				best_d = d
				best = Vector2i(tc, slot_r)
	var top_left: Vector2 = screen_pos - (Vector2(best) + Vector2(0.5, 0.5)) * pitch - Vector2.ONE * float(border_w)
	if best_d == INF:
		# Larger than the screen: the middle slot, kept on screen as best it can be.
		top_left = Vector2(MainGlobals.clamp_popup_rect(top_left, popup.size, 4).position)
	# BEHIND THE MENU THE BOARD IS BLURRED, all but the slot over the tapped tile, which stays sharp
	# so the tile and the player show through it (menu_blur.gdshader on a layer just under the popup;
	# freed with the popup).
	# The blur is fitted to where the slots actually landed, a frame after layout (_fit_menu_blur):
	# a panel sizes itself from its content, so the popup's computed size was off by a few pixels
	# and the margins came out uneven. It belongs to THIS popup: when a new menu replaces an old one,
	# the old one leaving the tree must not take the new menu's blur with it.
	var menu_swatches: Array = []
	var center_swatch: Array = [null]
	popup.popup(Rect2i(Vector2i(top_left), popup.size))
	MainGlobals.set_popup_open(true)
	if not popup.popup_hide.is_connected(MainGlobals.set_popup_open.bind(false)):
		popup.popup_hide.connect(MainGlobals.set_popup_open.bind(false))

	# The tools take the slots nearest the tapped one, then read left to right, top to bottom so the
	# order is steady; the slots left over are "put it back" buttons, like the see-through one.
	var others: Array = []
	for r2 in grid.y:
		for c2 in grid.x:
			if Vector2i(c2, r2) != best:
				others.append(Vector2i(c2, r2))
	others.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a - best).length_squared() < Vector2(b - best).length_squared())
	var tool_slots: Array = others.slice(0, n)
	tool_slots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x))
	var slots: Array = tool_slots + others.slice(n) + [best]

	for i in slots.size():
		var slot: Vector2i = slots[i]
		var panel := action_scene.instantiate()
		if i < n:
			var action = actions_to_use[i]
			var action_texture = action_textures.get(action.name, [])
			var swatch = panel.init(box_w, sep, swatch_color, action.name.to_upper()[0], "", action_texture, action.level,
				action.name, action.level / action.overflow_level if action.overflow_level > 1e-3 else 0.0)
			swatch.set_meta("target_pos", _board_pos)
			swatch.set_meta("action_id", action.id)
			swatch.gui_input.connect(_on_action_pressed.bind(swatch))
			menu_swatches.append(swatch)
		else:
			var swatch = panel.init(box_w, sep, Color.TRANSPARENT if slot == best else empty_color)
			swatch.set_meta("target_pos", _board_pos)
			swatch.set_meta("action_id", -1)
			swatch.gui_input.connect(_on_action_pressed.bind(swatch))
			menu_swatches.append(swatch)
			if slot == best:
				center_swatch[0] = swatch
		origin.add_child(panel)
		panel.anchor_left = 0
		panel.anchor_top = 0
		panel.anchor_right = 0
		panel.anchor_bottom = 0
		panel.size_flags_horizontal = 0
		panel.size_flags_vertical = 0
		# `origin` is the middle of the menu.
		panel.position = (Vector2(slot) - Vector2(grid) * 0.5) * pitch
	_fit_menu_blur(popup, menu_swatches, center_swatch[0], float(sep) * 3.0 + 2.0)

func get_action_by_id(action_id:int, pop:bool):
	for a_idx in range(available_actions.size()):
		if available_actions[a_idx].id == action_id:
			var a = available_actions[a_idx]
			if pop:
				available_actions.remove_at(a_idx)
			return a
	return null

func sort_available_actions():
	available_actions.sort_custom(func(a: CAction, b:CAction): return a.id <= b.id)
	
func _on_action_pressed(event, rect: Control):
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var target_pos: Vector2i = rect.get_meta("target_pos")
		var action_id: int = rect.get_meta("action_id")
		if game.in_board(target_pos):
			var cell = board[target_pos.y][target_pos.x]
			if !cell.ispipe:
				return
			var prev_action:CAction = cell.action
			if action_id == -1:	# pickup
				if prev_action != null and prev_action.name != "drain":
					game.play_sound("tap")
					prev_action.level = cell.pipe.action_level
					available_actions.append(prev_action)
					cell.action = null
					cell.pipe.set_action("", [], 0, 0)
			else:
				var new_action = get_action_by_id(action_id, false)

				if prev_action != null and prev_action.name == "drain":
					# Points only for emptying a tool worth emptying: more than half full.
					if _tool_fill(new_action) > 0.5:
						_add_points("drains", DRAIN_POINTS)
					new_action.level = 0
					game.play_sound("water_pour")
				else:
					game.play_sound("tap")
					var pipe = cell.pipe
					if prev_action != null:
						prev_action.level = pipe.action_level
						available_actions.append(prev_action)
					get_action_by_id(action_id, true)

					cell.action = new_action
					var action_texture = action_textures.get(new_action.name, [])
					pipe.set_action(new_action.name, action_texture, new_action.level, new_action.overflow_level)
					game.tutorial_notify("tool_placed")
		
		sort_available_actions()
		MainGlobals.swipe_was_drag = true
		_close_popup()

func _close_popup():
	MainGlobals.set_popup_open(false)
	popup.hide()
	popup.queue_free()
	popup = null

# THE INVENTORY CLOSES WHENEVER SOMETHING ELSE TAKES OVER. It is a PopupPanel -- a separate window
# drawn above everything -- so nothing that happens around it hides it: it stayed open on top of
# "Oh no!", the level summary and the next round. Closed on any card (game.sig_card_shown), at the end
# of a round, on a new board, when the level is hidden, when help opens, and on the app's
# sig_need_to_close_info_popups. Safe to call with nothing open.
func close_inventory() -> void:
	if popup != null and is_instance_valid(popup):
		_close_popup()
	popup = null

# saved: furniture still dry. worst: the most flooded room's share, 0..1.
# THE SCORE. What a round is worth, in parts, so what earned it can be read back (round_points):
#   drains     +DRAIN_POINTS for emptying a tool more than half full -- emptying a near-empty one is busywork
#   furniture  minus each ruined piece's value (`furniture` above): what you chose to protect counts
#   overflowed -OVERFLOW_POINTS when a tool under a leak fills up and the water runs over it (pipe.pour())
#   outcome    +WIN_POINTS for getting through the storm, -LOSS_POINTS for a room lost
#   margin     on a won round only, how far the worst room stayed under the level's line, in percentage
#              points: lost at 40%, finished at 39% is 1, at 20% is 20
# Putting a tool down scores nothing: it was +2, and farmable by putting one down and picking it up
# again. Emptying was +5 whatever was in the tool. The win bonus was min(5, 60 - seconds played),
# written when a round lasted about a minute: with storms of 2 to 5 minutes, surviving one cost 60 to
# 240 points. A bonus of 100 minus the percent of the WHOLE house under water was tried and measured:
# it came to 64-85 a round, most of it a flat reward for winning -- a room at 38%, one short of
# losing, still earned 81 -- and it outweighed every other part together.
const DRAIN_POINTS: int = 5
const OVERFLOW_POINTS: int = 1
const WIN_POINTS: int = 20
const LOSS_POINTS: int = 20
var round_points: Dictionary = {}

func _add_points(part: String, n: int) -> void:
	round_points[part] = int(round_points.get(part, 0)) + n
	_level_points += n
	game.add_score_and_time(n, 0)

# EACH LEVEL'S OWN SCORE, for the stats' per-level tab. The score on screen runs on from 100 across a
# whole play, and a play is saved as one record when it ends, so its score mixes every level played in
# it. This counts a level on its own -- from the same 100, by the same parts, every round of it, lost
# ones included -- and files it in the play's record (`level_scores`) when the level is finished.
# A level left unfinished is not filed: fewer rounds would not compare with a whole level.
var _level_points: int = 0
var _points_level: int = -1

func _file_level_score() -> void:
	game.record_list("level_scores", {"level": level,
		"score": maxi(0, game.initial_score + _level_points),
		"ts": int(Time.get_unix_time_from_system())})

# How full a tool is, 0..1. Tape holds nothing, so it is always empty.
func _tool_fill(a: CAction) -> float:
	return float(a.level) / float(a.overflow_level) if float(a.overflow_level) > 1e-3 else 0.0

func count_round_stats() -> Dictionary:
	var saved: int = 0
	for p in pipes:
		if p != null and is_instance_valid(p) and p.furniture_value > 0 and not p.furniture_ruined:
			saved += 1
	var worst: float = 0.0
	for sh in room_flood():
		worst = maxf(worst, float(sh))
	return {"saved": saved, "worst": worst}

func add_drains():
	var per_room: int = int(_cfg.get("drains_per_room", 1))
	for r in rooms:
		for _i in per_room:
			var p = MainGlobals.pick_one_cell(r.position.x, r.position.y, r.end.x-1, r.end.y-1,
				func(x,y): return board[y][x].is_fillable())
			if p.x >= 0:
				var cell = board[p.y][p.x]
				cell.action = CAction.new("drain",-1)
				cell.pipe.set_action("drain", action_textures["drain"], 0, 0)
		
func _on_path_drawn(_path: Array[Vector2i]) -> void:
	var path = game.get_player_path(player, _path, 9, Callable(self, "calc_cost_to_move_player_to"))
	if path.size() > 0:
		path = _repair_path(path)
	if path.size() > 0:
		player.path = path
		next_player_dir = -1
		game.tutorial_notify("path_drawn")   # no-op outside tutorial mode

# A FINGER'S PATH, MADE WALKABLE (2026-11-16). The stroke is the cells under the finger, and a finger
# cutting the corner into a side corridor crosses the wall cell beside the opening: the player stopped
# there for good -- the rest of the stroke still queued, so neither it nor the corridor run went on ("it
# refused to enter a corridor which opened to the left", "it doesn't auto advance in corridors"). Now a
# cell that cannot be walked is dropped, and the walk to the next one that can is routed (A*, short).
const PATH_DETOUR_MAX: int = 8
func _repair_path(raw: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if player == null:
		return out
	var cur: Vector2i = player.board_pos
	var cost: Callable = Callable(self, "calc_cost_to_move_player_to")
	for c in raw:
		var q: Vector2i = c
		if q == cur or not can_go_to(q):
			continue
		var d: Vector2i = q - cur
		if absi(d.x) + absi(d.y) == 1 and not is_wall_between(cur, q):
			out.append(q)
			cur = q
			continue
		var seg: Array[Vector2i] = game.astar(cur, q, cost, -1, cur)
		while seg.size() > 0 and seg[0] == cur:
			seg.pop_front()
		if seg.is_empty() or seg[-1] != q or seg.size() > PATH_DETOUR_MAX:
			continue
		var walkable: bool = true
		for sq in seg:
			if not can_go_to(sq):
				walkable = false
				break
		if not walkable:
			continue
		out.append_array(seg)
		cur = q
	return out

func calc_cost_to_move_player_to(prev_pos: Vector2i, from: Vector2i, to:Vector2i, _id: int, goal: Vector2i):
	var isgoal = to == goal
	if !game.in_board(to, board_margin-1) and not isgoal:
		return -1

	var tocell = bcell(to)
	if !tocell.ispipe and not isgoal:
		return -1
	if tocell.ispipe and tocell.pipe.has_brick >= 0:
		return -1
	if tocell.ispipe and not isgoal and _blocks_feet(tocell):
		return -1
	if is_wall_between(from,to):
		return -1
	# if tocell.room_id < 0:
	# 	return -1
	
	var dir_prev = from - prev_pos
	var dir = to - from	
	if dir != dir_prev:
		return 20
	return 1

func bcell(p:Vector2i, margin=0) -> OneCell:
	if !game.in_board(p, margin):
		return null
	else:
		return board[p.y][p.x]

func is_wall_between(p, q, also_check_brick:bool = true):
	var to = bcell(q)
	var from = bcell(p)

	if !to.ispipe || !from.ispipe:
		return true

	if also_check_brick and (to.pipe.has_brick >= 0 || from.pipe.has_brick >= 0):
		return true

	return false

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
	# with the game camera: the whole-mansion view (zoom_camera(false)) shows more than the board and a
	# screen, and on a tall phone a bare band showed above and below the lawn (2026-11-16)
	var cam: Camera2D = game_cam if game_cam != null and is_instance_valid(game_cam) and game_cam.enabled else null
	var field: Control = GrassField.fit(get_node_or_null("BgLayer"), get_node_or_null("BgLayer/TextureRect") as CanvasItem, game, 19, cam)
	_fit_weather(field)

# The rain's slant over time: it HOLDS a direction for a while, then swings smoothly across to the
# other side over a few seconds, and back -- a slow sine pushed through tanh, so it rests near each
# extreme instead of drifting through the middle. A period of about 40 s, so the wind turns every
# 20 s or so, and a random start per storm (`_wind_phase`), so a round does not always open the same
# way. Between -0.40 and 0.40 (x per y). The first version was two slow sines that barely left one
# side in a round ("it always pours from top right to bottom left"); before that a fixed 0.28.
var _wind_phase: float = 0.0

func _wind_at(sec: float) -> float:
	return 0.40 * tanh(2.6 * sin(sec * TAU / 40.0 + _wind_phase))

# THE STORM over the lawn (storm_rain.gdshader): the light darkened and cooled, rain streaks, splash
# rings. A rect over the lawn in the lawn's own layer, after the grass -- so the house, in front,
# covers it and the rain stops at the walls with no mask. There was no weather at all before: a
# storm game on a sunny lawn.
var _rain: ColorRect = null
var _rain_mat: ShaderMaterial = null

func _fit_weather(field: Control) -> void:
	var bg: Node = get_node_or_null("BgLayer")
	if bg == null or field == null:
		return
	if _rain == null:
		_rain = ColorRect.new()
		_rain.name = "Weather"
		_rain.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_rain_mat = ShaderMaterial.new()
		_rain_mat.shader = preload("res://storm/scenes/storm_rain.gdshader")
		_rain.material = _rain_mat
		bg.add_child(_rain)
	bg.move_child(_rain, bg.get_child_count() - 1)
	_rain.position = field.position
	_rain.size = field.size
