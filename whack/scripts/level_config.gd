class_name WhackLevelConfig

# Per-level parameters for Whack.
# interval between targets = randf_range(interval_min_ms, interval_max_ms)
# show_ms                   : how long targets stay visible before auto-disappearing
# num_targets_in_round      : target presentations in one round. A presentation is one target shown
#                             — hit, missed, or correctly left alone.
# num_rounds                : rounds played at this level before it is judged. A short panel marks
#                             each round boundary; the level ends after the last one.
# pass_pct                  : share of the level's presentations that must be answered right to
#                             move on. Below it the SAME level is played again.
#                             A level is num_rounds x num_targets_in_round presentations, so only
#                             some percentages exist: out of 20 the rungs are multiples of 5, and
#                             every value below lands exactly on one.
# num_decoys                : how many decoy targets appear alongside the real one
# no_real_chance            : probability (0.0-1.0) that a round has only decoys and no real target
# same_color_decoy          : if true, decoys share the real target's color but have no center dot
# use_many_colors_for_decoys: if true, each decoy cycles through a varied color palette (not blue)
#                             ignored when same_color_decoy is true
# Number of levels is derived from LEVELS.size().
# Level 4 (2026-12-25): 6 decoys and 1.2 s, were 8 and 1.0. Decoys of the target's OWN color are told apart only by the dot, one by one, so
# 8 of them made it harder than level 5, whose 12 are of other colors (an average player passed 1 of 11 there, 2 of 3 on level 5).

const LEVELS: Array = [
	{
		"level":                      1,
		"radius":                     38.0,
		"interval_min_ms":           700.0,
		"interval_max_ms":          1500.0,
		"show_ms":                  2000.0,
		"num_targets_in_round":       5,
		"num_rounds":                  4,
		"pass_pct":                   60,
		"num_decoys":                   0,
		# 0 on purpose: with no decoys, an "empty" round would show nothing at all.
		"no_real_chance":             0.0,
		"same_color_decoy":          true,
		"use_many_colors_for_decoys": true,
	},
	{
		"level":                      2,
		"radius":                     30.0,
		"interval_min_ms":            700.0,
		"interval_max_ms":           1200.0,
		"show_ms":                   1500.0,
		"num_targets_in_round":       5,
		"num_rounds":                  4,
		"pass_pct":                   60,
		"num_decoys":                    2,
		"no_real_chance":              0.2,
		"same_color_decoy":           true,
		"use_many_colors_for_decoys":  true,
	},
	{
		"level":                      3,
		"radius":                     25.0,
		"interval_min_ms":            700.0,
		"interval_max_ms":           1200.0,
		"show_ms":                   1000.0,
		"num_targets_in_round":       5,
		"num_rounds":                  4,
		"pass_pct":                   70,
		"num_decoys":                    4,
		"no_real_chance":              0.3,
		"same_color_decoy":           true,
		"use_many_colors_for_decoys":  true,
	},
	{
		"level":                      4,
		"radius":                     20.0,
		"interval_min_ms":            700.0,
		"interval_max_ms":           1500.0,
		"show_ms":                   1200.0,
		"num_targets_in_round":       5,
		"num_rounds":                  4,
		"pass_pct":                   70,
		"num_decoys":                    6,
		"no_real_chance":              0.3,
		"same_color_decoy":            true,
		"use_many_colors_for_decoys": true,
	},
	{
		"level":                      5,
		"radius":                     19.0,
		"interval_min_ms":            600.0,
		"interval_max_ms":           1200.0,
		"show_ms":                    950.0,
		"num_targets_in_round":       5,
		"num_rounds":                  4,
		"pass_pct":                   75,
		"num_decoys":                    12,
		"no_real_chance":              0.3,
		"same_color_decoy":            false,
		"use_many_colors_for_decoys": true,
	},
	{
		"level":                      6,
		"radius":                     17.0,
		"interval_min_ms":            500.0,
		"interval_max_ms":           1000.0,
		"show_ms":                    900.0,
		"num_targets_in_round":       5,
		"num_rounds":                  4,
		"pass_pct":                   75,
		"num_decoys":                    15,
		"no_real_chance":              0.3,
		"same_color_decoy":            false,
		"use_many_colors_for_decoys": true,
	},
	{
		"level":                      7,
		"radius":                     15.0,
		"interval_min_ms":            500.0,
		"interval_max_ms":           1000.0,
		"show_ms":                    850.0,
		"num_targets_in_round":       5,
		"num_rounds":                  4,
		"pass_pct":                   70,
		"num_decoys":                    20,
		"no_real_chance":              0.3,
		"same_color_decoy":            false,
		"use_many_colors_for_decoys": true,
	},
]

# THE TOP LEVEL IS ENDLESS (2026-12-05, every game): each time the last level is passed in a play, the next one is a step
# harder by these rules (GenericGameUtil.endless_cfg: ["mul", factor, limit] or ["add", per step, limit]).
const ENDLESS: Dictionary = {"show_ms": ["mul", 0.95, 320], "interval_min_ms": ["mul", 0.95, 300], "interval_max_ms": ["mul", 0.95, 600], "num_decoys": ["add", 1, 28]}

const DEFAULT_PASS_PCT: int = 70

# Falls back rather than failing, so adding a level without a pass_pct cannot silently make it
# ungated.
static func pass_pct_for(level_id: int) -> int:
	for lv: Dictionary in LEVELS:
		if int(lv["level"]) == level_id:
			return int(lv.get("pass_pct", DEFAULT_PASS_PCT))
	return DEFAULT_PASS_PCT

static func targets_in_round_for(level_id: int) -> int:
	for lv: Dictionary in LEVELS:
		if int(lv["level"]) == level_id:
			return int(lv.get("num_targets_in_round", 5))
	return 5

static func rounds_for(level_id: int) -> int:
	for lv: Dictionary in LEVELS:
		if int(lv["level"]) == level_id:
			return int(lv.get("num_rounds", 4))
	return 4
