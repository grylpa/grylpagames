extends CanvasLayer

var game: GenericGameUtil

var max_difficulty := 6
var level := 1
var num_corrects_in_level_so_far := 0
var num_corrects_for_next_level := 3
var grid_cols := 2
var grid_rows := 2
# Per level, from WerisLevelConfig. `find_ms` used to be a single WerisG.find_time_sec of 30 s for
# every level; it is now the level's own, and the bar along the top counts it down.
var study_ms := 5000
var find_ms := 15000

var times_to_answer := []

enum Phase { STUDY, FIND, FEEDBACK }
var phase := Phase.STUDY

var target_idx := 0
var study_start_time_ms := 0
var find_start_time_ms := 0
var feedback_start_time_ms := 0
var feedback_level_done := false

const FEEDBACK_DURATION_MS = 1500
const CARD_GAP = 6
const LABEL_BOTTOM = 162  # bottom y of InstructionsLabel/FindLabel in scene (below HUD level label)

# Card aspect ratio used for sizing (width:height = 236:334; matches the shared
# card's ASPECT_H_OVER_W = 334/236 in res://shared/scripts/card.gd)
const CARD_W_UNSCALED = 236.0
const CARD_H_UNSCALED = 334.0

var study_card = null
var find_cards := []

const CARD_SCRIPT: GDScript = preload("res://shared/scripts/card.gd")
const YELLOW: Color = Color(1, 0.8039216, 0, 1)  # weris card border color

signal started_playing
signal sig_level_is_done(didwin: bool)

# What the score was when this level began. A level that misses the gate gives its points
# back (see the level-done function): without that, failing forever is a way to earn forever
# — every attempt banked its points and the retry cost nothing.
var _board: ColorRect = null

var _score_at_level_start: int = 0
var _rollback_score_on_next_level: bool = false

func _ready() -> void:
	game = WerisG.game
	game.sig_time_over.connect(on_time_over)
	# Right / wrong made for this game (devtools/make_answer_sounds.py); they replaced an arcade coin and a swoosh.
	game.add_sound(self, "correct", preload("res://art/sounds/weris_right.ogg"))
	game.add_sound(self, "wrong", preload("res://art/sounds/weris_wrong.ogg"))
	game.add_sound(self, "deal", preload("res://art/sounds/card_deal.ogg"))       # (an action sound, 2026-11-19: devtools/make_game_sounds.py)
	game.add_sound(self, "spread", preload("res://art/sounds/weris_spread.ogg"))
	# Two ambients (devtools/make_ambient_sounds.py), one per phase: a few slow electric-piano notes
	# while the face is studied, a room of people talking while it is searched for (_ambient).
	game.add_sound(self, "amb_card", preload("res://art/sounds/weris_card_ambient.ogg"), true)
	game.add_sound(self, "amb_crowd", preload("res://art/sounds/weris_crowd_ambient.ogg"), true)
	game.set_sound_volume("amb_card", -7.0)
	game.set_sound_volume("amb_crowd", -9.0)
	level = WerisG.starting_level
	increase_difficulty(false)
	_apply_look()

# Cosmetics only: the drawn ground the rest of the app uses (scripts/screen_backdrop.gd) in this
# game's own green, in place of the tiled `res://art/grass.png` every screen used to wear, and the
# labels set in the app's prose face.
func _apply_look() -> void:
	# THE CORKBOARD (cork.gdshader) the photos are pinned to; it was the shared green backdrop
	var ground: TextureRect = $TextureRect
	ground.texture = null
	if _board == null:
		_board = ColorRect.new()
		_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_board.set_anchors_preset(Control.PRESET_FULL_RECT)
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = preload("res://weris/scripts/cork.gdshader")
		_board.material = mat
		ground.add_child(_board)
		var fit: Callable = func() -> void: mat.set_shader_parameter("size", _board.size)
		_board.resized.connect(fit)
		fit.call()
	set_process(true)
	for label: Label in [%InstructionsLabel, %FindLabel, %FeedbackLabel]:
		label.add_theme_font_override("font", MainGlobals.get_text_font())
	# the captions in a warm cream with a shadow, so they read on the cork
	for label: Label in [%InstructionsLabel, %FindLabel, %CountdownLabel]:
		label.add_theme_color_override("font_color", Color(1.0, 0.91, 0.72))
		label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
		label.add_theme_constant_override("shadow_offset_y", 2)
		label.add_theme_constant_override("shadow_outline_size", 5)
	%FeedbackLabel.add_theme_color_override("font_color", Color(1.0, 0.96, 0.90))
	_make_timeout_bar()

