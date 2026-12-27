class_name PneumoLevelConfig

# Per-level configuration for Pneumo.
#
# The level's whole shape lives here rather than in a `match level:` ladder inside level.gd, so
# adding or retuning a level is one line in one place.
#
# time_between_dispatches_ms : gap between capsules being sent in
# max_speed_scale            : fastest a capsule may move (each is sent at a random speed from 0.8 to this)
# min_deliveries             : capsules that must be landed for the level to be PASSED. Surviving
#                              the clock is not enough on its own: standing back and touching
#                              nothing crashes nothing, and would otherwise promote the player.
# allowed_collisions         : how many crashes the player is allowed before the game is over. The
#                              counter at the top of the screen starts here and ticks DOWN with
#                              every collision; at zero the session ends.
# level_time                 : seconds the level lasts. Surviving to zero IS passing the level —
#                              deliveries are what you score, not a quota to finish.
# doors_reset                : (optional, false when left out) a door that has turned a capsule's head
#                              opens again once the head has left it (level.gd, _open_used_door)

# FOR TRYING THINGS OUT: true sends a new capsule only once the board is empty, so one chain at a time
# can be watched (level.gd, _on_agent_dispatch_timer_timeout). Leave false for the real game.
const ONE_CAPSULE_AT_A_TIME: bool = false

# ONE CAPSULE, NO CHAINS (2026-12-07, the author's choice). Levels 3-9 used to send longer capsules (num_more_packets: a head
# and up to six tubes following it). A chain lies across several cells while only its leading end reads the doors, so a
# door changed under it -- by a tap, or opening after use -- left the chain going round a corner the door no longer
# showed, and after a bounce it came back round turns a single capsule would not take. A pneumatic capsule is one
# object: the levels now get harder by sending capsules more often and faster instead.
const LEVELS: Array = [
	{"level": 1, "doors_reset": true, "min_deliveries": 3, "time_between_dispatches_ms": 5000, "max_speed_scale": 1.0,
	 "allowed_collisions": 5, "level_time": 90},
	{"level": 2, "doors_reset": true, "min_deliveries": 4, "time_between_dispatches_ms": 2500, "max_speed_scale": 1.2,
	 "allowed_collisions": 5, "level_time": 100},
	{"level": 3, "doors_reset": true, "min_deliveries": 5, "time_between_dispatches_ms": 3000, "max_speed_scale": 1.4,
	 "allowed_collisions": 4, "level_time": 110},
	{"level": 4, "doors_reset": true, "min_deliveries": 6, "time_between_dispatches_ms": 2200, "max_speed_scale": 1.5,
	 "allowed_collisions": 4, "level_time": 120},
	{"level": 5, "doors_reset": true, "min_deliveries": 7, "time_between_dispatches_ms": 2200, "max_speed_scale": 1.6,
	 "allowed_collisions": 3, "level_time": 130},
	{"level": 6, "doors_reset": true, "min_deliveries": 8, "time_between_dispatches_ms": 2000, "max_speed_scale": 1.8,
	 "allowed_collisions": 3, "level_time": 140},
	{"level": 7, "doors_reset": true, "min_deliveries": 9, "time_between_dispatches_ms": 1800, "max_speed_scale": 1.9,
	 "allowed_collisions": 3, "level_time": 150},
	{"level": 8, "doors_reset": true, "min_deliveries": 10, "time_between_dispatches_ms": 1700, "max_speed_scale": 2.0,
	 "allowed_collisions": 3, "level_time": 160},
	{"level": 9, "doors_reset": true, "min_deliveries": 11, "time_between_dispatches_ms": 1600, "max_speed_scale": 2.1,
	 "allowed_collisions": 3, "level_time": 170},
]

# THE TOP LEVEL IS ENDLESS (2026-12-05, every game): each time the last level is passed in a play, the next one is a step
# harder by these rules (GenericGameUtil.endless_cfg: ["mul", factor, limit] or ["add", per step, limit]).
const ENDLESS: Dictionary = {"time_between_dispatches_ms": ["mul", 0.94, 1000], "min_deliveries": ["add", 1, 16], "max_speed_scale": ["mul", 1.03, 2.8]}

# A level past the end of the table plays the last one again rather than crashing, which is what
# the old ladder did with its `elif level >= 9` catch-all.
static func get_level(level_id: int) -> Dictionary:
	for lv: Dictionary in LEVELS:
		if int(lv["level"]) == level_id:
			return lv
	return LEVELS[LEVELS.size() - 1]
