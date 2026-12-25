extends Node

@onready var hud = $HUD
var game:GenericGameUtil
var main_menu
var _did_per_level_save: bool = false

const STRIP_PAIR_SHIFT: float = 62.0

func _ready() -> void:
	process_priority = 100
	game = GuidemG.game
	randomize()
	RenderingServer.set_default_clear_color(Color.hex(0x3C5D3EFF))
	GuidemG.load_settings()
	main_menu = game.create_main_menu(self)	
	main_menu.sig_slider_changed.connect(on_menu_slider_changed)
	main_menu.sig_start_game.connect(_on_main_menu_menu_start_game)
	main_menu.add_entry(1, "Level", 1, GuidemLevelConfig.LEVELS.size(), false)
	# the theme: a list (Day, Night, Rain, Random)
	main_menu.add_option_entry(2, "Theme", GuidemLevelConfig.theme_names())
	main_menu.show_all_options(true)        # every option on show, no cog; the scene moves up above them
	main_menu.sig_option_changed.connect(_on_menu_option_changed)
	refresh_menu()
	show_main_menu()
	$Help.set_texts({
		"F":"Faster",
		"L":"sLower",
		"N":"New game",
	})
	$Help.close_help.connect(_on_help_close_help)
	hud.set_game(game)
	# the count is of cars still to park: the engine the board draws (devtools/make_thumbs.py hud_icons)
	hud.set_packets_icon(preload("res://art/engine_icon.png"), 0.2, Color.WHITE)
	hud.show_packets()
	# THE CRASH ALLOWANCE beside it (2026-12-06): crashes the level can still take, under two of the game's cars hitting head-on
	# (crash_icon.gd, Pneumo's crash icon adapted, baked at 64 px and shown at 40, the size of the car beside it). The crash's own cost is now only
	# that and a point: it took 10 s off the clock too, which nobody saw.
	var crash_icon: GDScript = load("res://guidem/scripts/crash_icon.gd")
	hud.set_lives_icon(crash_icon.call("bake"), Vector2.ONE * (40.0 / float(crash_icon.get("ICON_PX"))), Color.WHITE)
	hud.show_tally(func() -> int: return $Level.crashes_left)
	# the two counters share the strip's center in the HUD scene: the cars to park go left of it, the crashes right
	for pair: Array in [["PacketsContainer", -STRIP_PAIR_SHIFT], ["LivesContainer", STRIP_PAIR_SHIFT]]:
		var box: Control = hud.get_node(str(pair[0]))
		box.offset_left += float(pair[1])
		box.offset_right += float(pair[1])
	game.score_for_collision = [-1, 0]
	$Level.sig_crashes_used_up.connect(_on_level_crashes_used_up)
	hud.show()
	game.sig_game_is_done.connect(on_game_is_done)
	game.sig_no_more_packets.connect(on_game_no_more_packets)
	# the Restart button under "Game over": it was connected to nothing here, alone of all the games, and did nothing (2026-12-24)
	hud.start_game.connect(_on_hud_start_game)
	if not $Level.sig_level_is_done.is_connected(_on_level_sig_level_is_done):
		$Level.sig_level_is_done.connect(_on_level_sig_level_is_done)

	game.set_instructions("Valet", 
		"Deliver all the cars to the parking spots\n\n" + 
		"Do not let the cars crash into each other: the number beside the two crashing cars at the top counts the crashes the level can still take, and at 0 the level is lost\n\n" + 
		"Click on any junction to change its door")
	if !game.shown_instructions:
		game.show_instructions(self)
		GuidemG.save_settings()
	game.show_scores_level = true
	game.scores_callback = Callable(self, "add_score_line_vals")
	game.progress_level_pos = 6
	game.sig_level_is_done.connect(_on_game_sig_level_is_done)

	# Teach instead of showing the menu when the player asked for the tutorial from the
	# chooser's "How to play", never on its own (2026-11-22).
	if MainGlobals.take_pending_tutorial("guidem"):
		call_deferred("start_tutorial")

var _tutorial_saved_level: int = -1

# The real level with the real rules, scored by nobody: TutorialRunner puts the game into
# tutorial_mode, which suppresses every write in generic_game_util.gd until the tutorial ends.
func start_tutorial() -> void:
	var tut: Script = load("res://guidem/scripts/tutorial.gd")
	# BEFORE new_game(): new_game() -> game.reset(true) -> convert_ongoing_score_to_permanent(),
	# which would commit and upload the player's unfinished real session.
	game.begin_tutorial()
	# starting_level lives on GuidemG, not the game util, so the snapshot does not cover it.
	_tutorial_saved_level = GuidemG.starting_level
	GuidemG.starting_level = tut.tutorial_level_id()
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
		GuidemG.starting_level = _tutorial_saved_level
		_tutorial_saved_level = -1

func _exit_tree() -> void:
	_restore_tutorial_globals()
# the main menu's poster (main_menu.gd asks the game for one): a grand hotel's forecourt at night, guests' cars parked by the valet
func menu_backdrop() -> Control:
	return preload("res://guidem/scripts/menu_world.gd").new()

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
		$Level.times_to_answer.clear()
	show_level()
	hud.new_game(from_scratch)
	game.reset(from_scratch)
	$Level.new_game(from_scratch)	
	hud.update_all()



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
	GuidemG.save_settings()
	new_game()

func _on_hud_start_game() -> void:
	new_game(true)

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
	if not _wasaborted:
		game.note_level_result(_didwin)      # its pass or fail goes on the record, like any other level's
	_did_per_level_save = true      # going to the menu after this saved the ended level a second time (2026-12-24)
	game.save_score(get_game_score(_didwin, _wasaborted))

func _save_ongoing_score():
	game.save_ongoing_score(get_game_score(false, false))

# the allowance is gone: the level is failed and the play ends, as when the clock runs out
func _on_level_crashes_used_up() -> void:
	hud.update_all()
	game.playing = false
	game.game_is_done(false, false)

func on_game_no_more_packets():
	hud.update_all()

func refresh_menu():
	main_menu.update_val(1, GuidemG.starting_level)
	main_menu.update_option(2, GuidemLevelConfig.theme_index(GuidemG.theme))

func _on_menu_option_changed(id: int, idx: int) -> void:
	if id == 2:
		GuidemG.theme = int(GuidemLevelConfig.THEMES[idx]["look"])
		GuidemG.save_settings()

func on_menu_slider_changed(id, val):
	if id == 1:
		GuidemG.starting_level = roundi(val)
func add_score_line_vals(score_row: Array) -> Array:
	if score_row.size() > 6:
		var val = score_row[6]
		return [str(int(val)) if not val is String else val]
	return []