# The find-phase clock, along the top edge.
#
# The timeout existed before this and was invisible: the round simply ended in "Time's up!" with
# nothing having warned the player it was coming, which reads as the game cheating rather than as
# running out of time. The bar is scripts/session_bar.gd, the same widget the breathing games use,
# so the geometry and the mobile alpha boost are shared rather than restated.
#
# It DRAINS — full at the start of the phase, empty when the round is lost — and its colour runs
# green to amber to red on the way, so "nearly out" reads at a glance without reading a number.
var _bar: Control = null

# Bottom of the HUD's LevelLabel (scenes/generic_game_hud.tscn: offset_top 48, offset_bottom 92 --
# 12 up since 2026-11-11: the strip lost its 4-unit black line, and the label's letters now start 4
# units under the strip's 56, the box's top being 12 above the tops of its letters at 36).
const LEVEL_LABEL_BOTTOM: float = 92.0

func _make_timeout_bar() -> void:
	if _bar != null and is_instance_valid(_bar):
		return
	_bar = Control.new()
	_bar.name = "TimeoutBar"
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	# In the GAP between the HUD's level label and this game's own instruction line.
	#
	# Two things are already up there. The HUD's header owns 0..60 (score, clock), and its LevelLabel
	# owns 60..104 — the bar started at the header's edge and landed at 78, straight through the level
	# string. This game's InstructionsLabel then starts at 116, so 104..116 is the one clear band.
	#
	# SessionBar draws at its own Y of 18 inside whatever control it is given, so the control is
	# placed that much higher for the bar itself to come out at LEVEL_LABEL_BOTTOM.
	_bar.position.y = LEVEL_LABEL_BOTTOM - SessionBar.Y
	_bar.custom_minimum_size = Vector2(0, SessionBar.Y + 16.0)
	_bar.z_index = 50
	add_child(_bar)
	_bar.draw.connect(_draw_timeout_bar)

func _draw_timeout_bar() -> void:
	# Only while a round is actually running against the clock. Drawn during STUDY it would be a
	# second countdown competing with the number already on screen, and during FEEDBACK it would be
	# counting down something that has already been decided.
	if phase != Phase.FIND or game == null or game.level_is_done:
		return
	var left: float = clampf(1.0 - float(game.game_time - find_start_time_ms) / maxf(float(find_ms), 1.0),
		0.0, 1.0)
	var fill: Color = Color(1.0, 0.72, 0.15).lerp(Color(0.95, 0.25, 0.2), 1.0 - left) if left < 0.5 \
		else Color(0.35, 0.9, 0.45).lerp(Color(1.0, 0.72, 0.15), (1.0 - left) * 2.0)
	SessionBar.draw(_bar, _bar.size.x, left, Color(0.8, 0.85, 0.9), fill, 2.0)

func _process(_delta: float) -> void:
	if _bar != null and is_instance_valid(_bar):
		_bar.queue_redraw()

func new_game(from_scratch = true):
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
	game.level_is_ready = false
	if from_scratch:
		level = WerisG.starting_level
		WerisG.shuffle_people()
	increase_difficulty(game.need_to_increase_level)
	game.need_to_increase_level = false
	game.level_label_changed("Level %d" % level)
	num_corrects_in_level_so_far = 0
	_start_study_phase()
	started_playing.emit()
	game.level_is_ready = true

func _clear_cards():
	for c in find_cards:
		if is_instance_valid(c):
			c.queue_free()
	find_cards.clear()
	if study_card != null and is_instance_valid(study_card):
		study_card.queue_free()
		study_card = null

# The phase's ambient plays on from where it was; the other one is paused, not stopped, so each
# resumes mid-phrase rather than from its start every round. "" pauses both.
func _ambient(which: String) -> void:
	for key: String in ["amb_card", "amb_crowd"]:
		var player: Node = game.sounds.get(key, null)
		if player == null:
			continue
		if key == which:
			player.set("stream_paused", false)
			game.play_sound(key, false)
		else:
			player.set("stream_paused", true)

