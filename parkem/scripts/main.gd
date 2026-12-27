extends Node

@onready var hud = $HUD
var game:GenericGameUtil
var main_menu
var _did_per_level_save: bool = false

func _ready() -> void:
	process_priority = 100
	game = ParkemG.game
	# live docks must not look like the idle orange ones (GenericGameUtil.DOCK_LOOKALIKE_COLOR_IDXS)
	game.skip_color_idxs = GenericGameUtil.DOCK_LOOKALIKE_COLOR_IDXS.duplicate()
	game.score_for_collision = [0, 0]
	# A CAR PARKED PAYS POINTS ONLY, NO SECONDS (2026-12-08, the author: where only the clock ends a level, adding time
	# with the score lets good play stretch the level without end). It added 10 s a car.
	game.score_for_deliver_one = [10, 0]
	# The clock belongs to the LEVEL here, not to the session: running it out is how a level is
	# passed, so it must not be the end of the game (see Level.on_time_over).
	game.game_over_on_time_out = false
	randomize()
	RenderingServer.set_default_clear_color(Color.hex(0x3C5D3EFF))
	ParkemG.load_settings()
	main_menu = game.create_main_menu(self)	
	main_menu.sig_slider_changed.connect(on_menu_slider_changed)
	main_menu.sig_start_game.connect(_on_main_menu_menu_start_game)
	main_menu.add_entry(1, "Level", 1, ParkemLevelConfig.LEVELS.size(), false)
	# the theme: a list (Dungeon, Courtyard, Random)
	main_menu.add_option_entry(2, "Theme", ParkemLevelConfig.theme_names())
	main_menu.show_all_options(false)       # every option on show, no cog; the scene stays put (MOVE_SCENE)
	main_menu.sig_option_changed.connect(_on_menu_option_changed)
	refresh_menu()
	show_main_menu()
	$Help.set_texts({
		"F": "Faster",
		"L": "sLower",
		"N": "New game",
	})
	$Help.close_help.connect(_on_help_close_help)
	hud.set_packets_icon(_creature_head_icon(), 0.25, Color.WHITE)
	hud.set_game(game)
	hud.show_packets()
	hud.show()
	game.sig_game_is_done.connect(on_game_is_done)
	game.sig_level_is_done.connect(_on_game_sig_level_is_done)
	game.sig_no_more_packets.connect(on_game_no_more_packets)	
	$Level.sig_level_is_done.connect(_on_level_sig_level_is_done)

	game.set_instructions("Detour", 
		"Prevent the creatures from reaching their goals\n\n" + 
		"You can do this by causing doors to appear on their way forcing them to " + 
		"change direction")
	if !game.shown_instructions:
		game.show_instructions(self)
		ParkemG.save_settings()		
	_maybe_start_tutorial()
	
# Teach instead of showing the menu when the player asked for the tutorial from the
# chooser's "How to play", never on its own (2026-11-22).
func _maybe_start_tutorial() -> void:
	if MainGlobals.take_pending_tutorial("parkem"):
		call_deferred("start_tutorial")

var _tutorial_saved_level: int = -1

# The real game with the real rules, recorded by nobody: TutorialRunner puts the game into
# tutorial_mode, which suppresses every write in generic_game_util.gd until the tutorial ends.
func start_tutorial() -> void:
	var tut: Script = load("res://parkem/scripts/tutorial.gd")
	# BEFORE new_game(): new_game() -> game.reset(true) -> convert_ongoing_score_to_permanent(),
	# which would commit and upload the player's unfinished real session.
	game.begin_tutorial()
	_tutorial_saved_level = ParkemG.starting_level
	ParkemG.starting_level = tut.tutorial_level_id()
	new_game()
	var runner: TutorialRunner = TutorialRunner.new()
	# Only the creature. The spot and the door are each the SPOTLIGHT's subject on their own step,
	# and the spotlight already outweighs keep_clear 8:1 — listing them here as well just hands the
	# placer three scattered small zones to satisfy at once with a full-width caption, which on a
	# busy board is impossible, so it ends up burying one of them completely.
	runner.keep_clear = [
		func(): return _rect_or_null($Level.tutorial_creature_pos(), 34.0),
	]
	runner.run(self, tut.steps($Level, game), game, Callable(self, "_on_tutorial_done"))

