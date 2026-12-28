extends CanvasLayer

var game: GenericGameUtil

var max_difficulty := 6
var time_increased_difficulty_ms = 0
var level := 0
var num_corrects_for_next_level := 5
var num_corrects_in_level_so_far := 0

var num_friends := [3,0]	# per row

var cards = []
var times_to_answer := []

# SOUNDS made for this game (devtools/make_answer_sounds.py): `dispatch` the target appearing
# (a soft step and a small chime), `delivery` a right answer (a rising chime), `swoosh` a wrong one (a soft low note), and
# one STEADY ambient loop. They replaced a heavy bell, an arcade coin, a swoosh and three stock
# ocean-wave loops.
var dispatch_audio := preload("res://art/sounds/friends_show.ogg")
var delivery_audio := preload("res://art/sounds/friends_right.ogg")
var swoosh_audio := preload("res://art/sounds/friends_wrong.ogg")

var card_size := Vector2i(100,150)
var new_person_size := Vector2i(150,225)

enum modes {DISPLAY_ALL_FRIENDS, DISPLAY_SOMEONE }
var mode = modes.DISPLAY_ALL_FRIENDS

var dtime_to_ignore_when_no_answer_ms := 4 * 1000
# True only while the grow-to-full-size timeout is driving the Ignore handler, so an unanswered
# arrival is recorded as "no answer" rather than as a deliberate Ignore.
var _auto_ignoring: bool = false
var dtime_to_show_all_friends_ms := 60 * 1000
var time_to_next_mode_ms = 0
var time_shown_new_person_ms = 0
var max_id_used := 1
var lure_pct: float = 0.0
var _next_stranger: int = 0          # the deck's next unused face (the friends are 0..max_id_used)
var _seen_strangers: Array = []      # strangers already shown this level: the lures come from these

const CARD_SCRIPT: GDScript = preload("res://shared/scripts/card.gd")
const YELLOW: Color = Color(1, 0.8039216, 0, 1)  # friends card border color

var ambient_audios := [ 
	preload("res://art/sounds/friends_ambient.ogg"),
]

signal started_playing
signal sig_level_is_done(didwin:bool)

const WALK: GDScript = preload("res://friends/scripts/walk.gd")
# THE PACE (2026-12-27, the author: play should be "nicer"): the next person is in sight this long after an answer (it was 2 s, always): right,
# a friend greeted (they stop to say Hi), wrong (there is something to read)
const NEXT_RIGHT_MS: float = 450.0
const NEXT_GREETED_MS: float = 850.0
const NEXT_WRONG_MS: float = 1900.0
const PASS_S: float = 0.75                    # how long someone takes to walk past us and out of sight
var _walk: Control = null
var _air: Control = null                      # over the photos: the sparks
var _near_width: float = 380.0                # a photo's width when it has reached us
var _next_at_ms: float = -1.0                 # when the next person comes in sight (-1: no one is due)
var _passing: Array = []                      # those answered: {"card", "q", "x", "side", "t", "hold", "glow", "bob"}
var _arrivals: int = 0
var _swipe_start: Vector2 = Vector2.ZERO
var _swipe_tracking: bool = false

# What the score was when this level began. A level that misses the gate gives its points
# back (see the level-done function): without that, failing forever is a way to earn forever
# — every attempt banked its points and the retry cost nothing.
var _score_at_level_start: int = 0
var _rollback_score_on_next_level: bool = false

func _ready() -> void:
	game = FriendsG.game
	# the ambient registered at once, so the main menu can play it under the poster (GenericGameUtil.menu_ambient)
	game.add_sound(self, "ambient", ambient_audios[0], true)
	game.set_sound_volume("ambient", -6.0)
	game.sig_time_over.connect(on_time_over)
	level = FriendsG.starting_level
	increase_difficulty(false)
	_apply_look()

	game.add_sound(self, "dispatch", dispatch_audio)
	game.add_sound(self, "delivery", delivery_audio)
	game.add_sound(self, "swoosh", swoosh_audio)
	# THE STRANGER'S STEPS ARE A LOOP (2026-12-13, the author: "keep the steps all the while the card is growing"): it
	# walks exactly while the card grows toward the player and stops the moment it is answered (`_walk_sound`)
	game.add_sound(self, "steps", preload("res://art/sounds/friends_steps.ogg"), true)   # devtools/make_game_sounds.py
	game.add_sound(self, "deal", preload("res://art/sounds/card_deal.ogg"))

	FriendsG.board_top = %Instructions.position.y + %Instructions.size.y + 30

