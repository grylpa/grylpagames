class_name MovingCardsLevelConfig

# Per-level configuration for Moving Cards.
#
# num_cards          : number of cards on the board
# moving_cards       : whether cards animate to new positions after display
# random_order       : whether cards are numbered in a random (non-sequential) order
# num_rounds         : rounds played in this level, right or wrong. It used to count only the
#                      SUCCESSFUL ones — a wrong answer simply bought another round, so the level
#                      could not be failed and there was nothing for an accuracy gate to measure.
# pass_pct           : accuracy (%) needed to move on; below it the SAME level is played again.
#                      A level is exactly `num_rounds` rounds long, so only some percentages are
#                      reachable: out of 6 rounds a score is 0/16/33/50/66/83/100, out of 8 it is
#                      a multiple of 12.5, out of 10 a multiple of 10. These land exactly —
#                      4/6, 3/6, 4/8, 5/10 — so the number on the card is the number required.
#                      Recheck them whenever num_rounds changes.
#
# A GENTLER CLIMB (2026-12-25). Every card must be tapped in its place, so one more card multiplies the chance of a slip, and the
# mark went up with it: the cards were 2 3 4 5 6 6 7 8 with marks of 60 66 66 66 75 75 80 80, and someone who gets each tap right
# 82 times in 100 had a chance of 26% at level 3, 14% at 4 and 1% at 5. Following about four moving things at once is as much
# as people can do, so the cards now grow every other level (2 3 3 4 4 5 5 6), the pace carrying the climb between, and half
# the rounds are enough from level 2. The endless top level still grows to 9 cards.
# display_time_ms    : milliseconds the cards are shown face-up before hiding
# speed_scale        : multiplier applied to base card movement speed (200 px/s)
# movement_style     : "fixed"  — predefined board-position paths (card by card)
#                      "random" — fully random linear paths, no card overlap,
#                                 respecting top/bottom screen margins

const LEVELS: Array = [
	{
		"level":            1,
		"num_cards":        2,
		"moving_cards":     true,
		"random_order":     true,
		"num_rounds":       6,
		"pass_pct":         60,
		"display_time_ms":  5000,
		"speed_scale":      1.0,
		"movement_style":   "random",
	},
	{
		"level":            2,
		"num_cards":        3,
		"moving_cards":     true,
		"random_order":     true,
		"num_rounds":       6,
		"pass_pct":         50,
		"display_time_ms":  5000,
		"speed_scale":      1.2,
		"movement_style":   "random",
	},
	{
		"level":            3,
		"num_cards":        3,
		"moving_cards":     true,
		"random_order":     true,
		"num_rounds":       6,
		"pass_pct":         50,
		"display_time_ms":  4500,
		"speed_scale":      1.4,
		"movement_style":   "random",
	},
	{
		"level":            4,
		"num_cards":        4,
		"moving_cards":     true,
		"random_order":     true,
		"num_rounds":       6,
		"pass_pct":         50,
		"display_time_ms":  4000,
		"speed_scale":      1.6,
		"movement_style":   "random",
	},
	{
		"level":            5,
		"num_cards":        4,
		"moving_cards":     true,
		"random_order":     true,
		"num_rounds":       8,
		"pass_pct":         50,
		"display_time_ms":  4000,
		"speed_scale":      1.8,
		"movement_style":   "random",
	},
	{
		"level":            6,
		"num_cards":        5,
		"moving_cards":     true,
		"random_order":     true,
		"num_rounds":       8,
		"pass_pct":         50,
		"display_time_ms":  3500,
		"speed_scale":      2.0,
		"movement_style":   "random",
	},
	{
		"level":            7,
		"num_cards":        5,
		"moving_cards":     true,
		"random_order":     true,
		"num_rounds":       10,
		"pass_pct":         50,
		"display_time_ms":  3000,
		"speed_scale":      2.2,
		"movement_style":   "random",
	},
	{
		"level":            8,
		"num_cards":        6,
		"moving_cards":     true,
		"random_order":     true,
		"num_rounds":       10,
		"pass_pct":         50,
		"display_time_ms":  3000,
		"speed_scale":      2.5,
		"movement_style":   "random",
	},
]

# THE TOP LEVEL IS ENDLESS (2026-12-05, every game): each time the last level is passed in a play, the next one is a step
# harder by these rules (GenericGameUtil.endless_cfg: ["mul", factor, limit] or ["add", per step, limit]).
const ENDLESS: Dictionary = {"display_time_ms": ["mul", 0.94, 1800], "speed_scale": ["mul", 1.05, 3.6], "num_cards": ["add", 0.5, 9]}
