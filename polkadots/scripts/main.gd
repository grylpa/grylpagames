extends Node

# Positions in the stored score row:
# [0:datetime, 1:score, 2:corrects, 3:mistakes, 4:didwin, 5:wasaborted, 6:level, 7:avg_time_ms, 8:pct_correct]
const POS_LEVEL: int = 6
const POS_TIME_MS: int = 7
const POS_PCT: int = 8

var game: GenericGameUtil
var _main_menu: Node = null
var _did_save: bool = false

func _ready() -> void:
	game = PolkadotsG.game
	randomize()
	RenderingServer.set_default_clear_color(Color(0.05, 0.05, 0.08))
	# The surround, on its own layer behind everything.
	var table: CanvasLayer = CanvasLayer.new()
	table.layer = -10
	# the poster's pond, its water moving (2026-12-28; devtools/make_behind.py; a dotted tablecloth before)
	var pond: TextureRect = TextureRect.new()
	pond.set_anchors_preset(Control.PRESET_FULL_RECT)
	pond.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pond.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pond.texture = load("res://polkadots/art/wall_%s.webp" % ("m" if MainGlobals.is_mobile() else "d"))
	var moving: ShaderMaterial = ShaderMaterial.new()
	moving.shader = preload("res://polkadots/scripts/pond.gdshader")
	moving.set_shader_parameter("dry", load("res://polkadots/art/dry_%s.webp" % ("m" if MainGlobals.is_mobile() else "d")))
	if not MainGlobals.is_mobile():
		moving.set_shader_parameter("pic", Vector2(680.0, 788.0))
		moving.set_shader_parameter("cam_view", Vector3(0.06, 0.9982, 640.0))
		moving.set_shader_parameter("lamp", Vector4(0.798, 0.858, 0.028, 0.065))
	pond.material = moving
	table.add_child(pond)
	add_child(table)
	PolkadotsG.load_settings()
	PolkadotsG.init_globals()

	_main_menu = game.create_main_menu(self)
	# a light jazz waltz while the board is up (devtools/make_ambient_sounds.py); stopped at the menu
	game.add_sound(self, "ambient", preload("res://art/sounds/polkadots_ambient.ogg"), true)
	game.set_sound_volume("ambient", -6.0)
	_main_menu.sig_start_game.connect(_on_main_menu_start_game)
	_main_menu.sig_option_changed.connect(_on_menu_option_changed)
	var level_names: Array = []
	for cfg in PolkadotsLevelConfig.LEVELS:
		level_names.append(str(cfg["level"]))
	_main_menu.add_option_entry(1, "Level", level_names)
	refresh_menu()
	show_main_menu()

	$HUD.set_game(game)
	$HUD.show()
	$HUD.show_corrects_mistakes()

	$Level.sig_level_is_done.connect(_on_level_sig_level_is_done)
	$Level.update_score.connect(_on_level_update_score)

	# Right / wrong made for this game (devtools/make_answer_sounds.py); they replaced an arcade coin and a swoosh.
	game.add_sound(self, "correct", preload("res://art/sounds/polkadots_right.ogg"))
	game.add_sound(self, "wrong", preload("res://art/sounds/polkadots_wrong.ogg"))
	game.add_sound(self, "dots", preload("res://art/sounds/polkadots_dots.ogg"))   # (an action sound, 2026-11-19: devtools/make_game_sounds.py)
	game.set_instructions("Polka Dots",
		"Look at the fireflies over the pond\n\n" +
		"They all hang on one letter or number\n\n" +
		"Tap it among the lily pads below, before the time bar runs out")
	$Help.set_texts({"N": "New game"})

	game.game_over_on_time_out = false
	game.scores_callback = Callable(self, "_score_row_extra")
	game.progress_level_pos = POS_LEVEL
	game.progress_time_pos = POS_TIME_MS
	game.progress_pct_pos = POS_PCT
	game.progress_level_names = {}
	for cfg in PolkadotsLevelConfig.LEVELS:
		game.progress_level_names[cfg["level"]] = str(cfg["level"])
	game.progress_pct_label = "% Correct"
	game.progress_pct_format = "%d"

# the main menu's poster (main_menu.gd asks the game for one): fireflies over a pond, gathering into a letter
func menu_backdrop() -> Control:
	return preload("res://polkadots/scripts/menu_world.gd").new()

func show_main_menu() -> void:
	game.stop_sound("ambient")
	_main_menu.show()
	$Level.hide()
	MainGlobals.update_bottom_bar(["help", "mute", "scores"])
	MainGlobals.add_action_button(null)

func show_level() -> void:
	game.play_sound("ambient", false)
	get_viewport().gui_release_focus()
	$Level.show()
	_main_menu.hide()
	MainGlobals.update_bottom_bar(["help", "mute"])
	MainGlobals.add_action_button(null)

