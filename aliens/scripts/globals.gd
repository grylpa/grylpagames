extends Node

# AliensG autoload — shared state for the Aliens game (drag roaming aliens into or out of the
# target areas' rings). Self-contained; the aliens are drawn (see alien.gd), not images.

var starting_level_id: int = 1
# Desktop only, off by default: LEFT click boards a waiting alien, RIGHT click turns it away
# (level.gd _clicks_judge). Saved as the settings' second entry.
var click_mode: bool = false
var game: GenericGameUtil = GenericGameUtil.new("Aliens", "aliens", 0, 2, 0)

# Ordered list of level IDs to play next. Popped one at a time; refilled from
# LEVEL_PROGRESSION_ORDER when empty.
var level_queue: Array = []

# A trailing -1 in LEVEL_PROGRESSION_ORDER means "once the list is exhausted, keep replaying its
# LAST level" instead of cycling back to the beginning. The sentinel is never a level id itself.
const REPEAT_LAST: int = -1

# Last level actually handed out — what a trailing REPEAT_LAST keeps returning.
var _last_level_id: int = 0

func init_globals() -> void:
	game.init_sizes()
	game.reset(true)

# The progression order with the trailing REPEAT_LAST sentinel (if present) stripped off.
func _progression() -> Array:
	var order: Array = AliensLevelConfig.LEVEL_PROGRESSION_ORDER.duplicate()
	if not order.is_empty() and int(order[order.size() - 1]) == REPEAT_LAST:
		order.remove_at(order.size() - 1)
	return order

func _repeats_last() -> bool:
	var order: Array = AliensLevelConfig.LEVEL_PROGRESSION_ORDER
	return not order.is_empty() and int(order[order.size() - 1]) == REPEAT_LAST

func reset_queue_from(start_id: int) -> void:
	_last_level_id = 0
	var base: Array = _progression()
	var idx: int = base.find(start_id)
	if idx < 0 and start_id > 0:
		# a level the order never names (the menu offers every level): start THERE, then go on as from the
		# order's last level -- it used to start the whole order from level 1
		level_queue = [start_id] if _repeats_last() else [start_id] + base
		return
	if _repeats_last():
		# No wrap-around tail: the run plays through to the final level and then stays there,
		# so starting mid-list never makes an earlier level the one that repeats.
		level_queue = base.slice(idx) if idx > 0 else base
	elif idx > 0:
		level_queue = base.slice(idx) + base.slice(0, idx)
	else:
		level_queue = base

func pop_next_level_id() -> int:
	if level_queue.is_empty():
		if _repeats_last() and _last_level_id > 0:
			return _last_level_id      # stay on the last level instead of wrapping to the start
		level_queue = _progression()
	if level_queue.is_empty():
		return _last_level_id if _last_level_id > 0 else 1
	_last_level_id = level_queue.pop_front()
	return _last_level_id

# After completing a level, optionally schedule a repeat if accuracy was poor.
# The accuracy a level demands before the player moves on, from that level's own config. 70 was
# hardcoded here for every level, which is why a harder level asked no more of the player than the
# first one.
const DEFAULT_PASS_PCT: int = 70

func pass_pct_for(level_id: int) -> int:
	for lv in AliensLevelConfig.LEVELS:
		if int(lv.get("id", -1)) == level_id:
			return int(lv.get("pass_pct", DEFAULT_PASS_PCT))
	return DEFAULT_PASS_PCT

# The accuracy every single gate must reach; a level without `gate_pass_pct` asks its overall mark at every gate.
func gate_pass_pct_for(level_id: int) -> int:
	for lv in AliensLevelConfig.LEVELS:
		if int(lv.get("id", -1)) == level_id:
			return int(lv.get("gate_pass_pct", lv.get("pass_pct", DEFAULT_PASS_PCT)))
	return DEFAULT_PASS_PCT

func level_name_for(level_id: int) -> String:
	for lv in AliensLevelConfig.LEVELS:
		if int(lv.get("id", -1)) == level_id:
			return str(lv.get("name", str(level_id)))
	return str(level_id)

# True when the player earned the next level. Failing now REPLAYS the same level next, instead of
# advancing and quietly re-queueing the failed one behind it — you could get every answer wrong and
# still move on, which is what made the accuracy number decorative.
# `worst_gate` is the weakest gate's accuracy (-1 with one gate).
func record_level_result(level_id: int, pct: int, worst_gate: int = -1) -> bool:
	if pct >= pass_pct_for(level_id) and (worst_gate < 0 or worst_gate >= gate_pass_pct_for(level_id)):
		return true
	level_queue.insert(0, level_id)
	return false

# What the player will get next, for the level-done popup to name. -1 when it cannot be known
# without consuming the queue.
func peek_next_level_id() -> int:
	return int(level_queue[0]) if not level_queue.is_empty() else -1

func save_settings() -> void:
	game.save_settings([starting_level_id, 1 if click_mode else 0])

func load_settings() -> void:
	var settings: Array = game.read_settings()
	if settings.size() > 0:
		starting_level_id = int(settings[0])
	if settings.size() > 1:
		click_mode = int(settings[1]) != 0

# the loop the menu plays under it (GenericGameUtil.menu_ambient looks for "ambient" by default): its hall music (aliens_ambient.ogg) --
# without this the menu was silent (2026-11-19)
func _ready() -> void:
	game.menu_ambient_names = ["hall"]