const CARD_PARTS: GDScript = preload("res://scripts/card_parts.gd")

# Cosmetics, plus the one thing that was not cosmetic: SAY HI is on the RIGHT now, because a right
# swipe and the right arrow are what say it. A button on the left labelled with the gesture that
# goes right is a trap, and the project has been caught by it before.
func _apply_look() -> void:
	# the park at dusk (walk.gd), where an empty evening of soft lights was (2026-12-27)
	$TextureRect.texture = null
	if _walk == null:
		_walk = WALK.new()
		add_child(_walk)
		move_child(_walk, 0)
		_air = Control.new()
		_air.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_air.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_air.z_index = 5
		add_child(_air)
		_walk.bring_sparks_up(_air)
	set_process(true)

	# [left spacer] Ignore [gap] Say Hi [right spacer]. Moving Ignore in front of Say Hi on its own
	# leaves the row's middle spacer stranded on the far side of the pair, so the two buttons end up
	# touching; the spacer is moved back between them.
	var row: HBoxContainer = $HBoxContainer
	var gap: Control = row.get_node_or_null("MarginContainer3") as Control
	row.move_child(%IgnoreButton, 1)
	if gap != null:
		row.move_child(gap, 2)
	row.add_theme_constant_override("separation", 0)
	for m: String in ["MarginContainer", "MarginContainer2", "MarginContainer3"]:
		(row.get_node(m) as MarginContainer).add_theme_constant_override("margin_left", 24)
	%IgnoreButton.text = "Ignore"
	%SayHiButton.text = "Say Hi"
	var fs: int = 34 if MainGlobals.is_mobile() else 24
	# the park's own finger posts: hide behind a newspaper, or wave (2026-12-28)
	CARD_PARTS.dress(%IgnoreButton, "left", "paper", -1)
	CARD_PARTS.dress(%SayHiButton, "right", "glove", 1)
	for b: Button in [%IgnoreButton, %SayHiButton]:
		b.add_theme_font_size_override("font_size", fs)
		b.custom_minimum_size.y = 88.0 if MainGlobals.is_mobile() else 58.0
		b.size_flags_stretch_ratio = 5.0
	CARD_PARTS.dress($ReadyButton, "park", "shoes")          # (they are going for a walk)
	$ReadyButton.add_theme_font_size_override("font_size", fs)
	$ReadyButton.custom_minimum_size = Vector2(390.0, 88.0) if MainGlobals.is_mobile() else Vector2(262.0, 58.0)
	$ReadyButton.size = $ReadyButton.custom_minimum_size
	ScreenBackdrop.style_caption(%Instructions)
	if not MainGlobals.is_mobile():
		# (between the first pair of lamps, over the lanterns)
		%Instructions.add_theme_font_size_override("font_size", 26)
		%Instructions.offset_top = 88.0
		%Instructions.offset_bottom = 162.0
	%Instructions.add_theme_color_override("font_color", Color(1.0, 0.90, 0.74))
	%Instructions.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	%Instructions.add_theme_constant_override("shadow_offset_y", 2)
	%Instructions.add_theme_constant_override("shadow_outline_size", 4)
	# the friend's reply: a soft speech bubble -- green when they say Hi back, plum when puzzled --
	# not a full-width bar in bright green or red with a yellow border
	for pair: Array in [[%CorrectText, Color(0.20, 0.50, 0.34, 0.94)], [%WrongText, Color(0.50, 0.22, 0.30, 0.94)]]:
		var lbl: Label = pair[0]
		lbl.add_theme_font_override("font", MainGlobals.get_text_font())
		lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.90))
		if not MainGlobals.is_mobile():
			lbl.add_theme_font_size_override("font_size", 26)
		var bubble: StyleBoxFlat = StyleBoxFlat.new()
		bubble.bg_color = pair[1]
		bubble.set_corner_radius_all(26)
		bubble.shadow_color = Color(0, 0, 0, 0.40)
		bubble.shadow_size = 10
		bubble.shadow_offset = Vector2(0, 4)
		bubble.border_width_top = 2
		bubble.border_color = Color(1, 1, 1, 0.18)
		bubble.content_margin_top = 10
		bubble.content_margin_bottom = 10
		bubble.content_margin_left = 26
		bubble.content_margin_right = 26
		bubble.anti_aliasing = true
		lbl.add_theme_stylebox_override("normal", bubble)
		lbl.set_anchors_preset(Control.PRESET_TOP_LEFT)
		lbl.z_index = 6