func _start_study_phase():
	_ambient("amb_card")
	_clear_cards()
	phase = Phase.STUDY
	feedback_level_done = false

	# NEVER THE PERSON OF THE TURN BEFORE (the user, 2026-11-19): compared by WHO, not by index -- a new game
	# reshuffles which person an index is (WerisG.shuffle_people), so the index check let the last face of one game
	# come straight back as the first of the next; WerisG.last_target outlives the game
	var num_people: int = WerisG.get_num_people()
	if num_people > 1:
		var tries: int = 0
		target_idx = game.rng.randi_range(0, num_people - 1)
		while WerisG.get_person_name(target_idx) == WerisG.last_target and tries < 50:
			target_idx = game.rng.randi_range(0, num_people - 1)
			tries += 1
	else:
		target_idx = 0
	WerisG.last_target = WerisG.get_person_name(target_idx)

	var screen_w = MainGlobals.screen_size.x
	var screen_h = MainGlobals.screen_size.y
	var buttons_h = game.buttons_height

	# Study card: fit in vertical space below label, leave room for countdown
	var avail_h = screen_h - (LABEL_BOTTOM + 4) - buttons_h - 70 - 20
	var card_w = int(min(screen_w * 0.45, avail_h * CARD_W_UNSCALED / CARD_H_UNSCALED))
	var card_h = int(card_w * CARD_H_UNSCALED / CARD_W_UNSCALED)

	study_card = CARD_SCRIPT.new()
	add_child(study_card)
	game.play_sound("deal")
	study_card.fit = CARD_SCRIPT.Fit.COVER
	study_card.set_photo(true)
	study_card.setup(WerisG.get_person_image(target_idx), YELLOW)
	_add_pin(study_card, float(card_w))
	study_card.set_width(float(card_w))
	study_card.position = Vector2(screen_w / 2.0, LABEL_BOTTOM + 4)

	# Position countdown below the card
	var countdown_y = LABEL_BOTTOM + 4 + card_h + 28
	%CountdownLabel.offset_left = 0.0
	%CountdownLabel.offset_top = float(countdown_y)
	%CountdownLabel.offset_right = float(screen_w)
	%CountdownLabel.offset_bottom = float(countdown_y + 70)
	%CountdownLabel.show()

	var first_name = WerisG.get_person_name(target_idx).split(" ")[0]
	%InstructionsLabel.text = "This is %s" % first_name
	%InstructionsLabel.show()
	%FindLabel.hide()
	%FeedbackLabel.hide()

	study_start_time_ms = int(game.game_time)

func _start_find_phase():
	_ambient("amb_crowd")
	_clear_cards()
	phase = Phase.FIND
	%CountdownLabel.hide()
	%InstructionsLabel.hide()
	%FeedbackLabel.hide()
	var first_name = WerisG.get_person_name(target_idx).split(" ")[0]
	%FindLabel.text = "Where is %s?" % first_name
	%FindLabel.show()

	var screen_w = MainGlobals.screen_size.x
	var screen_h = MainGlobals.screen_size.y
	var buttons_h = game.buttons_height

	var usable_top = LABEL_BOTTOM + 4
	var usable_h = screen_h - usable_top - buttons_h - 10
	var usable_w = screen_w - 8

	# Compute card size: height-first for portrait ratio
	var card_h_from_rows = int((usable_h - CARD_GAP * (grid_rows - 1)) / grid_rows)
	var card_w_from_cols = int((usable_w - CARD_GAP * (grid_cols - 1)) / grid_cols)
	# Portrait ratio: card_w from height
	var card_w = int(card_h_from_rows * CARD_W_UNSCALED / CARD_H_UNSCALED)
	var card_h = card_h_from_rows
	# If width-constrained, recalculate height
	if card_w > card_w_from_cols:
		card_w = card_w_from_cols
		card_h = int(card_w * CARD_H_UNSCALED / CARD_W_UNSCALED)

	var total_grid_w = grid_cols * card_w + CARD_GAP * (grid_cols - 1)
	var total_grid_h = grid_rows * card_h + CARD_GAP * (grid_rows - 1)
	# start_x is center-x of first card (Node2D centered layout)
	var start_x = int((screen_w - total_grid_w) / 2.0) + card_w / 2
	var start_y = int(usable_top + (usable_h - total_grid_h) / 2.0)

	var grid_size = grid_cols * grid_rows
	var people_in_grid = _build_grid_people(grid_size)
	game.play_sound("spread")                  # the crowd's cards laid out

	for i in grid_size:
		var row = i / grid_cols
		var col = i % grid_cols
		var card = CARD_SCRIPT.new()
		add_child(card)
		card.fit = CARD_SCRIPT.Fit.COVER
		card.tappable = true
		card.meta = people_in_grid[i]
		card.set_photo(true)
		card.setup(WerisG.get_person_image(people_in_grid[i]), YELLOW)
		card.set_width(float(card_w))
		card.rotation = deg_to_rad(randf_range(-2.5, 2.5))
		_add_pin(card, float(card_w))
		card.position = Vector2(start_x + col * (card_w + CARD_GAP), start_y + row * (card_h + CARD_GAP))
		card.card_pressed.connect(_on_find_card_pressed)
		find_cards.append(card)

	find_start_time_ms = int(game.game_time)

