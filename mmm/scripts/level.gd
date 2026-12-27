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
	var room_kind := -1      # room_kinds.gd: the room's kind, so its floor
	var color_idx := -1
	var pipe = null
	var is_corridor = false

	func is_fillable() -> bool:
		return ispipe && door_type < 0 && !has_agent && pipe.can_fill()
	
var times_to_answer := []

var rounds_per_level: int = 3
var start_dispatch := false
var time_between_dispatches_ms = 5000
var board: Array
var agents = []
var pipes = []
var empties = []
var doors = []

# VAULTS, THEN THE MAP (2026-11-16) -- memory AND navigation. Every room has a VAULT (a pedestal under a
# brass dome) with an OBJECT inside. Walking the castle, you open each vault by walking into it: the
# object shows, big, and the vault closes again. When every vault has been opened the view pulls back
# to the whole castle as a PLAIN map --
# every floor the same gray, so "the anchor is in the red room" does not answer it -- and you are asked
# for each object in turn: tap the room where you left it. That needs a map of the castle in your head,
# built while you walked it (the point of the old floor-color quiz, which asked about colors).
# A right room shows its color and its object; a wrong one opens its pedestal for a moment, costs a
# point, and you try again. Hazards end the round while you walk.
# Tried and dropped: carrying the objects and storing them yourself ("we don't have a good story for
# carrying"), and requests interleaved with the storing, fetched by walking back ("now it's just a
# memory game").
const OBJECTS: Array = [
	["♛", "crown", Color(0.85, 0.62, 0.05)], ["⚓", "anchor", Color(0.12, 0.35, 0.75)],
	["☂", "umbrella", Color(0.72, 0.15, 0.45)], ["♞", "knight", Color(0.35, 0.35, 0.40)],
	["✉", "letter", Color(0.15, 0.55, 0.65)], ["✂", "scissors", Color(0.80, 0.25, 0.15)],
	["⌛", "hourglass", Color(0.62, 0.42, 0.18)], ["⚘", "flower", Color(0.25, 0.60, 0.20)],
	["☎", "telephone", Color(0.10, 0.10, 0.12)], ["♫", "music box", Color(0.48, 0.25, 0.70)],
	["☕", "teacup", Color(0.50, 0.30, 0.20)], ["⚖", "scales", Color(0.20, 0.45, 0.42)]]
const QUESTION_GAP_MS: int = 900          # after one room is found, before the next question
const REVEAL_MS: int = 1100               # how long a wrong room's pedestal stays open
const BOMB_CLEAR: int = 2                 # no bomb within this many tiles of a pedestal
const PEDESTAL_SCRIPT: GDScript = preload("res://mmm/scripts/pedestal.gd")
const FETCH_HUD_SCRIPT: GDScript = preload("res://mmm/scripts/fetch_hud.gd")
var pedestals: Dictionary = {}            # room id -> {"pos", "obj" (-1 empty), "node"}
var _ped_at: Dictionary = {}              # cell -> room id
var _to_ask: Array = []                   # stored objects still to be asked about on the map
var _request: int = -1                    # the object asked about now, or -1
var _next_question_ms: int = 0
var _request_since_ms: int = 0
var _found_rooms: Dictionary = {}         # room id -> true, once found on the map
var _on_map: bool = false
var _last_found: int = -1                 # the object in the vault opened last (for the tutorial)
var _hud: Control = null                  # fetch_hud.gd: the cards, the announcements, the pops
var agent_start_positions = []
var agent_start_directions = []
var time_started_level_ms = 0
var time_increased_difficulty_ms = 0
var level: int = 0
var round_in_level: int = 0

# Set when the level's last round has been judged, so the next new_game() knows it is
# starting a LEVEL and not just the next round.
var _level_is_over: bool = false
# The level gate counts FULLY CORRECT rounds: every room named right, first try, and the round
# survived. It cannot ride on game.corrects / game.mistakes the way the other gated games do,
# because here those two already count ROOM ANSWERS and the HUD shows them.
var _rounds_played: int = 0
var _rounds_fully_correct: int = 0     # rounds WON: with no more wrong answers than wrong_ok (the name is what probe_gate reads)
var _round_wrong_answers: int = 0      # this round's wrong rooms and run-out bars; wrong_ok of them still win it
# What the score was when this level began; a level that misses the gate goes back to it.
var _score_at_level_start: int = 0
var _rollback_score_on_next_level: bool = false
var num_more_packets = 0
var num_rooms := 4
var player = null
var player_max_speed_scale = 1.5
var agent_max_speed_scale = 1.0
var next_player_dir = -1
var time_to_hide := 0
var play_start_sound := true
var num_bomb_agents_to_add := 3
var num_bricks_per_room := 2
var MAX_POSSIBLE_ROOMS := 12
var MAX_COLORS_TO_USE := 12
var last_level_was_a_win := true
@export var pipe_scene: PackedScene = load("res://mmm/scenes/pipe.tscn")
@export var empty_scene: PackedScene = load("res://mmm/scenes/empty_space.tscn")
@export var agent_scene: PackedScene = load("res://mmm/scenes/agent.tscn")
@export var door_scene: PackedScene = load("res://mmm/scenes/door.tscn")
@export var player_scene: PackedScene = load("res://mmm/scenes/player.tscn")

# SOUNDS made for this game (devtools/make_mmm_sounds.py). The names in code are the old ones:
# `motor` is the castle's music -- a harp ostinato, a recorder-like tune, a soft drone, a frame drum
# (devtools/make_ambient_sounds.py; it was a car engine, then a noise bed, then a soundscape of wind
# and drips the author called "a mess"). It starts with the first round and plays on between rounds until the main menu. `feet` footsteps on stone (they were on grass), `delivery` a coin
# picked up, `right` a room named right (it shared the coin's sound), `gaveup` a room named wrong,
# `swoosh` the shimmer as the floor plan opens out, `explosion` an explosion when a hazard catches
# you (it was a car crash, then a muffled boom), `start` a heavy door closing behind you. `dispatch` is never played.
var explosion_audio := preload("res://art/sounds/mmm_hit.ogg")
var caught_audio := preload("res://art/sounds/mmm_caught.ogg")      # a monster catching you: a roar, a chomp
var motor_audio := preload("res://art/sounds/mmm_ambient.ogg")
var feet_audio := preload("res://art/sounds/mmm_steps.ogg")
var delivered_audio := preload("res://art/sounds/mmm_coin.ogg")
var right_audio := preload("res://art/sounds/mmm_right.ogg")
var start_audio := preload("res://art/sounds/mmm_start.ogg")
var swoosh_audio := preload("res://art/sounds/mmm_reveal.ogg")
var gaveup_audio := preload("res://art/sounds/mmm_wrong.ogg")
# the castle's hazards can be HEARD: a fuse fizzing near a bomb, a monster's growl near a moving one,
# each louder the closer the nearest one is (_hazard_sounds; devtools/make_ambient_sounds.py)
var fuse_audio := preload("res://art/sounds/mmm_fuse_ambient.ogg")
var enemy_audio := preload("res://art/sounds/mmm_enemy_ambient.ogg")
const HAZARD_HEAR_TILES: float = 4.0

signal started_playing
signal sig_level_is_done(didwin:bool)

signal delivered_one
signal collision
signal update_score(score:int)

func _ready() -> void:
	# After the player each frame (a parent's _process otherwise runs before its children's), so the
	# camera frames where the player IS, not where they were a frame ago.
	process_priority = 1
	game = MmmG.game
	game.sig_time_over.connect(on_time_over)
	game.sig_lives_depleted.connect(on_lives_depleted)
	level = MmmG.starting_level
	round_in_level = 0
	_apply_level()
	# After _apply_level(), which is what sets the board's geometry: the lawn exists before anything
	# is shown, so the first thing on screen is grass rather than the window's clear colour.
	_fit_ground_to_board()

	game.add_sound(self, "explosion", explosion_audio)
	game.add_sound(self, "caught", caught_audio)
	game.add_sound(self, "motor", motor_audio, true)
	game.add_sound(self, "feet", feet_audio, true)
	game.add_sound(self, "delivery", delivered_audio)
	game.add_sound(self, "start", start_audio)
	game.add_sound(self, "swoosh", swoosh_audio)
	game.add_sound(self, "right", right_audio)
	for vol: Array in [["motor", -7.0], ["feet", 2.0], ["delivery", -4.0], ["right", -3.0], ["swoosh", -3.0]]:
		game.set_sound_volume(vol[0], vol[1])
	game.add_sound(self, "gaveup", gaveup_audio)	
	game.add_sound(self, "fuse", fuse_audio, true)
	game.add_sound(self, "enemy", enemy_audio, true)

	MAX_COLORS_TO_USE = min(MAX_COLORS_TO_USE, game.colors.size())
	# Each round card is followed through its OWN `closed` signal (level_is_done, _finish_level). The
	# app-wide "a card closed" signal cannot tell a round card from the level's briefing, and closing
	# the briefing started the next round.
	MainGlobals.sig_path_drawn.connect(_on_path_drawn)  
	_make_hud()
	
func reset():
	start_dispatch = false
	next_player_dir = -1
	time_to_hide = 0
	play_start_sound = true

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
	for c in agents:
		c.queue_free()
	for c in doors:
		c.queue_free()
	for c in empties:
		c.queue_free()
	pipes.clear()
	empties.clear()
	agents.clear()
	doors.clear()
	for rid in pedestals.keys():
		var node = pedestals[rid]["node"]
		if node != null and is_instance_valid(node):
			node.queue_free()
	pedestals.clear()
	_ped_at.clear()
	_to_ask.clear()
	_found_rooms.clear()
	_on_map = false
	_last_room_named = -2
	_round_token += 1
	_request = -1
	if _hud != null:
		_hud.clear_all()

	agent_start_positions = []
	agent_start_directions = []
	time_started_level_ms = 0
	num_more_packets = 0

# THE BRIEFING GOES UP AT ONCE, HELD, WHILE THE CASTLE IS BUILT BEHIND IT (the same mechanism as
# Storm's, copied: games do not share scripts). The card reads only "Building world", with no Start
# button (game_popup.hold()), laid out at its final size with the real text hidden underneath. When the
# board is ready, and at least BRIEF_HOLD_MS after the card went up so the hold never flickers past,
# _release_brief() puts in the real text -- with the rooms the board actually got -- and shows Start.
# The round begins when the card closes. It replaced a yellow "building level" label, after which the
# round started at once, with the build freezing the game while it ran.
#
# Unlike Storm's, the background stays OPAQUE while held: every room's floor color is the question
# at the end of the round, and a castle drawn behind a dim card would show them all at once.
const BRIEF_HOLD_MS: int = 450
# For devtools/probe_mmm_build.gd: real levels and the real briefing under tutorial_mode, which is what
# keeps a probe from writing the player's scores. Without it, tutorial_mode shrinks the castle to the
# lesson's two rooms and skips the card.
var probe_real_round: bool = false
var _board_ready: bool = false
var _brief = null
var _brief_shown_ms: int = 0

