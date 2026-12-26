extends RefCounted
class_name LevelProgress
# WHERE A PLAYER STANDS IN ONE GAME, in words a layman reads at once (2026-12-03, the stats
# redesign -- docs/game-audit-2026-12.md section 4). Shared by the scores window's Progress tab and
# the "Your progress" screen, so the two can never disagree.
#
#   your level     the highest level passed among the last RECENT levels played. Recent, so a level
#                  passed years ago does not stand for today; a window, not the last one, so one bad
#                  evening does not drop it.
#   best ever      the highest level ever passed.
#   working on     the level played last, with how many of its recent tries were passes.
#   then / now     accuracy and speed AT ONE LEVEL, the last fortnight against the month before it:
#                  only like with like is honest, since a harder level is slower and less accurate.
#                  A verdict only where the change is larger than the session-to-session spread.
#   own reading    the one number the game measures best (Pinpoint's shortest flash, ...), now
#                  against what it was.
#
# A level's verdict is the record's `passed` (stamped since 2026-12-03 from the game's own
# MainGlobals.global_level_is_done); an older record falls back to its `didwin`, except in a game
# whose `didwin` does not mean "passed" (DIDWIN_IS_NOT_PASSED).

const RECENT: int = 10                  # levels played that "your level" looks back over
const NOW_DAYS: float = 14.0
const THEN_DAYS: float = 45.0           # "then" is days 14..45 back
const MIN_PER_SIDE: int = 3             # sessions at the level, in each window, before comparing
const DAY: float = 86400.0
const DIDWIN_IS_NOT_PASSED: Array = ["tipscales"]   # sends true for every level it ends

# The one reading each game measures best, where it keeps one on its records:
# folder -> [metric, sentence label, higher is better, format ("s" ms shown in seconds, "pct", "n", "n2")]
const OWN_READING: Dictionary = {
	"didi": ["flash_threshold_ms", "Shortest flash you catch", false, "s"],
	"movingcards": ["span", "Longest order you held", true, "n"],
	"pickpocket": ["street_pct", "Thefts spotted", true, "pct"],
	"change": ["extra_coins", "Extra coins per payment", false, "n2"],
	"dinoback": ["lure_error_pct", "Fooled by a near match", false, "pct"],
	"aliens": ["after_change_pct", "Mistakes right after the gates swap", false, "pct"],
	"taxi": ["wait_mean", "Passengers' wait for a taxi", false, "s"],
	"mmm": ["wrong_rooms_per_q", "Wrong rooms per question", false, "n2"],
	"lightsout": ["goal_pct", "Runs that reached the goal", true, "pct"],
	"ptbits": ["balls_lost_pct", "Balls lost", false, "pct"],
	"deliverem": ["order_errors_per_delivery", "Stops reached out of turn, per delivery", false, "n2"],
	"delemfp": ["order_errors_per_delivery", "Stops reached out of turn, per delivery", false, "n2"],
	"gorilla": ["rescue_ms", "Time to a rescue", false, "s"],
	"weris": ["rt_mean", "Time to find the face", false, "s"],
}

# The game's level table, found by its file (every game has `{folder}/scripts/level_config.gd`
# autoloaded with a LEVELS array whose entries carry "id" or "level"), so no game is named here.
static func level_table(folder: String) -> Array:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null:
		return []
	var want: String = "res://%s/scripts/level_config.gd" % folder
	for n: Node in tree.root.get_children():
		var sc: Script = n.get_script() as Script
		if sc != null and sc.resource_path == want:
			var lv: Variant = n.get("LEVELS")
			if lv is Array:
				return lv
	# Not every game autoloads its table. Read it from the script itself: a const from the script's
	# constants, a var from a throwaway instance. On the web a game's files arrive only when the game
	# is first opened (GamePacks), so a game never opened has no table here -- and gets no ladder.
	if not ResourceLoader.exists(want):
		return []
	var cfg_script: Script = load(want) as Script
	if cfg_script == null:
		return []
	var consts: Dictionary = cfg_script.get_script_constant_map()
	if consts.get("LEVELS") is Array:
		return consts["LEVELS"]
	if cfg_script.can_instantiate():
		var inst: Object = cfg_script.new()
		var lv2: Variant = inst.get("LEVELS")
		var out: Array = (lv2 as Array).duplicate(true) if lv2 is Array else []
		if inst is Node:
			(inst as Node).free()
		return out
	return []

