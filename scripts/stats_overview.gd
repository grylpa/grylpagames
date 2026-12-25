extends RefCounted
class_name StatsOverview

# The across-games view: one row per category, which is the right unit to lead with.
#
# A single game's numbers are too noisy to read month to month — that is the whole reason the plan
# leads with categories rather than with 34 sparklines. But raw values cannot simply be averaged
# together: 300 ms in Whack and 4000 ms in Change are not the same quantity, and a category mean
# over them would be dominated by whichever game happens to have the biggest numbers.
#
# So every session is first expressed as a DISTANCE FROM THAT GAME'S OWN BASELINE, in units of that
# game's own spread. Those are comparable across games by construction, and a category is their
# average. The sign convention is fixed once here: POSITIVE IS ALWAYS BETTER, whichever direction
# the underlying metric happens to run in.

# The metrics a category score is built from, and which way each runs.
# `false` means a lower number is the better one.
const METRICS: Dictionary = {
	"rt_cv": false,        # consistency — the one that moves first
	# Pinpoint's staircase: the flash it settles at, where the player is right about 80% of the time.
	# Its accuracy is held near 80% by design, so this, not the percentage, is what moves.
	"flash_threshold_ms": false,
	"pct_correct": true,
	"rt_mean": false,
	# The calm games and typit speak a different vocabulary, and without these their whole category
	# could never say anything but "not yet" however much the player practised.
	"missed_breaths": false,
	"missed_cycles": false,
	"session_ps": true,    # how closely the path was followed
	"speed_cpm": true,
	"wpm": true,
	"first_time_pct": true,
	"dist_pct": false,
	"mistake_rate": false,
	# Crack the Safe counts nothing else. Without it that game had no metric any of these screens
	# recognised, so its Summary rows were empty and its category could never contribute.
	"cycles_opened": true,
	# Whack times its taps under the `react` prefix rather than `rt`, because a reaction is not
	# an answer. Nothing here knew those names, so the one game in the app that is purely about
	# reaction time had NO rows at all and its category could never say anything about it.
	"react_cv": false,
	"react_mean": false,
	# The main task failing: caught by a monster, or stood still too long to eat.
	"rounds_lost": false,
	# THE COUNTING GAMES. Five games -- the whole Planning category bar one, plus Moving Cards --
	# keep nothing but counts, and a count was not a metric any of these screens recognised. So
	# they had no Summary rows at all and their categories could never hear from them, while the
	# numbers they need were being recorded all along.
	#
	# A raw count is only comparable against the same task, which is exactly what a baseline is
	# built from -- the same reasoning that already let crack's `cycles_opened` work.
	"span": true,                 # Moving Cards: the longest order held
	"jobs_cancelled": false,      # Taxi: a plan revised after it was made
	"collisions": false,          # Pneumo
	"crumbs_through": false,      # Ants: what the colony got past the player
	# Ants again, and these are the ones worth watching. A road re-forming is a low-salience change
	# with an onset, so the gap before the player acts on it is a reaction time -- and `react_cv`
	# and `react_mean` above already carry it, since Whack taught these screens that vocabulary.
	"obstacles_moved": true,      # Ants: lifted and re-used rather than left as scenery
	"roads_missed": false,        # Ants: a road matured and was never answered
	"roads_unseen": false,        # Ants: a road the player never had on screen at all
	# 2026-12-03: the readings each game was missing (see docs/game-audit-2026-12.md)
	"cup_pct": true,                    # Pickpocket: the ball
	"street_pct": true,                 # Pickpocket: the theft
	"extra_coins": false,               # Change: coins beyond the fewest, per exact payment
	"level_score": true,                # where nothing else tells a good play (StatsBaseline.shows_metric)
	"wait_n": true,                     # Taxi: passengers picked up
	"wait_mean": false,                 # Taxi: a passenger's wait to be picked up
	"lure_error_pct": false,            # Dino N-Back: "match" said to the card one place off
	"after_change_pct": false,          # Aliens: errors in the 10 s after the gates swap
	"balls_lost_pct": false,            # Nudge
	"order_errors_per_delivery": false, # Dispatch, Headlights
	"wrong_rooms_per_q": false,         # Mind Palace
	"goal_pct": true,                   # Lights Out
	"placements_wasted": false,   # Ants: a wall dropped where nothing was walking
	# MOSAIC: the same picture rebuilt from memory round after round. How long the last rebuild took,
	# how much faster it was than the first, how much was right when the first round ended, and how
	# many rounds ran out.
	"solve_ms": false,
	"crossing_ms": false,         # Lighthouse
	"faster_pct": true,
	"first_try_pct": true,
	"failed_rounds": false,
	"ants_killed": false,         # Ants: crushed under a dropped obstacle, which is not the job
	"creatures_stopped": true,    # Detour (folder parkem): creatures turned back
}