func _brief_text(n_rooms: int) -> String:
	# The level's facts only: what to do is the instructions screen's (2026-11-12, it repeated it here).
	var wrong_ok: int = MmmLevelConfig.wrong_ok_for(level)
	return "Rooms: %d\nRounds: %d\nWrong answers allowed: %s" % [n_rooms, rounds_per_level,
		_count_or_none(wrong_ok) + ("" if wrong_ok == 0 else " a round")]

func _count_or_none(n: int) -> String:
	return "none" if n == 0 else str(n)

const BUILD_VEIL: GDScript = preload("res://scripts/build_veil.gd")
var _veil: ColorRect = null             # over the board while it is built

func new_game(from_scratch=true):
	while _building:
		await get_tree().process_frame
	# Claimed HERE, the moment the wait is over, not when create_board() starts: a second new_game()
	# in the frames between found the flag down and reset() a board a build was still filling (Storm
	# crashed on exactly that).
	_building = true
	reset()
	_board_ready = false
	_veil = BUILD_VEIL.draw_over(self, Color(0.043, 0.055, 0.086))
	await get_tree().process_frame
	if from_scratch:
		level = MmmG.starting_level
		round_in_level = 0
		_answer_limit_ms = ANSWER_START_MS
		# The first level of a session starts clean and stamps its own starting score; every later
		# level does the same from _advance_if_needed().
		_level_is_over = false
		_rollback_score_on_next_level = false
		_rounds_played = 0
		_rounds_fully_correct = 0
		_round_wrong_answers = 0
		_score_at_level_start = game.score
		game.time_scale = 0.5
	_advance_if_needed()
	game.need_to_increase_level = false
	time_last_dispatch = -10000
	pos_last_dispatch = Vector2i(-1,-1)
	_brief = null
	if not game.tutorial_mode or probe_real_round:
		var brief = game.show_game_popup(self, "Level %d" % level, _brief_text(num_rooms))
		brief.hold("Building world")
		brief.closed.connect(_on_closed_intro_popup)
		_brief = brief
		_brief_shown_ms = Time.get_ticks_msec()
	# Let the card draw before the board is built behind it.
	await get_tree().process_frame
	await get_tree().process_frame
	create_board()
	time_started_level_ms = MainGlobals.timems()
	time_increased_difficulty_ms = time_started_level_ms
	started_playing.emit()
	BE.upsert_game_state("Mmm",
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
	elif event.is_action_pressed("right") or event.is_action_pressed("ui_right"):
		move_dir(0)
	elif event.is_action_pressed("down") or event.is_action_pressed("ui_down"):
		move_dir(1)
	elif event.is_action_pressed("left") or event.is_action_pressed("ui_left"):
		move_dir(2)
	elif event.is_action_pressed("up") or event.is_action_pressed("ui_up"):
		move_dir(3)
	elif event.is_action_pressed("stop"):
		next_player_dir = -1
		if player != null:
			player.path.clear()

func move_dir(dir):
	if player == null or !game.level_is_ready:
		return
	game.tutorial_notify("player_moved")   # no-op outside tutorial mode
	player.path.clear()

	next_player_dir = dir
	if abs(dir - player.direction) == 2:
		player.last_major_tick_ms = 0
		tick(true)

func _start_playing():
	if play_start_sound:
		play_start_sound = false
		game.play_sound("start")
		game.play_sound("motor", false)
		if player != null:
			player.play()

func _process(delta: float) -> void:
	if _late_follow == null:
		_late_follow = LateFollow.new()
		_late_follow.fn = _follow_player_room
		_late_follow.process_priority = 1000      # after the player's own _process and the chained tick (100)
		add_child(_late_follow)
	_update_fetch_view()
	if game.playing and game.level_is_ready and not game.level_is_done:
		_update_questions()
		_run_question_clock(delta)
	if player != null and game.playing and not game.paused() and game.level_is_ready \
			and not game.level_is_done and _in_corridor(player.board_pos):
		move_player_on_tick()
	if player != null and !player.was_hit:
		if time_to_hide > 0 and MainGlobals.timems() >= time_to_hide:
			_start_playing()
		check_agent_collisions()
	_hazard_sounds()

# The nearest bomb and the nearest moving monster each set the loudness of their own loop: silent
# beyond HAZARD_HEAR_TILES, full when touching. Only once the round is really being played (after the
# lights go down), never in the tutorial castle (which has no hazards anyway).
func _hazard_sounds() -> void:
	var live: bool = player != null and not player.was_hit and game.playing and not game.paused() \
			and game.level_is_ready and not game.level_is_done and not play_start_sound
	var near: Array = [INF, INF]                    # [bomb, monster], in tiles
	if live:
		for a in agents:
			if a.was_hit or a.arrived:
				continue
			var d: float = (a.position - player.position).length() / float(game.tile_size)
			var k: int = 0 if a.agent_type == 0 else 1
			near[k] = minf(near[k], d)
	var names: Array = ["fuse", "enemy"]
	for k in 2:
		var closeness: float = clampf(1.0 - float(near[k]) / HAZARD_HEAR_TILES, 0.0, 1.0)
		if closeness <= 0.0:
			if game.is_sound_playing(names[k]):
				game.stop_sound(names[k])
			continue
		game.set_sound_volume(names[k], lerpf(-30.0, -4.0, closeness))
		game.play_sound(names[k], false)
	
func add_pipe(p, room_id := -1):
	if room_id >= 0:
		board[p.y][p.x].room_kind = _kind_of(room_id)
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
	board[p.y][p.x].room_id = room_id
	add_child(pipe)
	pipes.append(pipe)
	pipe.pipe_pressed.connect(_on_floor_tapped)   # the map at the end of the round is answered by tapping

func mean_time_to_answer_ms() -> int:
	if times_to_answer.is_empty(): return 9999
	var s := 0
	for t in times_to_answer: s += t
	return roundi(float(s) / times_to_answer.size())

func add_empty(p):
	var e = empty_scene.instantiate()
	e.board_pos = p
	e.position = game.board_to_px(p)
	add_child(e)
	empties.append(e)

func dist_from_agents_and_player(p):
	var d = dist_from_agents(p)
	return min(d, (p - player.board_pos).length())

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
		await _breathe()
		e.show_hide_walls(board)
	
var room_min_size = 5
var room_max_size = 10

# NO ROOM WIDER THAN 11 ON A PHONE (as in Storm). A room fills the screen's width (_frame_for()), so its
# side sets the size of a tile: 13 would come out at about 5.4 mm a tile on a phone. mmm's own range,
# 5..10 made odd, tops out at 11 already; this keeps it so if the range ever grows.
const MOBILE_MAX_ROOM_SIDE: int = 11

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
const KINDS_SCRIPT: Script = preload("res://mmm/scripts/room_kinds.gd")
var _room_kinds: Array = []               # room id -> kind (room_kinds.gd), shuffled per castle
var _last_room_named: int = -2            # the room whose name was shown last

func _kind_of(room_id: int) -> int:
	if room_id < 0 or _room_kinds.is_empty():
		return -1
	return int(_room_kinds[room_id % _room_kinds.size()])

func room_name(room_id: int) -> String:
	return KINDS_SCRIPT.kind_name(_kind_of(room_id))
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
	# every room a different kind while there are kinds to go round
	_room_kinds = range(KINDS_SCRIPT.KINDS.size())
	_room_kinds.shuffle()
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
# big build (measured in Storm, whose search this was: on level 12 about 560 searches, 85% of them finding no way through and so searching their
# whole area, 1.7 s of the phase's 2.3 s). GenericGameUtil.astar() with calc_cost_to_move_to() is the
# same algorithm, step for step: the same states (a tile and the tile it was entered from), the same
# costs, the same heap and so the same order among equal costs, the same neighbor order. What changed
# is only how it is stored and called:
#   * the cost is worked out inline, not through a Callable per neighbor;
#   * a state is the tile times 5 plus the way it was entered (4 = the start), so the costs, links and
#     closed set are flat packed arrays, not Dictionaries;
#   * "is this tile built on" reads a byte mask (_pipe_mask, kept by add_pipe()), not a OneCell;
#   * the heap is two parallel packed arrays, not an Array of [f, state] pairs.
# `verify_corridor_astar` runs the shared search beside it on every query and counts any path that
# differs (devtools/probe_mmm_build.gd). Copied from Storm, where it was measured: games do not share scripts.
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


# THE BOARD IS BUILT IN SLICES (as in Storm): every loop of the build calls _breathe(), which hands the
# frame back once BUILD_SLICE_US of work has gone by, so the held card stays drawn meanwhile.
const BUILD_SLICE_US: int = 28000       # (as Storm's: with 14 half the build was waiting for the next frame)
var _slice_start: int = 0
var _building: bool = false

func _breathe() -> void:
	if Time.get_ticks_usec() - _slice_start > BUILD_SLICE_US:
		await get_tree().process_frame
		_slice_start = Time.get_ticks_usec()

func create_board() -> void:
	_building = true      # already set by new_game(); here too for any other caller
	_slice_start = Time.get_ticks_usec()
	# BEFORE the cells: a level change resizes the board, and the lawn under it has to be right from
	# the first frame of "building board", not after it.
	_fit_ground_to_board()
	if game.tutorial_mode and not probe_real_round:
		# BEFORE create_rooms() below reads num_rooms, and before the hazard counts are used.
		_tutorial_setup()
	# rng = RandomNumberGenerator.new()
	# rng.seed = 1110

	game.colors.shuffle()

	start_dispatch = false
	board.clear()
	for row_index in game.board_size.y:
		var row: Array[OneCell]
		row.resize(game.board_size.x)
		for col_index in game.board_size.x:
			row[col_index] = OneCell.new()
		board.append(row)

	await get_tree().process_frame

	# if get_tree():
	# 	get_tree().reload_current_scene()

	await create_rooms(num_rooms, board_margin)
	# for row in range(board_margin,game.board_size.y-board_margin):
	# 	for col in range(board_margin,game.board_size.x-board_margin):
	# 		add_pipe(Vector2i(col,row))
	
	# NO CELL NODES OFF THE FLOOR (2026-12-06): every cell that was not floor got an `empty_space` node -- an Area2D
	# with ten sprites, all hidden (the walls are drawn by _draw_castle_walls, the ground by the lawn), nothing reading
	# it. ~2,600 of them on level 1, and with them in the tree one frame in six took ~45 ms on any GPU (the engine's
	# deferred work between the physics step and _process): the author's "pretty bad" motion. add_empty() is kept, unused.
				
	for pipe in pipes:
		await _breathe()
		pipe.set_rot(board)
	_add_wall_shade()
	_add_castle_walls()
	_place_hall_decor()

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
	zoom_camera(true)

	add_pedestals()
	add_bricks()
	add_bomb_agents()
	add_moving_agents()

	# time_to_hide = MainGlobals.timems() + 1000
	# MainGlobals.global_start_countdown(1)

	# zoom_camera(false)
	_building = false
	_board_ready = true
	if _brief == null:
		# The tutorial teaches by doing: no briefing, straight in, as before.
		_begin_round()
	else:
		_release_brief()

# The real briefing and its Start button, once the board is built and the card has been up at least
# BRIEF_HOLD_MS (checked against the clock each frame: a timer let it end a few ms short).
func _release_brief() -> void:
	var brief = _brief
	while Time.get_ticks_msec() - _brief_shown_ms < BRIEF_HOLD_MS:
		await get_tree().process_frame
	if brief == null or not is_instance_valid(brief) or brief != _brief:
		return      # a newer round has replaced this card
	brief.release(_brief_text(rooms.size()), true)      # the dark stays behind the card: the palace is first seen when play begins

func _on_closed_intro_popup() -> void:
	if not _board_ready:
		return
	_begin_round()

# The round's clock starts here, when play does -- not while the card was up.
func _begin_round() -> void:
	_veil.call("clear")
	game.level_is_ready = true
	time_started_level_ms = MainGlobals.timems()
	time_increased_difficulty_ms = time_started_level_ms
	_start_playing()

func close_to_corridor(p:Vector2i, dist:int):
	for add_r in range(-dist,dist+1):
		for add_c in range(-dist,dist+1):
			var q = p + Vector2i(add_c,add_r)
			if game.in_board(q) and board[q.y][q.x].is_corridor:
				return true
	return false

# One PEDESTAL per room, where the room's coin used to be, and the objects for this round: as many as
# there are rooms, handed over in a random order, the first already in hand.
func add_pedestals() -> void:
	var placed: Array = []
	for rid in rooms.size():
		var r: Rect2i = rooms[rid]
		var p = MainGlobals.pick_one_cell(r.position.x + 1, r.position.y + 1, r.end.x - 2, r.end.y - 2,
			func(x, y):
				var _p: Vector2i = Vector2i(x, y)
				return !close_to_corridor(_p, 2) and board[y][x].is_fillable() and dist_from_agents_and_player(_p) >= 1)
		if p.x < 0:
			continue
		var node: Node2D = PEDESTAL_SCRIPT.new()
		node.tile = float(game.tile_size)
		node.position = game.board_to_px(p)
		node.z_index = 2
		add_child(node)
		pedestals[rid] = {"pos": p, "obj": -1, "seen": false, "node": node}
		_ped_at[p] = rid
		board[p.y][p.x].pipe.has_brick = -1
		placed.append(rid)
	# an object in every vault, none twice
	var ids: Array = range(OBJECTS.size())
	ids.shuffle()
	for k in placed.size():
		var prid: int = placed[k]
		pedestals[prid]["obj"] = ids[k]
		var pn = pedestals[prid]["node"]
		if pn != null and is_instance_valid(pn):
			pn.set_state(pn.State.COVERED)
	_to_ask.clear()
	_request = -1

func add_bricks():
	var brick0 = game.rng.randi_range(0,2)
	for r in rooms:
		brick0 += 1
		for nb in range(num_bricks_per_room):
			var p = MainGlobals.pick_one_cell(r.position.x+1, r.position.y+1, r.end.x-2, r.end.y-2, 
				func(x,y):
					var cell = board[y][x]
					if cell.is_fillable() and not _near_pedestal(Vector2i(x, y)): 
						var d_to_player = (Vector2i(x,y) - player.board_pos).length()
						var d_to_agents = dist_from_agents(Vector2i(x,y))
						if d_to_player >= 1 and d_to_agents >= 1:
							return true
					return false)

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
# corridor it follows the player at the zoom it had. For the answers (zoom_in false) it frames every
# room the same way -- the whole castle. (Copied from Storm, games do not share scripts; mmm's own
# camera followed the player at one zoom, sized for the largest room it could make, so a 5-wide room
# took up half the screen's width.)
const FRAME_MARGIN: float = 0.25
const HUD_TOP: float = 60.0
const ROOM_GLIDE_SEC: float = 0.45
var _framed_room: int = -2
var _frame_tween: Tween = null

# ONE ZOOM FOR THE WHOLE ROUND: the one that fits the castle's LARGEST room (_play_zoom, set when the
# camera first frames a room). Framing each room as large as it fits changed the zoom by up to 2x from
# one room to the next -- mmm's rooms run from 5 to 11 tiles a side -- which was more movement than
# anyone wanted; a smaller room now sits in the middle of the same view.
var _play_zoom: float = -1.0

func _largest_room_zoom() -> float:
	var z: float = INF
	for r in rooms:
		z = minf(z, float(_frame_for(Rect2(r))["zoom"]))
	return z

# Where the camera goes, and how far in, to show `r` (in tiles) as large as it fits -- or, given
# `fixed_zoom`, at that zoom, centred the same way.
# `top`: screen space kept clear above the frame (the HUD strip; on the map, the question's banner too).
func _frame_for(r: Rect2, fixed_zoom: float = -1.0, top: float = HUD_TOP) -> Dictionary:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var bottom: float = 70.0 if MainGlobals.is_mobile() else 44.0
	var t: float = float(game.tile_size)
	var w_px: float = (r.size.x + 2.0 * FRAME_MARGIN) * t
	var h_px: float = (r.size.y + 2.0 * FRAME_MARGIN) * t
	var z: float = minf(view.x / w_px, (view.y - top - bottom) / h_px)
	if fixed_zoom > 0.0:
		z = fixed_zoom
	var top_left: Vector2 = game.board_to_px(Vector2i(r.position)) - Vector2(t, t) * 0.5
	var center: Vector2 = top_left + r.size * t * 0.5
	# Centred in the band between the HUD strip and the button bar, not in the whole screen.
	return {"pos": center - Vector2(0.0, (top - bottom) * 0.5) / z, "zoom": z}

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
		# below the question's banner, so it never covers a room (it did: "the question sometimes hides
		# a vault")
		var map_top: float = HUD_TOP
		if _hud != null:
			map_top = maxf(HUD_TOP, _hud.banner_rect().end.y + 12.0)
		_set_cam(_frame_for(_castle_rect(), -1.0, map_top))

# THE CAMERA MOVES AFTER THE PLAYER, LOCKED TO IT IN A CORRIDOR (2026-12-09; the author: on the first exit of a room
# "the entire view moves in a jittery way", settling after a few seconds). It eased toward the player by `delta * 6`, a
# share that changed with every frame's length (uneven for the first seconds of a run), after a player whose own steps
# were uneven (player.gd "EVEN STEPS"). Now it runs last of all (`LateFollow`, after the chained tick too) and in a
# corridor sits at the player plus an offset that fades away (`_corridor_off`), so the view moves exactly as the player.
class LateFollow extends Node:
	var fn: Callable
	func _process(delta: float) -> void:
		fn.call(delta)

var _late_follow: LateFollow = null
var _corridor_off: Vector2 = Vector2.ZERO
const CORRIDOR_CATCH_UP: float = 6.0      # per second: how fast the offset left from the room's frame fades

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
		if _framed_room != -1:
			_framed_room = -1
			if _frame_tween != null and _frame_tween.is_valid():
				_frame_tween.kill()
			_corridor_off = game_cam.position - player.global_position
		_corridor_off *= exp(-CORRIDOR_CATCH_UP * minf(delta, 0.05))
		game_cam.position = player.global_position + _corridor_off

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

# Nothing hunts the player during a tutorial. Being killed mid-lesson ends the round outright
# (check_agent_collisions -> mark_hit -> level_is_done(false)) and teaches nothing but frustration.
var tutorial_no_movers: bool = false

func _tutorial_setup() -> void:
	tutorial_no_movers = true
	num_bomb_agents_to_add = 0
	# The smallest castle the game can make: two rooms, so two objects to store and fetch.
	num_rooms = 2
	# No bricks either. They are harmless — they only block a tile — but the tutorial never
	# mentions them, and an unexplained object in a room the coach is talking about is one more
	# thing for a first-timer to wonder about. _apply_level puts the count back for real play.
	num_bricks_per_room = 0

# --- spotlight helpers. Rooms and coins are board coordinates, not nodes, so they are converted to
# SCREEN space here; the runner takes a Rect2 as already being in screen space.
func _screen_rect_for_cells(p0: Vector2i, p1: Vector2i) -> Rect2:
	if not game.in_board(p0) or not game.in_board(p1):
		return Rect2()
	var c0 = board[p0.y][p0.x]
	var c1 = board[p1.y][p1.x]
	if c0.pipe == null or c1.pipe == null:
		return Rect2()
	var t: Transform2D = get_viewport().get_canvas_transform()
	var a: Vector2 = t * c0.pipe.global_position
	var b: Vector2 = t * c1.pipe.global_position
	# Tile positions are points, so a single cell came out as a zero-size rect and the frame drawn
	# round it was 20px — smaller than the coin inside it, which reads as a rendering glitch rather
	# than as "look here". Grow by half a tile on each side so one cell frames one tile.
	# Tile size from the camera, NOT from a neighbouring tile: add_coins() puts some coins on a
	# room's edge, where the tile to the right is a wall with no pipe to measure against. That made
	# the frame collapse to a fixed 8px inset there, so the same marker came out about two tiles
	# wide in the middle of a room and about one on its edge.
	var half: float = game.tile_size * t.get_scale().x * 0.5
	var lo: Vector2 = Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(half, half)
	return Rect2(lo, (b - a).abs() + Vector2(half, half) * 2.0).grow(6.0)

func tutorial_room_rect(room_id: int) -> Rect2:
	if room_id < 0 or room_id >= rooms.size():
		return Rect2()
	var r = rooms[room_id]
	return _screen_rect_for_cells(r.position, r.end - Vector2i(1, 1))

# The room the player is standing in, so a caption about "this room" points at the right one.
func tutorial_current_room() -> int:
	if player == null or not is_instance_valid(player):
		return -1
	return bcell(player.board_pos).room_id

func tutorial_current_room_rect() -> Rect2:
	return tutorial_room_rect(tutorial_current_room())

# A room that has not been entered yet — where the coach sends them next.
func tutorial_unvisited_room_rect() -> Rect2:
	for rid in rooms.size():
		if not visited_rooms.has(rid):
			return tutorial_room_rect(rid)
	return Rect2()

# A PATCH of floor beside the player, not the whole room. A room rect is most of the screen, so a
# caption cannot get out of its way — it ended up sitting on the very floor it was telling the
# player to look at.
# Movement is continuous: one swipe and you keep going. So a step that says "look at THIS room"
# has to stop the player first, or the freeze catches them halfway down a corridor and the caption
# is talking about a floor they have already left.
func tutorial_halt_player() -> void:
	next_player_dir = -1
	if player != null and is_instance_valid(player):
		player.path.clear()

# The pedestal in the room the player is in (or any pedestal), in screen space, for the coach.
func tutorial_pedestal_here_rect() -> Rect2:
	var here: int = tutorial_current_room()
	if pedestals.has(here):
		var hp: Vector2i = pedestals[here]["pos"]
		return _screen_rect_for_cells(hp, hp)
	for rid in pedestals.keys():
		var pp: Vector2i = pedestals[rid]["pos"]
		return _screen_rect_for_cells(pp, pp)
	return Rect2()

# The player, as a screen rect round their cell (the tile, so the frame is the same size as the
# pedestal's).
func tutorial_player_rect() -> Rect2:
	if player == null or not is_instance_valid(player):
		return Rect2()
	return _screen_rect_for_cells(player.board_pos, player.board_pos)

func tutorial_cards_rect() -> Rect2:
	return _hud.cards_rect() if _hud != null else Rect2()

func tutorial_last_found_name() -> String:
	return "%s %s" % [_obj_symbol(_last_found), _obj_name(_last_found)] if _last_found >= 0 else ""

func tutorial_request_name() -> String:
	return "%s %s" % [_obj_symbol(_request), _obj_name(_request)] if _request >= 0 else ""

func add_moving_agents():
	if tutorial_no_movers:
		return
	var n := 0
	for r in rooms:
		var candidates = [r.position, r.position + Vector2i(r.size.x-1,0), r.position + Vector2i(0,r.size.y-1), r.position + Vector2i(r.size.x-1,r.size.y-1)]
		candidates.shuffle()
		for p in candidates:
			if board[p.y][p.x].is_fillable():
				if dist_from_agents_and_player(p) >= 2:
					board[p.y][p.x].has_agent = true
					add_agent_at(p, n % 2, 1)
					n += 1
					break

func add_bomb_agents():
	# Setting num_bomb_agents_to_add to 0 does NOT mean "no bombs": nloops divides by it, and the
	# "have I placed enough?" check happens AFTER the first one is placed — so a count of 0 still
	# left exactly one bomb on the board, usually in the first room. Hazards are off for the
	# tutorial, so leave outright.
	if tutorial_no_movers:
		return
	var n = 0
	var nloops = int((rooms.size() + num_bomb_agents_to_add - 1.0) / num_bomb_agents_to_add)
	for i in range(nloops):
		for r in rooms:
			var p = MainGlobals.pick_one_cell(r.position.x+1, r.position.y+1, r.end.x-2, r.end.y-2, 
				# never beside a pedestal: a bomb there made one unusable ("a bomb in a vault")
				func(x,y): return board[y][x].is_fillable() and dist_from_agents_and_player(Vector2i(x,y)) >= 1 \
					and not _near_pedestal(Vector2i(x, y), BOMB_CLEAR))
			if p.x >= 0:
				board[p.y][p.x].has_agent = true
				add_agent_at(p, 0, 0)
				n += 1
				if n >= num_bomb_agents_to_add:
					return

var next_agent_id := 1
func add_agent_at(p: Vector2i, direction: int, agent_type: int = 1):
	var agent = agent_scene.instantiate()
	agent.direction = direction
	agent.board_pos = p
	agent.speed_scale = agent_max_speed_scale * rng.randf_range(0.8, 2.0)
	agent.set_type(agent_type)
	add_child(agent)
	agent.set_id(next_agent_id)
	if agent_type != 0:
		agent.is_moving = true
		agent.set_color(next_agent_id)
	next_agent_id += 1
	# agent.agent_pressed.connect(on_agent_pressed)
	board[p.y][p.x].has_agent = true
	# agent.hit.connect(on_agent_hit)
	agent.remove_agent.connect(on_agent_remove_agent)
	agents.append(agent)
	agent.set_pos(game.board_to_px(p), direction)
		
	return agent
			
func on_player_is_really_moving(is_moving: bool):
	if is_moving:
		game.play_sound("feet")
	else:
		game.stop_sound("feet")

func on_clicked_door(_pos: Vector2i):
	pass
	# for i in doors.size():
	# 	var door = doors[i]
	# 	if door.board_pos == pos:
	# 		var current = door.rot_idx
	# 		var newdir = (current + 1) % 3
	# 		door.set_rot(newdir)
	# 		board[pos.y][pos.x].door_type = newdir
	# 		break

func can_go_to(p):
	if !game.in_board(p, board_margin):
		return false
	var cell = board[p.y][p.x]
	var cond = cell.ispipe && cell.pipe.has_brick < 0 && not _ped_at.has(p)    # a pedestal is solid
	return cond
	
func all_agents_done():
	if agents.size() == 0:
		return false
	for agent in agents:
		if !agent.arrived:
			return false
	return true
	
# THE WALLS CAST A SOFT SHADOW INTO EACH ROOM: a band along every edge where a room's floor meets
# anything that is not more of that room, fading out over WALL_SHADE of a tile. It makes a room an
# enclosed space rather than a flat colored box. Only the edge band darkens, faintly: the floor's
# COLOR is what the player has to remember, and the middle of every room is untouched. On the
# floors' z (-1, pipe.gd), added after every tile, so it lies over the floor and under the coins.
const WALL_SHADE: float = 0.30
const HEAP: GDScript = preload("res://scripts/shape_heap.gd")      # all of it in one draw
var _wall_shade: Node2D = null

func _add_wall_shade() -> void:
	if _wall_shade != null and is_instance_valid(_wall_shade):
		_wall_shade.queue_free()
	_wall_shade = Node2D.new()
	_wall_shade.z_index = -1
	_wall_shade.draw.connect(_draw_wall_shade.bind(_wall_shade))
	add_child(_wall_shade)

func _draw_wall_shade(node: Node2D) -> void:
	var t: float = float(game.tile_size)
	var heap: RefCounted = HEAP.new()
	var d: float = t * WALL_SHADE
	var dark: Color = Color(0.0, 0.0, 0.05, 0.26)
	var clear: Color = Color(0.0, 0.0, 0.05, 0.0)
	var cols: PackedColorArray = PackedColorArray([dark, dark, clear, clear])
	# over the board array itself, not game.board_size: during a rebuild the size changes first
	for y in board.size():
		for x in board[y].size():
			var cell: OneCell = board[y][x]
			if cell == null or not cell.ispipe or cell.room_id < 0:
				continue
			var c: Vector2 = game.board_to_px(Vector2i(x, y))
			for dv: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + dv
				var other: OneCell = null
				if q.y >= 0 and q.y < board.size() and q.x >= 0 and q.x < board[q.y].size():
					other = board[q.y][q.x]
				# more of this room, or a corridor leading out: open, no wall
				if other != null and other.ispipe and (other.room_id == cell.room_id or other.room_id < 0):
					continue
				var n: Vector2 = Vector2(dv)
				var side: Vector2 = Vector2(-n.y, n.x)
				var e0: Vector2 = c + n * t * 0.5 + side * t * 0.5
				var e1: Vector2 = c + n * t * 0.5 - side * t * 0.5
				heap.quad(PackedVector2Array([e0, e1, e1 - n * d, e0 - n * d]), cols)
	heap.send(node)

# THE PALACE'S WALLS (2026-11-12): a rim of dressed stone along every edge where floor (a room or a
# corridor) meets the sky, lit along its top-left, with a soft shadow falling outward onto the sky. The
# shadow is its own node one step down, so the floor (z -1) covers whatever of it falls inward.
const CASTLE_WALL: float = 0.17        # thickness, in tiles
var _walls_node: Node2D = null
var _walls_shadow: Node2D = null

func _add_castle_walls() -> void:
	for n in [_walls_node, _walls_shadow]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_walls_shadow = Node2D.new()
	_walls_shadow.z_index = -2
	_walls_shadow.draw.connect(_draw_castle_walls.bind(true, _walls_shadow))
	add_child(_walls_shadow)
	_walls_node = Node2D.new()
	_walls_node.z_index = -1
	_walls_node.draw.connect(_draw_castle_walls.bind(false, _walls_node))
	add_child(_walls_node)

# (handed its own node: see Storm's _draw_house_walls -- an old node drawing after a rebuild hit the new one)
func _draw_castle_walls(shadow: bool, node: Node2D) -> void:
	var t: float = float(game.tile_size)
	var heap: RefCounted = HEAP.new()
	var w: float = t * CASTLE_WALL
	var light: Vector2 = Vector2(-0.45, -0.9).normalized()
	# the stone of EVERY wall first, then every edge line: drawn wall by wall, the next strip's stone
	# covered the end of the last one's lines, and each doorway corner lost a stretch of its line
	var lines: Array = []          # [a, b, color, width]
	for y in board.size():
		for x in board[y].size():
			var cell: OneCell = board[y][x]
			if cell == null or not cell.ispipe:
				continue
			var c: Vector2 = game.board_to_px(Vector2i(x, y))
			for dv: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + dv
				if q.y >= 0 and q.y < board.size() and q.x >= 0 and q.x < board[q.y].size():
					var other: OneCell = board[q.y][q.x]
					if other != null and other.ispipe:
						continue
				var n: Vector2 = Vector2(dv)
				var side: Vector2 = Vector2(-n.y, n.x)
				var side_i: Vector2i = Vector2i(-dv.y, dv.x)
				var here: Vector2i = Vector2i(x, y)
				# each END of this edge is one of three joints (2026-11-12: the strips' lines ran on and
				# crossed at the corners):
				#   OUTSIDE corner (no floor beside it): the strip and its outer line run on by the wall's
				#     width, to meet the perpendicular wall's exactly at the corner's point;
				#   STRAIGHT (floor beside it, none past it): the next cell's wall carries on, stop here;
				#   INSIDE corner (floor beside it AND past it): the strip stops here, and its outer line
				#     a wall's width short, where it meets the other wall's outer line.
				var ends: Array = []
				for sgn in [1.0, -1.0]:
					var sv: Vector2i = side_i * int(sgn)
					if not _is_floor(here + sv):
						ends.append([w, w])                     # [strip run, outer line run]
					elif _is_floor(here + sv + dv):
						ends.append([0.0, -w])
					else:
						ends.append([0.0, 0.0])
				var mid: Vector2 = c + n * t * 0.5
				var a0: Vector2 = mid + side * (t * 0.5 + float(ends[0][0]))
				var a1: Vector2 = mid - side * (t * 0.5 + float(ends[1][0]))
				var quad: PackedVector2Array = PackedVector2Array([a0, a1, a1 + n * w, a0 + n * w])
				if shadow:
					var off: Vector2 = Vector2(0.10, 0.15) * t
					var sq: PackedVector2Array = PackedVector2Array()
					for p in quad:
						sq.append(p + off)
					heap.flat(sq, Color(0.0, 0.0, 0.02, 0.55))
					continue
				heap.flat(quad, Color(0.66, 0.61, 0.52))       # warm ivory stone
				# its outer edge: lit if it faces the light, dark if not -- butt-ended, so the lines of two
				# walls meet at a corner without running past each other
				var o0: Vector2 = mid + n * w + side * (t * 0.5 + float(ends[0][1]))
				var o1: Vector2 = mid + n * w - side * (t * 0.5 + float(ends[1][1]))
				var facing: float = n.dot(-light)
				# a gold edge: bright toward the light, deep away from it
				var edge_col: Color = Color(0.90, 0.74, 0.40) if facing > 0.1 else Color(0.46, 0.35, 0.16)
				lines.append([o0, o1, edge_col, 1.3])
				# where it meets the floor: a dark line, the floor edge's own length
				lines.append([mid + side * t * 0.5, mid - side * t * 0.5, Color(0.12, 0.11, 0.14, 0.8), 1.0])
	for ln: Array in lines:
		heap.line(ln[0], ln[1], ln[2], float(ln[3]))
	heap.send(node)

# THE GREAT HALL'S FURNISHINGS (2026-11-12, hall_decor.gd), LAID OUT, not scattered: scattered at
# random, small and many, they read as clutter when the whole castle is in view (the author). So, few and
# composed:
#   PLAZAS   -- a fountain in each of the largest open spaces (farthest from any floor), a topiary on
#              either side of it;
#   COLONNADES -- along the longest room walls, a fixed distance out, centered on the wall, the columns
#              two cells apart;
#   then a reflecting pool or a rug or two only where real open space is left.
# On cells with a clear cell all round (never against a wall), `rise` rows clear above a standing piece,
# apart from each other; up to DECOR_REACH past the board. Deterministic for a board.
var _decor: Array = []
const DECOR_REACH: int = 5            # cells round the castle that are furnished
const DECOR_GAP: float = 2.0          # clear cells between two pieces, at least
const PLAZA_OPEN: int = 4             # a plaza's fountain wants this many clear cells all round
const COLONNADE_OUT: int = 3          # cells between a room wall and its colonnade

func _place_hall_decor() -> void:
	for d in _decor:
		if is_instance_valid(d):
			d.queue_free()
	_decor.clear()
	if board.is_empty():
		return
	# the CASTLE's own area and a margin, not the whole board: the board is much bigger than the castle
	# on it, and its most open spots were far out in its empty corners, off the screen
	var lo: Vector2i = Vector2i(1 << 20, 1 << 20)
	var hi: Vector2i = Vector2i(-(1 << 20), -(1 << 20))
	for y in board.size():
		for x in board[y].size():
			if _is_floor(Vector2i(x, y)):
				lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
				hi = Vector2i(maxi(hi.x, x + 1), maxi(hi.y, y + 1))
	if hi.x < lo.x:
		return
	lo -= Vector2i(DECOR_REACH, DECOR_REACH)
	hi += Vector2i(DECOR_REACH, DECOR_REACH)
	# how open each cell is: Chebyshev distance to the nearest floor (rooms and corridors)
	var open: Dictionary = {}
	var queue: Array = []
	for y in range(lo.y, hi.y):
		for x in range(lo.x, hi.x):
			if _is_floor(Vector2i(x, y)):
				open[Vector2i(x, y)] = 0
				queue.append(Vector2i(x, y))
	var qi: int = 0
	while qi < queue.size():
		var c: Vector2i = queue[qi]
		qi += 1
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var q: Vector2i = c + Vector2i(dx, dy)
				if q.x < lo.x or q.y < lo.y or q.x >= hi.x or q.y >= hi.y or open.has(q):
					continue
				open[q] = int(open[c]) + 1
				queue.append(q)
	var placed: Array = []           # Rect2, in cells, the pieces' footprints with their rise
	# PLAZAS: the most open spots first -- open spaces BETWEEN the rooms (inside the castle's own bounds)
	# before the margin round it
	var inner_lo: Vector2i = lo + Vector2i(DECOR_REACH, DECOR_REACH)
	var inner_hi: Vector2i = hi - Vector2i(DECOR_REACH, DECOR_REACH)
	var spots: Array = []
	for k in open.keys():
		if int(open[k]) >= PLAZA_OPEN:
			spots.append(k)
	var inside: Callable = func(c: Vector2i) -> int:
		return 1 if c.x >= inner_lo.x and c.y >= inner_lo.y and c.x < inner_hi.x and c.y < inner_hi.y else 0
	spots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var ka: int = int(inside.call(a)) * 1000 + int(open[a])
		var kb: int = int(inside.call(b)) * 1000 + int(open[b])
		return ka > kb or (ka == kb and (a.y * 1000 + a.x) < (b.y * 1000 + b.x)))
	var n_plazas: int = 0
	var max_plazas: int = maxi(1, ((hi.x - lo.x) * (hi.y - lo.y)) / 900)     # (at /450 a big castle repeated them)
	for sp: Vector2i in spots:
		if n_plazas >= max_plazas:
			break
		var at: Vector2i = sp - Vector2i(1, 1)
		if not _try_decor(MmmHallDecor.Kind.FOUNTAIN, at, Vector2i(3, 3), 1, placed, 9.0):
			continue
		n_plazas += 1
		# a topiary on EITHER side, or neither: one alone made the plaza lopsided
		if _decor_fits(sp + Vector2i(-3, 0), Vector2i.ONE, 1) and _decor_fits(sp + Vector2i(3, 0), Vector2i.ONE, 1):
			for side in [-1, 1]:
				_try_decor(MmmHallDecor.Kind.TREE, sp + Vector2i(side * 3, 0), Vector2i.ONE, 1, placed, 0.5)
	# COLONNADES along the longest room walls
	var walls: Array = []            # [length, row start, length, horizontal]
	for r: Rect2i in rooms:
		walls.append([r.size.x, Vector2i(r.position.x, r.position.y - 1 - COLONNADE_OUT), true])
		walls.append([r.size.x, Vector2i(r.position.x, r.end.y + COLONNADE_OUT), true])
	walls.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) > int(b[0]))
	var n_cols: int = 0
	for wl: Array in walls:
		if n_cols >= maxi(1, rooms.size()):
			break
		var length: int = int(wl[0])
		var start: Vector2i = wl[1]
		# an odd number of cells, so the columns (two apart) end on both sides alike, centered on the wall
		var span: int = length - 2
		if span % 2 == 0:
			span -= 1
		if span < 3:
			continue
		var at2: Vector2i = start + Vector2i((length - span) / 2, 0)
		var d: MmmHallDecor = _try_decor(MmmHallDecor.Kind.COLONNADE, at2, Vector2i(span, 1), 2, placed, DECOR_GAP)
		if d != null:
			d.spacing = 2
			n_cols += 1
	# then a pool and a rug or two, only in real open space
	var extras: Array = [[MmmHallDecor.Kind.POOL, Vector2i(4, 2)], [MmmHallDecor.Kind.CARPET, Vector2i(4, 3)], [MmmHallDecor.Kind.CARPET, Vector2i(3, 2)]]
	for ex: Array in extras:
		for sp2: Vector2i in spots:
			var fp: Vector2i = ex[1]
			if _try_decor(int(ex[0]), sp2 - fp / 2, fp, 0, placed, DECOR_GAP + 1.0) != null:
				break