# [{id, name}] in the table's order.
static func levels_of(folder: String) -> Array:
	var out: Array = []
	for e: Variant in level_table(folder):
		if not e is Dictionary:
			continue
		var d: Dictionary = e
		var id: int = int(d.get("id", d.get("level", -1)))
		if id < 0:
			continue
		out.append({"id": id, "name": str(d.get("name", ""))})
	return out

static func passed_of(folder: String, rec: Dictionary) -> int:
	if rec.has("passed"):
		return 1 if bool(rec["passed"]) else 0
	if DIDWIN_IS_NOT_PASSED.has(folder) or not rec.has("didwin"):
		return -1
	if bool(rec.get("aborted", false)):
		return -1
	return 1 if bool(rec["didwin"]) else 0

static func _sorted(sessions: Array) -> Array:
	var out: Array = []
	for r: Variant in sessions:
		if r is Dictionary and (r as Dictionary).has("level"):
			out.append(r)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("ts", 0)) < int(b.get("ts", 0)))
	return out

# Everything both screens show, from the game's saved records.
static func for_game(folder: String, sessions: Array = []) -> Dictionary:
	if sessions.is_empty():
		var gu: GenericGameUtil = GenericGameUtil.new(folder, folder, 0, 5, 0)
		sessions = gu.read_sessions()
	var recs: Array = _sorted(sessions)
	var levels: Array = levels_of(folder)
	var order: Dictionary = {}           # level id -> 1-based place on the ladder
	for i: int in levels.size():
		order[int(levels[i]["id"])] = i + 1
	var res: Dictionary = {"folder": folder, "levels": levels, "n_levels": levels.size(),
		"records": recs.size(), "has_pass": false}
	if recs.is_empty():
		return res
	# levels missing from the table (an old level id) still get a place, after the known ones
	for r: Dictionary in recs:
		var lid: int = int(r["level"])
		if not order.has(lid):
			order[lid] = order.size() + 1
	res["order"] = order
	res["n_levels"] = maxi(levels.size(), order.size())
	res["your_level"] = your_level_at(folder, recs, recs.size(), order)
	var best: int = 0
	var any_pass: bool = false
	for r: Dictionary in recs:
		var p: int = passed_of(folder, r)
		if p >= 0:
			res["has_pass"] = true
		if p == 1:
			any_pass = true
			best = maxi(best, int(order[int(r["level"])]))
	res["best"] = best
	res["any_pass"] = any_pass
	var last: Dictionary = recs[recs.size() - 1]
	res["last_ts"] = int(last.get("ts", 0))
	var work: int = int(last["level"])
	res["working_on"] = int(order[work])
	res["working_on_id"] = work
	var tries: int = 0
	var passes: int = 0
	for i: int in range(recs.size() - 1, -1, -1):
		var r: Dictionary = recs[i]
		if int(r["level"]) != work:
			continue
		var p: int = passed_of(folder, r)
		if p < 0:
			continue
		tries += 1
		passes += p
		if tries >= 5:
			break
	res["work_tries"] = tries
	res["work_passes"] = passes
	res["compare"] = compare_at_level(folder, StatsBaseline.same_rules(recs))
	res["own"] = own_reading(folder, StatsBaseline.same_rules(recs))
	res["level_a_month_ago"] = _level_days_ago(folder, recs, order, 30.0)
	return res

# "Your level" as it stood after the first `upto` records: the highest level passed among the last
# RECENT of them. 0 = none passed yet.
static func your_level_at(folder: String, recs: Array, upto: int, order: Dictionary) -> int:
	var lv: int = 0
	var seen: int = 0
	for i: int in range(upto - 1, -1, -1):
		var r: Dictionary = recs[i]
		seen += 1
		if passed_of(folder, r) == 1:
			lv = maxi(lv, int(order.get(int(r["level"]), 0)))
		if seen >= RECENT:
			break
	return lv