func new_game(from_scratch: bool = true) -> void:
	if from_scratch:
		_did_save = false
	else:
		if game.need_to_increase_level:
			$Level.advance_level()
			game.need_to_increase_level = false
	show_level()
	$HUD.new_game(from_scratch)
	game.reset(from_scratch)
	$Level.new_game(from_scratch)
	game.level_label_changed("Level %d" % $Level.get_level())

func refresh_menu() -> void:
	_main_menu.update_option(1, PolkadotsG.starting_level - 1)

func _on_main_menu_start_game(_start_new: bool) -> void:
	PolkadotsG.save_settings()
	new_game(true)

func _on_menu_option_changed(id: int, idx: int) -> void:
	if id == 1:
		PolkadotsG.starting_level = idx + 1
		PolkadotsG.save_settings()

func _on_level_show_main_menu() -> void:
	game.playing = false
	show_main_menu()
	if _did_save:
		game.clear_ongoing_score()

func _on_level_sig_level_is_done(level_id: int, avg_time_ms: int, pct_correct: int) -> void:
	_did_save = true
	game.score_was_changed = true
	# Passing is a RESULT, not a formality: below the level's own accuracy the SAME level is played
	# again. It used to advance on completion alone, so every answer could be wrong and the player
	# still moved up.
	var need: int = PolkadotsG.pass_pct_for(level_id)
	var passed: bool = pct_correct >= need
	# A failed level earns nothing — but the player does not see it vanish while the summary is
	# still up. The row saved here has to record the score actually kept, or failing repeatedly
	# would farm the score list; so the kept value is in place just for the save, the screen keeps
	# showing the level that was played, and the rollback lands with the counters when the player
	# presses Continue (see Level.new_game).
	if not passed:
		var earned_this_level: int = game.score
		game.score = $Level.score_at_level_start
		game.save_score([false, false, level_id, avg_time_ms, pct_correct])
		game.score = earned_this_level
		$Level.rollback_score_on_next_level = true
	else:
		game.save_score([false, false, level_id, avg_time_ms, pct_correct])
	MainGlobals.global_level_is_done(passed)
	# (The top level used to skip its card and play on with its counts kept: the count of rounds was already full, so
	# every single answer after the first time through "ended" the level again, 2026-12-24. It ends like any other now.)
	game.need_to_increase_level = passed
	if not MainGlobals.sig_level_done_popup_closed.is_connected(_on_level_done_popup_closed):
		MainGlobals.sig_level_done_popup_closed.connect(_on_level_done_popup_closed)
	# Say what happens next, either way: "80% correct" alone does not tell the player whether they
	# are moving on, which is the only thing they want to know at that moment.
	# Just the number. The threshold is stated in full by the progress line below the table
	# ("You need at least NN% accuracy..."), so "(need NN%)" here said it twice; and on a level the
	# player passed, the bar they cleared is not something they need told.
	var text_add: String = "\n\nAccuracy: %d%%\nAverage time to answer: %s\n\n%s" % [
		pct_correct, GenericGameUtil.secs(avg_time_ms), _progress_line(passed, need, level_id)]
	# `passed` and the level id: this game can END a level without PASSING it, so the card must not
	# say "complete!" over a "you need at least NN%" line.
	game.show_level_done_popup(self, "", "", level_id, text_add, passed)

# What the player gets next, in words.
func _progress_line(passed: bool, need: int, level_id: int) -> String:
	if not passed:
		return "You need at least %d%% accuracy to pass to the next level." % need
	if level_id >= PolkadotsLevelConfig.LEVELS.size():
		return "Level passed. This is the top level: the next one is a step harder."
	return "Level passed. On to level %d." % (level_id + 1)

func _on_level_done_popup_closed() -> void:
	new_game(false)

func _on_level_update_score(delta: int) -> void:
	game.add_score_and_time(delta, 0)
	game.add_correct_or_mistake(1 if delta > 0 else 0, 1 if delta <= 0 else 0)
	$HUD.update_all()

func _score_row_extra(score_row: Array) -> Array:
	var res: Array = []
	if score_row.size() > POS_LEVEL:
		var lvl = score_row[POS_LEVEL]
		res.append(str(int(lvl)) if not lvl is String else lvl)
	if score_row.size() > POS_TIME_MS:
		res.append(str(int(score_row[POS_TIME_MS])))
	return res

func close_help_window() -> void:
	game.pause(false)
	$Level.pause_round(false)
	$Help.hide()

func _on_help_close_help() -> void:
	close_help_window()

func _on_hud_start_game() -> void:
	new_game(true)

func _input(event: InputEvent) -> void:
	if MainGlobals.ignore_keyboard_actions:
		return
	if game.handle_new_board(self, event, Callable(self, "new_game")):
		pass
	elif game.handle_main_menu(self, event, Callable(self, "_on_level_show_main_menu")):
		pass
	elif game.test_open_scores_screen(event, self):
		pass
	elif event.is_action_pressed("help"):
		$Level.pause_round(true)
		$Help.show()
	elif event.is_action_pressed("esc"):
		if $Help.is_visible():
			close_help_window()
	else:
		game.handle_event(event, self)