# One piece at `at` (its footprint's top-left cell) if it fits clear of floor and of the pieces already
# placed (`gap` cells apart); returns it, or null.
func _try_decor(kind: int, at: Vector2i, fp: Vector2i, rise: int, placed: Array, gap: float) -> MmmHallDecor:
	if not _decor_fits(at, fp, rise):
		return null
	var rect: Rect2 = Rect2(Vector2(at) - Vector2(0, rise), Vector2(fp) + Vector2(0, rise))
	for o in placed:
		if (o as Rect2).grow(gap).intersects(rect):
			return null
	placed.append(rect)
	var d: MmmHallDecor = MmmHallDecor.new()
	d.kind = kind
	d.cells = fp
	d.seed_v = fposmod(float(at.x * 7 + at.y * 13) * 0.137, 1.0)
	d.position = game.board_to_px(at) + Vector2(fp - Vector2i.ONE) * float(game.tile_size) * 0.5
	d.z_index = -2
	add_child(d)
	_decor.append(d)
	return d

func _decor_fits(at: Vector2i, fp: Vector2i, rise: int = 0) -> bool:
	# `rise`: rows above it a standing piece reaches up into, seen at the three-quarter angle
	for y in range(at.y - 1 - rise, at.y + fp.y + 1):
		for x in range(at.x - 1, at.x + fp.x + 1):
			if _is_floor(Vector2i(x, y)):
				return false
	return true