func _rect_or_null(p: Vector2, r: float):
	if p == Vector2.ZERO:
		return null
	return Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0)

func _on_tutorial_done(_completed: bool) -> void:
	_restore_tutorial_globals()
	game.playing = false
	_on_level_show_main_menu()

# Also called from _exit_tree: leaving the game mid-tutorial frees the scene, and the runner's own
# _exit_tree does not invoke this callback, so the stashed level would stay applied.
func _restore_tutorial_globals() -> void:
	if is_instance_valid($Level):
		$Level.tutorial_hold_dispatch = false
		$Level.tutorial_freeze_creatures(false)
	if _tutorial_saved_level >= 0:
		ParkemG.starting_level = _tutorial_saved_level
		_tutorial_saved_level = -1

func _exit_tree() -> void:
	_restore_tutorial_globals()

# the main menu's poster (main_menu.gd asks the game for one): a dungeon corridor, a door swinging shut before each creature reaches the gold
func menu_backdrop() -> Control:
	return preload("res://parkem/scripts/menu_world.gd").new()

func show_main_menu():
	main_menu.show()
	$Level.hide()
	MainGlobals.update_bottom_bar(["help","mute","scores"])

func show_level():
	get_viewport().gui_release_focus()
	$Level.show()
	main_menu.hide()
	MainGlobals.update_bottom_bar("htfs")
		
func new_game(from_scratch=true):
	if from_scratch:
		_did_per_level_save = false
	show_level()
	hud.new_game(from_scratch)
	game.reset(from_scratch)
	$Level.new_game(from_scratch)
	hud.update_all()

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
	ParkemG.save_settings()
	new_game()
	show_level()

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

func _on_hud_start_game() -> void:
	new_game(true)

# a level has ended while the play goes on: its own record (2026-12-24; only the end of a play used to be saved)
func _on_game_sig_level_is_done(_didwin: bool) -> void:
	_did_per_level_save = true
	game.save_score(get_game_score(_didwin, false))

func get_game_score(_didwin, _wasaborted):
	return [_didwin, _wasaborted, $Level.level]

func on_game_is_done(_didwin:bool, _wasaborted:bool):
	if not _wasaborted:
		game.note_level_result(_didwin)      # its pass or fail goes on the record, like any other level's
	_did_per_level_save = true
	game.save_score(get_game_score(_didwin, _wasaborted))

func _save_ongoing_score():
	game.save_ongoing_score(get_game_score(false, false))

# The allowance is spent: one creature too many reached its spot. That is the end of the session,
# not just of the level — there is no way to earn the allowance back.
func on_game_no_more_packets():
	hud.update_all()
	game.playing = false
	game.game_is_done(false, false)

# The counter at the top of the screen counts CREATURES, so it wears a creature's head. It used to
# wear the HUD's default icon, which is the same picture the lives counter uses — so a number
# counting how many more may park read as how many lives the player had left.
func _creature_head_icon() -> Texture2D:
	# the monster head the board draws (scripts/monster_art.gd), as a picture: made by
	# devtools/make_thumbs.py monster_icon
	return preload("res://art/monster_head_icon.png")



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
		game.handle_event(event,self)

func refresh_menu():
	main_menu.update_val(1, ParkemG.starting_level)
	main_menu.update_option(2, ParkemLevelConfig.theme_index(ParkemG.theme))

func _on_menu_option_changed(id: int, idx: int) -> void:
	if id == 2:
		ParkemG.theme = int(ParkemLevelConfig.THEMES[idx]["look"])
		ParkemG.save_settings()

func on_menu_slider_changed(id, val):
	if id == 1:
		ParkemG.starting_level = roundi(val)