static func _level_days_ago(folder: String, recs: Array, order: Dictionary, days: float) -> int:
	var cut: float = Time.get_unix_time_from_system() - days * DAY
	var upto: int = 0
	for r: Dictionary in recs:
		if float(r.get("ts", 0)) <= cut:
			upto += 1
	if upto == 0:
		return -1
	return your_level_at(folder, recs, upto, order)

# The steps of "your level" across all records, for the chart: [{ts, i, level, played, passed}].
static func history(folder: String, res: Dictionary, sessions: Array) -> Array:
	var recs: Array = _sorted(sessions)
	var order: Dictionary = res.get("order", {})
	var out: Array = []
	for i: int in recs.size():
		var r: Dictionary = recs[i]
		out.append({"ts": int(r.get("ts", 0)), "i": i,
			"level": your_level_at(folder, recs, i + 1, order),
			"played": int(order.get(int(r["level"]), 0)),
			"passed": passed_of(folder, r)})
	return out

static func _accuracy(r: Dictionary) -> float:
	if r.has("pct_correct"):
		return float(r["pct_correct"])
	return float(StatsBaseline.derived_pct(r))

static func _speed(r: Dictionary) -> float:
	for k: String in ["rt_median", "rt_mean", "react_mean"]:
		if r.has(k) and float(r[k]) > 0.0 and float(r[k]) < 9999.0:
			return float(r[k])
	return -1.0

static func _mean(a: Array) -> float:
	var s: float = 0.0
	for v: float in a:
		s += v
	return s / float(maxi(1, a.size()))

static func _sd(a: Array) -> float:
	if a.size() < 2:
		return 0.0
	var m: float = _mean(a)
	var s: float = 0.0
	for v: float in a:
		s += (v - m) * (v - m)
	return sqrt(s / float(a.size() - 1))

# Accuracy and speed at ONE level, then and now. Picks the level with the most sessions in both
# windows. {} when no level has enough in each.
static func compare_at_level(folder: String, recs: Array) -> Dictionary:
	var now_t: float = Time.get_unix_time_from_system()
	var by_level: Dictionary = {}       # level -> {"now": [recs], "then": [recs]}
	for r: Dictionary in recs:
		var age: float = (now_t - float(r.get("ts", 0))) / DAY
		var side: String = "now" if age <= NOW_DAYS else ("then" if age <= THEN_DAYS else "")
		if side == "":
			continue
		var lid: int = int(r["level"])
		if not by_level.has(lid):
			by_level[lid] = {"now": [], "then": []}
		(by_level[lid][side] as Array).append(r)
	var best_lid: int = -1
	var best_n: int = 0
	for lid: int in by_level.keys():
		var a: int = (by_level[lid]["now"] as Array).size()
		var b: int = (by_level[lid]["then"] as Array).size()
		if a >= MIN_PER_SIDE and b >= MIN_PER_SIDE and mini(a, b) > best_n:
			best_n = mini(a, b)
			best_lid = lid
	if best_lid < 0:
		return {}
	var out: Dictionary = {"level_id": best_lid, "rows": []}
	# then the game's own readings, for a game with neither (Taxi, Storm, Mosaic...: this never showed anything for them)
	var specs: Array = [["Accuracy", "acc", true], [GameInstrument.time_name(folder), "speed", false]]
	# (not the one the game shows for itself under this: Taxi's wait stood there twice)
	var own_key: String = str((OWN_READING[folder] as Array)[0]) if OWN_READING.has(folder) else ""
	for rd: Array in StatsBaseline.readings_for(folder):
		if not str(rd[0]) in ["pct_correct", "rt_mean", "react_mean", own_key]:
			specs.append([str(GameInstrument.SUMMARY_ROWS.get(rd[0], rd[0])).get_slice(" (", 0), str(rd[0]), bool(rd[1])])
	var at_level: Array = StatsBaseline.completed((by_level[best_lid]["then"] as Array) + (by_level[best_lid]["now"] as Array))
	var n_then: int = (by_level[best_lid]["then"] as Array).size()
	by_level[best_lid] = {"then": at_level.slice(0, n_then), "now": at_level.slice(n_then)}
	for spec: Array in specs:
		if (out["rows"] as Array).size() >= 2:
			break
		var then_v: Array = []
		var now_v: Array = []
		for side: String in ["then", "now"]:
			for r: Dictionary in by_level[best_lid][side]:
				var v: float = -1.0
				match str(spec[1]):
					"acc":
						v = _accuracy(r)
					"speed":
						v = _speed(r)
					_:
						v = float(r.get(spec[1], -1.0))
				if v >= 0.0:
					(then_v if side == "then" else now_v).append(v)
		if then_v.size() < MIN_PER_SIDE or now_v.size() < MIN_PER_SIDE:
			continue
		var a: float = _mean(then_v)
		var b: float = _mean(now_v)
		# the noise: the spread of single sessions, pooled, over the root of the smaller side
		var spread: float = sqrt((_sd(then_v) * _sd(then_v) + _sd(now_v) * _sd(now_v)) / 2.0)
		var noise: float = spread / sqrt(float(mini(then_v.size(), now_v.size())))
		# and a floor, so a perfectly steady player is not told "better" over a hair
		var floor_v: float = 3.0 if spec[1] == "acc" else a * 0.05
		var diff: float = b - a
		var gain: float = diff if bool(spec[2]) else -diff
		var verdict: String = "about the same"
		if absf(diff) > maxf(2.0 * noise, floor_v):
			# said about the number shown: "a bit lower" stood beside a time that had gone UP
			var worse: String = "a bit lower" if bool(spec[2]) else ("a bit slower" if spec[1] == "speed" else "a bit higher")
			verdict = "better" if gain > 0.0 else worse
		(out["rows"] as Array).append({"label": spec[0], "kind": spec[1], "then": a, "now": b,
			"verdict": verdict})
	if (out["rows"] as Array).is_empty():
		return {}
	return out