func _is_floor(q: Vector2i) -> bool:
	if q.y < 0 or q.y >= board.size() or q.x < 0 or q.x >= board[q.y].size():
		return false
	var o: OneCell = board[q.y][q.x]
	return o != null and o.ispipe

func bcell(p:Vector2i) -> OneCell:
	return board[p.y][p.x]

# THE PLAYER IS A BIT FASTER IN A CORRIDOR (as in Storm, which runs there at 3x). A corridor holds no
# coin and asks nothing, so it is only the way to the next room. A step into a corridor tile is taken at
# CORRIDOR_RUN times the walking speed, a step into a room at the walking speed; and in a corridor the
# next step is taken the frame the player arrives (_process), not at the next game tick, whose wait
# would otherwise eat much of the gain.
const CORRIDOR_RUN: float = 2.0

func _set_player_pace(q: Vector2i) -> void:
	var run: float = CORRIDOR_RUN if _in_corridor(q) else 1.0
	player.speed_scale = player_max_speed_scale * run

func _in_corridor(p: Vector2i) -> bool:
	var cell: OneCell = bcell(p)
	return cell != null and cell.ispipe and cell.room_id < 0

func move_player_on_tick(force:bool = false):
	if player == null:
		return
	if !player.need_to_major_tick() and !force:
		return
	var cell = board[player.board_pos.y][player.board_pos.x]

	player.set_major_tick_now()

	# if player.need_to_stop:
	# 	player.need_to_stop = false
	# 	player.is_moving = false

	if player.arrived or player.was_hit:
		return	

	if _round_complete():
		for agent in agents:
			agent.is_moving = false
		player.arrived = true           # walking is over; _finish_exploring takes it from here
		_finish_exploring()
		return

	var p = player.board_pos

	if player.path.size() > 0:
		var q = player.path[0]
		if _ped_at.has(q):
			_use_pedestal(q)              # walked into a pedestal: use it, and stop there
			player.path.clear()
			next_player_dir = -1
			return
		if !can_go_to(q):
			next_player_dir = -1
			return
			# player.path.clear()
		else:
			q = player.path.pop_front()
			var vdir = q - p
			var dir = game.dt_to_dir(vdir)
			player.direction = dir
			next_player_dir = dir
			_set_player_pace(q)
			player.set_board_pos(q, board)
			mark_visited_room(bcell(q).room_id)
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
		if _ped_at.has(q):
			_use_pedestal(q)              # walked into a pedestal: use it, and stop there
			next_player_dir = -1
			return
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
			mark_visited_room(bcell(q).room_id)
			_set_player_pace(q)
			player.set_board_pos(q, board)
			if true or bcell(q).room_id < 0:	# continuous movement
				next_player_dir = dir
				return
	next_player_dir = -1

