extends RefCounted
class_name StatsBaseline

# "Is this different from how I usually am?" — answered against the player's OWN early sessions,
# never against anyone else's.
#
# Three rules decide what goes into a baseline, and each exists because ignoring it produces a
# confident wrong answer:
#
#   1. GROUP BY TASK. Sessions only compare if they were the same task. A level number is an index
#      into an editable table (see SessionStats.task_key), so grouping by it silently mixes a
#      retuned level with its old self.
#   2. SKIP THE LEARNING CURVE. The first sessions of any game improve steeply for reasons that have
#      nothing to do with the player's mind — they are learning the controls. Baselining from
#      session one makes every player's first month look like a triumph and the inevitable levelling
#      off afterwards look like decline.
#   3. IGNORE THIN SESSIONS. A mean over three trials is noise. Sessions below the trial floor are
#      still recorded, and still shown in the table, but must not shape a baseline or a verdict.

# Sessions skipped at the start of a task, as practice rather than measurement.
const WARMUP_SESSIONS: int = 3
# Sessions needed AFTER the warm-up before a baseline means anything.
const MIN_BASELINE_SESSIONS: int = 5
# How wide the "usual range" is, in standard deviations either side of the player's own mean.
# 2 sigma: about 19 sessions in 20 land inside it.
const BAND_SD: float = 2.0
# How many of the recent sessions must sit outside the band, in the same direction, before anything
# is said. One unusual session is a bad night, not a finding.
const RECENT_WINDOW: int = 6
const RECENT_TRIGGER: int = 3

# THESE TWO NUMBERS ONLY MEAN ANYTHING TOGETHER, so do not change one without the other.
#
# The band is not just a picture: state_for() reports a drift when RECENT_TRIGGER of the last
# RECENT_WINDOW sessions fall outside it on the same side. So the pair sets both how often the app
# cries wolf and how small a real decline it can still see. Opening the progress screen performs
# about 88 such checks (31 games with a baseline, ~3 metrics each), which is what turns a
# per-check false-alarm rate into a rate per visit:
#
#   band    trigger   false alarm/visit   catches 1.5 sigma   2 sigma   3 sigma
#   1.0     4 of 6          72%                 --              --        --
#   1.5     4 of 6         4.6%                 34%             73%      99.5%
#   2.0     4 of 6        0.07%                7.7%             34%        94%
#   2.0     3 of 6         3.9%                 27%             66%      99.3%
#
# 1 sigma is unusable: it would flag something on nearly every visit. 2 sigma at 4 of 6 fails the
# other way -- it sees a 1.5 sigma drift only 8% of the time, and a slow drift is the entire point.
# The pair above is the operating point in between, stated in the conventional unit.
#
# 2026-12-03: "LOWER THAN USUAL" NEEDS A RUN. The audit's rule (docs/game-audit-2026-12.md 4.2):
# the bad-news state needs the LAST RECENT_TRIGGER sessions ALL below the band -- in a row, not 3
# scattered over 6 -- since the screens now check many more metrics per game and a worried
# player should be told only what keeps happening. Nominally 1 in 80,000 per check by chance
# (0.023^3), so a few hundred checks a visit stay under 1%. The good-news state keeps 3 of 6.
#
# Both figures are NOMINAL. They assume sessions are normal and independent; response times have a
# long slow tail, and sleep, mood and illness arrive in streaks, so the real false-alarm rate runs
# above the table for any choice here.

enum State { UNKNOWN, STEADY, WATCH, IMPROVING }

# Sessions of one game that are worth comparing with each other, newest last.
static func for_task(sessions: Array, task_key: String) -> Array:
	var out: Array = []
	for rec: Dictionary in sessions:
		if str(rec.get("task_key", "")) != task_key:
			continue
		if int(rec.get("n_trials", SessionStats.MIN_TRIALS_FOR_TREND)) < SessionStats.MIN_TRIALS_FOR_TREND:
			continue
		out.append(rec)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("ts", 0)) < int(b.get("ts", 0)))
	return completed(out)

# COUNTS ARE KEPT ONLY WHEN THEY HAPPEN: a play with no collision at all has no "collisions" on its record, so the
# usual was worked out from the bad plays alone, and "Last play" showed the last play that HAD one (2026-12-24). Once any
# of these plays has such a count, a play without it had none.
const COUNTS: Array = ["collisions", "jobs_cancelled", "passengers_lost", "rounds_lost", "creatures_stopped",
	"creatures_parked", "items_ruined", "overflows", "crumbs_through", "ants_killed", "obstacles_moved", "placements_wasted",
	"roads_missed", "roads_unseen", "failed_rounds", "deliveries", "cars_parked", "rounds_right"]

