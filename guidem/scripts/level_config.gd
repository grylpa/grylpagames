class_name GuidemLevelConfig

# Per-level configuration for Valet.
#
# rounds           : rounds played at this level before it advances (a level is one board)
# board_size       : board width/height in tiles, before the screen caps it. ODD: the roads run on the
#                    even rows and columns, so an odd size ends every side on a row of short stubs
#                    with the docks beyond them. The cap is made odd too (level.gd,
#                    _fit_board_to_screen).
# dispatch_ms      : time between two cars being sent out
# num_more_packets : extra body segments on each car
# max_speed_scale  : each car's speed is picked from 0.8 up to this
# cars_to_park     : cars to park to pass the level (raised 2026-12-06: with 3, cars wandering into docks on their
#                    own passed about half the levels with no one playing -- devtools/bots/REPORT.md)
# allowed_crashes  : the crash allowance shown in the top strip; the crash that brings it to 0 fails the level.
#                    Set from the steering bot (devtools/bot_players/guidem.gd, 2026-12-06): players of three skills
#                    finished every level with the allowance lifted, and each level allows a little more than the
#                    crashes the FAIR one (2 taps a second, looking 4 cells ahead) needed. Checked with crashes
#                    counting: the GOOD one (3 a second, 6 cells) passed 16 of 16 runs of levels 6-9, the fair one
#                    7 of 16 there (every run of 1-5), and doing nothing failed every run of every level.
#
# This table used to be an `if level == n:` ladder in level.gd, with the board size computed
# beside it as 7 + 2 * level. Every level now states its own values.

# THE THEME (2026-11-12), chosen in the main menu (GuidemG.theme, saved with the settings): the weather and
# the hour the roads lie in. LOOK_DAY the roads as they were; LOOK_NIGHT a dark cool lawn, darker asphalt
# and streetlights casting warm pools (level.gd StreetLamp); LOOK_RAIN an overcast lawn, wet asphalt
# with puddles (scripts/road_ground.gdshader), falling rain and ripples on the roads (level.gd RainFX).
# Random picks one for every board. GuidemG.look is the CURRENT board's (settled in create_board); pipe.gd,
# level.gd and the shader read it. A new theme: one more entry here (before Random) and its look there.
const LOOK_DAY: int = 0
const LOOK_NIGHT: int = 1
const LOOK_RAIN: int = 2
const LOOK_RANDOM: int = -1
const DEFAULT_THEME: int = LOOK_RANDOM
const REAL_LOOKS: Array = [LOOK_DAY, LOOK_NIGHT, LOOK_RAIN]
const THEMES: Array = [
	{"look": LOOK_DAY, "name": "Day"},
	{"look": LOOK_NIGHT, "name": "Night"},
	{"look": LOOK_RAIN, "name": "Rain"},
	{"look": LOOK_RANDOM, "name": "Random"},
]

static func theme_names() -> Array:
	var out: Array = []
	for t: Dictionary in THEMES:
		out.append(t["name"])
	return out

static func theme_index(look: int) -> int:
	for i in THEMES.size():
		if int(THEMES[i]["look"]) == look:
			return i
	return 0

const LEVELS: Array = [
	{"level": 1, "rounds": 1, "board_size": 9,  "dispatch_ms": 5000, "num_more_packets": 0, "max_speed_scale": 1.0, "cars_to_park": 5, "allowed_crashes": 3},
	{"level": 2, "rounds": 1, "board_size": 11, "dispatch_ms": 2500, "num_more_packets": 0, "max_speed_scale": 1.5, "cars_to_park": 6, "allowed_crashes": 3},
	{"level": 3, "rounds": 1, "board_size": 13, "dispatch_ms": 3500, "num_more_packets": 1, "max_speed_scale": 2.0, "cars_to_park": 6, "allowed_crashes": 4},
	{"level": 4, "rounds": 1, "board_size": 15, "dispatch_ms": 2500, "num_more_packets": 1, "max_speed_scale": 2.0, "cars_to_park": 7, "allowed_crashes": 4},
	{"level": 5, "rounds": 1, "board_size": 17, "dispatch_ms": 3000, "num_more_packets": 2, "max_speed_scale": 2.0, "cars_to_park": 7, "allowed_crashes": 4},
	{"level": 6, "rounds": 1, "board_size": 19, "dispatch_ms": 3000, "num_more_packets": 3, "max_speed_scale": 3.0, "cars_to_park": 8, "allowed_crashes": 6},
	{"level": 7, "rounds": 1, "board_size": 21, "dispatch_ms": 3000, "num_more_packets": 4, "max_speed_scale": 3.0, "cars_to_park": 8, "allowed_crashes": 7},
	{"level": 8, "rounds": 1, "board_size": 23, "dispatch_ms": 2000, "num_more_packets": 5, "max_speed_scale": 3.0, "cars_to_park": 9, "allowed_crashes": 8},
	{"level": 9, "rounds": 1, "board_size": 25, "dispatch_ms": 2000, "num_more_packets": 6, "max_speed_scale": 4.0, "cars_to_park": 10, "allowed_crashes": 9},
]

# THE TOP LEVEL IS ENDLESS (2026-12-05, every game): each time the last level is passed in a play, the next one is a step
# harder by these rules (GenericGameUtil.endless_cfg: ["mul", factor, limit] or ["add", per step, limit]).
const ENDLESS: Dictionary = {"dispatch_ms": ["mul", 0.94, 1300], "cars_to_park": ["add", 1, 16], "max_speed_scale": ["mul", 1.04, 5.0]}

# Past the last level, the last level.
static func get_level(level_id: int) -> Dictionary:
	for lv: Dictionary in LEVELS:
		if int(lv["level"]) == level_id:
			return lv
	return LEVELS[LEVELS.size() - 1]