# var last_major_tick_ms = -10000.0
func tick(force:bool = false):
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
		
func _on_level_done_popup_closed():
	sig_level_is_done.emit(true)

func _on_game_popup_closed():
	sig_level_is_done.emit(last_level_was_a_win)

func level_is_done(didwin: bool):
	last_level_was_a_win = didwin
	game.level_is_done = true
	# the halls play on between rounds (stopping them here was a gap at every round); main.gd stops
	# them at the main menu
	game.stop_sound("feet")
	BE.send_event("level_done", "Mmm", {
		"level": level,
		"round_in_level": round_in_level,
		"didwin": int(didwin),
	})
	start_dispatch = false
	# A tutorial round ends the same way a real one does, but none of the celebration belongs here:
	# the coach still has its closing caption to show, and a "Level 1 completed" panel lands on top
	# of it. Every branch below ends in a popup, so leave before any of them. Nothing is lost —
	# scoring and level progression are suppressed in tutorial_mode anyway.
	if game.tutorial_mode:
		return
	# EVERY round counts toward the level now, won or lost. Before this, round_in_level only
	# moved when need_to_increase_level had been set, which happened on a WIN — so a lost
	# round did not count at all and a level could be postponed forever but never failed.
	_rounds_played += 1
	var wrong_ok: int = MmmLevelConfig.wrong_ok_for(level)
	var wrong_line: String = "Wrong answers: %d (%s allowed)" % [_round_wrong_answers, _count_or_none(wrong_ok)]
	if didwin and _round_wrong_answers <= wrong_ok:
		_rounds_fully_correct += 1
	_round_wrong_answers = 0
	round_in_level += 1
	if didwin:
		# The speed bonus is for a round that was won; it used to sit before the win/lose branch
		# only because there was nothing else in front of it.
		var time_from_start_s = (MainGlobals.timems() - time_started_level_ms) / 1000
		var score_add = min(5, 60 - time_from_start_s)
		game.add_score_and_time(score_add, 0)      # (no session clock to add time to)
	if round_in_level >= rounds_per_level:
		_finish_level()
		return
	if didwin:
		# Never reset() under a build: create_board() hands the frame back on every slice, and a reset
		# in between frees cells it is about to read (a segfault, not a script error). new_game() waits
		# the same way.
		while _building:
			await get_tree().process_frame
		reset()
		await get_tree().process_frame
		var won_card = game.show_game_popup(self, "Well done!", "Round %d\nof\nLevel %d\n\ncompleted\n\n%s" % [round_in_level, level, wrong_line])
		won_card.closed.connect(_on_game_popup_closed)
	else:
		var lost_card = game.show_game_popup(self, "Oh no!", "Round %d\nof\nLevel %d\n\nnot completed" % [round_in_level, level])
		lost_card.closed.connect(_on_game_popup_closed)