func _process(delta: float) -> void:
	_tick_person()
	if not game.paused():
		_tick_passing(delta)
	_say_who_is_there()

# Right is Hi, left is Ignore — the same pairing the buttons are laid out in and the arrows point
# at. Both the arrow keys and a horizontal swipe say it.
func _input(event: InputEvent) -> void:
	# `answered_current_person` and not just the row's visibility: the row is hidden inside
	# answered(), but two events can arrive in the same frame before that happens.
	if answered_current_person or not $HBoxContainer.visible or not _can_play():
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_swipe_start = event.position
			_swipe_tracking = true
		else:
			_swipe_tracking = false
	elif event is InputEventScreenDrag and _swipe_tracking:
		var delta: Vector2 = event.position - _swipe_start
		if delta.length() > 60.0:
			_swipe_tracking = false
			MainGlobals.swipe_was_drag = true
			if abs(delta.x) >= abs(delta.y):
				if delta.x > 0.0:
					_on_say_hi_button_pressed()
				else:
					_on_ignore_button_pressed()
	if event.is_action_pressed("right") or event.is_action_pressed("ui_right"):
		_on_say_hi_button_pressed()
	elif event.is_action_pressed("left") or event.is_action_pressed("ui_left"):
		_on_ignore_button_pressed()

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
	game.level_is_ready = false
	if from_scratch:
		level = FriendsG.starting_level

	mode = modes.DISPLAY_ALL_FRIENDS
	FriendsG.back_textures.shuffle()
	FriendsG.shuffle_people()

	increase_difficulty(game.need_to_increase_level)
	game.need_to_increase_level = false
	game.level_label_changed("Level %d" % level)
	create_board()

	ambient_audios.shuffle()
	game.add_sound(self, "ambient", ambient_audios[0], true)
	game.set_sound_volume("ambient", -6.0)
	game.play_sound("ambient")

	started_playing.emit()
	BE.upsert_game_state("Friends", 
		{"state":"new","starting_level": level})

func use_b12(b):
	return b == 1 or (b == 2 and game.rng.randi() % 2 == 0)

var new_person_card_pos := Vector2(0, 0)

