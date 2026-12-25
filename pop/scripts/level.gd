extends CanvasLayer

var game: GenericGameUtil

class OneCell:
	var agent = null
	# The box drawn behind this cell's shape, and only while there IS one — see _add_box_at().
	var box: Sprite2D = null

var max_difficulty: int = 8	
var board: Array
var agents = []
var agent_start_positions = []
var agent_start_directions = []
var time_increased_difficulty_ms = 0
var level: int = 0
var agent_time_to_hide_model_ms: int = 2000
var agent_time_to_hide_alternatives_ms: int = 2000
var agent_time_to_show_alternatives_after_model: int = 1000
var agent_time_to_show_model_after_alternatives: int = 1000

var agent_model_color = null
# The edge the current model flashed at, for the per-direction breakdown. -1 between rounds.
var _model_dir: int = -1

# This game's `dir` is an EDGE, not one of eight compass points: 0 left, 1 top, 2 right, 3
# bottom, as add_agent_pos_dir() assigns them. Mapped to the 3x3 the stats screen draws so the
# shared panel needs to know nothing about either scheme.
const DIR_SLOT: Array = [3, 1, 5, 7]
const DIR_NAME: Array = ["Left edge", "Top edge", "Right edge", "Bottom edge"]
var agent_model_texture_idx: int = 0
var agent_can_use_two_colors: int = 0
var agent_use_same_color_for_all: int = 0
var agent_use_same_shape_for_alternatives: int = 0
var num_alternatives: int = 2
var num_corrects_for_next_level: int = 5

# --- tutorial staging (all inert outside tutorial_mode) ---------------------
# Whether the board on screen was built FOR a tutorial. Captured at board-creation time: a level
# can be completed after the coach has finished, when tutorial_mode has already gone false.
var _tutorial_board: bool = false
# Freezes the board for a lesson: nothing times out, and no new model or lineup is dispatched.
# The tutorial's ACTION steps run unpaused, so game_time alone does not protect them.
var tutorial_hold_board: bool = false
var num_corrects_in_level_so_far: int = 0

var times_to_answer: Array = []

@export var agent_scene: PackedScene = load("res://pop/scenes/agent.tscn")

# The box a shape stands on. Lineup (`ooo`) frames every candidate position for the whole round;
# here a box exists only while a shape is on it and goes when the shape goes, so the screen carries
# nothing the player is not being asked about. One sprite, created in code — a scene for one textured
# node is more machinery than the thing deserves.
var box_texture: Texture2D = preload("res://art/box.png")

# SOUNDS made for this game (devtools/make_answer_sounds.py): `dispatch` the target appearing
# (a faint airy tick), `delivery` a right answer (a rising chime), `swoosh` a wrong one (a soft low note), and
# one STEADY ambient loop. They replaced a heavy bell, an arcade coin, a swoosh and three stock
# ocean-wave loops.
var dispatch_audio = preload("res://art/sounds/pop_show.ogg")
var delivery_audio = preload("res://art/sounds/pop_right.ogg")
var swoosh_audio = preload("res://art/sounds/pop_wrong.ogg")

var ambient_audios = [ 
	preload("res://art/sounds/pop_ambient.ogg"),
]

signal started_playing
signal sig_level_is_done(didwin:bool)

# What the score was when this level began. A level that misses the gate gives its points
# back (see the level-done function): without that, failing forever is a way to earn forever
# — every attempt banked its points and the retry cost nothing.
var _score_at_level_start: int = 0
var _rollback_score_on_next_level: bool = false

func _ready() -> void:
	game = PopG.game
	game.sig_time_over.connect(on_time_over)
	level = PopG.starting_level
	increase_difficulty(false)

	game.add_sound(self, "dispatch", dispatch_audio)
	game.add_sound(self, "delivery", delivery_audio)
	game.add_sound(self, "swoosh", swoosh_audio)
	_fit_ground_to_board()

