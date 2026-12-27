extends CanvasLayer

var game: GenericGameUtil

var max_difficulty := 6
var level := 1
# THE SAME PERSON FOR A FEW ROUNDS (WerisLevelConfig people / rounds_per_person): shown once, then looked for in one new crowd after another
var people_in_level: int = 4
var rounds_per_person: int = 3
var person_no: int = 0              # which of the level's people this is, from 1
var round_no: int = 0               # which of their rounds, from 1
# what each round gave over the level's people, [round 1, round 2, ...]: the times of the right finds, how many right, how many asked
var round_times: Array = []
var round_right: Array = []
var round_asked: Array = []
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
const CARD_GAP = 12
const LABEL_BOTTOM = 162  # bottom y of InstructionsLabel/FindLabel in scene (below HUD level label)

# Card aspect ratio used for sizing (width:height = 236:334; matches the shared
# card's ASPECT_H_OVER_W = 334/236 in res://shared/scripts/card.gd)
const CARD_W_UNSCALED = 236.0
const CARD_H_UNSCALED = 334.0

var study_card = null
var find_cards := []

const CARD_SCRIPT: GDScript = preload("res://shared/scripts/card.gd")
const PARTS: GDScript = preload("res://scripts/card_parts.gd")   # the light round the right face
const LIT_BAR: GDScript = preload("res://scripts/lit_bar.gd")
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
	# the answer in words stands where the question stood: in the middle of the screen it lay over the faces
	%FeedbackLabel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	%FeedbackLabel.offset_left = -200.0
	%FeedbackLabel.offset_right = 200.0
	%FeedbackLabel.offset_top = 99.0
	%FeedbackLabel.offset_bottom = 153.0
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
	var h: float = 18.0 if MainGlobals.is_mobile() else 12.0
	_bar.draw_set_transform(Vector2(22.0, SessionBar.Y + 2.0))
	LIT_BAR.draw(_bar, Vector2(_bar.size.x - 44.0, h), (_bar.size.x - 44.0) * left, fill)
	_bar.draw_set_transform(Vector2.ZERO)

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
	person_no = 0
	_last_spot = -1
	round_times.clear()
	round_right.clear()
	round_asked.clear()
	for _k in rounds_per_person:
		round_times.append([])
		round_right.append(0)
		round_asked.append(0)
	_start_study_phase()
	started_playing.emit()
	game.level_is_ready = true

func _clear_cards():
	for c in find_cards:
		if is_instance_valid(c):
			PARTS.fade_away(c)
	find_cards.clear()
	if study_card != null and is_instance_valid(study_card):
		PARTS.fade_away(study_card)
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
	person_no += 1
	round_no = 0

	# NEVER A PERSON SHOWN LATELY (the author, 2026-11-19: not the one of the turn before; since 2026-12-26 none of the last
	# WerisG.KEEP_SHOWN, so a person's first round is their first): compared by WHO, not by index -- a new game reshuffles which
	# person an index is (WerisG.shuffle_people). WerisG.shown_lately outlives the game
	var num_people: int = WerisG.get_num_people()
	if num_people > 1:
		var tries: int = 0
		target_idx = game.rng.randi_range(0, num_people - 1)
		while WerisG.shown_lately.has(WerisG.get_person_name(target_idx)) and tries < 200:
			target_idx = game.rng.randi_range(0, num_people - 1)
			tries += 1
	else:
		target_idx = 0
	WerisG.note_shown(WerisG.get_person_name(target_idx))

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
	_arrive(study_card, 0.0)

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
	round_no += 1
	%CountdownLabel.hide()
	%InstructionsLabel.hide()
	%FeedbackLabel.hide()
	var first_name = WerisG.get_person_name(target_idx).split(" ")[0]
	%FindLabel.text = "Where is %s?   Round %d of %d" % [first_name, round_no, rounds_per_person]
	%FindLabel.show()

	var screen_w = MainGlobals.screen_size.x
	var screen_h = MainGlobals.screen_size.y
	var buttons_h = game.buttons_height

	var usable_top = LABEL_BOTTOM + 4
	var usable_h = screen_h - usable_top - buttons_h - 10
	var usable_w = screen_w - 44               # clear of the edges: the prints hang a little crooked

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
		_arrive(card, 0.12 * float(i) / float(grid_size))

	find_start_time_ms = int(game.game_time)