func create_board() -> void:
	while !cards.is_empty():
		cards.pop_back().queue_free()

	var tmp_c = CARD_SCRIPT.new()
	add_child(tmp_c)
	tmp_c.fit = CARD_SCRIPT.Fit.COVER
	tmp_c.set_photo(true)
	tmp_c.show_label(true)

	var card_w = MainGlobals.screen_size.x / 6
	if MainGlobals.is_mobile():
		card_w = MainGlobals.screen_size.x / 4 - 10

	tmp_c.set_width(card_w)
	await get_tree().process_frame
	var card_h = tmp_c.scaled_size().y

	tmp_c.show_label(false)
	await get_tree().process_frame
	tmp_c.set_width(card_w)
	var card_h_no_label = tmp_c.scaled_size().y

	tmp_c.queue_free()

	FriendsG.p_scale = Vector2(MainGlobals.screen_size.x / 4, card_h + 40)
	
	card_size = Vector2i(int(card_w), int(card_h))
	# a photo that has reached us: as wide as fits between the lanterns and its foot on the path
	var tall: float = card_h_no_label / card_w
	var top: float = float(_walk.strings_at[0]) + (76.0 if MainGlobals.is_mobile() else 40.0)
	_near_width = minf((float(_walk.foot_near) - LIFT - top) / tall, float(MainGlobals.screen_size.x) * 0.58)
	new_person_size = Vector2i(int(_near_width), int(_near_width * tall))

	var top_of_bottom_card := 0
	var bottom := 0
	var id := 0
	var radd := 0#1 if num_friends[1] == 0 else 0
	for r in 2:
		var start:float = 0.5 - num_friends[r] / 2.0
		for c in num_friends[r]:
			var newcard = add_card_at(Vector2(start + c,r + radd), id)
			id += 1
			top_of_bottom_card = max(top_of_bottom_card, newcard.position.y)
	bottom = top_of_bottom_card + card_size.y
	max_id_used = id - 1
	_next_stranger = max_id_used + 1
	_seen_strangers.clear()
	game.play_sound("deal")                    # the friends' cards laid out

	$ReadyButton.show()
	var p = FriendsG.board_to_px(Vector2(0,0))
	p.y = bottom + 30
	p.x -= $ReadyButton.size.x/2
	$ReadyButton.position = p

	_clear_people()
	set_new_person_id(0)
	new_person_card.hide()
	$HBoxContainer.hide()
	await get_tree().process_frame
	# the two answers stand at the screen's foot, under the thumbs, and stay there all the while
	$HBoxContainer.position = Vector2(0.0, float(_walk.foot_near) + (38.0 if MainGlobals.is_mobile() else 26.0))
	_walk.new_level(num_corrects_for_next_level)
	_walk.dim_to(0.42)
	_next_at_ms = -1.0
	_arrivals = 0
	%Instructions.modulate.a = 1.0

	%Instructions.text = "These are your friends\nRemember them"

	$HBoxContainer.hide()
	%CorrectText.hide()
	%WrongText.hide()
	%Instructions.show()
	$ReadyButton.show()

	num_corrects_in_level_so_far = 0
	time_to_next_mode_ms = game.game_time + dtime_to_show_all_friends_ms

	game.level_is_ready = true

var new_person_card = null

# a card of its own for everyone: the one just answered is still walking past while the next is already on the way
func set_new_person_id(card_id: int):
	new_person_card = CARD_SCRIPT.new()
	add_child(new_person_card)
	new_person_card.fit = CARD_SCRIPT.Fit.COVER
	new_person_card.set_photo(true)
	new_person_card.set_width(new_person_size.x)
	new_person_card.meta = card_id  # the guessed person shows no name
	new_person_card.setup(FriendsG.get_person_image(card_id), YELLOW)
	return new_person_card

func _clear_people() -> void:
	for p: Dictionary in _passing:
		(p["card"] as Node).queue_free()
	_passing.clear()
	if new_person_card != null:
		new_person_card.queue_free()
		new_person_card = null

func add_card_at(p: Vector2, card_id: int):
	var card = CARD_SCRIPT.new()
	add_child(card)
	card.fit = CARD_SCRIPT.Fit.COVER
	card.set_photo(true)
	# laid on the table by hand: each a few degrees off straight
	card.rotation = deg_to_rad(randf_range(-3.5, 3.5))
	card.meta = card_id
	card.setup(FriendsG.get_person_image(card_id), YELLOW)
	card.set_label(FriendsG.first_name(FriendsG.get_person_name(card_id)))
	card.set_width(card_size.x)
	card.set_card_position(FriendsG.board_to_px(p))
	cards.append(card)
	return card

func find_card(card_id):
	for c in cards:
		if c.meta == card_id:
			return c
	return null

var last_major_tick := 0.0
var last_one_sec_tick := 0.0

func tick():
	if game.level_is_done or !game.level_is_ready or game.paused():
		return
							
func _on_level_done_popup_closed():
	sig_level_is_done.emit(true)