# The game's own reading: the median of the last 5 sessions that kept it, against the median of
# the 5 before the last month (or the first 5, when the whole history is newer than that).
static func own_reading(folder: String, recs: Array) -> Dictionary:
	if not OWN_READING.has(folder):
		return {}
	var spec: Array = OWN_READING[folder]
	var key: String = spec[0]
	var vals: Array = []     # [ts, value]
	for r: Dictionary in recs:
		if r.has(key) and float(r[key]) >= 0.0 and not int(r[key]) in [9999, 99999]:      # (no answer to time)
			vals.append([float(r.get("ts", 0)), float(r[key])])
	if vals.size() < 3:
		return {}
	var now_set: Array = []
	for i: int in range(maxi(0, vals.size() - 5), vals.size()):
		now_set.append(vals[i][1])
	var cut: float = Time.get_unix_time_from_system() - 30.0 * DAY
	var old: Array = []
	for v: Array in vals:
		if float(v[0]) <= cut:
			old.append(v[1])
	if old.size() > 5:
		old = old.slice(old.size() - 5)
	if old.is_empty() and vals.size() >= 10:
		for i: int in 5:
			old.append(vals[i][1])
	var out: Dictionary = {"label": spec[1], "higher_better": spec[2], "fmt": spec[3],
		"now": _median(now_set)}
	if not old.is_empty():
		out["was"] = _median(old)
	return out

static func _median(a: Array) -> float:
	var b: Array = a.duplicate()
	b.sort()
	var n: int = b.size()
	if n == 0:
		return 0.0
	var h: int = n >> 1
	return float(b[h]) if n % 2 == 1 else (float(b[h - 1]) + float(b[h])) / 2.0

static func fmt_value(v: float, fmt: String) -> String:
	match fmt:
		"s":
			return "%.2f s" % (v / 1000.0) if v < 10000.0 else "%.1f s" % (v / 1000.0)
		"pct":
			return "%d%%" % roundi(v)
		"n2":
			return "%.2f" % v if absf(v) < 10.0 else "%d" % roundi(v)
		_:
			return "%d" % roundi(v) if absf(v - roundf(v)) < 0.05 else "%.1f" % v

# The level's name where the table names it ("Level 7" otherwise).
static func level_name(res: Dictionary, place: int) -> String:
	var levels: Array = res.get("levels", [])
	if place >= 1 and place <= levels.size():
		var nm: String = str(levels[place - 1].get("name", ""))
		if nm != "" and not nm.to_lower().begins_with("level"):
			# a name that is only a number and a tag ("6 N2") reads as one with the word in front
			return ("Level " + nm) if nm.substr(0, 1).is_valid_int() else nm
	return "Level %d" % place