# A level is `rounds_per_level` rounds, and it is PASSED on the share of them won.
func _finish_level() -> void:
	var need: int = MmmLevelConfig.pass_pct_for(level)
	var pct: int = 0 if _rounds_played <= 0 else int(round(100.0 * float(_rounds_fully_correct) / float(_rounds_played)))
	var passed: bool = pct >= need
	var is_last: bool = level >= MmmLevelConfig.LEVELS.size()
	game.need_to_increase_level = passed and not is_last
	_rollback_score_on_next_level = not passed
	_level_is_over = true
	# No fanfare over a level that was not passed.
	MainGlobals.global_level_is_done(passed)
	game.emit_sig_level_is_done(passed, -1 if passed else _score_at_level_start)      # its record
	var textadd: String = "\n\nRounds won: %d of %d\nAccuracy: %d%%\n\n%s" % [
		_rounds_fully_correct, _rounds_played, pct, _progress_line(passed, need, is_last)]
	var done_card = game.show_level_done_popup(self, "", "", level, textadd, passed)
	done_card.closed.connect(_on_level_done_popup_closed)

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
		# A replay has to be a FRESH attempt: the gate reads these, so a retry that inherited the
		# rounds which failed the level could not pass it even played perfectly. game.corrects /
		# game.mistakes are deliberately NOT touched — they are the session's room answers and the
		# HUD shows them.
		_rounds_played = 0
		_rounds_fully_correct = 0
		_round_wrong_answers = 0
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
	var s: int = 51 + level * 2
	# How many rounds this level is judged over — the gate reads it, so it has to come from the
	# config rather than staying at whatever the member was initialised to.
	var cfg: Dictionary = {}
	for lv: Dictionary in MmmLevelConfig.LEVELS:
		if int(lv["level"]) == level:
			cfg = game.endless_cfg(lv, MmmLevelConfig.LEVELS, MmmLevelConfig.ENDLESS)
			rounds_per_level = int(cfg["rounds"])
			break
	num_rooms = min(MAX_POSSIBLE_ROOMS, MAX_COLORS_TO_USE, OBJECTS.size(), 2 + level)
	game.forced_board_size = Vector2i(s, s)
	num_more_packets = 0
	player_max_speed_scale = 1.5
	agent_max_speed_scale = float(cfg.get("agent_speed", min(0.4 + 0.2 * (level - 1), 2)))
	num_bomb_agents_to_add = int(cfg.get("bombs", 3))
	num_bricks_per_room = 2
	game.init_sizes()

func add_player_at(p: Vector2i, direction: int):
	if player != null:
		player.queue_free()
		player_cam = null
	player = player_scene.instantiate()
	add_child(player)
	player.reset()
	player.direction = direction
	player.board_pos = p
	# player.speed_scale = rng.randf_range(0.8, player_max_speed_scale)
	player.speed_scale = player_max_speed_scale
	# player.player_pressed.connect(on_agent_pressed)
	player.sig_is_really_moving.connect(on_player_is_really_moving)
	board[p.y][p.x].has_agent = true
	# agent.hit.connect(on_agent_hit)
	player.remove_player.connect(on_player_remove_player)
	player.set_pos(game.board_to_px(p), direction)
	mark_visited_room(bcell(p).room_id)

	var color = Color(0.1,0.5,0.99) #game.next_color()
	player.set_color(color)

func mark_visited_room(room_id):
	if room_id >= 0 and not visited_rooms.has(room_id):
		game.tutorial_notify("room_entered")   # no-op outside tutorial mode
	visited_rooms[room_id] = true

func add_player():
	var p = game.get_board_center()
	add_player_at(p, 1)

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
					p = agent_start_positions[idx]
					dir = agent_start_directions[idx]
					if board[p.y][p.x].has_agent:
						continue
					if (pos_last_dispatch - p).length() > 4:
						got_p = true
						break
				else:
					break
			if got_p:
				pos_last_dispatch = p
				add_agent_at(p, dir, 1)

func on_agent_remove_agent(agent_id, _good_remove: bool):
	for i in agents.size():
		if agents[i].agent_id == agent_id:
			board[agents[i].board_pos.y][agents[i].board_pos.x].has_agent = false
			agents[i].queue_free()
			agents.remove_at(i)
			break

# The round ends when the player spins away: won when everything was stored and fetched (there is no
# quiz any more), lost when a hazard caught them.
# The player leaves only when caught (a round won goes on to the map through _finish_exploring).
func on_player_remove_player(_arrived: bool):
	if not _arrived:
		level_is_done(false)

func check_agent_collisions():
	if player == null or player.arrived:
		return                         # walking is over (every safe opened): nothing can catch the player now
	for i in agents.size():
		var a1 = agents[i]
		# var d_p_to_a = (a1.board_pos - player.board_pos).length()
		var d_p_to_a = (a1.position - player.position).length()
		if d_p_to_a < 0.5 * game.tile_size:
			# a bomb goes off; a monster roars and bites -- two different deaths, two different sounds
			game.play_sound("explosion" if a1.agent_type == 0 else "caught")
			a1.mark_hit()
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
							a1.mark_hit()
							a2.mark_hit()
							collision.emit()

# func show_clue():
# 	update_score.emit(-1)

# The game is over (time or lives): the map's question, the announcements and anything still playing out
# go with it -- the "WHERE IS" banner stayed up under the game-over card.
func on_time_over():
	_end_overlays()

func on_lives_depleted():
	_end_overlays()

func _end_overlays() -> void:
	_round_token += 1          # a recap, cut or reveal still running stops
	_request = -1
	_to_ask.clear()
	if _hud != null:
		_hud.clear_all()

func add_door_at(p):
	if not game.in_board(p):
		return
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

