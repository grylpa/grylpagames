extends Node

var starting_level: int = 1
var card_move_speed: float = 200.0  # base px/s; scaled per level by speed_scale from config

var game: GenericGameUtil = GenericGameUtil.new("Moving Cards", "movingcards", 0, 5, 0)

# Which of the nine backs (card_art.gd HUES) each card id wears: shuffled once a play, so a color is never the same
# number from one play to the next (the old nine back pictures were shuffled the same way).
var back_order: Array = [0, 1, 2, 3, 4, 5, 6, 7, 8]

# `from_scratch`: a new play (it was never said, so every play carried the same `times_run` and the first record had no
# playing time, 2026-12-24)
func reset(from_scratch: bool = false) -> void:
	back_order.shuffle()
	game.reset(from_scratch)

func init_globals() -> void:
	game.tile_size = 88
	# No session clock: nothing in this game calls restart_time_left_timer(), so the countdown
	# would sit frozen at its starting value in the HUD and on every summary card.
	game.uses_session_clock = false
	reset()
	game.init_sizes()

func px_to_board(p: Vector2) -> Vector2i:
	return Vector2i((p - game.get_viewport_center()) / game.tile_size)

func board_to_px(p: Vector2) -> Vector2:
	return Vector2(p) * game.tile_size + game.get_viewport_center()

func save_settings() -> void:
	game.save_settings([starting_level])

func load_settings() -> void:
	var settings: Array = game.read_settings()
	if settings.size() > 0:
		starting_level = settings[0]