func new_game(from_scratch=true):
	# The failed level's points go back HERE, on Continue, together with everything else that is
	# cleared — so the summary card was still read against the score the player had while playing.
	if _rollback_score_on_next_level:
		_rollback_score_on_next_level = false
		game.score = _score_at_level_start
	_score_at_level_start = game.score
	# A replay has to be a FRESH attempt. The gate reads these, so a retry that inherited the
	# misses which failed the level could not pass it even played perfectly; and the summary's
	# timing average would fold in the attempt the player is being made to redo.
	game.corrects = 0
	game.mistakes = 0
	times_to_answer.clear()
	_tutorial_board = game.tutorial_mode
	game.level_is_ready = false
	if from_scratch:
		level = PopG.starting_level

	increase_difficulty(game.need_to_increase_level)
	game.need_to_increase_level = false
	game.level_label_changed("Level %d" % level)
	pos_last_dispatch = Vector2i(-1,-1)
	create_board()

	ambient_audios.shuffle()
	game.add_sound(self, "ambient", ambient_audios[0], true)
	game.set_sound_volume("ambient", -6.0)
	game.play_sound("ambient")

	started_playing.emit()
	BE.upsert_game_state("Pop", 
		{"state":"new","starting_level": level})

func use_b12(b):
	return b == 1 or (b == 2 and game.rng.randi() % 2 == 0)

# The box behind one shape. Drawn UNDER the agent (which sets z_index 10 in its own _ready) and
# above the backdrop, and never an Area2D: a box that could be tapped would steal the tap meant for
# the shape standing on it.
func _add_box_at(p: Vector2i) -> void:
	var box: Sprite2D = Sprite2D.new()
	box.texture = box_texture
	box.position = game.board_to_px(p)
	box.z_index = 1
	add_child(box)
	board[p.y][p.x].box = box

func _all_boxes() -> Array:
	var out: Array = []
	for row: Array in board:
		for cell: OneCell in row:
			if cell != null and cell.box != null and is_instance_valid(cell.box):
				out.append(cell.box)
	return out

func _remove_box_at(p: Vector2i) -> void:
	var cell: OneCell = board[p.y][p.x]
	if cell.box != null and is_instance_valid(cell.box):
		cell.box.queue_free()
	cell.box = null

func add_agent_pos_dir(p):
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
	agent_start_positions.append(q)
	agent_start_directions.append(dir)
	return q

func create_board() -> void:
	_fit_ground_to_board()
	# Clear the OLD board before replacing it. A box is reached through its cell, so sweeping after
	# board.clear() finds nothing and leaves every box on screen as an orphan child.
	for c in agents:
		if is_instance_valid(c):
			c.queue_free()
	for b in _all_boxes():
		b.queue_free()
	agents.clear()

	board.clear()
	for row_index in game.board_size.y:
		var row: Array[OneCell]
		row.resize(game.board_size.x)
		for col_index in game.board_size.x:
			row[col_index] = OneCell.new()
		board.append(row)

	agent_start_positions = []
	agent_start_directions = []

	# There is no BOARD here, only the ring of places a shape can appear: every other cell along the
	# four edges. This game used to lay a maze of road pipes between them and floor every remaining
	# cell with a walled tile — scenery for a world it does not have, and the thing the player is
	# straining to see sat on top of it. Nothing is drawn now until a shape needs somewhere to stand.
	var target_rows = range(2,game.board_size.y-1,2)
	var target_cols = range(2,game.board_size.x-1,2)
	for row in target_rows:
		add_agent_pos_dir(Vector2i(0,row))
		add_agent_pos_dir(Vector2i(game.board_size.x-1,row))
	for col in target_cols:
		add_agent_pos_dir(Vector2i(col,0))
		add_agent_pos_dir(Vector2i(col,game.board_size.y-1))

	need_to_show_model = true
	time_to_show_model_ms = game.game_time + agent_time_to_show_model_after_alternatives
	
	num_corrects_in_level_so_far = 0
	create_camera(min(2.0, 1.0 / game.get_board_part_of_width()))
	game.level_is_ready = true


var next_agent_id: int = 1
func add_agent_at(p: Vector2i, direction: int, color, is_model = false, is_correct = false):
	var agent = agent_scene.instantiate()
	if is_model:
		agent.agent_textures.shuffle()
	agent.time_to_hide_ms = agent_time_to_hide_model_ms if is_model else agent_time_to_hide_alternatives_ms
	agent.is_model = is_model
	agent.is_correct = is_correct
	agent.id = next_agent_id
	next_agent_id += 1
	agent.board_pos = p
	# Before the agent, so the box is the older sibling and draws under it even without the z_index.
	_add_box_at(p)
	add_child(agent)
	agent.agent_pressed.connect(on_agent_pressed)	
	board[p.y][p.x].agent = agent
	agent.need_to_remove_agent.connect(on_agent_need_to_remove_agent)
	agents.append(agent)
	agent.set_pos(game.board_to_px(p), direction)
	agent.set_colors(color)
	game.tutorial_notify("model_shown" if is_model else "candidate_shown")   # no-op outside a tutorial
	return agent
			