# Copies of the records with those zeros put in, and the accuracy worked out where a game keeps only what it is made of.
static func completed(sessions: Array) -> Array:
	var present: Array = []
	for key: String in COUNTS:
		for rec: Dictionary in sessions:
			if rec.has(key):
				present.append(key)
				break
	var out: Array = []
	for rec: Dictionary in sessions:
		var r: Dictionary = rec.duplicate()
		for key: String in present:
			if not r.has(key):
				r[key] = 0
		# 9999 (Aliens: 99999) stands for "no answer to time" in a game's columns; it is not a time
		for key: String in ["rt_mean", "react_mean", "rescue_ms"]:
			if r.has(key) and int(r[key]) in [9999, 99999]:
				r.erase(key)
		# Tip the Scales keeps its typical time in whole seconds, every other game in milliseconds ("0.06 s" for a minute)
		if r.has("puzzle_mean") and r.has("rt_mean"):
			r["rt_mean"] = r["puzzle_mean"]
		if not r.has("pct_correct"):
			var pct: int = derived_pct(r)
			if pct >= 0:
				r["pct_correct"] = pct
		out.append(r)
	return out

# Accuracy from the rounds right of the rounds played (Moving Cards), or from the four outcomes; -1 where a game has neither.
static func derived_pct(rec: Dictionary) -> int:
	var right: int = -1
	var asked: int = 0
	if rec.has("rounds_right") and rec.has("rounds"):
		right = int(rec["rounds_right"])
		asked = int(rec["rounds"])
	elif rec.has("rounds_right") or rec.has("rounds_wrong"):
		right = int(rec.get("rounds_right", 0))
		asked = right + int(rec.get("rounds_wrong", 0))
	elif rec.has("tp") or rec.has("tn"):
		right = int(rec.get("tp", 0)) + int(rec.get("tn", 0))
		asked = right + int(rec.get("fp", 0)) + int(rec.get("fn", 0)) + int(rec.get("no_answer", 0))
	return roundi(100.0 * float(right) / float(asked)) if asked > 0 else -1

# PLAYS FROM BEFORE A GAME'S RULES CHANGED (2026-12-26): Weris looks for each person several times now, so its times and shares are not
# those of the plays before. Once there is a play under the new rules (its task names the setting), "your usual" and "then against
# now" are worked out from such plays alone. The old ones keep their place in the scores and on the ladder of levels.
# "pace" (2026-12-27): Friends (people come along the path from a size a face can be told at) and Sorting Robots (slower belts).
# 2026-12-28: Pockets (more time for a ball) and Polka Dots (the choices fade before the round is over).
const NEW_RULE_SETTINGS: Array = ["rounds_per_person", "pace"]

static func same_rules(sessions: Array) -> Array:
	for setting: String in NEW_RULE_SETTINGS:
		var now: Array = sessions.filter(func(rec: Dictionary) -> bool: return (rec.get("task", {}) as Dictionary).has(setting))
		if not now.is_empty():
			return now
	return sessions

# The task signature the player has played most, which is what a screen should open on.
static func busiest_task(all_sessions: Array) -> String:
	var sessions: Array = same_rules(all_sessions)
	var counts: Dictionary = {}
	for rec: Dictionary in sessions:
		var k: String = str(rec.get("task_key", ""))
		counts[k] = int(counts.get(k, 0)) + 1
	var best_key: String = ""
	var best_n: int = -1
	for k in counts.keys():
		if int(counts[k]) > best_n:
			best_n = int(counts[k])
			best_key = str(k)
	return best_key

# The most sessions a baseline is built from: the player's EARLY plays, so it does not follow a slow change and hide it.
# 10, not 20 (2026-12-24): with 20, a player who got better or worse over a few weeks had that very change inside their
# "usual", which grew so wide that nothing was ever outside it. Tried on 40 careers a game put together from bot plays
# (devtools/bots/run_rates.sh): going from weak to sharp over 24 plays was noticed in 0 of 40 at Pinpoint, 3 of 40 at
# Aliens, 1 of 40 at Change; with 10, in all of them, and a steady player is told "changed" no more often (about 1 in 40).
const BASELINE_WINDOW: int = 10

