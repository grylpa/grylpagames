extends Node

@onready var hud = $HUD

var game:GenericGameUtil
var main_menu
var _did_per_level_save: bool = false

var sheep_tex: Texture2D = preload("res://wolves/art/sheep_icon.png")

func _ready() -> void:
	game = WolvesG.game
	game.initial_score = 100
	randomize()
	RenderingServer.set_default_clear_color(Color.hex(0x3C5D3EFF))
	WolvesG.load_settings()
	main_menu = game.create_main_menu(self)	
	main_menu.sig_slider_changed.connect(on_menu_slider_changed)
	main_menu.sig_start_game.connect(_on_main_menu_menu_start_game)
	var n_levels = WolvesLevelConfig.LEVELS.size()
	main_menu.add_entry(1, "Level", 1, n_levels, false)
	# main_menu.add_entry(2, "Always move", 0, 1, true)
	refresh_menu()
	show_main_menu()
	$Help.set_texts({
		"F": "Faster",
		"L": "sLower",
		"N": "New game",
	})
	$Help.close_help.connect(_on_help_close_help)
	hud.set_lives_icon(sheep_tex, Vector2(0.27, 0.27), Color(1,1,1,1))
	hud.set_game(game)
	hud.show()
	hud.show_lives()	
	hud.update_all()
	game.game_over_on_time_out = false
	game.sig_game_is_done.connect(on_game_is_done)
	game.sig_add_life.connect(on_add_life)	
	MainGlobals.path_tile_size = game.tile_size                                                                                                                                                                                                                                                 
	MainGlobals.path_screen_offset = game.screen_offset                                                                                                                                                                                                                                         
	MainGlobals.path_board_size = game.board_size      

	game.set_instructions("Wolves", 
		"You are a dog guarding a sheep compound.\n" +
		"The fence of the compound is old and pieces fall off. When they do, the sheep can wander around.\n" +
		"You need to scare them back into the compound\n" +
		"The farm fence may also fail and sheep might wander off forever or wolves might come into the farm and grab sheep\n" +
		"Don't let them!\n\n" +
		_controls_text()
	)
	if !game.shown_instructions:
		game.show_instructions(self)
		WolvesG.save_settings()		
	game.show_scores_level = true
	game.progress_level_pos = 6
	game.scores_callback = Callable(self, "add_score_line_vals")
	game.sig_level_is_done.connect(_on_game_sig_level_is_done)

	# Teach instead of showing the menu when the player asked for the tutorial from the
	# chooser's "How to play", never on its own (2026-11-22).
	if MainGlobals.take_pending_tutorial("wolves"):
		call_deferred("start_tutorial")

# The controls, for the device in hand (2026-11-13): a phone has no keys, so no keys are mentioned.
# Levels 1-3 have two dogs, 4-5 three (2026-12-24).
func _controls_text() -> String:
	if MainGlobals.is_mobile():
		return "Draw a path with your finger and the dog walks along it.\n\n" + \
			"You have two dogs, and three from level 4. A path goes to the dog nearest where you start drawing it."
	return "Draw a path with your mouse, or use the arrow keys. Space stops the dog.\n\n" + \
		"You have two dogs, and three from level 4. A path goes to the dog nearest where you start drawing it. " + \
		"The arrow keys move the dog with the gold outline; Tab passes them to the next dog."

var _tutorial_saved_level: int = -1

# The real level with the real rules, scored by nobody: TutorialRunner puts the game into
# tutorial_mode, which suppresses every write in generic_game_util.gd until the tutorial ends.
func start_tutorial() -> void:
	var tut: Script = load("res://wolves/scripts/tutorial.gd")
	# BEFORE new_game(): new_game() -> game.reset(true) -> convert_ongoing_score_to_permanent(),
	# which would commit and upload the player's unfinished real session.
	game.begin_tutorial()
	# starting_level lives on WolvesG, not the game util, so the snapshot does not cover it.
	_tutorial_saved_level = WolvesG.starting_level
	WolvesG.starting_level = tut.tutorial_level_id()
	new_game()
	var runner: TutorialRunner = TutorialRunner.new()
	runner.run(self, tut.steps($Level, game), game, Callable(self, "_on_tutorial_done"))

func _on_tutorial_done(_completed: bool) -> void:
	_restore_tutorial_globals()
	game.playing = false
	game.level_is_ready = false
	refresh_menu()
	show_main_menu()
	

# Also called from _exit_tree: leaving the game mid-tutorial frees the scene, and the runner's
# own _exit_tree does not invoke this callback — so without it the tutorial's stashed values
# stayed applied to the player's real settings.
func _restore_tutorial_globals() -> void:
	if _tutorial_saved_level >= 0:
		WolvesG.starting_level = _tutorial_saved_level
		_tutorial_saved_level = -1

func _exit_tree() -> void:
	_restore_tutorial_globals()
# the main menu's poster (main_menu.gd asks the game for one): the flock, the dog and the wolves
func menu_backdrop() -> Control:
	return preload("res://wolves/scripts/menu_world.gd").new()

func show_main_menu():
	# the pasture's bells used to ring on over the menu when a level was left part way
	game.stop_sound("ambient")
	game.stop_sound("feet")
	main_menu.show()
	$Level.hide()
	MainGlobals.draw_path_mode = false
	MainGlobals.update_bottom_bar(["help","mute","scores"])