# A PUSHPIN at the top of a photo: a colored head with a highlight and its shadow on the photo. The
# color is fixed by the card's position in the tree, so it does not flicker between rounds.
const PIN_COLORS: Array = [Color(0.85, 0.20, 0.20), Color(0.20, 0.45, 0.85), Color(0.95, 0.75, 0.15),
	Color(0.25, 0.65, 0.35), Color(0.85, 0.85, 0.82)]

func _add_pin(card: Node2D, w: float) -> void:
	var pin: Node2D = Node2D.new()
	var r: float = clampf(w * 0.055, 3.0, 9.0)
	var col: Color = PIN_COLORS[card.get_index() % PIN_COLORS.size()]
	pin.position = Vector2(0.0, w * 0.045)
	pin.draw.connect(func() -> void:
		pin.draw_circle(Vector2(r * 0.35, r * 0.55), r * 1.05, Color(0, 0, 0, 0.35))
		pin.draw_circle(Vector2.ZERO, r, col.darkened(0.30))
		pin.draw_circle(Vector2(-r * 0.12, -r * 0.12), r * 0.80, col)
		pin.draw_circle(Vector2(-r * 0.35, -r * 0.35), r * 0.28, Color(1, 1, 1, 0.75)))
	card.add_child(pin)

# The feedback as a speech bubble: green when found, red when wrong or out of time, light text.
func _feedback_bubble(bg: Color) -> void:
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = bg
	st.set_corner_radius_all(22)
	st.shadow_color = Color(0, 0, 0, 0.40)
	st.shadow_size = 8
	st.shadow_offset = Vector2(0, 4)
	st.border_width_top = 2
	st.border_color = Color(1, 1, 1, 0.18)
	st.content_margin_left = 18
	st.content_margin_right = 18
	st.content_margin_top = 8
	st.content_margin_bottom = 10
	st.anti_aliasing = true
	%FeedbackLabel.add_theme_stylebox_override("normal", st)

func _build_grid_people(grid_size: int) -> Array:
	var others := []
	var tries := 0
	while others.size() < grid_size - 1 and tries < 1000:
		tries += 1
		var r = game.rng.randi_range(0, WerisG.get_num_people() - 1)
		if r != target_idx and r not in others:
			others.append(r)
	var result = others.duplicate()
	result.resize(grid_size - 1)
	var target_pos = game.rng.randi_range(0, grid_size - 1)
	result.insert(target_pos, target_idx)
	return result

func _on_find_card_pressed(pressed_idx: int):
	if phase != Phase.FIND:
		return
	var elapsed = game.game_time - find_start_time_ms
	_resolve_find(pressed_idx == target_idx, elapsed, false)

func _resolve_find(is_correct: bool, elapsed_ms: int, timed_out: bool):
	# Time against crowd size. The SLOPE of that -- the cost of each extra face -- is steadier
	# across sessions than raw speed, and the level table already sweeps the crowd from 4 to 20,
	# so the range needed to fit it comes for free.
	game.record_trial({"crowd": grid_cols * grid_rows, "ms": elapsed_ms,
		"right": is_correct, "timeout": timed_out})
	if phase != Phase.FIND:
		return
	phase = Phase.FEEDBACK
	_clear_cards()
	%FindLabel.hide()
	%InstructionsLabel.hide()

	if is_correct:
		game.play_sound("correct")
		var score = max(1, 10 - int(elapsed_ms / 200))
		game.add_score_and_time(score, 15)
		game.add_correct_or_mistake(1, 0)
		if elapsed_ms > 0:
			times_to_answer.append(elapsed_ms)
			while times_to_answer.size() > GenericGameUtil.MAX_TRIALS_PER_SESSION:
				times_to_answer.remove_at(0)
		num_corrects_in_level_so_far += 1
		var first_name = WerisG.get_person_name(target_idx).split(" ")[0]
		%FeedbackLabel.text = "Found %s! +%d" % [first_name, score]
		_feedback_bubble(Color(0.20, 0.50, 0.34, 0.94))
	else:
		game.play_sound("wrong")
		game.add_score_and_time(-1, -5)
		game.add_correct_or_mistake(0, 1)
		%FeedbackLabel.text = "Time's up!" if timed_out else "Wrong person!"
		_feedback_bubble(Color(0.55, 0.20, 0.22, 0.94))

	%FeedbackLabel.show()
	feedback_start_time_ms = int(game.game_time)
	feedback_level_done = is_correct and num_corrects_in_level_so_far >= num_corrects_for_next_level

