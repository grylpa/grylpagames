class_name LightsoutLevelConfig

# Per-level configuration for Lightsout.
# rounds: how many rounds at this level before it is judged
# pass_pct: share of those rounds that must be WON to move on. Below it the SAME level is played
#   again. A level is a fixed number of rounds, so only some percentages exist: out of 3 the rungs
#   are 0, 33, 66 and 100. 60 lands exactly on 2 of 3. Recheck it whenever "rounds" changes.
# board_size: width and height of the board (square)
# num_bombs: number of bomb agents to add

# THE BOARD'S THEME (2026-11-12), chosen in the main menu (LightsG.theme, saved with the settings):
# LOOK_GARDEN a garden at night (flagstone paths, a moonlit lawn, garden lamps), LOOK_MINE a coal mine
# (packed-earth tunnels through rock with coal seams, flickering lanterns). level.gd, pipe.gd,
# empty_space.gd and garden_path.gdshader read LightsG.look -- the look the CURRENT board is drawn in,
# settled as it is built (LightsG.settle_look): the chosen theme, or for RANDOM one of the real ones at
# random, a new pick for every board. THEMES is the menu's list, in its order; a new theme is one more
# entry here (before Random) and its look in those four, and REAL_LOOKS gets it too.
const LOOK_GARDEN: int = 0
const LOOK_MINE: int = 1
const LOOK_RANDOM: int = -1
const DEFAULT_THEME: int = LOOK_RANDOM      # (Random since 2026-11-12; it was the mine)
const REAL_LOOKS: Array = [LOOK_MINE, LOOK_GARDEN]
const THEMES: Array = [
	{"look": LOOK_MINE, "name": "Coal mine"},
	{"look": LOOK_GARDEN, "name": "Night garden"},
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
	{"level": 1, "rounds": 3, "pass_pct": 60, "board_size": 9,  "num_bombs": 2, "dispatch_ms": 5000},
	{"level": 2, "rounds": 3, "pass_pct": 60, "board_size": 11, "num_bombs": 4, "dispatch_ms": 2500},
	{"level": 3, "rounds": 3, "pass_pct": 60, "board_size": 13, "num_bombs": 5, "dispatch_ms": 3500},
	{"level": 4, "rounds": 3, "pass_pct": 60, "board_size": 15, "num_bombs": 7, "dispatch_ms": 2500},
	# 5 put in between (2026-12-05): board 15 -> 23 and bombs 7 -> 11 in one step was a cliff. The old 5 is now 6.
	{"level": 5, "rounds": 3, "pass_pct": 60, "board_size": 19, "num_bombs": 9,  "dispatch_ms": 2250},
	{"level": 6, "rounds": 3, "pass_pct": 60, "board_size": 23, "num_bombs": 11, "dispatch_ms": 2000},
]

# THE TOP LEVEL IS ENDLESS (2026-12-05, every game): each time the last level is passed in a play, the next one is a step
# harder by these rules (GenericGameUtil.endless_cfg: ["mul", factor, limit] or ["add", per step, limit]).
const ENDLESS: Dictionary = {"num_bombs": ["add", 1, 15], "dispatch_ms": ["mul", 0.94, 1300]}

const DEFAULT_PASS_PCT: int = 60

# Falls back rather than failing, so adding a level without a pass_pct cannot silently make it
# ungated.
static func pass_pct_for(level_id: int) -> int:
	for lv: Dictionary in LEVELS:
		if int(lv["level"]) == level_id:
			return int(lv.get("pass_pct", DEFAULT_PASS_PCT))
	return DEFAULT_PASS_PCT