func _on_path_drawn(_path: Array[Vector2i]) -> void: 
	var path = game.get_player_path(player, _path, 9, Callable(self, "calc_cost_to_move_player_to"))
	if path.size() > 0:
		player.path = path.duplicate()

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
	# if tocell.room_id < 0:
	# 	return -1
	
	var dir_prev = from - prev_pos
	var dir = to - from	
	if dir != dir_prev:
		return 20
	return 1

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
# arranged, and the cells are half of it.
#
# What it must get right is SCALE. The board is drawn through a zoomed camera (_frame_for(): a room
# as large as it fits), so its cells appear at `tile x zoom`; a ground tiled in screen space appears
# at `tile`, and the two are visibly different grass the moment the camera zooms in. That is what "the
# background changes once the board is built" was. So the ground lives in the WORLD: its layer
# follows the viewport and its rect covers the whole board, which also means it cannot run out at
# the sides the way a screen-sized ground in a following layer did.
# The ground node is looked up with get_node_or_null because this script is not only on the
# level scene: storm's blackout.tscn carries a copy of it too, and a hard $ path there throws.
func _fit_ground_to_board() -> void:
	var field: Control = GrassField.fit(get_node_or_null("BgLayer"), get_node_or_null("BgLayer/TextureRect") as CanvasItem, game, 7, null, true)
	if field == null:
		return
	# THE PALACE FLOATS IN A NIGHT SKY (2026-11-12, palace_sky.gdshader): the lawn is still sized and
	# fitted (the probes check it), but hidden, and the sky drawn over the same area.
	field.visible = false
	if _sky == null or not is_instance_valid(_sky):
		_sky = ColorRect.new()
		_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = preload("res://mmm/scripts/palace_sky.gdshader")
		_sky.material = m
		field.get_parent().add_child(_sky)
	field.get_parent().move_child(_sky, field.get_index() + 1)
	# Well past the board on every side: the map is framed below the question's banner, and pulled out
	# to the whole castle the view reached past the lawn's rect -- the window's green showed as a strip
	# along the top and sides.
	var margin: Vector2 = Vector2(SKY_MARGIN_TILES, SKY_MARGIN_TILES) * float(game.tile_size)
	_sky.position = field.position - margin
	_sky.size = field.size + margin * 2.0
	(_sky.material as ShaderMaterial).set_shader_parameter("origin", _sky.position)
	_sky.show()

var _sky: ColorRect = null
const SKY_MARGIN_TILES: float = 40.0

# --- store, then the map ------------------------------------------------------------------------

func _obj_name(o: int) -> String:
	return str(OBJECTS[o][1]) if o >= 0 else ""

func _obj_symbol(o: int) -> String:
	return str(OBJECTS[o][0]) if o >= 0 else ""

func _obj_color(o: int) -> Color:
	return OBJECTS[o][2] if o >= 0 else Color.WHITE

func _round_complete() -> bool:
	if pedestals.is_empty():
		return false
	for rid in pedestals.keys():
		if not pedestals[rid]["seen"]:
			return false
	return true

# A pedestal is SOLID: the player uses it by walking into it, and stops there. (Stepping ONTO it would
# let a walk across a room brush a pedestal by accident.)
func _near_pedestal(c: Vector2i, reach: int = 1) -> bool:
	for pc in _ped_at.keys():
		if absi(pc.x - c.x) <= reach and absi(pc.y - c.y) <= reach:
			return true
	return false

# The player walked into the vault at `cell`: the first time, it opens and shows what is inside, big,
# then closes again. Opened once, it stays shut (it is the map that asks about it now).
const OPEN_SHOW_MS: int = 1300            # how long an opened vault shows its object
func _use_pedestal(cell: Vector2i) -> void:
	var rid: int = int(_ped_at[cell])
	var ped: Dictionary = pedestals[rid]
	var o: int = int(ped["obj"])
	if ped["seen"]:
		_peek(rid)      # opened before: look again, for nothing and at no cost
		return
	ped["seen"] = true
	_last_found = o
	var node = ped["node"]
	if node != null and is_instance_valid(node):
		node.set_state(node.State.OPEN, _obj_symbol(o), _obj_color(o))
		var tws: Tween = node.create_tween()
		tws.tween_interval(OPEN_SHOW_MS / 1000.0)
		tws.tween_callback(func() -> void:
			if is_instance_valid(node) and not _found_rooms.has(rid):
				node.set_state(node.State.COVERED))
	# The LAST safe gets no FOUND card: it goes straight into the "ALL FOUND" moment (_finish_exploring);
	# its card first, then the recap, left a dead pause between them.
	if _hud != null and not _round_complete():
		var safe_rect: Rect2 = _screen_rect_for_cells(cell, cell)
		_hud.announce_found(o, room_name(rid), safe_rect.get_center().y if safe_rect.size.x > 0.0 else -1.0)
	_to_ask.append(o)
	game.add_score_and_time(1, 0)
	game.play_sound("delivery")
	game.tutorial_notify("found")    # the last one ends the walk: move_player_on_tick sees _round_complete()

# A vault opened before, walked into again: it opens for a moment and shows what it holds (and the
# room's name, as a reminder). No points, no cost, no announcement.
func _peek(rid: int) -> void:
	var ped: Dictionary = pedestals[rid]
	var node = ped["node"]
	var o: int = int(ped["obj"])
	if node == null or not is_instance_valid(node) or node.state == node.State.OPEN:
		return
	node.set_state(node.State.OPEN, _obj_symbol(o), _obj_color(o))
	var tw: Tween = node.create_tween()
	tw.tween_interval(OPEN_SHOW_MS / 1000.0)
	tw.tween_callback(func() -> void:
		if is_instance_valid(node) and not _found_rooms.has(rid):
			node.set_state(node.State.COVERED))
	_pop_at(ped["pos"], "%s %s" % [_obj_symbol(o), _obj_name(o)], Color(1.0, 0.90, 0.60))
	game.play_sound("swoosh")
	game.tutorial_notify("peeked")

# THE MAP: the whole castle from above, every floor plain gray (pipe.gd, zoomed out), the covers on.
# EVERY SAFE OPENED (2026-11-16): an "ALL FOUND" card pops up with every object's badge in a row, and the
# map fades in behind it (see _finish_exploring).
const RECAP_AFTER_S: float = 0.35         # the last safe opening, then at once the recap
const CURTAIN_CLOSE_S: float = 0.3        # a short dip to dark hides the jump to the whole castle
const CURTAIN_OPEN_S: float = 0.9         # and the gray map fades in behind the ALL FOUND card
var _round_token: int = 0                 # bumped by reset(): a sequence still running from an old round stops

# THE WALK IS OVER: the recap of what was found, over a CUT to the map -- not a glide. A short dip to dark,
# the view put on the whole castle with every floor already gray behind it, and the map fades in while the
# ALL FOUND card is still up (not a dark screen behind the card: "bleak", the author). A glide out from
# where the player stood, over the furnished floors, showed the player how the rooms they walked lie
# together: the very map the round asks them to have built in their head.
func _finish_exploring() -> void:
	var token: int = _round_token
	await get_tree().create_timer(RECAP_AFTER_S).timeout
	if token != _round_token or game.level_is_done or not game.playing:
		return
	if _hud != null:
		var objs: Array = []
		for rid in pedestals.keys():
			objs.append(int(pedestals[rid]["obj"]))
		_hud.show_recap(objs)
		var twc: Tween = _hud.create_tween()
		twc.tween_property(_hud, "curtain", 1.0, CURTAIN_CLOSE_S)
	game.play_sound("swoosh")
	_on_map = true
	_next_question_ms = MainGlobals.timems() + 1000000000     # no question before _start_map
	await get_tree().create_timer(CURTAIN_CLOSE_S).timeout
	if token != _round_token or game.level_is_done or not game.playing:
		return
	# behind the curtain: no player, no monsters, every floor gray, the view on the whole castle (the timer
	# and the tween do not end on the same frame: the jump must never show)
	if _hud != null:
		_hud.curtain = 1.0
	for agent in agents:
		agent.queue_free()
	agents.clear()
	if player != null and is_instance_valid(player):
		player.modulate.a = 0.0
	game.zoomed_in = false
	_framed_room = -2
	var map_top: float = HUD_TOP
	if _hud != null:
		map_top = maxf(HUD_TOP, _hud.banner_rect().end.y + 12.0)
	var frame: Dictionary = _frame_for(_castle_rect(), -1.0, map_top)
	if _frame_tween != null and _frame_tween.is_valid():
		_frame_tween.kill()
	if game_cam != null:
		game_cam.position = frame["pos"]
		game_cam.zoom = Vector2.ONE * float(frame["zoom"])
	for pipe in pipes:
		pipe.set_rot(board)
	if _hud != null:
		var two: Tween = _hud.create_tween()
		two.tween_interval(0.08)          # a few frames fully dark: the jump is drawn behind them
		two.tween_property(_hud, "curtain", 0.0, CURTAIN_OPEN_S)
	var rest: float = (_hud.recap_seconds() - CURTAIN_CLOSE_S) if _hud != null else 0.5
	await get_tree().create_timer(maxf(CURTAIN_OPEN_S, rest)).timeout
	if token != _round_token or game.level_is_done or not game.playing:
		return
	_start_map()

# EVERYTHING SHOWN at the end of the map: room by room, each floor comes back and each safe opens on its
# object, in a ripple; then the round card ("when all are done, show all" -- on the higher levels a
# found room shows nothing any more, so the player never saw the whole palace at once).
const REVEAL_STEP_S: float = 0.18
func _reveal_all(during_tutorial: bool) -> void:
	var token: int = _round_token
	await get_tree().create_timer(0.6).timeout
	var order: Array = range(rooms.size())
	for rid in order:
		if token != _round_token:
			return
		_color_room(rid)
		if pedestals.has(rid):
			var node = pedestals[rid]["node"]
			var o: int = int(pedestals[rid]["obj"])
			if node != null and is_instance_valid(node):
				node.big = true           # about 2x2 cells, centered on its safe
				node.set_state(node.State.OPEN, _obj_symbol(o), _obj_color(o))
				node.scale = Vector2.ONE * 0.3
				var tw: Tween = node.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				tw.tween_property(node, "scale", Vector2.ONE, 0.30)
		await get_tree().create_timer(REVEAL_STEP_S).timeout
	game.play_sound("right")
	await get_tree().create_timer(1.6).timeout
	# not if the round was left meanwhile (back to the menu: the card would come up over it)
	if token != _round_token or during_tutorial or not game.playing or game.level_is_done:
		return
	level_is_done(true)

func _start_map() -> void:
	_on_map = true
	if game.zoomed_in:
		zoom_camera(false)
	_to_ask.shuffle()
	_next_question_ms = MainGlobals.timems() + QUESTION_GAP_MS
	game.play_sound("swoosh")
	game.tutorial_notify("map_shown")

# The next question once the last is answered and the pause is over.
func _update_questions() -> void:
	if not _on_map or _request >= 0 or _to_ask.is_empty() or game.paused():
		return
	if MainGlobals.timems() < _next_question_ms:
		return
	_request = _to_ask.pop_front()
	_request_since_ms = MainGlobals.timems()
	_req_used_ms = 0.0
	if _hud != null:
		_hud.set_request(_request)
	game.tutorial_notify("asked")

