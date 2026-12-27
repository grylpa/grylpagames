extends Node

@onready var hud = $HUD
var game:GenericGameUtil
var main_menu
var _did_per_level_save: bool = false


func _ready() -> void:
	game = PneumoG.game
	# Palette index 10 (#004d33, deep yellowish green) sits almost on top of this game's own
	# background (measured rgb 0.00,0.30,0.20 against 0.00,0.32,0.11 -- a distance of 0.17 when
	# the next nearest color is 0.88), so a capsule wearing it is nearly invisible.
	game.skip_color_idxs = [10] + GenericGameUtil.DOCK_LOOKALIKE_COLOR_IDXS
	# The clock belongs to the LEVEL here, not to the session: running it out is how a level is
	# passed, so it must not be the end of the game (see Level.on_time_over).
	game.game_over_on_time_out = false
	# A DELIVERY PAYS POINTS ONLY, A CRASH COSTS A POINT ONLY -- NO SECONDS EITHER WAY (2026-12-08, the author: level 1 "just
	# never ends that way"). The shared default adds 10 s a delivery: the level's clock is its length, and a player landing
	# a capsule every 10 s kept it from ever running down. (A crash already costs one of the allowed crashes.)
	game.score_for_deliver_one = [10, 0]
	game.score_for_collision = [-1, 0]
	randomize()
	RenderingServer.set_default_clear_color(Color.hex(0x3C5D3EFF))
	PneumoG.load_settings()
	main_menu = game.create_main_menu(self)	
	main_menu.sig_slider_changed.connect(on_menu_slider_changed)
	main_menu.sig_start_game.connect(_on_main_menu_menu_start_game)
	main_menu.add_entry(1, "Level", 1, PneumoLevelConfig.LEVELS.size(), false)
	refresh_menu()
	show_main_menu()
	$Help.set_texts({
		"F": "Faster",
		"L": "sLower",
		"N": "New game",
	})
	$Help.close_help.connect(_on_help_close_help)
	# The counter at the top of the screen counts CRASHES the player may still afford, so it wears
	# two of this game's own capsules hitting each other — built from the board's body sprite, see
	# pneumo/scripts/collision_icon.gd. A single tube there said "deliveries", which is not what the
	# number means, and a bomb read as a hazard sitting on the board.
	#
	# White modulate: the icon is real sprite art, and the HUD's yellow tint turns it to mud.
	hud.set_packets_icon(PneumoCollisionIcon.make(
		game.color_by_index(6), game.color_by_index(7)), 0.5, Color.WHITE)
	hud.set_game(game)
	hud.show_packets()
	hud.show()
	game.sig_game_is_done.connect(on_game_is_done)
	game.sig_level_is_done.connect(_on_game_sig_level_is_done)
	game.sig_no_more_packets.connect(on_game_no_more_packets)	
	$Level.sig_level_is_done.connect(_on_level_sig_level_is_done)

	game.set_instructions("Air Tubes",
		"Capsules ride the air tubes by themselves. Tap a door to turn it and send each capsule to the gate of its own color.\n\n" +
		"A door opens again once a capsule has turned at it.\n\n" +
		"A new capsule waits a few seconds in its gate. Tap its gate, the gate it is going to, or the capsule itself to send it off at once.\n\n" +
		"Keep the capsules from crashing into each other.")
	if !game.shown_instructions:
		game.show_instructions(self)
		PneumoG.save_settings()	
	_maybe_start_tutorial()

# Teach instead of showing the menu when the player asked for the tutorial from the
# chooser's "How to play", never on its own (2026-11-22).
func _maybe_start_tutorial() -> void:
	if MainGlobals.take_pending_tutorial("pneumo"):
		call_deferred("start_tutorial")

var _tutorial_saved_level: int = -1

# The real game with the real rules, recorded by nobody: TutorialRunner puts the game into
# tutorial_mode, which suppresses every write in generic_game_util.gd until the tutorial ends.
func start_tutorial() -> void:
	var tut: Script = load("res://pneumo/scripts/tutorial.gd")
	# BEFORE new_game(): new_game() -> game.reset(true) -> convert_ongoing_score_to_permanent(),
	# which would commit and upload the player's unfinished real session.
	game.begin_tutorial()
	_tutorial_saved_level = PneumoG.starting_level
	PneumoG.starting_level = tut.tutorial_level_id()
	new_game()
	var runner: TutorialRunner = TutorialRunner.new()
	# The caption must stay off the capsule, its receiver and the door being pointed at.
	runner.keep_clear = [
		func(): return _rect_or_null($Level.tutorial_capsule_pos(), 34.0),
		func(): return _rect_or_null($Level.tutorial_receiver_pos(), 30.0),
		func(): return _rect_or_null($Level.tutorial_next_door_pos(), 30.0),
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
		$Level.tutorial_freeze_capsules(false)
	if _tutorial_saved_level >= 0:
		PneumoG.starting_level = _tutorial_saved_level
		_tutorial_saved_level = -1

func _exit_tree() -> void:
	_restore_tutorial_globals()

# the main menu's poster (main_menu.gd asks the game for one): the pneumatic post room: glass tubes, a junction's dial, capsules to their receivers
func menu_backdrop() -> Control:
	return preload("res://pneumo/scripts/menu_world.gd").new()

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

func _on_game_tick_timeout() -> void:
	game.tick_game_time()
	# (the capsules move themselves every frame, agent.gd: the level has nothing to hand out on this tick)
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
	PneumoG.save_settings()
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

# The crash allowance is spent. That is the end of the session, not just of the level — there is
# no way to earn the allowance back.
func on_game_no_more_packets():
	hud.update_all()
	game.playing = false
	game.game_is_done(false, false)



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
	main_menu.update_val(1, PneumoG.starting_level)

func on_menu_slider_changed(id, val):
	if id == 1:
		PneumoG.starting_level = roundi(val)