# The player's usual range for one metric: {"ok": bool, "mean":, "sd":, "lo":, "hi":, "n":}.
# `ok` false means there is not yet enough to say anything, which the screens must show as "not yet"
# rather than as a flat line at zero.
#
# THE RECENT SESSIONS ARE EXCLUDED, and that exclusion is the difference between this working and
# not. Measured on a run of ten steady sessions followed by five clearly slower ones: including the
# slow ones pulled the mean from 300 to 438 and the spread from 3 to 171, widening the band to
# 182-694 — so the drift sat comfortably inside its own baseline and nothing was ever reported.
# A baseline may not contain the period it is judging.
static func band(sessions: Array, metric: String) -> Dictionary:
	var usable: Array = []
	for i in range(sessions.size()):
		if i < WARMUP_SESSIONS:
			continue
		if sessions[i].has(metric):
			usable.append(float(sessions[i][metric]))
	# Hold back the window being judged, as long as enough is left to say anything at all. Early on
	# there is no such luxury: the whole history is used, and the recent window still has to
	# disagree with it before anything is reported.
	return band_from_values(usable, least_width(metric))

# A change smaller than this is not worth a word however steady the player is: a bot answering within 2 ms of the same time
# every play was "faster than usual" by 3 ms. For shares 4 points either way, for anything else 6% of the usual.
static func least_width(metric: String) -> Array:
	if metric.ends_with("_pct") or metric in ["pct_correct", "session_ps"]:
		return ["points", 4.0]
	return ["share", 0.06]

# The same rules applied to a plain list of values in time order, for callers that already have the
# series they are plotting and do not need to go back to the records.
static func band_from_values(usable: Array, least: Array = []) -> Dictionary:
	# Hold back the window being judged, as long as enough is left to say anything at all. Early on
	# there is no such luxury: the whole history is used, and the recent window still has to
	# disagree with it before anything is reported.
	var vals: Array = usable
	if usable.size() - RECENT_WINDOW >= MIN_BASELINE_SESSIONS:
		vals = usable.slice(0, usable.size() - RECENT_WINDOW)
	if vals.size() > BASELINE_WINDOW:
		vals = vals.slice(0, BASELINE_WINDOW)
	if vals.size() < MIN_BASELINE_SESSIONS:
		return {"ok": false, "n": vals.size()}
	var m: float = SessionStats.mean(vals)
	var s: float = SessionStats.sd(vals)
	var half: float = BAND_SD * s
	if not least.is_empty():
		half = maxf(half, float(least[1]) if str(least[0]) == "points" else absf(m) * float(least[1]))
	return {
		"ok": true, "n": vals.size(), "mean": m, "sd": s,
		"lo": m - half, "hi": m + half,
	}

# Whether recent sessions have drifted out of that range, and which way.
#
# Deliberately hard to trigger. With 34 games and a dozen metrics each, something will always look
# like it is moving; requiring several recent sessions to agree on a direction is what keeps this
# from crying wolf on a tired Tuesday.
static func state_for(sessions: Array, metric: String, higher_is_better: bool) -> Dictionary:
	var b: Dictionary = band(sessions, metric)
	if not bool(b.get("ok", false)):
		return {"state": State.UNKNOWN, "band": b}
	var recent: Array = []
	var start: int = maxi(0, sessions.size() - RECENT_WINDOW)
	for i in range(start, sessions.size()):
		if sessions[i].has(metric):
			recent.append(float(sessions[i][metric]))
	if recent.size() < RECENT_TRIGGER:
		return {"state": State.UNKNOWN, "band": b}
	# The good direction too. Counting only the bad one meant a player who had genuinely got better was
	# told they were "steady", which is true of the band and useless to them.
	var better: int = 0
	for v: float in recent:
		var below: bool = v < float(b["lo"])
		var above: bool = v > float(b["hi"])
		if (higher_is_better and above) or ((not higher_is_better) and below):
			better += 1
	# the run of worse sessions at the newest end
	var run: int = 0
	for i in range(recent.size() - 1, -1, -1):
		var v2: float = float(recent[i])
		var low: bool = (higher_is_better and v2 < float(b["lo"])) \
			or ((not higher_is_better) and v2 > float(b["hi"]))
		if not low:
			break
		run += 1
	if run >= RECENT_TRIGGER:
		return {"state": State.WATCH, "band": b, "count": run, "of": run}
	if better >= RECENT_TRIGGER:
		return {"state": State.IMPROVING, "band": b, "count": better, "of": recent.size()}
	return {"state": State.STEADY, "band": b}

