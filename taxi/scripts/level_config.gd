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
# idle_tank    : how many times longer a STANDING taxi's tank lasts than TaxiG.time_to_empty_fuel_tank_on_idle_sec (a minute)
#
# A GENTLER CLIMB (2026-12-25): every taxi stood its tank empty in a minute, so each one the fleet grew by was one more trip to
# the pump a minute, and a player giving an order every two seconds passed level 1 and nothing after it (0 of 32 plays on 2-9). The
# pump trips a minute now stay about level (num_taxis / idle_tank: 4 at level 1, about 3 after it; they were 4 to 12), and the passengers come faster
# at every level (level 2 sent them faster than 3 to 7).

const LEVELS: Array = [
	{"level": 1, "rounds": 1, "board_size": 21, "max_board": 31, "dispatch_ms": 5000, "num_taxis": 4, "idle_tank": 1.0},
	{"level": 2, "rounds": 1, "board_size": 23, "max_board": 33, "dispatch_ms": 4200, "num_taxis": 5, "idle_tank": 1.4},
	{"level": 3, "rounds": 1, "board_size": 25, "max_board": 35, "dispatch_ms": 3800, "num_taxis": 6, "idle_tank": 2.0},
	{"level": 4, "rounds": 1, "board_size": 27, "max_board": 37, "dispatch_ms": 3500, "num_taxis": 7, "idle_tank": 2.2},
	{"level": 5, "rounds": 1, "board_size": 29, "max_board": 39, "dispatch_ms": 3200, "num_taxis": 8, "idle_tank": 2.6},
	{"level": 6, "rounds": 1, "board_size": 31, "max_board": 41, "dispatch_ms": 3000, "num_taxis": 9, "idle_tank": 3.3},
	{"level": 7, "rounds": 1, "board_size": 31, "max_board": 43, "dispatch_ms": 2800, "num_taxis": 10, "idle_tank": 3.5},
	{"level": 8, "rounds": 1, "board_size": 31, "max_board": 45, "dispatch_ms": 2400, "num_taxis": 11, "idle_tank": 4.0},
	{"level": 9, "rounds": 1, "board_size": 31, "max_board": 47, "dispatch_ms": 2000, "num_taxis": 12, "idle_tank": 4.4},
]

# THE TOP LEVEL IS ENDLESS (2026-12-05, every game): each time the last level is passed in a play, the next one is a step
# harder by these rules (GenericGameUtil.endless_cfg: ["mul", factor, limit] or ["add", per step, limit]).
const ENDLESS: Dictionary = {"dispatch_ms": ["mul", 0.94, 1300]}

static func get_level(level_id: int) -> Dictionary:
	for lv: Dictionary in LEVELS:
		if int(lv["level"]) == level_id:
			return lv
	return LEVELS[LEVELS.size() - 1]
