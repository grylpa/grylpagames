extends Node

# NIGHT WIRE (was Typit until 2026-12-05; folder, autoload and save key stay `typit`). A night telegraph office:
# each telegram is typed out on the office's keyboard and sent before its train leaves. A level is a pace in words
# a minute; the keyboard's size is a setting.

var game: GenericGameUtil
var main_menu
var _did_per_level_save: bool = false

const OPT_LEVEL: int = 1
const OPT_KEYS: int = 2

func _ready() -> void:
	game = TypitG.game
	TypitG.load_settings()
	main_menu = game.create_main_menu(self)
	# a laid-back lo-fi beat while the board is up (devtools/make_ambient_sounds.py); stopped at the menu
	game.add_sound(self, "ambient", preload("res://art/sounds/typit_ambient.ogg"), true)
	game.set_sound_volume("ambient", -6.0)

	main_menu.sig_start_game.connect(_on_main_menu_start_game)
	main_menu.sig_slider_changed.connect(_on_menu_slider_changed)
	main_menu.sig_option_changed.connect(_on_menu_option_changed)
	main_menu.add_entry(OPT_LEVEL, "Level", 1, TypitG.num_levels(), false)
	# the keyboard's size: a setting (it was the level, 2026-12-05), its row ALWAYS on show under the level's -- no cog
	main_menu.add_option_entry(OPT_KEYS, "Keyboard", TypitG.key_size_names())
	# the poster is LIFTED (by half the Keyboard row, menu_world.gd set_scene_lift): left in place, the line being
	# typed at the roller sat under the Level row; lifted the whole height, the page covered the pitch line
	main_menu.show_all_options(true)
	refresh_menu()
	show_main_menu()

	$Help.set_texts({"N": "New game"})
	$Help.close_help.connect(_on_help_close)

	game.set_instructions("Night Wire",
		"You work the night shift at the wire office. Each telegram comes in on a strip of tape at the top of " +
		"the form: type it out on the keyboard, then press Send.\n\n" +
		"The clock on the wall shows how long until its train leaves. If the train goes first, the telegram goes " +
		"with what you typed so far, and the next one comes in.\n\n" +
		"A wrong key leaves an ink blot. Fix it with the back key, or send it as it is.\n\n" +
		"A telegram passes when it goes before its train with hardly a letter wrong: one in twenty at most. " +
		"Pass five of the six and the level is yours.\n\n" +
		"Each level asks for a faster pace, and its telegrams grow: longer words, then capitals, then numbers.\n\n" +
		"Typing on a phone's screen is a skill of its own: the keys are small, there is nothing to feel under " +
		"your fingers, and your eyes have to stay on the words while your fingers find the keys.",
		34 if MainGlobals.is_mobile() else 20)
	if not game.shown_instructions:
		game.show_instructions(self)
		TypitG.save_settings()

	main_menu.show_continue_and_start_new(false)
	# Score = words a minute: the "Score" chart tab shows the pace over time
	game.progress_score_label = "Words a minute"
	# This game's save array is not the generic shape, so its columns are named here;
	# otherwise the defaults would file each value under the wrong name.
	game.score_columns = ["level", "correct_chars", "total_chars", "mistakes", "wpm", "dist_pct", "mistake_rate",
		"first_time_pct", "late", "key_size"]
	game.show_scores_level = true
	game.show_scores_time = false
	game.progress_level_pos = 4
	# Chart metric 1 (Time tab): how far off a key's center you tap, % -- [9] = dist_pct
	game.progress_time_pos = 9
	game.progress_time_label = "Off center"
	game.progress_time_format = "%d%%"
	# Chart metric 2 (Pct tab): wrong keys % -- [10] = mistake_rate
	game.progress_pct_pos = 10
	game.progress_pct_label = "Wrong keys"
	game.progress_pct_low_is_better = true
	game.progress_pct_format = "%d%%"

	game.scores_callback = func(row: Array) -> Array:
		if row.size() <= 7:
			return []
		return [str(int(row[5])), str(int(row[7]))]

	# Custom scores scene = standard scores_list + a Keys tab (inherited scene).
	# Set as game.scores_scene so the normal scores-button path opens exactly one screen.
	game.scores_scene = load("res://typit/scenes/typit_scores.tscn")

	$Level.sig_level_saved.connect(_on_level_saved)
	$Level.sig_show_main_menu.connect(_on_level_show_main_menu)

# the main menu's poster (main_menu.gd asks the game for one): a typewriter on a desk at night, a telegram being typed
func menu_backdrop() -> Control:
	return preload("res://typit/scripts/menu_world.gd").new()

func show_main_menu() -> void:
	game.stop_sound("ambient")
	main_menu.show_continue_and_start_new(false)
	main_menu.show()
	$Level.hide()
	$Level.call("stop")
	MainGlobals.update_bottom_bar(["help", "mute", "scores"])
	MainGlobals.add_action_button(null)

func show_level() -> void:
	game.play_sound("ambient", false)
	get_viewport().gui_release_focus()
	$Level.show()
	main_menu.hide()
	MainGlobals.update_bottom_bar(["menu", "mute"])
	MainGlobals.add_action_button(null)

func new_game() -> void:
	_did_per_level_save = false
	game.reset(true)
	show_level()
	$Level.new_game()

func _on_level_saved() -> void:
	_did_per_level_save = true

func _on_level_show_main_menu() -> void:
	game.playing = false
	show_main_menu()
	if _did_per_level_save:
		game.clear_ongoing_score()
	else:
		game.convert_ongoing_score_to_permanent()

func _on_main_menu_start_game(_start_new: bool) -> void:
	TypitG.save_settings()
	new_game()

func refresh_menu() -> void:
	main_menu.update_val(OPT_LEVEL, TypitG.selected_level)
	main_menu.update_option(OPT_KEYS, TypitG.key_size)

func _on_menu_slider_changed(id: int, val: float) -> void:
	if id == OPT_LEVEL:
		TypitG.selected_level = roundi(val)
	refresh_menu()
	TypitG.save_settings()

func _on_menu_option_changed(id: int, idx: int) -> void:
	if id == OPT_KEYS:
		TypitG.key_size = clampi(idx, 0, TypitG.num_key_sizes() - 1)
		TypitG.save_settings()

func _on_help_close() -> void:
	game.pause(false)
	$Help.hide()

func _input(event: InputEvent) -> void:
	if MainGlobals.ignore_keyboard_actions:
		return
	if game.handle_main_menu(self, event, _on_level_show_main_menu):
		pass
	elif event.is_action_pressed("help"):
		$Help.show()
	elif event.is_action_pressed("esc"):
		if $Help.is_visible():
			_on_help_close()
	elif event.is_action_pressed("new_board"):
		# During a tutorial this restarts the LESSON — new_game() alone would rebuild the board
		# under the running coach and wedge it. See GenericGameUtil.restart_tutorial().
		if not game.restart_tutorial():
			new_game()
	elif event.is_action_pressed("lost_focus"):
		game.in_focus = false
	elif event.is_action_pressed("resumed_focus"):
		game.in_focus = true
	else:
		game.handle_event(event, self)