var last_major_tick: float = 0.0
var last_one_sec_tick: float = 0.0

func tick():
	if game.level_is_done or !game.level_is_ready or game.paused():
		return
							
func _on_level_done_popup_closed():
	sig_level_is_done.emit(true)

func level_is_done(didwin: bool):
	if game.tutorial_mode or _tutorial_board:
		# A level-done popup landing on the coach's closing caption is the failure mmm taught us to
		# guard against; _tutorial_board keeps it holding once tutorial_mode has gone false.
		return	
	game.level_is_done = true
	# The gate is decided BEFORE the level's score row is written: main.gd saves that row on
	# game.sig_level_is_done, and it has to carry the score the player actually KEEPS, or
	# failing the same level over and over is a way to farm the score list.
	#
	# Passing is a RESULT, not a formality: below this level's accuracy the SAME level comes
	# round again. The bar rises with the level, from 60% to at most 80%.
	var need: int = mini(60 + 5 * (level - 1), 80)
	var pct: int = game.session_pct_correct()
	var passed: bool = true
	if didwin and level < max_difficulty:
		passed = pct >= need
		_rollback_score_on_next_level = not passed
	if passed:
		game.sig_level_is_done.emit(didwin)
	else:
		# The kept value is put in place just for the save. The SCREEN keeps showing the score
		# the player had while playing, because watching it drop out from under a summary you
		# are still reading is alarming; the visible rollback lands on Continue, in new_game().
		var earned_this_level: int = game.score
		game.score = _score_at_level_start
		game.sig_level_is_done.emit(didwin)
		game.score = earned_this_level
	game.stop_sound("ambient")
	BE.send_event("level_done", "Pop", {
		"level": level,
		"didwin": int(didwin),
	})
	if didwin:
		# No fanfare for a level that was not passed.
		MainGlobals.global_level_is_done(passed)
		if level >= max_difficulty:
			sig_level_is_done.emit(true)
		else:
			game.need_to_increase_level = passed
			if not MainGlobals.sig_level_done_popup_closed.is_connected(_on_level_done_popup_closed):
				MainGlobals.sig_level_done_popup_closed.connect(_on_level_done_popup_closed)
			var textadd = "\n\nAverage time: %s\nAccuracy: %d%%\n\n%s" % [GenericGameUtil.secs(mean_time_to_answer_ms()), pct, _progress_line(passed, need)]
			game.show_level_done_popup(self, "", "", level, textadd, passed)
	else:
		# MainGlobals.sleep(1.0)
		sig_level_is_done.emit(didwin)

func increase_difficulty(increase=true):
	if game == null:
		return
	if increase:
		level += 1
	level = clamp(level, 1, max_difficulty)
	var s = 9# + int(level/2) * 2
	game.max_board_size = Vector2i(s,s)
	game.forced_board_size = Vector2i(s,s)
	agent_time_to_hide_model_ms = max(500, 1000 - (level - 1) * 250)
	agent_time_to_hide_alternatives_ms = max(1000, 2000 - (level - 1) * 500)
	agent_time_to_show_alternatives_after_model = 1000 + (level - 1) * 250
	match  level:
		1:	# one color, same shape, 2 alternatives
			agent_can_use_two_colors = 0
			agent_use_same_shape_for_alternatives = 1
			agent_use_same_color_for_all = 0
			num_alternatives = 2
			num_corrects_for_next_level = 5
		2:	# one color, different shapes, 2 alternatives, all same color
			agent_can_use_two_colors = 0
			agent_use_same_shape_for_alternatives = 0
			agent_use_same_color_for_all = 1
			num_alternatives = 2
			num_corrects_for_next_level = 10
		3:	# two colors, same shapes, 2 alternatives
			agent_can_use_two_colors = 1
			agent_use_same_shape_for_alternatives = 1
			agent_use_same_color_for_all = 0
			num_alternatives = 2
			num_corrects_for_next_level = 5
		4:	# one color, different shape, 3 alternatives, all same color
			agent_can_use_two_colors = 0
			agent_use_same_shape_for_alternatives = 0
			agent_use_same_color_for_all = 1
			num_alternatives = 3
			num_corrects_for_next_level = 20
		5:	# one color, same or different shapes, 3 alternatives, all same color or different colors
			agent_can_use_two_colors = 0
			agent_use_same_shape_for_alternatives = 2
			agent_use_same_color_for_all = 2
			num_alternatives = 3
			num_corrects_for_next_level = 20
		6:	# one color, same or different shapes, 4 alternatives, all same color or different colors
			agent_can_use_two_colors = 0
			agent_use_same_shape_for_alternatives = 2
			agent_use_same_color_for_all = 2
			num_alternatives = 4
			num_corrects_for_next_level = 20
		7:	# two colors, same shape, 4 alternatives, fast
			agent_can_use_two_colors = 1
			agent_use_same_shape_for_alternatives = 1
			agent_use_same_color_for_all = 2
			num_alternatives = 4
			num_corrects_for_next_level = 20
			agent_time_to_hide_model_ms = 250
		8:	# one color, same or different shapes, 4 alternatives, all same color or different colors
			agent_can_use_two_colors = 0
			agent_use_same_shape_for_alternatives = 2
			agent_use_same_color_for_all = 2
			num_alternatives = 4
			num_corrects_for_next_level = 500
		
	# if MainGlobals.is_mobile():
	# 	var bsh = 0
	# 	var bsv = 2
	# 	game.max_board_size += Vector2i(bsh,bsv)
	# 	game.forced_board_size += Vector2i(bsh, bsv)
	game.init_sizes()