# A print is put up, not switched on: it comes the last few units onto the board as it appears.
func _arrive(card: Node2D, wait: float) -> void:
	var to_pos: Vector2 = card.position
	card.modulate.a = 0.0
	card.position = to_pos - Vector2(0.0, 12.0)
	var tw: Tween = card.create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "modulate:a", 1.0, 0.10).set_delay(wait)
	tw.tween_property(card, "position", to_pos, 0.12).set_delay(wait)
	card.set_meta("arriving", tw)
	card.set_meta("stands", to_pos)

# THE PLAYER'S OWN PICK ANSWERS (the author, 2026-12-26): it grows a little, with a green light round it when it is the right person and
# a red one when it is not. The right person is NEVER pointed out after a miss -- the same face is looked for again in the next round,
# and showing it would be a second look. The crowd stays up, nobody is dimmed. Out of time: nothing was picked, nothing is lit.
const PICKED_SCALE: float = 1.10
const LIGHT_RIGHT: Color = Color(0.35, 0.95, 0.42)
const LIGHT_WRONG: Color = Color(1.0, 0.30, 0.24)

func _show_pick(picked: int, is_right: bool) -> void:
	for card: Node2D in find_cards:
		card.set("tappable", false)
		if int(card.get("meta")) != picked:
			continue
		var sz: Vector2 = card.call("scaled_size")
		PARTS.halo(card, sz, LIGHT_RIGHT if is_right else LIGHT_WRONG)
		card.z_index = 1
		# tapped while it was still coming onto the board: it is there now
		var arriving: Tween = card.get_meta("arriving", null) as Tween
		if arriving != null:
			arriving.kill()
		card.modulate.a = 1.0
		# it grows about its own middle (a card hangs from its top center), and stays on the screen and under the words
		var half: Vector2 = sz * PICKED_SCALE * 0.5 + Vector2(10.0, 0.0)
		var mid: Vector2 = (card.get_meta("stands", card.position) as Vector2) + Vector2(0.0, sz.y * 0.5).rotated(card.rotation)
		mid.x = clampf(mid.x, half.x, maxf(half.x, float(MainGlobals.screen_size.x) - half.x))
		mid.y = maxf(mid.y, %FeedbackLabel.offset_bottom + 8.0 + half.y)
		var tw: Tween = card.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(card, "scale", Vector2.ONE * PICKED_SCALE, 0.16)
		tw.tween_property(card, "position", mid - Vector2(0.0, sz.y * 0.5 * PICKED_SCALE).rotated(card.rotation), 0.16)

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
		# seen from a little in front: a collar on the print, a waist, and the head standing up and to the left of it
		for k in 3:
			pin.draw_circle(Vector2(r * 0.55, r * 0.95) * (0.6 + 0.3 * float(k)), r * (0.95 + 0.12 * float(k)), Color(0, 0, 0, 0.16), true, -1.0, true)
		pin.draw_circle(Vector2.ZERO, r * 0.86, col.darkened(0.48), true, -1.0, true)
		pin.draw_circle(Vector2(-r * 0.06, -r * 0.08), r * 0.74, col.darkened(0.22), true, -1.0, true)
		pin.draw_line(Vector2.ZERO, Vector2(-r * 0.24, -r * 0.62), col.darkened(0.42), r * 0.86, true)
		var hd: Vector2 = Vector2(-r * 0.30, -r * 0.78)
		pin.draw_circle(hd, r, col.darkened(0.36), true, -1.0, true)
		for k in 5:
			pin.draw_circle(hd - Vector2(r, r) * 0.055 * float(k), r * (0.94 - 0.13 * float(k)), col.darkened(0.14).lerp(col.lightened(0.24), float(k) / 4.0), true, -1.0, true)
		pin.draw_circle(hd + Vector2(-r * 0.36, -r * 0.40), r * 0.20, Color(1, 1, 1, 0.85), true, -1.0, true))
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