func level_is_done(didwin: bool):	
	game.level_is_done = true
	# The gate is decided BEFORE the level's score row is written: main.gd saves that row on
	# game.sig_level_is_done, and it has to carry the score the player actually KEEPS, or
	# failing the same level over and over is a way to farm the score list.
	#
	# Passing is a RESULT, not a formality: below this level's accuracy the SAME level comes
	# round again. 75% on levels 1 to 4, 80% above (2026-12-27; it began at 60%, and with half the
	# people friends, always pressing Ignore passed level 1 about one time in four).
	var need: int = clampi(60 + 5 * (level - 1), 75, 80)
	var pct: int = game.session_pct_correct()
	var passed: bool = true
	# THE TOP LEVEL IS JUDGED TOO (2026-12-05, found by devtools/probe_bot_play.gd: doing nothing passed level 6): it was
	# exempt (`level < max_difficulty`), so every finished top-level run counted as a pass and the endless steps climbed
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
	game.stop_sound("ambient")
	BE.send_event("level_done", "Friends", {
		"level": level,
		"didwin": int(didwin),
	})
	if didwin:
		# No fanfare for a level that was not passed.
		MainGlobals.global_level_is_done(passed)
		# the top level gets its card too (it went straight on with none, so a pass there never said "a step harder")
		game.need_to_increase_level = passed and level < max_difficulty
		if not MainGlobals.sig_level_done_popup_closed.is_connected(_on_level_done_popup_closed):
			MainGlobals.sig_level_done_popup_closed.connect(_on_level_done_popup_closed)
		var textadd = "\n\nAverage time: %s\nAccuracy: %d%%\n\n%s" % [GenericGameUtil.secs(mean_time_to_answer_ms()), pct, _progress_line(passed, need)]
		game.show_level_done_popup(self, "", "", level, textadd, passed)
	else:
		# MainGlobals.sleep(1.0)
		sig_level_is_done.emit(didwin)

# Every per-level value comes from FriendsLevelConfig. This was a `match level:` ladder, and the
# level_config file beside it stated a DIFFERENT set of round counts that nothing read — the two had
# already drifted. Read the table, and there is only one set of numbers to be wrong.
func increase_difficulty(increase=true):
	if game == null:
		return
	if increase:
		level += 1
	level = clamp(level, 1, max_difficulty)
	var cfg: Dictionary = game.endless_cfg(FriendsLevelConfig.get_level(level), FriendsLevelConfig.LEVELS, FriendsLevelConfig.ENDLESS)
	num_friends = (cfg["num_friends"] as Array).duplicate()
	num_corrects_for_next_level = int(cfg["rounds"])
	dtime_to_show_all_friends_ms = int(cfg["study_ms"])
	dtime_to_ignore_when_no_answer_ms = int(cfg["answer_ms"])
	lure_pct = float(cfg.get("lure_pct", 0.0))
	# (another pace since 2026-12-27, a face to be told from the start: its times are not those of the plays before, StatsBaseline.NEW_RULE_SETTINGS)
	game.set_task_signature({"level": level, "pace": 2})
	game.init_sizes()

func _can_play():
	return not game.paused() and not game.level_is_done and game.level_is_ready and game.playing

func _tick_person() -> void:
	_walk_sound()
	if _can_play():
		var now = game.game_time
		if time_to_next_mode_ms > 0 and now >= time_to_next_mode_ms:
			change_to_next_mode()
		elif mode == modes.DISPLAY_SOMEONE and time_shown_new_person_ms > 0:
			if !answered_current_person and now >= time_shown_new_person_ms + dtime_to_ignore_when_no_answer_ms:
				time_shown_new_person_ms = 0
				# Letting the card reach full size scores as an Ignore, but it is NOT a decision —
				# the player answered nothing. It must not be counted as a deliberate "no".
				_auto_ignoring = true
				_on_ignore_button_pressed()
				_auto_ignoring = false
			elif !answered_current_person:
				_stand(new_person_card, _nearness(), 0.0, smoothstep(0.0, 260.0, float(now) - time_shown_new_person_ms), 0.0, _step_of())
		if _next_at_ms > 0.0 and now >= _next_at_ms:
			_next_at_ms = -1.0
			display_new_person()

const LIFT: float = 14.0                      # a photo's foot over its shadow

# How near the one on the way is: 1 / the way left. They walk at an even pace, so the photo grows slowly at first and faster as it comes, as anyone
# seen coming does; it starts at a size a face can be told at (it grew from nothing: under a fifth of its size after the 1.8 s in which speed counted).
func _nearness() -> float:
	var u: float = clampf(float(game.game_time - time_shown_new_person_ms) / float(dtime_to_ignore_when_no_answer_ms), 0.0, 1.0)
	return 1.0 / lerpf(1.0 / float(_walk.far_size), 1.0, u)

func _step_of() -> float:
	return float(game.game_time - time_shown_new_person_ms) * 0.001

