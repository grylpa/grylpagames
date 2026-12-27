class_name DelemfpLevelConfig

# Per-level configuration for Headlights.
#
# rounds           : rounds played at this level before it advances. A round is one board; the level
#                    is `rounds` of them.
# num_more_packets : extra packets the courier carries (on top of the setting's num_packets, 3 by default; never more
#                    than there are docks -- one packet per dock)
# docks            : docks on the board (2026-12-05: it was a fixed 7, so the packets stopped growing at level 5)
# board_size       : board width/height in tiles -- a CAP: the board is the screen in 40-unit tiles (17 across), so
#                    past 17 only a tall phone's height grows; odd only (an even size is trimmed back)
#
# These were two formulas in level.gd (`7 + level * 2` and `max(0, min(7, level - 1))`). A formula
# is fine until one level needs to be different, and then it cannot be — the table can.

# THE THEME (2026-11-12), chosen in the main menu (DelemfpG.theme, saved with the settings): the weather and
# the hour the roads lie in. LOOK_DAY the roads as they were; LOOK_NIGHT a dark cool lawn, darker asphalt
# and streetlights casting warm pools (level.gd StreetLamp); LOOK_RAIN an overcast lawn, wet asphalt
# with puddles (scripts/road_ground.gdshader), falling rain and ripples on the roads (level.gd RainFX).
# Random picks one for every board. DelemfpG.look is the CURRENT board's (settled in create_board); pipe.gd,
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
	{"level": 1, "rounds": 5, "num_more_packets": 0, "board_size": 9, "docks": 7},
	{"level": 2, "rounds": 5, "num_more_packets": 1, "board_size": 11, "docks": 7},
	{"level": 3, "rounds": 5, "num_more_packets": 1, "board_size": 13, "docks": 7},
	{"level": 4, "rounds": 5, "num_more_packets": 2, "board_size": 15, "docks": 7},
	{"level": 5, "rounds": 5, "num_more_packets": 2, "board_size": 17, "docks": 7},
	{"level": 6, "rounds": 5, "num_more_packets": 3, "board_size": 19, "docks": 8},
	{"level": 7, "rounds": 5, "num_more_packets": 3, "board_size": 21, "docks": 9},
	{"level": 8, "rounds": 5, "num_more_packets": 4, "board_size": 23, "docks": 10},
	{"level": 9, "rounds": 5, "num_more_packets": 4, "board_size": 25, "docks": 11},
]

# THE TOP LEVEL IS ENDLESS (2026-12-05, every game): each time the last level is passed in a play, the next one is a step
# harder by these rules (GenericGameUtil.endless_cfg: ["mul", factor, limit] or ["add", per step, limit]).
# NO LONGER THAN A PERSON CAN HOLD (2026-12-09; the author: "dont use lists of numbers too long for a person to remember.
# i think 8 is already above STM capabilities"). A truck's order -- the setting's packets (3) plus the level's extra --
# was 11 at level 9 and 14 at the endless top. Digit span is about 7, and held while steering it is less, so an order
# is at most MAX_ORDER; the levels reach it gently (3, 4, 4, 5, 5, 6, 6, 7, 7) and from there the board and its docks grow.
const MAX_ORDER: int = 7
const ENDLESS: Dictionary = {"docks": ["add", 1, 14], "board_size": ["add", 2, 29]}

static func get_level(level_id: int) -> Dictionary:
	for lv: Dictionary in LEVELS:
		if int(lv["level"]) == level_id:
			return lv
	return LEVELS[LEVELS.size() - 1]
