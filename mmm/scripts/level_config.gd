class_name MmmLevelConfig

# Per-level configuration for Mmm.
# rounds: how many rounds at this level before it is judged
# pass_pct: share of those rounds that must be WON to move on. Below it the SAME level is played
#   again. A level is a fixed number of rounds, so only some percentages exist: out of 3 the rungs
#   are 0, 33, 66 and 100. 60 lands exactly on 2 of 3. Recheck it whenever "rounds" changes.

# wrong_ok: wrong answers (a wrong room, or a bar run out) a round may have and still be won (2026-12-25). It took NONE, so every
#   room added was one more chance to lose the round: someone right 8 times in 10 won level 1 seven times in ten, level 3 four,
#   level 6 one, and 9 to 12 never. One now, two from level 7 (nine rooms and up). Level 1 still
#   takes none: with three rooms, someone who only guessed would pass it half the time.

# THE MAP'S HELP, withdrawn level by level (2026-11-16). On level 1 the map helps as much as it can; from
# there each kind of help goes in turn, so the castle in the player's head has to carry more:
#   reveal_wrong  a wrong room shows what is really in it ("That's the teacup"). Off from level 2: the
#                 reveal told the player where ANOTHER object was, answering a later question for them.
#                 OFF ON EVERY LEVEL since 2026-12-09 (the author: "don't tell me what's actually in the place i
#                 clicked") -- a wrong room says "Not there"; the flag stays for the table's shape.
#   color_found   a room found on the map takes back its floor. Off from level 3: the colored rooms
#                 narrowed what was left to choose from.
#   keep_found    a found room's object stays on show. Off from level 4: the same, for the objects.
const LEVELS: Array = [
	{"level": 1, "rounds": 3, "pass_pct": 60, "wrong_ok": 0, "reveal_wrong": false, "color_found": true, "keep_found": true},
	{"level": 2, "rounds": 3, "pass_pct": 60, "wrong_ok": 1, "reveal_wrong": false, "color_found": true, "keep_found": true},
	{"level": 3, "rounds": 3, "pass_pct": 60, "wrong_ok": 1, "reveal_wrong": false, "color_found": false, "keep_found": true},
	{"level": 4, "rounds": 3, "pass_pct": 60, "wrong_ok": 1, "reveal_wrong": false, "color_found": false, "keep_found": false},
	{"level": 5, "rounds": 3, "pass_pct": 60, "wrong_ok": 1, "reveal_wrong": false, "color_found": false, "keep_found": false},
	{"level": 6, "rounds": 3, "pass_pct": 60, "wrong_ok": 1, "reveal_wrong": false, "color_found": false, "keep_found": false},
	{"level": 7, "rounds": 3, "pass_pct": 60, "wrong_ok": 2, "reveal_wrong": false, "color_found": false, "keep_found": false},
	{"level": 8, "rounds": 3, "pass_pct": 60, "wrong_ok": 2, "reveal_wrong": false, "color_found": false, "keep_found": false},
	{"level": 9, "rounds": 3, "pass_pct": 60, "wrong_ok": 2, "reveal_wrong": false, "color_found": false, "keep_found": false},
	{"level": 10, "rounds": 3, "pass_pct": 60, "wrong_ok": 2, "reveal_wrong": false, "color_found": false, "keep_found": false},
	{"level": 11, "rounds": 3, "pass_pct": 60, "wrong_ok": 2, "reveal_wrong": false, "color_found": false, "keep_found": false},
	# 12 states the two things the endless rule raises (12 rooms and a monster speed of 2 are reached by level 10):
	# bombs = monsters added to the castle, agent_speed = their top speed.
	{"level": 12, "rounds": 3, "pass_pct": 60, "wrong_ok": 2, "reveal_wrong": false, "color_found": false, "keep_found": false,
	 "bombs": 3, "agent_speed": 2.0},
]

# THE TOP LEVEL IS ENDLESS (2026-12-05, every game): each time the last level is passed in a play, the next one is a step
# harder by these rules (GenericGameUtil.endless_cfg: ["mul", factor, limit] or ["add", per step, limit]).
const ENDLESS: Dictionary = {"bombs": ["add", 1, 8], "agent_speed": ["mul", 1.05, 2.6]}

const DEFAULT_PASS_PCT: int = 60

# Falls back rather than failing, so adding a level without a pass_pct cannot silently make it
# ungated.
static func pass_pct_for(level_id: int) -> int:
	for lv: Dictionary in LEVELS:
		if int(lv["level"]) == level_id:
			return int(lv.get("pass_pct", DEFAULT_PASS_PCT))
	return DEFAULT_PASS_PCT

static func wrong_ok_for(level_id: int) -> int:
	for lv: Dictionary in LEVELS:
		if int(lv["level"]) == level_id:
			return int(lv.get("wrong_ok", 0))
	return 0

static func flag(level_id: int, key: String, default: bool = true) -> bool:
	for lv: Dictionary in LEVELS:
		if int(lv["level"]) == level_id:
			return bool(lv.get(key, default))
	return default