# THE QUESTION'S TIME BAR (2026-11-16). Each question has its own time, shown as a bar draining on the
# banner (fetch_hud.gd `time_frac`), and it ADAPTS to the player, a staircase over the session: an answer in
# under ANSWER_QUICK of the time tightens it by ANSWER_TIGHTEN, a question run out loosens it by
# ANSWER_LOOSEN, within ANSWER_MIN_MS..ANSWER_MAX_MS. So the pressure stays near the edge of what this
# player can do, the way adaptive speed training works, instead of the session clock's random cut. The
# walk is not timed at all (main.gd: no session clock). Counted only while the game runs (not paused); none
# in the tutorial. A question run out is a miss: -1, a mistake, and the right room shows its object.
const ANSWER_START_MS: float = 12000.0
const ANSWER_MIN_MS: float = 4000.0
const ANSWER_MAX_MS: float = 20000.0
const ANSWER_QUICK: float = 0.6
const ANSWER_TIGHTEN: float = 0.9
const ANSWER_LOOSEN: float = 1.25
var _answer_limit_ms: float = ANSWER_START_MS
var _req_used_ms: float = 0.0

func _run_question_clock(delta: float) -> void:
	var timed: bool = _on_map and _request >= 0 and not game.tutorial_mode
	if _hud != null:
		_hud.time_frac = (1.0 - _req_used_ms / _answer_limit_ms) if timed else -1.0
	if _request < 0 or game.paused():
		return
	_req_used_ms += delta * 1000.0
	if timed and _req_used_ms >= _answer_limit_ms:
		_question_ran_out()

func _question_ran_out() -> void:
	var o: int = _request
	var rid: int = -1
	for r in pedestals.keys():
		if int(pedestals[r]["obj"]) == o:
			rid = r
	_answer_limit_ms = minf(ANSWER_MAX_MS, _answer_limit_ms * ANSWER_LOOSEN)
	game.record_count("answer_timeouts")
	game.record_trial({"found": false, "wrong_taps": _wrong_this_q})
	game.record_count("questions")
	_wrong_this_q = 0
	game.add_score_and_time(-1, 0)
	game.add_correct_or_mistake(0, 1)
	game.play_sound("gaveup")
	_round_wrong_answers += 1
	if rid >= 0:
		# where it was: the room flashes amber and the object shows, LARGE, for a moment
		_found_rooms[rid] = true
		var node = pedestals[rid]["node"]
		var pcell: Vector2i = pedestals[rid]["pos"]
		_flash_room(rid, Color(1.0, 0.78, 0.25))
		if node != null and is_instance_valid(node):
			node.big = true
			node.set_state(node.State.OPEN, _obj_symbol(o), _obj_color(o))
			node.scale = Vector2.ONE * 0.3
			var twp: Tween = node.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			twp.tween_property(node, "scale", Vector2.ONE, 0.30)
			var help_level: int = MmmLevelConfig.LEVELS[0]["level"] if game.tutorial_mode else level
			if not MmmLevelConfig.flag(help_level, "keep_found"):
				var twf: Tween = node.create_tween()
				twf.tween_interval(REVEAL_MS / 1000.0)
				twf.tween_callback(func() -> void:
					if is_instance_valid(node):
						node.set_state(node.State.COVERED))
		_pop_at(pcell, "Time's up: it was here", Color(1.0, 0.78, 0.25))
	_request = -1
	if _hud != null:
		_hud.set_request(-1)
		_hud.time_frac = -1.0
	_next_question_ms = MainGlobals.timems() + QUESTION_GAP_MS + REVEAL_MS
	if _to_ask.is_empty():
		_reveal_all(game.tutorial_mode)

# Wrong rooms tapped for the question now asked (2026-12-03): how good the map in the head is. Each
# question files a trial {found, wrong_taps, ms}; `wrong_rooms` counts them for the level.
var _wrong_this_q: int = 0

# A tap on the map: which room is it?
func _on_floor_tapped(cell_pos: Vector2i) -> void:
	if not _on_map or _request < 0 or not game.in_board(cell_pos):
		return
	var rid: int = bcell(cell_pos).room_id
	if rid < 0 or not pedestals.has(rid):
		return
	# A room already found is ignored while it shows so (its floor or its object); where nothing marks it
	# any more (higher levels), tapping it again is just a wrong room.
	var lv_f: int = MmmLevelConfig.LEVELS[0]["level"] if game.tutorial_mode else level
	if _found_rooms.has(rid) and (MmmLevelConfig.flag(lv_f, "color_found") or MmmLevelConfig.flag(lv_f, "keep_found")):
		return
	var ped: Dictionary = pedestals[rid]
	var node = ped["node"]
	var pcell: Vector2i = ped["pos"]
	if int(ped["obj"]) == _request:
		# FOUND: the room takes its color back and shows its object for good
		var took: int = int(_req_used_ms)
		if not game.tutorial_mode:
			# the bar adapts: a quick answer tightens it; a slow one leaves it (a run-out loosens it)
			if _req_used_ms < _answer_limit_ms * ANSWER_QUICK:
				_answer_limit_ms = maxf(ANSWER_MIN_MS, _answer_limit_ms * ANSWER_TIGHTEN)
		times_to_answer.append(took)
		game.record_trial({"found": true, "wrong_taps": _wrong_this_q, "ms": took})
		game.record_count("questions")
		_wrong_this_q = 0
		var pts: int = 5 + maxi(0, 5 - took / 2000)
		game.add_score_and_time(pts, 0)
		game.add_correct_or_mistake(1, 0)
		game.play_sound("right")
		_found_rooms[rid] = true
		# how much stays on show is the level's (MmmLevelConfig: color_found, keep_found)
		var help_level: int = MmmLevelConfig.LEVELS[0]["level"] if game.tutorial_mode else level
		if MmmLevelConfig.flag(help_level, "color_found"):
			_color_room(rid)
		if node != null and is_instance_valid(node):
			# every right answer shows its object LARGE, about 2x2 cells, over its safe -- also where it
			# shows only for a moment (keep_found off)
			node.big = true
			node.set_state(node.State.OPEN, _obj_symbol(_request), _obj_color(_request))
			node.scale = Vector2.ONE * 0.3
			var twp: Tween = node.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			twp.tween_property(node, "scale", Vector2.ONE, 0.30)
			if not MmmLevelConfig.flag(help_level, "keep_found"):
				var twf: Tween = node.create_tween()
				twf.tween_interval(REVEAL_MS / 1000.0)
				twf.tween_callback(func() -> void:
					if is_instance_valid(node):
						node.set_state(node.State.COVERED))
		_flash_room(rid, Color(0.45, 1.0, 0.50))
		_pop_at(pcell, "✓ +%d" % pts, Color(0.45, 1.0, 0.50))
		_request = -1
		if _hud != null:
			_hud.set_request(-1)
		_next_question_ms = MainGlobals.timems() + QUESTION_GAP_MS
		game.tutorial_notify("room_answered")
		if _to_ask.is_empty():
			var during_tutorial: bool = game.tutorial_mode
			game.tutorial_notify("map_done")
			_reveal_all(during_tutorial)
	else:
		# WRONG: that room's pedestal opens on what is really there, then covers again
		game.record_count("wrong_rooms")
		_wrong_this_q += 1
		game.add_score_and_time(-1, 0)
		game.add_correct_or_mistake(0, 1)
		game.play_sound("gaveup")
		_round_wrong_answers += 1
		_flash_room(rid, Color(1.0, 0.35, 0.30))
		var lv_w: int = MmmLevelConfig.LEVELS[0]["level"] if game.tutorial_mode else level
		if MmmLevelConfig.flag(lv_w, "reveal_wrong"):
			if node != null and is_instance_valid(node):
				node.set_state(node.State.OPEN, _obj_symbol(int(ped["obj"])), _obj_color(int(ped["obj"])))
				var tw2: Tween = node.create_tween()
				tw2.tween_interval(REVEAL_MS / 1000.0)
				tw2.tween_callback(func() -> void:
					if is_instance_valid(node) and not _found_rooms.has(rid):
						node.set_state(node.State.COVERED))
			_pop_at(pcell, "✗ That's the %s" % _obj_name(int(ped["obj"])), Color(1.0, 0.42, 0.35))
		else:
			_pop_at(pcell, "✗ Not there", Color(1.0, 0.42, 0.35))
		game.tutorial_notify("map_missed")

# The tapped room lights up for a moment on the map (green right, red wrong) -- the answer is seen even
# where nothing stays on show.
func _flash_room(rid: int, c: Color) -> void:
	var r: Rect2i = rooms[rid]
	var t: float = float(game.tile_size)
	var flash: ColorRect = ColorRect.new()
	flash.color = Color(c.r, c.g, c.b, 0.45)
	flash.position = game.board_to_px(r.position) - Vector2(t, t) * 0.5
	flash.size = Vector2(r.size) * t
	flash.z_index = 3
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)
	var tw: Tween = flash.create_tween()
	tw.tween_property(flash, "color:a", 0.0, 0.7)
	tw.tween_callback(flash.queue_free)

# A found room shows its floor color again on the map.
func _color_room(rid: int) -> void:
	var r: Rect2i = rooms[rid]
	for row in range(r.position.y, r.end.y):
		for col in range(r.position.x, r.end.x):
			var c = board[row][col]
			if c.ispipe and c.room_id == rid and c.pipe != null:
				c.color_idx = rid
				c.pipe.set_rot(board)

# A result over the pedestal at `cell`, in screen space.
func _pop_at(cell: Vector2i, text: String, color: Color) -> void:
	if _hud == null:
		return
	var r: Rect2 = _screen_rect_for_cells(cell, cell)
	if r.size.x > 0.0:
		_hud.pop(text, color, r.get_center() - Vector2(0.0, r.size.y * 0.3))

func _make_hud() -> void:
	var hud_layer: CanvasLayer = CanvasLayer.new()
	hud_layer.layer = 5
	add_child(hud_layer)
	_hud = FETCH_HUD_SCRIPT.new()
	_hud.objects = OBJECTS
	_hud.position = Vector2.ZERO
	_hud.size = Vector2(MainGlobals.screen_size)
	hud_layer.add_child(_hud)

# Every frame: a vault not opened yet is a BEACON, so the ones still to find stand out from across a room.
func _update_fetch_view() -> void:
	var live: bool = game.level_is_ready and not game.level_is_done and not _on_map
	# the room's name, as the player walks in
	if live and _hud != null and player != null and is_instance_valid(player):
		var here: int = _player_room()
		if here != _last_room_named:
			_last_room_named = here
			if here >= 0:
				_hud.show_room(room_name(here))
	for rid in pedestals.keys():
		var node = pedestals[rid]["node"]
		if node != null and is_instance_valid(node):
			node.beacon = live and not pedestals[rid]["seen"]
