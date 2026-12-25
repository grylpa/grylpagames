extends Node

@onready var hud = $HUD

var game:GenericGameUtil
var main_menu
var _did_per_level_save: bool = false

func _ready() -> void:
	process_priority = 100
	game = MmmG.game
	game.initial_score = 100
	# NO SESSION CLOCK (2026-11-16): walking the castle is not timed -- the time that matters is how long a
	# question on the map takes, and that has its own adaptive bar (level.gd ANSWER_*). The clock only cut
	# sessions short at a random moment.
	game.uses_session_clock = false
	randomize()
	# the great hall's near-black, not the old lawn's green: wherever the view reaches past the hall's
	# drawn rect, it must not show as a green strip
	RenderingServer.set_default_clear_color(Color(0.035, 0.04, 0.055))
	MmmG.load_settings()
	main_menu = game.create_main_menu(self)	
	main_menu.sig_slider_changed.connect(on_menu_slider_changed)
	main_menu.sig_start_game.connect(_on_main_menu_menu_start_game)
	main_menu.add_entry(1, "Level", 1, MmmLevelConfig.LEVELS.size(), false)
	refresh_menu()
	show_main_menu()
	$Help.set_texts({
		"F": "Faster",
		"L": "sLower",
		"N": "New game",
	})
	$Help.close_help.connect(_on_help_close_help)
	hud.set_game(game)
	hud.show()
	hud.show_corrects_mistakes()	
	hud.update_all()
	game.sig_game_is_done.connect(on_game_is_done)
	game.sig_add_life.connect(on_add_life)

	game.set_instructions("Mind Palace", 
		"Your castle is your mind palace: keep it in your head, and what is in each room.\n\n" +
		"Every room has a vault with an object inside. Walk into a vault to open it and see what it holds. You can walk into it again later to look again.\n\n" +
		"When every vault is opened, you see the castle from above as a plain map, every room the same gray. For each object, tap the room it was in before its time bar runs out. A wrong room, or a bar run out, costs a point.\n\n" +
		"Bombs and enemies end the round if they touch you."
	)
	if !game.shown_instructions:
		game.show_instructions(self)
		MmmG.save_settings()		
	game.show_scores_level = true
	game.scores_callback = Callable(self, "add_score_line_vals")
	game.progress_level_pos = 6
	game.sig_level_is_done.connect(_on_game_sig_level_is_done)
	game.progress_time_pos = 7

	# Teach instead of showing the menu when the player asked for the tutorial from the
	# chooser's "How to play", never on its own (2026-11-22).
	if MainGlobals.take_pending_tutorial("mmm"):
		call_deferred("start_tutorial")

var _tutorial_saved_level: int = -1

# The real game with the real rules, recorded by nobody: TutorialRunner puts the game into
# tutorial_mode, which suppresses every write in generic_game_util.gd until the tutorial ends.
func start_tutorial() -> void:
	var tut: Script = load("res://mmm/scripts/tutorial.gd")
	# BEFORE new_game(): new_game() -> game.reset(true) -> convert_ongoing_score_to_permanent(),
	# which would commit and upload the player's unfinished real session.
	game.begin_tutorial()
	# starting_level lives on MmmG, not the game util, so the snapshot does not cover it.
	_tutorial_saved_level = MmmG.starting_level
	MmmG.starting_level = tut.tutorial_level_id()
	new_game()
	var runner: TutorialRunner = TutorialRunner.new()
	# The caption must not cover the pedestal being talked about (wherever the castle put it). NOT whole
	# rooms: a room is most of the screen, and listing it just forces the least-bad overlap anyway.
	runner.keep_clear = [
		func(): return _rect_or_null($Level.tutorial_pedestal_here_rect()),
		func(): return _rect_or_null($Level.tutorial_cards_rect()),
	]
	runner.run(self, tut.steps($Level, game), game, Callable(self, "_on_tutorial_done"))

func _rect_or_null(r: Rect2) -> Variant:
	if r.size.x > 0.0 and r.size.y > 0.0:
		return r
	return null

func _on_tutorial_done(_completed: bool) -> void:
	_restore_tutorial_globals()
	game.playing = false
	show_main_menu()

# Also called from _exit_tree: leaving the game mid-tutorial frees the scene, and the runner's own
# _exit_tree does not invoke this callback, so the stashed level would stay applied.
func _restore_tutorial_globals() -> void:
	$Level.tutorial_no_movers = false
	if _tutorial_saved_level >= 0:
		MmmG.starting_level = _tutorial_saved_level
		_tutorial_saved_level = -1

func _exit_tree() -> void:
	_restore_tutorial_globals()
	# MainGlobals.path_tile_size = game.tile_size                                                                                                                                                                                                                                                 
	# MainGlobals.path_screen_offset = game.screen_offset                                                                                                                                                                                                                                         
	# MainGlobals.path_board_size = game.board_size      
	
# the main menu's poster (main_menu.gd asks the game for one): the palace floating in the night, its windows lit in turn
func menu_backdrop() -> Control:
	return preload("res://mmm/scripts/menu_world.gd").new()

func show_main_menu():
	game.stop_sound("motor")
	game.stop_sound("feet")
	game.stop_sound("fuse")
	game.stop_sound("enemy")
	main_menu.show()
	$Level.hide()
	MainGlobals.update_bottom_bar(["help","mute","scores"])
	# MainGlobals.draw_path_mode = false

func show_level():
	get_viewport().gui_release_focus()
	$Level.show()
	main_menu.hide()
	MainGlobals.update_bottom_bar(["help","fast","slow","mute"])
	# MainGlobals.draw_path_mode = true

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

# THE LEVEL'S MOVES RUN EVERY FRAME (2026-12-06; Gorilla's fix): on the 50 ms GameTick a step that ended between two
# ticks waited for the next, a held frame at every cell. And AFTER the actors' own updates (process_priority, in
# _ready): a step ends in the actor's _process, and with the level first the next began a frame late. The timer only
# keeps the game clock and the saves now.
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
	MmmG.save_settings()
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

func _on_level_delivered_one() -> void:
	hud.delivered_one()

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
	game.record_times($Level.times_to_answer, "rt")
	return [_didwin, _wasaborted, $Level.level, $Level.mean_time_to_answer_ms()]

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
	main_menu.update_val(1, MmmG.starting_level)

func on_menu_slider_changed(id, val):
	if id == 1:
		MmmG.starting_level = roundi(val)
		MmmG.save_settings()

func add_score_line_vals(score_row: Array) -> Array:
	if score_row.size() > 6:
		var val = score_row[6]
		return [str(int(val)) if not val is String else val]
	return []