func tick():
	if game.level_is_done or !game.level_is_ready or game.paused():
		return
	var now = game.game_time
	match phase:
		Phase.STUDY:
			var elapsed = now - study_start_time_ms
			var remaining_s = ceili((study_ms - elapsed) / 1000.0)
			%CountdownLabel.text = str(max(0, remaining_s))
			if elapsed >= study_ms:
				_start_find_phase()
		Phase.FIND:
			if now - find_start_time_ms >= find_ms:
				_resolve_find(false, find_ms, true)
		Phase.FEEDBACK:
			if now - feedback_start_time_ms >= FEEDBACK_DURATION_MS:
				if feedback_level_done:
					level_is_done(true)
				else:
					_start_study_phase()

func on_time_over():
	pass

func level_is_done(didwin: bool):
	game.level_is_done = true
	_ambient("")
	# The gate is decided BEFORE the level's score row is written: main.gd saves that row on
	# game.sig_level_is_done, and it has to carry the score the player actually KEEPS, or
	# failing the same level over and over is a way to farm the score list.
	#
	# Passing is a RESULT, not a formality: below this level's accuracy the SAME level comes
	# round again. The bar rises with the level, from 60% to at most 80%.
	var need: int = mini(60 + 5 * (level - 1), 80)
	var pct: int = game.session_pct_correct()
	var passed: bool = true
	# THE TOP LEVEL IS JUDGED TOO (2026-12-05; the same exemption as Friends' and Pinpoint's, found by
	# devtools/probe_bot_play.gd): every finished top-level run counted as a pass and the endless steps climbed
	if didwin:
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
	if didwin:
		# No fanfare for a level that was not passed.
		MainGlobals.global_level_is_done(passed)
		# the top level gets its card too (it went straight on with none, so a pass there never said "a step harder")
		game.need_to_increase_level = passed and level < max_difficulty
		if not MainGlobals.sig_level_done_popup_closed.is_connected(_on_level_done_popup_closed):
			MainGlobals.sig_level_done_popup_closed.connect(_on_level_done_popup_closed)
		var textadd = "\n\nAverage find time: %s\nAccuracy: %d%%\n\n%s" % [GenericGameUtil.secs(mean_time_to_answer_ms()), pct, _progress_line(passed, need)]
		game.show_level_done_popup(self, "", "", level, textadd, passed)
	else:
		sig_level_is_done.emit(didwin)

func _on_level_done_popup_closed():
	sig_level_is_done.emit(true)

func increase_difficulty(increase = true):
	if game == null:
		return
	if increase:
		level += 1
	level = clamp(level, 1, max_difficulty)
	# Every per-level value comes from WerisLevelConfig. This was a `match level:` ladder, and the
	# level_config file beside it was read only for LEVELS.size().
	var cfg: Dictionary = game.endless_cfg(WerisLevelConfig.get_level(level), WerisLevelConfig.LEVELS, WerisLevelConfig.ENDLESS)
	grid_cols = int(cfg["grid_cols"])
	grid_rows = int(cfg["grid_rows"])
	num_corrects_for_next_level = int(cfg["rounds"])
	study_ms = int(cfg["study_ms"])
	find_ms = int(cfg["find_ms"])
	# The crowd size is the interesting variable here: comparing find times across sizes gives the
	# cost of each extra face, which is steadier session to session than raw speed.
	game.set_task_signature({
		"crowd": grid_cols * grid_rows,
		"study_ms": study_ms,
		"find_ms": find_ms,
	})
	# WerisG.study_time_sec is what the countdown label reads; keep it in step with the table.
	WerisG.study_time_sec = int(round(float(study_ms) / 1000.0))
	game.init_sizes()

func _can_play() -> bool:
	return not game.paused() and not game.level_is_done and game.level_is_ready and game.playing

func mean_time_to_answer_ms() -> int:
	var N = times_to_answer.size()
	if N == 0:
		return 9999
	var s := 0
	for t in times_to_answer:
		s += t
	return roundi(float(s) / N)

# What the player gets next, in words. An accuracy figure alone does not say whether they are
# moving on, which is the only thing they want to know at that moment.
func _progress_line(passed: bool, need: int) -> String:
	var top: bool = level >= max_difficulty
	if not passed:
		if top:
			return "You need at least %d%% accuracy to pass this level." % need
		return "You need at least %d%% accuracy to pass to the next level." % need
	if top:
		return "Level passed. This is the top level: the next one is a step harder."
	return "Level passed. On to level %d." % (level + 1)