# Sessions to draw in a row's sparkline.
const SPARK_LEN: int = 12

# Categories come from the app's own game table, so this cannot drift from the chooser.
static func categories() -> Array:
	var seen: Array = []
	for entry in MainCfg.games:
		if entry.size() > 3 and not seen.has(entry[3]) and not MainCfg.is_hidden(str(entry[0])):
			seen.append(entry[3])
	return seen

static func games_in(category: String) -> Array:
	var out: Array = []
	for entry in MainCfg.games:
		if entry.size() > 3 and entry[3] == category and not MainCfg.is_hidden(str(entry[0])):
			out.append(entry[0])
	return out

# One game's recent sessions as "how far from your usual, in your own units, positive = better".
#
# Returns [] when the game has no baseline yet, which is the honest answer for a game the player
# has barely touched — a zero would read as "average" and be a quiet lie.
static func z_series(folder: String) -> Array:
	var gu: GenericGameUtil = GenericGameUtil.new(folder, folder, 0, 5, 0)
	var all: Array = gu.read_sessions()
	if all.is_empty():
		return []
	var task: String = StatsBaseline.busiest_task(all)
	var sessions: Array = StatsBaseline.for_task(all, task)
	if sessions.size() < StatsBaseline.MIN_BASELINE_SESSIONS:
		return []

	var bands: Dictionary = {}
	for metric: String in METRICS.keys():
		if not StatsBaseline.shows_metric(folder, metric):
			continue
		var b: Dictionary = StatsBaseline.band(sessions, metric)
		if bool(b.get("ok", false)) and float(b.get("sd", 0.0)) > 0.0:
			bands[metric] = b
	if bands.is_empty():
		return []

	var out: Array = []
	for rec: Dictionary in sessions:
		var zs: Array = []
		for metric in bands.keys():
			if not rec.has(metric):
				continue
			var b2: Dictionary = bands[metric]
			var z: float = (float(rec[metric]) - float(b2["mean"])) / float(b2["sd"])
			# Fix the sign so that positive always means "better than usual", whichever way the
			# underlying metric runs. Without this, consistency and accuracy would cancel out.
			if not bool(METRICS[metric]):
				z = -z
			zs.append(z)
		if not zs.is_empty():
			out.append(SessionStats.mean(zs))
	return out