# a photo on the path: q of its full size, x beside the path's middle, how solid, how warmly lit, and how long it has walked (it bobs with the steps)
func _stand(card: Node2D, q: float, x: float, solid: float, glow: float, walked: float) -> void:
	var at: Vector2 = _walk.foot(q) + Vector2(x, 0.0)
	card.scale = Vector2(q, q)
	card.rotation = 0.011 * sin(walked * PI * 2.0)
	card.position = at - Vector2(0.0, (LIFT + 5.0 * absf(sin(walked * PI * 2.0)) + card.card_height()) * q)
	var l: float = _walk.light_at(q)
	var c: Color = Color(0.80, 0.755, 0.80).lerp(Color(1.04, 0.99, 0.92), l).lerp(Color(1.16, 1.08, 0.94), glow)
	c.a = solid
	card.modulate = c

# those who were answered walk on past us, a friend on the right, a stranger on the left; a friend greeted, or one we did not know, stops first
func _tick_passing(delta: float) -> void:
	for i in range(_passing.size() - 1, -1, -1):
		var p: Dictionary = _passing[i]
		var card: Node2D = p["card"]
		if float(p["hold"]) > 0.0:
			p["hold"] = float(p["hold"]) - delta
			p["held"] = float(p["held"]) + delta
			# (a small hop of a greeting)
			var hop: float = sin(clampf(float(p["held"]) / 0.34, 0.0, 1.0) * PI) if float(p["glow"]) > 0.0 else 0.0
			_stand(card, float(p["q"]) * (1.0 + 0.05 * hop), 0.0, 1.0, float(p["glow"]) * smoothstep(0.0, 0.15, float(p["held"])), float(p["walked"]))
			continue
		p["t"] = float(p["t"]) + delta / PASS_S
		var t: float = clampf(float(p["t"]), 0.0, 1.0)
		if t >= 1.0:
			card.queue_free()
			_passing.remove_at(i)
			continue
		var e: float = t * t * (3.0 - 2.0 * t)
		var q: float = float(p["q"]) * (1.0 + 0.40 * e)
		var out: float = float(MainGlobals.screen_size.x) * 0.5 + float(new_person_size.x) * q * 0.6
		p["walked"] = float(p["walked"]) + delta
		_stand(card, q, float(p["side"]) * out * e, 1.0 - smoothstep(0.75, 1.0, t), float(p["glow"]) * (1.0 - e), float(p["walked"]))

# whose shadows lie on the path (walk.gd draws them, and brightens the lamps they pass)
func _say_who_is_there() -> void:
	var there: Array = []
	if new_person_card != null and new_person_card.visible:
		there.append([new_person_card.scale.x, new_person_card.position.x - _walk.foot(new_person_card.scale.x).x, new_person_card.modulate.a])
	for p: Dictionary in _passing:
		var c: Node2D = p["card"]
		there.append([c.scale.x, c.position.x - _walk.foot(c.scale.x).x, c.modulate.a])
	_walk.people = there

# The steps loop while the card grows, as loud as it is near: the card's scale is its nearness (the size of a thing
# seen goes as one over its distance, and so does the loudness of its steps), so the volume is 20 log10(scale) --
# far off at the start, full as it reaches the player. Silent under any screen, a pause, an answer.
const WALK_FLOOR_DB: float = -34.0
func _walk_sound() -> void:
	var walking: bool = _can_play() and mode == modes.DISPLAY_SOMEONE and time_shown_new_person_ms > 0 \
		and !answered_current_person and new_person_card != null and new_person_card.visible
	if !walking:
		if game.is_sound_playing("steps"):
			game.stop_sound("steps")
		return
	var pct: float = _nearness()
	game.set_sound_volume("steps", maxf(WALK_FLOOR_DB, 20.0 * log(maxf(pct, 0.001)) / log(10.0)))
	game.play_sound("steps", false)

func on_time_over():
	game.stop_sound("ambient")
	
func mean_time_to_answer_ms() -> int:
	var N = times_to_answer.size()
	if N == 0:
		return 9999
	var s := 0
	for t in times_to_answer:
		s += t
	return roundi(float(s) / N)

func _add_time_to_answer_ms(t_ms: int):
	if t_ms <= 0:
		return
	times_to_answer.append(t_ms)
	while times_to_answer.size() > GenericGameUtil.MAX_TRIALS_PER_SESSION:
		times_to_answer.remove_at(0)

