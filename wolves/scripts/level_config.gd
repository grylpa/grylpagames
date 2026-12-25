class_name WolvesLevelConfig

# w,h						: width,height of center compund, if h is omitted, set h == w
# color						: color of center compound
# color_idx					: color index of center compound. use color if this doesn't exist
# compund_fence_interval	: mean time between removing pieces of the inner fence
# sheep_speed				: speed factor 0 to 1
# pct_sheep					: percentage of room area to fill with sheep
# wolves_interval			: mean time between appearance of new wolves, 0 or don't include to not have wolves at all
# dist_to_scare				: board distance for a sheep to get scared from the dog. reasonable values are 2,3
# max_wolves				: leave at 0 to not have a limit
# level_time				: initial time to end level, in seconds, default is 300
# dogs						: how many dogs (1 to 3, default 1); a swipe goes to the one nearest where it starts
# wolf_away_ms				: how long a wolf chased off the farm keeps away before it tries again
# pass_pct					: percentage of the flock that must still be inside at the end of the level.
#							  Below it the SAME level is played again.

const LEVELS: Array = [
	{"level": 1, "w": 7, "color": Color("#77AADD"), "compund_fence_interval": 5000, "farm_fence_interval": 8000, "sheep_speed": 0.2, "pct_sheep": 0.3, 
	"wolves_interval": 5000, "dist_to_scare": 3, "max_wolves": 3, "level_time": 120, "pass_pct": 50, "dogs": 2, "wolf_away_ms": 8000},
	# 2-5 RETUNED INTO AN EVEN CLIMB (2026-12-05): every value moves one way, a step at a time, and every level states its
	# time. Level 2 had wolves half as often as level 1 and ran 300 s; 3-5 fell back to 300 s; level 5 set every
	# interval to 1 s with 80% of the field in sheep and 9 wolves -- a cliff from 4.
	# EASED, FROM THE PLAYER BOT (2026-12-24, bot_players/wolves.gd): it lost nearly the whole flock on every run of 2-5. A
	# chased wolf now keeps away (it came straight back), the pen falls apart more slowly, and 4-5 have a third dog.
	{"level": 2, "w": 9, "h": 9, "color": Color("#EE8866"), "compund_fence_interval": 4900, "farm_fence_interval": 8000, "sheep_speed": 0.22, "pct_sheep": 0.3, 
	"wolves_interval": 5200, "dist_to_scare": 3, "max_wolves": 3, "level_time": 130, "pass_pct": 50, "dogs": 2, "wolf_away_ms": 12000},
	# 3 eased (2026-12-25) to halfway between 2 and what it was (4600, 7600, 0.25, 0.32, 4900, 140 s): it was harder than 4, which has
	# a third dog; an average player never passed it (0 of 16), a sharp one 7 of 16. Now 3 of 5 and 5 of 5.
	{"level": 3, "w": 9, "h": 9, "color": Color("#EEDD88"), "compund_fence_interval": 4800, "farm_fence_interval": 7900, "sheep_speed": 0.23, "pct_sheep": 0.3, 
	"wolves_interval": 5100, "dist_to_scare": 3, "max_wolves": 3, "level_time": 130, "pass_pct": 50, "dogs": 2, "wolf_away_ms": 12000},
	{"level": 4, "w": 9, "h": 9, "color": Color("#332288"), "compund_fence_interval": 4600, "farm_fence_interval": 7600, "sheep_speed": 0.27, "pct_sheep": 0.34, 
	"wolves_interval": 4700, "dist_to_scare": 3, "max_wolves": 4, "level_time": 130, "pass_pct": 50, "dogs": 3, "wolf_away_ms": 12000},
	{"level": 5, "w": 9, "h": 9, "color": Color("#f032e6"), "compund_fence_interval": 4500, "farm_fence_interval": 7500, "sheep_speed": 0.28, "pct_sheep": 0.35, 
	"wolves_interval": 4700, "dist_to_scare": 3, "max_wolves": 4, "level_time": 135, "pass_pct": 45, "dogs": 3, "wolf_away_ms": 12000},
]

# THE TOP LEVEL IS ENDLESS (2026-12-05, every game): each time the last level is passed in a play, the next one is a step
# harder by these rules (GenericGameUtil.endless_cfg: ["mul", factor, limit] or ["add", per step, limit]).
const ENDLESS: Dictionary = {"wolves_interval": ["mul", 0.93, 1800], "max_wolves": ["add", 1, 10], "compund_fence_interval": ["mul", 0.93, 1300], "farm_fence_interval": ["mul", 0.93, 2800], "sheep_speed": ["mul", 1.04, 0.65]}


const DEFAULT_PASS_PCT: int = 60

# Falls back rather than failing, so adding a level without a pass_pct cannot silently make it
# ungated.
static func pass_pct_for(level_id: int) -> int:
	for lv: Dictionary in LEVELS:
		if int(lv["level"]) == level_id:
			return int(lv.get("pass_pct", DEFAULT_PASS_PCT))
	return DEFAULT_PASS_PCT