func show_level():
	get_viewport().gui_release_focus()
	$Level.show()
	main_menu.hide()
	MainGlobals.draw_path_mode = true
	MainGlobals.update_bottom_bar(["help","fast","slow","mute"])

func new_game(from_scratch=true):
	if from_scratch:
		_did_per_level_save = false
		$Level.times_to_answer.clear()
	show_level()
	hud.new_game(from_scratch)
	game.reset(from_scratch)
	$Level.new_game(from_scratch)

func _on_level_started_playing() -> void:
	game.playing = true
	hud.restart_time_left_timer()

# THE LEVEL'S MOVES RUN EVERY FRAME (2026-11-13), before the animals move (a parent processes before
# its children): an animal that reaches its cell is given the next one in the same frame. On the 50 ms
# GameTick it waited for the next timeout -- standing up to 50 ms at every cell, then lurching on.
func _process(_delta: float) -> void:
	if game.playing and not game.paused():
		$Level.tick()

func _on_game_tick_timeout() -> void:
	game.tick_game_time()
	if game.time_since_saved_ongoing_score_sec() >= 60:
		_save_ongoing_score()

func _on_level_new_packet_message(text: String, isdispatch: bool) -> void:
	if isdispatch:
		hud.dispatch(text, true)
	else:
		hud.disp(text, true)

func _on_level_pressed_new_game() -> void:
	new_game()

func _on_level_sig_level_is_done(_didwin: bool) -> void:
	if game.playing:
		new_game(false)

func _on_main_menu_menu_start_game(_start_new: bool) -> void:
	WolvesG.save_settings()
	new_game()

func _on_level_show_main_menu() -> void:
	game.playing = false
	show_main_menu()
	if _did_per_level_save:
		game.clear_ongoing_score()
	else:
		_save_ongoing_score()
		game.convert_ongoing_score_to_permanent()

func close_help_window():
	game.pause(false)
	$Help.hide()

func _on_help_close_help() -> void:
	close_help_window()

func _on_level_show_help() -> void:
	if $Help.is_visible():
		close_help_window()
	else:
		$Help.show()

func _on_level_pressed_esc() -> void:
	if $Help.is_visible():
		close_help_window()

func _on_hud_help_button_pressed() -> void:
	$Help.show()

# func _on_level_delivered_one() -> void:
# 	hud.delivered_one()

func _on_level_collision() -> void:
	hud.collided()

func _on_level_update_score(_score_add:int):
	hud.add_score_and_time(_score_add, 0)

func _on_hud_start_game() -> void:
	new_game(true)

func _on_game_sig_level_is_done(_didwin: bool) -> void:
	_did_per_level_save = true
	game.save_score(get_game_score(_didwin, false))
	# Each level's record holds that level's times only (the list was a rolling 20 across levels and plays).
	$Level.times_to_answer.clear()

func get_game_score(_didwin, _wasaborted):
	# Keep the WHOLE distribution, not just its mean: spread and drift are what move first.
	# The interval from a sheep getting out to the player barking it back — the one measurement a
	# vigilance game is about. `times_to_answer` was declared and never filled, so this used to
	# record rt_n = 0 and nothing else.
	game.record_times($Level.times_to_answer, "rt")
	# The flock share IS the level's own pass mark, so it is the accuracy of a session here.
	# Without it this game returned three values, none of them a measurement, and was the one
	# game in the app whose Summary tab was empty.
	#
	# As a NAMED metric, not the positional column: pct_correct sits at index 4 and rt_mean at 3,
	# so filling it positionally would mean writing a response time this game does not have, and
	# a Speed row reading 0 ms is worse than no Speed row.
	game.record_metric("pct_correct", $Level.pct_flock_kept_now())
	return [_didwin, _wasaborted, $Level.level]

func add_score_line_vals(score_row: Array) -> Array:
	if score_row.size() > 6:
		var val = score_row[6]
		return [str(int(val)) if not val is String else val]
	return []

func on_game_is_done(_didwin:bool, _wasaborted:bool):
	_did_per_level_save = true      # going to the menu after this saved the ended level a second time (2026-12-24)
	game.save_score(get_game_score(_didwin, _wasaborted))

func _save_ongoing_score():
	game.save_ongoing_score(get_game_score(false, false))

func on_add_life():
	hud.add_life()

func _input(event) -> void:
	if MainGlobals.ignore_keyboard_actions:
		return
	if game.handle_new_board(self, event, new_game):
		pass
	elif game.handle_main_menu(self, event, _on_level_show_main_menu):
		pass
	elif event.is_action_pressed("help"):
		_on_level_show_help()
	elif event.is_action_pressed("esc"):
		_on_level_pressed_esc()
	else:
		game.handle_event(event,$Level)

func refresh_menu():
	main_menu.update_val(1, WolvesG.starting_level)
	# main_menu.update_val(2, 1 if WolvesG.always_moving else 0)

func on_menu_slider_changed(id, val):
	if id == 1:
		WolvesG.starting_level = roundi(val)
		WolvesG.save_settings()
	# elif id == 2:
	# 	WolvesG.always_moving = roundi(val)
	# 	WolvesG.save_settings()
	