# Wording for the player. Describes their own scores and stops there — never what it might mean
# about them. "Below your usual range" is the right register; anything diagnostic is not.
static func state_text(st: Dictionary, game_title: String) -> String:
	match int(st.get("state", State.UNKNOWN)):
		State.WATCH:
			return "%s has been below your usual for your last %d plays." % [
				game_title, int(st.get("count", 0))]
		State.IMPROVING:
			return "%s has been better than your usual range in %d of the last %d plays." % [
				game_title, int(st.get("count", 0)), int(st.get("of", 0))]
		State.STEADY:
			return "%s is in your usual range." % game_title
		_:
			return "%s needs a few more plays before there is anything to compare." % game_title

# --- the per-game verdict -----------------------------------------------------------------------

# WHAT A GAME IS JUDGED ON (2026-12-24): its own readings, the most telling first -- chosen by playing every game with a
# weak, an average and a sharp bot player and seeing which numbers tell them apart (devtools/bots/run_skills.sh).
# One list for all games came before it: consistency first, whatever the game. Seven games keep none of those numbers and
# said "play a few more times" for ever; where rounds are different amounts of work (Change, Valet) the spread of the
# times is about the rounds; and only the first number found was looked at, so a player whose accuracy had jumped read
# "Steady".
# In front of the points stands whatever says more; "level_score" is judged (and gets a tile) only in the games listed
# with it, where nothing else the game keeps tells a good play from a poor one.
const READINGS: Dictionary = {
	"aliens": [["pct_correct", true], ["after_change_pct", false], ["rt_mean", false]],
	"ants": [["crumbs_through", false], ["obstacles_moved", true]],
	"change": [["level_score", true], ["pct_correct", true]],
	"couples": [["rt_mean", false], ["pct_correct", true]],
	"delemfp": [["rt_mean", false], ["order_errors_per_delivery", false]],
	"deliverem": [["order_errors_per_delivery", false], ["level_score", true]],
	"didi": [["flash_threshold_ms", false], ["pct_correct", true]],
	"dinoback": [["pct_correct", true], ["lure_error_pct", false], ["rt_mean", false]],
	"friends": [["level_score", true], ["pct_correct", true], ["rt_mean", false]],
	"gorilla": [["rounds_lost", false], ["level_score", true]],
	"guidem": [["level_score", true], ["rt_mean", false]],
	"lighthouse": [["collisions", false], ["level_score", true]],
	"lightsout": [["goal_pct", true], ["rt_mean", false]],
	"mmm": [["wrong_rooms_per_q", false], ["rt_mean", false]],
	"mosaic": [["solve_ms", false], ["first_try_pct", true]],
	"movingcards": [["pct_correct", true], ["level_score", true], ["span", true]],
	"parkem": [["level_score", true], ["creatures_stopped", true]],
	"pickpocket": [["pct_correct", true], ["cup_pct", true], ["street_pct", true]],
	"pneumo": [["level_score", true], ["collisions", false]],
	"ptbits": [["balls_lost_pct", false], ["rt_mean", false]],
	"storm": [["level_score", true]],
	"taxi": [["wait_n", true], ["wait_mean", false]],
	"tipscales": [["rt_mean", false], ["pct_correct", true]],
	"typit": [["wpm", true], ["first_time_pct", true]],
	"whack": [["pct_correct", true], ["react_mean", false]],
	"wolves": [["pct_correct", true], ["level_score", true]],
}
const DEFAULT_READINGS: Array = [
	["pct_correct", true], ["rt_mean", false], ["react_mean", false], ["session_ps", true],
	["missed_breaths", false], ["missed_cycles", false], ["wpm", true], ["speed_cpm", true], ["cycles_opened", true],
]

# Measures that belong to every record, or to one game: a tile and a line only where the game is judged on them.
const ONLY_WHERE_JUDGED: Array = ["level_score", "wait_n"]

static func shows_metric(folder: String, metric: String) -> bool:
	if not ONLY_WHERE_JUDGED.has(metric):
		return true
	for spec: Array in readings_for(folder):
		if str(spec[0]) == metric:
			return true
	return false

