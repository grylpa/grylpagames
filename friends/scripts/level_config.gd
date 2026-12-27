class_name FriendsLevelConfig

# Per-level configuration for Friends.
#
# Everything the level varies lives HERE, not in a `match level:` ladder inside level.gd. This file
# used to state only `rounds`, and nothing read it except the menu slider's LEVELS.size() — the real
# numbers were in a ladder, and the two had already drifted apart (the ladder said 5/10/5 rounds
# where this said 10/10/10). One place, or they disagree again.
#
# num_friends   friends to memorize, per row: [top row, bottom row]. [3, 0] is a single row of
#               three; [3, 2] is three above and two below. The second row is what makes the later
#               levels hard — the faces are no longer in one line to scan.
# rounds        correct answers needed to advance
# study_ms      how long the whole cast is shown before the questions start
# answer_ms     how long one face waits for an answer before it counts as a miss
# lure_pct      of the STRANGERS who walk up, the share who are a stranger ALREADY SEEN this level (a deliberate trap:
#               "I have seen this face" is not "this is my friend"); the rest are new faces. 0 on level 1, an intro; from level 2 strangers come back (the
#               author, 2026-12-12).
#
# WHO WALKS UP (2026-12-11, the author: on level 1 there were the two friends and only ONE stranger): half the time a
# friend, half the time a stranger (FRIEND_PCT, every level); a stranger is a FRESH face from the rest of the deck
# (~45 photos), never repeated -- except the lure_pct share, who come back. It drew every arrival evenly from the first
# 2N-1 people of the deck: N friends and N-1 strangers met again and again (level 1: 67% friends, one stranger).

const LEVELS: Array = [
	{"level": 1, "num_friends": [2, 0], "rounds": 10, "study_ms": 60000, "answer_ms": 10000, "lure_pct": 0.0},
	{"level": 2, "num_friends": [3, 0], "rounds": 10, "study_ms": 30000, "answer_ms": 9000, "lure_pct": 0.25},
	{"level": 3, "num_friends": [4, 0], "rounds": 10, "study_ms": 30000, "answer_ms": 8000, "lure_pct": 0.25},
	{"level": 4, "num_friends": [3, 2], "rounds": 20, "study_ms": 30000, "answer_ms": 7500, "lure_pct": 0.25},
	{"level": 5, "num_friends": [3, 3], "rounds": 20, "study_ms": 30000, "answer_ms": 6500, "lure_pct": 0.30},
	{"level": 6, "num_friends": [4, 3], "rounds": 20, "study_ms": 30000, "answer_ms": 5000, "lure_pct": 0.35},
]

const FRIEND_PCT: float = 0.5

# THE TOP LEVEL IS ENDLESS (2026-12-05, every game): each time the last level is passed in a play, the next one is a step
# harder by these rules (GenericGameUtil.endless_cfg: ["mul", factor, limit] or ["add", per step, limit]).
const ENDLESS: Dictionary = {"study_ms": ["mul", 0.94, 18000], "answer_ms": ["mul", 0.95, 3000], "lure_pct": ["add", 0.03, 0.50]}

const MAX_LEVEL: int = 6

# A level past the end of the table plays the last one again rather than crashing, which is what the
# old ladder did with its unmatched `match` — it simply left the previous level's values in place.
static func get_level(level_id: int) -> Dictionary:
	for lv: Dictionary in LEVELS:
		if int(lv["level"]) == level_id:
			return lv
	return LEVELS[LEVELS.size() - 1]
