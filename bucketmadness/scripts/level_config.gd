extends Node

# fall_duration: seconds for item to fall top-to-bottom
# preview: seconds the rules are previewed before the round starts
# hide_after: rounds after which the rule labels are hidden
#
# rules: the pool of rule keys allowed for this level. The two shown rules are picked from this
#   pool at RANDOM each time the level loads, so which rules appear — and which bucket each one
#   lands on — varies from play to play (bigger pool = less predictable). Need at least 2.
#
#   An EMPTY list ([]) means "use every rule below" — handy for a free-for-all level.
#   Overlapping rules may safely sit in the same pool: the picker only ever shows a legal pair.
# Available rule keys (choose any for a level's "rules" pool):
#   "digit"        — Is it a digit?               (digits vs letters)
#   "square"       — Is it a square?              (■ vs other shapes)
#   "even_odd"     — Is it even? / Is it odd?     (random each pick)
#   "vowel"        — Is it a vowel?               (vowels vs consonants)
#   "prime"        — Is it prime?                 (prime vs non-prime numbers)
#   "filled"       — Is it a filled shape?        (■●▲★ vs □○△☆)
#   "hollow"       — Is it a hollow shape?        (□○△☆ vs ■●▲★)
#   "stroop"       — Color = text color?          (word/ink match)
#   "color_shape"  — Shape is blue or red?        (colored shapes)
#   "lines"        — Letter is straight lines?    (AEFHIKLMNTVWXYZ vs curved)
# NOTE: "square" overlaps with "filled"/"hollow" (a ■ is both square AND filled) — they are never
#   shown together as the two rules, so a pool may safely contain all of them.
# pass_pct: accuracy (%) needed to move on. Below it the SAME level is played again.
const LEVELS: Array = [
	{"id": 1, "name": "1", "rules": ["digit", "square"],                                            "hide_after": 11, "rounds": 10, "fall_duration": 5.5, "preview": 4, "pass_pct": 60},
	{"id": 2, "name": "2", "rules": ["color_shape", "digit"],                                       "hide_after": 6,  "rounds": 10, "fall_duration": 3.5, "preview": 4, "pass_pct": 65},
	{"id": 3, "name": "3", "rules": ["even_odd", "vowel", "hollow"],                                "hide_after": 5,  "rounds": 12, "fall_duration": 3.0, "preview": 4, "pass_pct": 70},
	{"id": 4, "name": "4", "rules": ["hollow", "even_odd", "vowel", "square"],                      "hide_after": 4,  "rounds": 12, "fall_duration": 3.5, "preview": 3, "pass_pct": 70},
	{"id": 5, "name": "5", "rules": ["prime", "filled", "vowel", "lines", "color_shape"],      	    "hide_after": 3,  "rounds": 15, "fall_duration": 2.8, "preview": 3, "pass_pct": 75},
	{"id": 6, "name": "6", "rules": ["lines", "hollow", "prime", "color_shape", "stroop", "vowel"], "hide_after": 2,  "rounds": 15, "fall_duration": 2.5, "preview": 2, "pass_pct": 75},
	# 7's roll is 2.0 s (2026-12-05; was 1.5). Measured with a person's timings (read the ball, recall the hidden
	# rules, pick a pocket, swipe): at 1.5 s a player answering in ~1.3 s passed 28% of the time and a careful one
	# (~1.5 s) 3%; at 2.0 s, 93% and 71%. A fast one (~0.9 s) passes either way.
	{"id": 7, "name": "7", "rules": [],                                                             "hide_after": 2,  "rounds": 15, "fall_duration": 2.0, "preview": 2, "pass_pct": 80},
]

# THE TOP LEVEL IS ENDLESS (2026-12-05, every game): each time the last level is passed in a play, the next one is a step
# harder by these rules (GenericGameUtil.endless_cfg: ["mul", factor, limit] or ["add", per step, limit]).
const ENDLESS: Dictionary = {"fall_duration": ["mul", 0.95, 1.4]}

# LEVEL_PROGRESSION_ORDER: the level play order; may repeat ids. When the list runs out it
#   cycles back to the start. End the list with -1 instead to REPEAT THE LAST LEVEL forever
#   (e.g. [1, 2, 3, 4, 5, -1] plays 1..5 then stays on 5). -1 is a sentinel, never a level id.
# (7 was missing until 2026-12-05: the menu offered it, but picking it started at level 1 and no play ever got past 6,
# so the endless top level, 7, never came round -- found by devtools/probe_bot_play.gd)
const LEVEL_PROGRESSION_ORDER: Array = [1, 2, 3, 4, 5, 3, 4, 5, 6, 7, -1]

func get_level(id: int) -> Dictionary:
	for lvl in LEVELS:
		if lvl["id"] == id:
			return lvl
	return {}

func level_names() -> Array:
	var names: Array = []
	for lvl in LEVELS:
		names.append(lvl["name"])
	return names

func id_to_index(id: int) -> int:
	for i in LEVELS.size():
		if LEVELS[i]["id"] == id:
			return i
	return 0