# One category row: {"category":, "values": Array, "state": int, "games": int, "worst_game": String}
static func category_row(category: String) -> Dictionary:
	var per_game: Array = []
	var worst_game: String = ""
	var worst_state: int = StatsBaseline.State.UNKNOWN
	var worst_count: int = 0
	var any_up: bool = false        # a game better than its usual range (2026-12-03: the row says "up")
	var up_game: String = ""        # the first such game, named on the Your progress screen
	var contributing: int = 0

	for folder: String in games_in(category):
		var zs: Array = z_series(folder)
		if zs.is_empty():
			continue
		contributing += 1
		per_game.append(zs)
		# A category is flagged when one of its games is, and the game is named — "Memory" alone
		# tells the player nothing they can act on.
		var gu: GenericGameUtil = GenericGameUtil.new(folder, folder, 0, 5, 0)
		var all: Array = gu.read_sessions()
		var sessions: Array = StatsBaseline.for_task(all, StatsBaseline.busiest_task(all))
		# the SAME question the game's own Details tab asks: this went through all forty measures, and could say "lower
		# than usual" of a game whose own screen said "steady" (2026-12-24)
		var st: Dictionary = StatsBaseline.game_state(folder, sessions)
		if int(st["state"]) == StatsBaseline.State.WATCH:
			worst_state = StatsBaseline.State.WATCH
			if worst_game == "":
				worst_game = folder
				worst_count = int(st.get("count", 0))
		elif int(st["state"]) == StatsBaseline.State.IMPROVING:
			any_up = true
			if up_game == "":
				up_game = folder
	if per_game.is_empty():
		return {"category": category, "values": [], "state": StatsBaseline.State.UNKNOWN,
				"games": 0, "worst_game": ""}

	# Average the games' series over their LAST sessions, which is what a row is showing. Games are
	# played different numbers of times, so they are aligned at the recent end rather than the start.
	var n: int = SPARK_LEN
	var merged: Array = []
	for i in range(n):
		var acc: Array = []
		for zs2: Array in per_game:
			var idx: int = zs2.size() - n + i
			if idx >= 0 and idx < zs2.size():
				acc.append(zs2[idx])
		if not acc.is_empty():
			merged.append(SessionStats.mean(acc))
	var state: int = worst_state
	if state != StatsBaseline.State.WATCH:
		if merged.size() < 3:
			state = StatsBaseline.State.UNKNOWN
		else:
			state = StatsBaseline.State.IMPROVING if any_up else StatsBaseline.State.STEADY
	return {"category": category, "values": merged, "state": state,
			"games": contributing, "worst_game": worst_game, "worst_count": worst_count, "up_game": up_game}

static func all_rows() -> Array:
	var rows: Array = []
	for c: String in categories():
		rows.append(category_row(c))
	return rows

# The practice line (2026-12-03): this month's days played, minutes and games.
static func month_summary() -> Dictionary:
	var cutoff: int = int(Time.get_unix_time_from_system()) - 30 * 86400
	var days: Dictionary = {}
	var ms: int = 0
	var games: Dictionary = {}
	for entry in MainCfg.games:
		var folder: String = entry[0]
		var gu: GenericGameUtil = GenericGameUtil.new(folder, folder, 0, 5, 0)
		for rec: Dictionary in gu.read_sessions():
			var ts: int = int(rec.get("ts", 0))
			if ts >= cutoff:
				days[Time.get_date_string_from_unix_time(ts + int(Time.get_time_zone_from_system().get("bias", 0)) * 60)] = true
				ms += int(rec.get("session_ms", 0))
				games[folder] = true
	# "played_days": the local dates played, for the progress screen's strip of the month's days
	return {"days": days.size(), "minutes": int(round(float(ms) / 60000.0)), "games": games.size(), "played_days": days}

# Adherence, which is the Goal 1 number and the one a player can actually act on.
static func week_summary() -> Dictionary:
	var cutoff: int = int(Time.get_unix_time_from_system()) - 7 * 86400
	var sessions: int = 0
	var ms: int = 0
	var games: Dictionary = {}
	for entry in MainCfg.games:
		var folder: String = entry[0]
		var gu: GenericGameUtil = GenericGameUtil.new(folder, folder, 0, 5, 0)
		for rec: Dictionary in gu.read_sessions():
			if int(rec.get("ts", 0)) >= cutoff:
				sessions += 1
				ms += int(rec.get("session_ms", 0))
				games[folder] = true
	return {"sessions": sessions, "minutes": int(round(float(ms) / 60000.0)),
			"games": games.size()}