var _last_spot: int = -1                # the cell the person stood in last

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
	# not where they stood a round ago: that would be found without looking
	while target_pos == _last_spot and grid_size > 1:
		target_pos = game.rng.randi_range(0, grid_size - 1)
	_last_spot = target_pos
	result.insert(target_pos, target_idx)
	return result

func _on_find_card_pressed(pressed_idx: int):
	if phase != Phase.FIND:
		return
	var elapsed = game.game_time - find_start_time_ms
	_resolve_find(pressed_idx == target_idx, elapsed, false, pressed_idx)

func _resolve_find(is_correct: bool, elapsed_ms: int, timed_out: bool, picked: int = -1):
	# Time against crowd size. The SLOPE of that -- the cost of each extra face -- is steadier
	# across sessions than raw speed, and the level table already sweeps the crowd from 4 to 20,
	# so the range needed to fit it comes for free.
	# The ROUND says how often this person had been looked for already: only first rounds are read for the slope.
	if phase != Phase.FIND:
		return
	game.record_trial({"crowd": grid_cols * grid_rows, "ms": elapsed_ms,
		"right": is_correct, "timeout": timed_out, "person": person_no, "round": round_no})
	phase = Phase.FEEDBACK
	_show_pick(picked, is_correct)
	var at_round: int = clampi(round_no - 1, 0, round_asked.size() - 1)
	round_asked[at_round] = int(round_asked[at_round]) + 1
	if is_correct:
		round_right[at_round] = int(round_right[at_round]) + 1
		(round_times[at_round] as Array).append(elapsed_ms)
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
	feedback_level_done = person_no >= people_in_level and round_no >= rounds_per_person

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
				elif round_no < rounds_per_person:
					_start_find_phase()                # the same person again, in a new crowd
				else:
					_start_study_phase()

func on_time_over():
	pass

func level_is_done(didwin: bool):
	game.level_is_done = true
	_clear_cards()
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
		var textadd = "\n\nAverage find time: %s\nTime by round: %s\nAccuracy: %d%%\n\n%s" % [
			GenericGameUtil.secs(mean_time_to_answer_ms()) if not times_to_answer.is_empty() else "-", _times_by_round(), pct, _progress_line(passed, need)]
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
	people_in_level = int(cfg["people"])
	rounds_per_person = int(cfg["rounds_per_person"])
	study_ms = int(cfg["study_ms"])
	find_ms = int(cfg["find_ms"])
	# The crowd size is the interesting variable here: comparing find times across sizes gives the
	# cost of each extra face, which is steadier session to session than raw speed.
	game.set_task_signature({
		"crowd": grid_cols * grid_rows,
		"study_ms": study_ms,
		"find_ms": find_ms,
		"rounds_per_person": rounds_per_person,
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

# ROUND BY ROUND (2026-12-26): the mean time of the right finds in every person's round 1, round 2, ... (0: none found in that round).
func round_means() -> Array:
	var out: Array = []
	for times: Array in round_times:
		out.append(roundi(SessionStats.mean(times)) if not times.is_empty() else 0)
	return out

# How much faster the last round was than the first, in percent; null while one of them has no find.
func faster_pct() -> Variant:
	var m: Array = round_means()
	if m.size() < 2 or int(m[0]) <= 0 or int(m[m.size() - 1]) <= 0:
		return null
	return roundi(100.0 * (1.0 - float(m[m.size() - 1]) / float(m[0])))

func _times_by_round() -> String:
	var said: PackedStringArray = PackedStringArray()
	for ms: int in round_means():
		said.append("%.1f" % (float(ms) / 1000.0) if ms > 0 else "-")
	return ", ".join(said) + " s"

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
