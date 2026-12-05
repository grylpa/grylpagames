class_name TaxiLevelConfig

# Per-level configuration for Taxi. Every value a level uses is HERE (2026-12-05): the difficulty used to live in
# level.gd's increase_difficulty() while this table said only "1 round", and the taxi count was set at level 1 and then
# grown by one per pass, so a level started from the menu could get a different fleet than the same level reached by
# playing up to it.
# rounds       : how many rounds at this level before advancing
# board_size   : the board's side in tiles (odd); a phone takes 10 off the width and 6 off the height
# max_board    : the largest side the board may grow to
# dispatch_ms  : time between new passengers
# num_taxis    : the fleet at this level

const LEVELS: Array = [
	{"level": 1, "rounds": 1, "board_size": 21, "max_board": 31, "dispatch_ms": 5000, "num_taxis": 4},
	{"level": 2, "rounds": 1, "board_size": 23, "max_board": 33, "dispatch_ms": 2500, "num_taxis": 5},
	{"level": 3, "rounds": 1, "board_size": 25, "max_board": 35, "dispatch_ms": 3500, "num_taxis": 6},
	{"level": 4, "rounds": 1, "board_size": 27, "max_board": 37, "dispatch_ms": 2500, "num_taxis": 7},
	{"level": 5, "rounds": 1, "board_size": 29, "max_board": 39, "dispatch_ms": 3000, "num_taxis": 8},
	{"level": 6, "rounds": 1, "board_size": 31, "max_board": 41, "dispatch_ms": 3000, "num_taxis": 9},
	{"level": 7, "rounds": 1, "board_size": 31, "max_board": 43, "dispatch_ms": 3000, "num_taxis": 10},
	{"level": 8, "rounds": 1, "board_size": 31, "max_board": 45, "dispatch_ms": 2000, "num_taxis": 11},
	{"level": 9, "rounds": 1, "board_size": 31, "max_board": 47, "dispatch_ms": 2000, "num_taxis": 12},
]

# THE TOP LEVEL IS ENDLESS (2026-12-05, every game): each time the last level is passed in a play, the next one is a step
# harder by these rules (GenericGameUtil.endless_cfg: ["mul", factor, limit] or ["add", per step, limit]).
const ENDLESS: Dictionary = {"dispatch_ms": ["mul", 0.94, 1300]}

static func get_level(level_id: int) -> Dictionary:
	for lv: Dictionary in LEVELS:
		if int(lv["level"]) == level_id:
			return lv
	return LEVELS[LEVELS.size() - 1]