func _get_color_for_agent(use_two_colors):
	if use_two_colors:
		return [game.next_color(), game.next_color()]		
	else:
		var c = game.next_color()
		return [c,c]

func is_texture_used(tex_idx):
	for a in agents:
		if a.texture_idx == tex_idx:
			return true
	return false

var pos_last_dispatch = Vector2i(-1,-1)
func _dispatch_new_agent(is_model=false, is_correct=false):
	if !game.paused():
		var p
		var dir
		var got_p = false
		var shuffled_idx = range(0, agent_start_positions.size())
		var forced_color = null
		var skip_color = null
		var forced_texture_idx = -1
		var use_two_colors = use_b12(agent_can_use_two_colors)
		if not is_model:
			if is_correct:
				forced_color = agent_model_color.duplicate(true)
				forced_texture_idx = agent_model_texture_idx
			else:
				var use_same_shape = use_b12(agent_use_same_shape_for_alternatives)
				var use_same_color = use_b12(agent_use_same_color_for_all)
				if use_same_color and use_same_shape:
					var selector = game.rng.randi() % 2 == 0
					use_same_color = use_same_color and selector
					use_same_shape = use_same_shape and (not selector)
				if use_same_shape:
					forced_texture_idx = agent_model_texture_idx
				if use_same_color:
					forced_color = agent_model_color.duplicate(true)
				else:
					skip_color = agent_model_color.duplicate(true)

		shuffled_idx.shuffle()
		for idx in shuffled_idx:
			p = agent_start_positions[idx]
			dir = agent_start_directions[idx]
			if board[p.y][p.x].agent != null:
				continue
			if (pos_last_dispatch - p).length() > 4:
				got_p = true
				var color = forced_color.duplicate(true) if forced_color != null else _get_color_for_agent(use_two_colors)
				while color == skip_color:
					color = _get_color_for_agent(use_two_colors)
				var agent = add_agent_at(p, dir, color, is_model, is_correct)
				# WHERE IT FLASHED. The shape appears at one spot around the edge and the
				# question is whether you caught it there; a percentage for the session cannot
				# show an edge the player never sees. Kept from the model, because the
				# alternatives that follow stand somewhere else entirely.
				if is_model:
					_model_dir = int(dir)
				if is_model:
					agent_model_color = color.duplicate(true)
					agent_model_texture_idx = agent.set_rand_texture()
					game.play_sound("dispatch")
				else:
					# if is_correct or use_b12(agent_use_same_shape_for_alternatives):
					# 	agent.set_texture(agent_model_texture_idx)
					if forced_texture_idx >= 0:
						agent.set_texture(forced_texture_idx)
					else:
						agent.set_rand_texture(agent_model_texture_idx)
				break
		if got_p:
			pos_last_dispatch = p

var need_to_show_alternatives: bool = false
var time_to_show_alternatives_ms: float = 0.0

var need_to_show_model: bool = false
var time_to_show_model_ms: float = 0.0

var time_shown_alternatives_ms: float = 0.0