func _on_ready_button_pressed() -> void:
	if mode == modes.DISPLAY_ALL_FRIENDS:
		change_to_next_mode()
			
func change_to_next_mode():
	if _can_play():
		if mode == modes.DISPLAY_ALL_FRIENDS:
			mode = modes.DISPLAY_SOMEONE
			%Instructions.text = "If this person is your\nfriend, say Hi"
			move_to_display_someone_mode()
		elif mode == modes.DISPLAY_SOMEONE:
			move_to_failed_mode()

func move_to_failed_mode():
	if _can_play():
		time_to_next_mode_ms = 0
		_on_ignore_button_pressed()

func move_to_display_someone_mode():
	if _can_play():
		$ReadyButton.hide()
		$HBoxContainer.show()
		for c in cards:
			c.hide()
		time_to_next_mode_ms = 0
		_walk.dim_to(1.0)
		display_new_person()

# SPEED COUNTS ALL ALONG THE WAY (2026-12-27): 10 points at once, 1 for an answer given as they reach us, by the level's own time. It was 10 less one for
# every 0.2 s, whatever the level: gone after 1.8 s, when on level 1 the face was still too small to know.
func points_for(ms: float) -> int:
	var u: float = ms / float(dtime_to_ignore_when_no_answer_ms)
	return clampi(roundi(lerpf(10.0, 1.0, (u - 0.10) / 0.70)), 1, 10)

func answered(correct: bool):
	answered_current_person = true
	var friend: bool = _is_person_friend()
	var card: Node2D = new_person_card
	var greeted: bool = correct and friend
	_passing.append({"card": card, "q": maxf(card.scale.x, float(_walk.far_size)), "side": 1.0 if friend else -1.0, "t": 0.0, "held": 0.0,
		"hold": 0.55 if greeted else (0.0 if correct else 1.35), "glow": 1.0 if greeted else 0.0, "walked": _step_of()})
	new_person_card = null
	_answers_ready(false)
	if correct:
		var time_since_shown_person_ms = game.game_time - time_shown_new_person_ms
		_add_time_to_answer_ms(time_since_shown_person_ms)
		game.add_score_and_time(points_for(float(time_since_shown_person_ms)), 15)
		game.add_correct_or_mistake(1,0)
		num_corrects_in_level_so_far += 1
		game.play_sound("delivery")
		_walk.light_next(card.position + Vector2(0.0, card.card_height() * card.scale.y * 0.35))
		if num_corrects_in_level_so_far >= num_corrects_for_next_level:
			# (the last lantern is seen to light before the card comes up)
			MainGlobals.do_after(1.7, func(): level_is_done(true))
			return
	else:
		game.add_score_and_time(-1,-5)
		game.add_correct_or_mistake(0,1)
		game.play_sound("swoosh")
	_next_at_ms = game.game_time + (NEXT_WRONG_MS if not correct else (NEXT_GREETED_MS if greeted else NEXT_RIGHT_MS))

# the two buttons keep their place between people, only paler
var _answers_tween: Tween = null
func _answers_ready(on: bool) -> void:
	if _answers_tween != null:
		_answers_tween.kill()
	_answers_tween = create_tween()
	_answers_tween.tween_property($HBoxContainer, "modulate:a", 1.0 if on else 0.55, 0.12)

# what they answer, in a bubble under their photo; it goes as the next person comes near
func _say(lbl: Label, words: String, for_s: float) -> void:
	%CorrectText.hide()
	%WrongText.hide()
	lbl.text = words
	lbl.reset_size()
	var c: Node2D = new_person_card
	var wide: Vector2 = lbl.get_combined_minimum_size()
	lbl.size = wide
	var foot_y: float = c.position.y + c.card_height() * c.scale.y
	lbl.position = Vector2(clampf(c.position.x - wide.x * 0.5, 16.0, float(MainGlobals.screen_size.x) - wide.x - 16.0), minf(foot_y + 16.0, $HBoxContainer.position.y - wide.y - 14.0))
	lbl.modulate.a = 0.0
	lbl.show()
	var tw: Tween = lbl.create_tween()
	tw.tween_property(lbl, "modulate:a", 1.0, 0.10)
	tw.tween_interval(for_s)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.22)