static func readings_for(folder: String) -> Array:
	return READINGS.get(folder, DEFAULT_READINGS)

# How the last plays compare with the player's usual, over all the game's readings: the first that has moved says so (they
# are in order of how much they tell), and only when none has is it steady. Both stats screens ask this one function.
static func game_state(folder: String, sessions: Array) -> Dictionary:
	var out: Dictionary = {"state": State.UNKNOWN, "metric": ""}
	for spec: Array in readings_for(folder):
		var st: Dictionary = state_for(sessions, str(spec[0]), bool(spec[1]))
		var s: int = int(st["state"])
		if s == State.UNKNOWN:
			continue
		if s == State.WATCH or s == State.IMPROVING:
			st["metric"] = str(spec[0])
			return st
		if int(out["state"]) == State.UNKNOWN:
			out = st
			out["metric"] = str(spec[0])
	return out

# Two separate questions, which is why this returns two lines.
#
#   "trend"     — is this different from how you usually are?      (noticing change)
#   "challenge" — is the game still asking anything of you?        (keeping it worth playing)
#
# They are not the same, and a player can be steady at a level that stopped stretching them months
# ago — which is the case a single trend line will never surface.
static func verdict(sessions: Array, where: String = "", folder: String = "") -> Dictionary:
	var out: Dictionary = {"state": State.UNKNOWN, "trend": "", "challenge": "", "metric": ""}
	if sessions.is_empty():
		out["trend"] = "No plays yet."
		return out
	var st: Dictionary = game_state(folder, sessions)
	out["state"] = int(st["state"])
	out["metric"] = str(st["metric"])
	match int(st["state"]):
		State.WATCH:
			out["trend"] = "Your last %d plays were below your usual." % int(st.get("count", 0))
		State.IMPROVING:
			out["trend"] = "%d of your last %d plays were better than your usual." % [
				int(st.get("count", 0)), int(st.get("of", 0))]
		State.STEADY:
			out["trend"] = "Steady: your last few plays were about as good as usual."
	if str(out["trend"]) == "":
		out["trend"] = "Play a few more times and you will see how you are doing."

	out["challenge"] = _challenge_text(sessions, where)
	return out

# Whether the game is still hard enough — the other half of the point, and the half a trend cannot
# answer. The aim is roughly three or four right out of five: comfortably above that and the game
# has stopped being exercise, well below and it is only discouraging.
# `where` names the level these sessions are of ("Level 4"), so "a harder level" has something to be harder than.
static func _challenge_text(sessions: Array, where: String = "") -> String:
	var pcts: Array = []
	var judged: int = 0
	var passes: int = 0
	var start: int = maxi(0, sessions.size() - RECENT_WINDOW)
	for i in range(start, sessions.size()):
		if sessions[i].has("pct_correct"):
			pcts.append(float(sessions[i]["pct_correct"]))
		if sessions[i].has("passed"):
			judged += 1
			passes += 1 if bool(sessions[i]["passed"]) else 0
	var at: String = (" at " + where) if where != "" else ""
	# THE PASSES COME FIRST (2026-12-24): "61% right. This level is a good fit for you" was said of a level never once passed
	# (Whack), and a game that keeps no share of right answers (Valet, Taxi, Storm...) got no word here at all.
	var never: bool = judged >= 4 and passes == 0
	if pcts.size() < 3:
		if judged < 3:
			return ""
		var did: String = "You passed %s of your last %d plays%s." % ["none" if passes == 0 else str(passes), judged, at]
		if passes == judged:
			return "You passed all of your last %d plays%s. You could try a harder level." % [judged, at]
		if never:
			return did + " An easier level may be more fun."
		return did + (" This level is a good fit for you." if passes * 3 >= judged else "")
	# said with the NUMBER it is about: "Difficulty looks about right" meant nothing to a player (2026-12-04)
	var m: float = SessionStats.mean(pcts)
	var got: String = "Lately you get %d%% of the answers right%s." % [int(round(m)), at]
	if never:
		return got + " You have not passed it lately: an easier level may be more fun."
	if judged < 3 or passes * 2 > judged:
		if m >= 88.0:
			return got + " A harder level would be more of a challenge."
		if m >= 80.0:
			return got + " You could try a harder level."
	if m < 55.0 and (judged < 3 or passes * 2 <= judged):
		return got + " An easier level may be more fun."
	return got + " This level is a good fit for you."