func _process(_delta: float) -> void:
	if tutorial_hold_board:
		return
	if not game.paused() and not game.level_is_done and game.level_is_ready:
		if need_to_show_alternatives and game.game_time > time_to_show_alternatives_ms:
			need_to_show_alternatives = false
			_dispatch_new_agent(false, true)
			for i in range(num_alternatives - 1):
				_dispatch_new_agent(false, false)
			time_shown_alternatives_ms = game.game_time
			game.tutorial_notify("lineup_shown")
		if need_to_show_model and game.game_time > time_to_show_model_ms:
			need_to_show_model = false
			_dispatch_new_agent(true, false)
			
func on_agent_need_to_remove_agent(agent):	
	if agent.timed_out and not agent.is_model and agent.is_correct:
		_show_score_popup(agent.board_pos, "-1", false)
		# The right answer expired untouched: a miss at that edge, not a round that never was.
		_record_dir_trial(false, 0)
		game.add_score_and_time(-1,-5)
		game.play_sound("swoosh")
		game.add_correct_or_mistake(0,1)
	for i in range(agents.size() - 1, -1, -1):
		if agents[i].id == agent.id:
			board[agents[i].board_pos.y][agents[i].board_pos.x].agent = null
			_remove_box_at(agents[i].board_pos)
			agents[i].queue_free()
			agents.remove_at(i)
			if agent.is_model:				
				# agent_model_color = agent.color.duplicate(true)
				need_to_show_alternatives = true
				time_to_show_alternatives_ms = game.game_time + agent_time_to_show_alternatives_after_model
			break
	if agents.size() == 0:
		if not agent.is_model:
			need_to_show_model = true
			time_to_show_model_ms = game.game_time + agent_time_to_show_model_after_alternatives

func _record_dir_trial(right: bool, ms: int) -> void:
	if _model_dir < 0:
		return
	game.record_trial({"dir": _model_dir, "slot": DIR_SLOT[_model_dir],
		"dir_name": DIR_NAME[_model_dir], "right": right, "ms": ms})
	_model_dir = -1

# THE SCORE RISES FROM THE ANSWER: "+N" in green over a right one, "-1" in red over a wrong one (or
# over the right one, when it expired untouched), floating up and fading -- as Pinpoint does it.
const FEEDBACK_OK_TEXT_COLOR: Color = Color(0.3, 1.0, 0.3)
const FEEDBACK_BAD_TEXT_COLOR: Color = Color(1.0, 0.4, 0.4)

func _show_score_popup(board_pos: Vector2i, text: String, is_correct: bool) -> void:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_color_override("font_color",
		FEEDBACK_OK_TEXT_COLOR if is_correct else FEEDBACK_BAD_TEXT_COLOR)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_font_size_override("font_size", 32)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(game.tile_size * 3, 0)
	var px: Vector2 = game.board_to_px(board_pos)
	label.position = px - Vector2(game.tile_size * 1.5, game.tile_size * 0.5)
	label.z_index = 20
	add_child(label)
	var tween: Tween = create_tween()
	tween.tween_property(label, "position:y", px.y - game.tile_size * 2.5, 0.65)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.65)
	tween.tween_callback(label.queue_free)

func on_agent_pressed(agent):
	if !agent.is_model and !game.paused():
		if agent.is_correct:
			var time_since_shown_alternatives_ms = game.game_time - time_shown_alternatives_ms
			var score_to_add = max(1, int(10 - time_since_shown_alternatives_ms / 200))
			_record_dir_trial(true, int(time_since_shown_alternatives_ms))
			_add_time_to_answer_ms(time_since_shown_alternatives_ms)
			game.add_score_and_time(score_to_add,15)
			_show_score_popup(agent.board_pos, "+" + str(score_to_add), true)
			game.add_correct_or_mistake(1,0)
			num_corrects_in_level_so_far += 1
			game.play_sound("delivery")
			game.tutorial_notify("answered_right")
			if num_corrects_in_level_so_far >= num_corrects_for_next_level:
				level_is_done(true)
		else:
			_record_dir_trial(false, int(game.game_time - time_shown_alternatives_ms))
			game.add_score_and_time(-1,-5)
			_show_score_popup(agent.board_pos, "-1", false)
			game.add_correct_or_mistake(0,1)
			game.play_sound("swoosh")
			game.tutorial_notify("answered_wrong")
		var ntries: int = 0
		while agents.size() > 0 and ntries < 100:
			on_agent_need_to_remove_agent(agents[0])
			ntries += 1

func on_time_over():
	game.stop_sound("ambient")

var agent_cam = null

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
	