# WHO WALKS UP (FriendsLevelConfig's header): a friend FRIEND_PCT of the time; otherwise a stranger -- a returning one
# (lure_pct of strangers, once any has been seen) or a fresh face from the rest of the deck. When the deck runs out the
# strangers already met come round again. `not_id` is the person on screen now, never shown twice running.
func get_rand_person_id(not_id: int = -1) -> int:
	if game.rng.randf() < FriendsLevelConfig.FRIEND_PCT:
		var f: int = game.rng.randi_range(0, max_id_used)
		if f == not_id and max_id_used > 0:
			f = (f + 1 + game.rng.randi_range(0, max_id_used - 1)) % (max_id_used + 1)
		return f
	var back: Array = _seen_strangers.filter(func(x: int) -> bool: return x != not_id)
	var fresh_left: bool = _next_stranger < FriendsG.get_num_people()
	if not back.is_empty() and (not fresh_left or game.rng.randf() < lure_pct):
		return int(back[game.rng.randi_range(0, back.size() - 1)])
	if not fresh_left:
		return game.rng.randi_range(0, max_id_used)       # (only with a deck smaller than the cast: never)
	var s_id: int = _next_stranger
	_next_stranger += 1
	_seen_strangers.append(s_id)
	return s_id

var _last_person: int = -1
var answered_current_person := false
func display_new_person():
	if mode != modes.DISPLAY_SOMEONE or game.level_is_done:
		return
	# THE STALL. This used to `return` whenever the game was not playable at that instant, and
	# nothing ever called it again — so the round stopped dead with the last person's reaction
	# ("Ann says Hi") on screen and no way forward but a new game.
	#
	# It is reached from a 2-second `do_after` after every answer, and `_can_play()` is false while
	# ANY screen is up (help, the level card, the pause), while the app is out of focus, and before
	# `game.playing` is set. Any of those landing in that 2-second window killed the round. Waiting
	# is the answer, not giving up.
	if !_can_play():
		_next_at_ms = game.game_time + 1.0       # (asked again by _tick_person, which runs only while the game can be played)
		return
	answered_current_person = false
	$HBoxContainer.show()
	_answers_ready(true)
	time_shown_new_person_ms = game.game_time
	var was: int = _last_person
	_last_person = get_rand_person_id(was)
	set_new_person_id(_last_person)
	# those walking off are nearer than the one coming
	move_child(new_person_card, _walk.get_index() + 1)
	_stand(new_person_card, _nearness(), 0.0, 0.0, 0.0, 0.0)
	# the question is read once or twice; then the walk is left to itself
	_arrivals += 1
	if _arrivals == 3:
		%Instructions.create_tween().tween_property(%Instructions, "modulate:a", 0.0, 0.8)

func _is_person_friend():
	for c in cards:
		if c.meta == new_person_card.meta:
			return true
	return false

func _on_say_hi_button_pressed() -> void:
	if answered_current_person or new_person_card == null or not _can_play():
		return
	var friend: bool = _is_person_friend()
	if friend:
		_say(%CorrectText, "\u201cHi! It\u2019s %s\u201d" % _name_of(new_person_card), 0.75)
	else:
		_say(%WrongText, "\u201cDo I know you?\u201d", 1.3)
	# Saying Hi is the "yes". Greeting more strangers as faces get harder would hold the percentage
	# steady while the false alarms climbed, so the four counts are kept apart.
	game.record_answer(true, friend)
	CARD_PARTS.kick(%SayHiButton)
	answered(friend)

func _on_ignore_button_pressed() -> void:
	if answered_current_person or new_person_card == null or not _can_play():
		return
	var friend: bool = _is_person_friend()
	if friend:
		# a friend missed: who it was, on the photo as it was at the start, and in words
		new_person_card.set_label(_name_of(new_person_card))
		_say(%WrongText, "That was %s,\nyour friend" % _name_of(new_person_card), 1.4)
	if _auto_ignoring:
		game.record_no_answer()
	else:
		game.record_answer(false, friend)
		CARD_PARTS.kick(%IgnoreButton)
	answered(!friend)

func _name_of(card: Node2D) -> String:
	return FriendsG.first_name(FriendsG.get_person_name(card.meta))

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