func mean_time_to_answer_ms() -> int:
	var N = times_to_answer.size()
	if N == 0:
		return min(9999, 2 * agent_time_to_hide_alternatives_ms)
	var s: int = 0
	for t in times_to_answer:
		s += t
	return roundi(float(s) / N)

func _add_time_to_answer_ms(t_ms: int):
	if t_ms <= 0:
		return
	times_to_answer.append(t_ms)
	while times_to_answer.size() > GenericGameUtil.MAX_TRIALS_PER_SESSION:
		times_to_answer.remove_at(0)

# --- tutorial staging -------------------------------------------------------
#
# No freeze work is needed: an agent's own timeout is measured in game.game_time (see agent.gd),
# which excludes paused time — so a caption holds the model, and later the lineup, on screen.

func _screen_of(n) -> Vector2:
	if n == null or not is_instance_valid(n):
		return Vector2.ZERO
	return (n as Node2D).get_global_transform_with_canvas().origin

# --- things for the coach to point at (all in SCREEN coordinates) -----------

func tutorial_model():
	for a in agents:
		if is_instance_valid(a) and a.is_model:
			return a
	return null

func tutorial_model_pos() -> Vector2:
	return _screen_of(tutorial_model())

func tutorial_has_model() -> bool:
	return tutorial_model() != null

func tutorial_correct_pos() -> Vector2:
	for a in agents:
		if is_instance_valid(a) and not a.is_model and a.is_correct:
			return _screen_of(a)
	return Vector2.ZERO

func tutorial_has_lineup() -> bool:
	for a in agents:
		if is_instance_valid(a) and not a.is_model:
			return true
	return false

# The candidates INDIVIDUALLY, so the caption placer can find the gap between them.
#
# Handing it the merged rect is useless here: the candidates ring the board, so their bounding box
# is most of the screen and "avoid this" becomes unsatisfiable — which is why the caption ended up
# sitting straight on top of them. As separate small obstacles they leave an obvious hole in the
# center of the board, which is exactly where the caption should go.
func tutorial_candidate_rect_at(i: int) -> Rect2:
	var found: int = 0
	for a in agents:
		if not is_instance_valid(a) or a.is_model:
			continue
		if found == i:
			var c: Vector2 = _screen_of(a)
			var fr: float = tutorial_frame_radius()
			return Rect2(c - Vector2(fr, fr), Vector2(fr, fr) * 2.0)
		found += 1
	return Rect2()

func tutorial_lineup_rect() -> Rect2:
	var res: Rect2 = Rect2()
	for a in agents:
		if not is_instance_valid(a) or a.is_model:
			continue
		var c: Vector2 = _screen_of(a)
		var r: Rect2 = Rect2(c - Vector2(game.tile_size, game.tile_size) * 0.5,
			Vector2(game.tile_size, game.tile_size))
		res = r if res.size.x <= 0.0 else res.merge(r)
	return res

# 1.5 board tiles, so a frame names one thing rather than a cluster. The camera zooms
# (create_camera), so the on-screen tile is tile_size * zoom.
func tutorial_frame_radius() -> float:
	var z: float = 1.0
	if agent_cam != null and is_instance_valid(agent_cam):
		z = agent_cam.zoom.x
	return maxf(12.0, game.tile_size * z * 0.75)

# Freeze everything on screen: existing agents stop counting down, and no new ones arrive.
func tutorial_freeze_board(hold: bool) -> void:
	tutorial_hold_board = hold
	for a in agents:
		if is_instance_valid(a):
			a.tutorial_hold = hold


# What the player gets next, in words. An accuracy figure alone does not say whether they are
# moving on, which is the only thing they want to know at that moment.
func _progress_line(passed: bool, need: int) -> String:
	if not passed:
		return "You need at least %d%% accuracy to pass to the next level." % need
	return "Level passed. On to level %d." % (level + 1)

# The background. This game has no world in it — a shape flashes and you answer — so there is no
# ground to draw: `scripts/study_backdrop.gd` puts a deep, near-uniform surface behind the board and
# nothing else. It is deliberately featureless. Glimpse is Lineup played at the EDGE of vision, and
# anything with structure out there competes with the thing the player is straining to catch.
#
# Called from _ready() once the board's geometry exists, and again at the START of create_board() so
# a level that changes the board size gets its backdrop before the cells go down. `fit()` only
# rebuilds when that size actually changed.
func _fit_ground_to_board() -> void:
	StudyBackdrop.fit(self, get_node_or_null("TextureRect") as CanvasItem, game,
		StudyBackdrop.GLIMPSE, 31)
