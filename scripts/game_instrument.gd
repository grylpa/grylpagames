extends RefCounted
class_name GameInstrument

# The per-game panel: the one measurement a game is uniquely placed to make.
#
# This turns a game's per-trial log into a control ready to be shown. It is deliberately separate
# from the scores window, so adding an instrument to a game does not mean editing a shared screen,
# and a game with nothing special simply has no entry here.
#
# THE TAB EXISTS FOR EVERY GAME, and always shows something:
#
#   1. the four games below get their own picture, drawn from the per-trial log
#   2. a game that asks a yes/no question gets its four cells as a 2x2
#   3. anything else gets a plain readout of the numbers that game keeps
#   4. and where there is not yet enough, it says what is still needed and how much
#
# A tab that appears and disappears tells the player nothing, and leaves them no way to learn the
# view exists at all.

# The games whose own measurement IS a chart. These are shown as an extra metric in the Charts tab,
# beside score / time / accuracy — a chart belongs with the charts, and a separate tab holding one
# picture is a distinction the player would have to learn for no reason.
const CHART_GAMES: Dictionary = {
	"dino": "Recall",
	# Weris looks for the same person round after round (2026-12-26): the time per round is that person being remembered better. What
	# each extra face in the crowd costs, its chart before, is said in words on the Details tab (_findings).
	"weris": "Rounds",
	# Gorilla's rounds log each lost baby -- how far away it appeared, whether it was rescued, how long
	# it took. (Its "Counting" chart went with its count question, 2026-11-09.)
	"gorilla": "Rescue",
	"monkeyc": "Rules",
	# The three games that flash something off to one side. Their panel is a 3x3 laid out like
	# the screen, because "which corner do I keep missing" is a question about a place.
	"didi": "Directions",
	"ddooo": "Directions",
	"pop": "Edges",
	# Mosaic plays the same picture for several rounds; its view is each level's time per round --
	# the learning curve on one picture. Read from the session records, not from trials.
	"mosaic": "Rounds",
	# Lighthouse records its crossings the same way, and on a same-sea level a falling line is the
	# sea being learned.
	"lighthouse": "Rounds",
}

# The games whose own view is time per round, per level (_round_curves), and what that time is.
const ROUND_GAMES: Dictionary = {"mosaic": "time to rebuild", "lighthouse": "time to the pier", "weris": "time to find"}

# Polka Dots has a view of its own too, but not a curve: it compares two CONDITIONS rather than
# plotting a metric against a scale, so it sits in the Charts tab as a pair of bars.

# SUFFICIENCY, and it is not the same thing as variety.
#
# An earlier version asked only for two distinct buckets, which one session could satisfy with a
# dozen trials — and would then draw a confident-looking curve out of noise. That is exactly the
# failure the plan's own pitfalls warn about, so these floors match the rest of the system: the
# baseline skips warm-up sessions and ignores thin ones, and so does this.
const MIN_SESSIONS: int = 3        # separate sittings that contributed trials
const MIN_PER_BUCKET: int = 4      # samples before a bucket is worth averaging
const MIN_BUCKETS: int = 2         # points needed to have a shape at all

# A game's OWN VIEW: the one picture it is uniquely placed to draw. It occupies a single extra
# metric slot in the Charts tab, whether it happens to be a curve or a table.
#
#   dino / weris / gorilla   a curve      (accuracy against lag, time against round, rescue time
#                                         against how far away the baby appeared)
#   polkadots                two bars     (accuracy with the choices up, against from memory)
#   the other yes/no games   a 2x2        (said yes / said no against was yes / was no)
#
# All of them are PICTURES, so all of them belong with the charts. The Summary tab is words and
# numbers — a verdict, a difficulty note, a readout — and mixing a picture into it produced exactly
# the "these two things are unrelated" problem twice over.
const YES_NO_GAMES: Array = ["aliens", "sortingrobots", "dino", "dinoback", "friends", "whack"]

# Games whose answer is a THREE-way choice, drawn as a 3x3 of what was right against what was
# chosen. The 2x2 cannot express these: with three destinations "wrong" splits three ways, and
# which way it split is the only thing a matrix adds to a percentage.
#
# Each entry is the option labels in the game's own index order, used for both axes.
const THREE_WAY_GAMES: Dictionary = {
	"bucketmadness": ["Left", "Dumpster", "Right"],
}

static func has_chart(folder: String) -> bool:
	return CHART_GAMES.has(folder)

static func has_own_view(folder: String) -> bool:
	return has_chart(folder) or folder == "polkadots" or YES_NO_GAMES.has(folder) \
		or THREE_WAY_GAMES.has(folder)

# What the extra metric button says. Named after the measurement, since it sits beside "Score" and
# "Avg Time" which are also named after theirs.
static func chart_metric_name(folder: String) -> String:
	if CHART_GAMES.has(folder):
		return str(CHART_GAMES[folder])
	if folder == "polkadots":
		# Not "Letters": the view is not about individual characters. What it separates is the
		# round played with the choices on screen from the same round played from memory.
		return "Memory"
	if YES_NO_GAMES.has(folder) or THREE_WAY_GAMES.has(folder):
		return "Answers"
	return "Detail"

# Friendly names for the game-specific counters, so a readout is readable rather than a dump of
# field names. Anything not listed here is simply not shown.
const METRIC_LABELS: Dictionary = {
	"creatures_stopped": "Creatures stopped", "creatures_parked": "Creatures that got through",
	"door_actions": "Door changes", "deliveries": "Delivered", "collisions": "Collisions",
	"jobs_assigned": "Jobs assigned", "jobs_cancelled": "Jobs canceled",
	"span": "Longest order held", "rounds_right": "Rounds correct", "rounds_wrong": "Rounds wrong",
	"cycles": "Cycles completed", "no_answer": "Left unanswered",
	# Both say what the number IS, not just what it is called. "Lapses" and "spread" are the terms
	# the code uses; neither tells a player what was counted or what it was measured across.
	"rt_lapses": "Very slow rounds",
	"rt_sd": "How much your answer time varies",
	"rt_mean": "Typical answer time",
	"jumped_ahead": "Jumped ahead", "fell_back": "Fell back",
	# The breathing games and typit keep their own vocabulary, and without these their Detail tab
	# fell through to "play a session" even with a full history behind it.
	"duration_min": "Minutes practised", "mean_interval_ms": "Typical breath length",
	"bpm": "Breaths per minute", "num_taps": "Breaths marked",
	"missed_breaths": "Out of rhythm", "num_reversals": "Cycles", "missed_cycles": "Out of rhythm",
	"session_ps": "Following the path", "react_ms": "Reaction time",
	"cycles_opened": "Safe turns", "speed_cpm": "Typing speed", "wpm": "Words a minute",
	"first_time_pct": "Right first time",
	"mistake_rate": "Mistakes", "dist_pct": "How far off the key's center",
	# Ants. Without these its readout listed nothing and fell through to "play a session" under
	# twenty sessions' worth of graphs -- the same trap the breathing games fell into above.
	"crumbs_through": "Crumbs that got past you", "ants_killed": "Ants crushed",
	"obstacles_moved": "Obstacles lifted and reused",
	"placements_wasted": "Placed where nothing was walking",
	"roads_missed": "New roads never answered", "roads_unseen": "New roads never looked at",
	"react_mean": "Typical time to act",
}

# Keys that are a RATE or a TYPICAL value, so a total across sessions would be meaningless — a
# breathing rate summed over five sittings is not a number about anything.
const AVERAGED: Array = ["rt_mean", "rt_sd", "mean_interval_ms", "bpm", "session_ps", "react_ms",
	"speed_cpm", "mistake_rate", "dist_pct", "duration_min", "react_mean", "wpm", "first_time_pct"]

# What the tab should show: either the panel, or a plain statement of what is still missing.
# Always returns a Control for a game that has an instrument.
# The game's own view, ready to drop into the Charts tab. Null where it has none, or has not been
# played enough to draw one.
static func chart_for(folder: String) -> Control:
	if not has_own_view(folder):
		return null
	var gu: GenericGameUtil = GenericGameUtil.new(folder, folder, 0, 5, 0)
	if ROUND_GAMES.has(folder):
		# (Weris' rounds take a second or two: whole seconds, and tenths too, gave its scale the same number twice)
		return _round_curves(gu, str(ROUND_GAMES[folder]), 2 if folder == "weris" else 0)
	if has_chart(folder) or folder == "polkadots":
		if gu.read_trial_blocks().size() < MIN_SESSIONS:
			return null
		return _body_for(folder)
	if THREE_WAY_GAMES.has(folder):
		return _choice_cells(gu, THREE_WAY_GAMES[folder] as Array)
	return _four_cells(gu)

# The rows the Summary tab shows, in this order, and what to call each one.
#
# The same shape as the global "Your progress" overlay, one zoom level in: a row per METRIC this
# game measures rather than a row per category, drawn from this game's own sessions only. A game
# shows the rows it actually has -- most have the first three, the calm games and typit speak their
# own vocabulary, and nothing invents a row out of data that was never recorded.
#
# Direction (which way is better) is NOT repeated here; it comes from StatsOverview.METRICS, so the
# two screens cannot disagree about whether a rising line is good news.
# WHERE A SPREAD OF ANSWER TIMES MEANS ANYTHING.
#
# The number is how much the answer times vary within a session. That is about the PLAYER only
# where a round is the same job as the round before it: the occasional very slow answer is
# attention going elsewhere, and it moves before the average does.
#
# Where each round is a different amount of work the number still moves, but it is measuring the
# ROUNDS. In Change one board is four coins and the next is nine. In the planning and navigation
# games a "round" is a whole level, so its length is the level's design. Those games keep Speed
# and Accuracy, which survive uneven rounds, and lose the spread.
const EVEN_ROUNDS: Array = [
	# one quick judgment per item, repeated
	"aliens", "sortingrobots", "bucketmadness", "whack", "ptbits",
	# one shuffle, one theft, two answers
	"pickpocket",
	# one flash, one answer
	"didi", "ddooo", "pop", "ooo", "polkadots",
	# one card, one answer
	"dino", "dinoback", "movingcards", "couples", "friends", "weris",
]

# EVERY NAME HERE NAMES THE QUANTITY ITS LINE PLOTS, not a virtue. The row's small graph draws the
# number itself -- a falling line under "Answer time" is a player getting faster -- so a name like
# "Speed" or "Steadiness" over a lower-is-better number contradicted its own line: speed went up
# while the line went down. The verdict word beside it (improving / steady / worse) is what says
# which way is good. Rows on the Progress screen are different: they are CATEGORIES mixing several
# games' metrics, so there "up = better" is the only thing that can work.
const SUMMARY_ROWS: Dictionary = {
	# NAMED SO IT EXPLAINS ITSELF, and named for what it COUNTS. "Consistency" said nothing about
	# what was consistent; "Steadiness", which replaced it, named a virtue over a number where
	# higher means LESS steady, and once the row's line stopped being sign-flipped that name ran
	# the opposite way to its own graph. "Unevenness" goes up when the line goes up.
	"flash_threshold_ms": "Shortest flash you catch (about 4 in 5 right)",
	"rt_cv": "Ups and downs",
	"react_cv": "Ups and downs",
	"rt_mean": "Answer time (typical)",
	"react_mean": "Answer time (typical)",
	"pct_correct": "Accuracy",
	"missed_breaths": "Out of rhythm",
	"missed_cycles": "Out of rhythm",
	"session_ps": "Following the path",
	"speed_cpm": "Typing speed",
	# Night Wire (2026-12-05): its pace, its keys right first time, and its aim
	"wpm": "Words a minute",
	"first_time_pct": "Right first time",
	"dist_pct": "Off the key's center",
	# (Typit's "mistake_rate" tile is gone: "Right first time" says the same, the other way up)
	"cycles_opened": "Safe turns",
	"rounds_lost": "Rounds lost (caught, or starved)",
	# The games that keep counts rather than answers. Named for what the number IS, since a bare
	# "Overflows" beside a sparkline says nothing about which way is good.
	"span": "Longest order held",
	# the KEY keeps the spelling saved sessions and StatsOverview use; only the wording is American
	"jobs_cancelled": "Changes of plan (jobs assigned then canceled)",
	"collisions": "Collisions",
	"creatures_stopped": "Turned back (creatures you stopped)",
	# Ants is an interdiction game: the colony is trying to carry food home and the player is
	# trying to stop it. Both numbers are direct consequences of where things were put.
	"crumbs_through": "Crumbs that got past you",
	"ants_killed": "Ants crushed (they are not the target)",
	"obstacles_moved": "Obstacles lifted and reused",
	"placements_wasted": "Placed where nothing was walking",
	"roads_missed": "New roads never answered",
	"roads_unseen": "New roads never even looked at",
	"solve_ms": "Time to rebuild the picture (last round)",
	"crossing_ms": "Time to reach the pier (last round)",
	"faster_pct": "How much faster by the last round",
	"first_try_pct": "Pieces right in the first round",
	"failed_rounds": "Rounds that ran out of time",
	# 2026-12-03: the readings each game was missing (see docs/game-audit-2026-12.md)
	"cup_pct": "Ball found under the right cup",
	"street_pct": "Street read right (thief or victim)",
	"extra_coins": "Extra coins per payment (beyond the fewest)",
	"level_score": "Points for the level",
	"wait_n": "Passengers picked up",
	"wait_mean": "How long passengers waited for a taxi",
	"lure_error_pct": "Fooled by a near match (one card off)",
	"after_change_pct": "Mistakes just after the gates swap",
	"balls_lost_pct": "Balls lost",
	"order_errors_per_delivery": "Stops reached out of turn (per delivery)",
	"wrong_rooms_per_q": "Wrong rooms per question",
	"goal_pct": "Runs that reached the goal",
}

# Sessions drawn in a Summary row's sparkline.
const SUMMARY_SPARK_LEN: int = 12

# How many timed answers a session of this game typically has. Zero when it never recorded one,
# which reads as "not enough" and is the right answer for a game with no timed answers at all.
static func _typical_n(sessions: Array, key: String) -> float:
	var ns: Array = []
	for rec: Dictionary in sessions:
		if rec.has(key):
			ns.append(float(rec[key]))
	return SessionStats.median(ns) if not ns.is_empty() else 0.0

# This game's own rows, or null when it has recorded nothing that can fill one.
static func summary_rows_for(folder: String) -> Control:
	var made: Array = _metric_rows(folder)
	if made.is_empty():
		return null
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 6)
	for m: Dictionary in made:
		for cell: Control in ScreenBackdrop.stats_row_cells(str(m["name"]), m["vals"], int(m["state"])):
			grid.add_child(cell)
	return grid

# The metrics behind the verdict, each {"name", "vals" (distance from usual, oldest first), "state"}.
static func _metric_rows(folder: String) -> Array:
	var out: Array = []
	var gu: GenericGameUtil = GenericGameUtil.new(folder, folder, 0, 5, 0)
	var all: Array = gu.read_sessions()
	if all.is_empty():
		return out
	var sessions: Array = StatsBaseline.for_task(all, StatsBaseline.busiest_task(all))
	if sessions.is_empty():
		return out
	var shown_names: Array = []
	for metric: String in SUMMARY_ROWS.keys():
		if not StatsOverview.METRICS.has(metric) or not StatsBaseline.shows_metric(folder, metric):
			continue
		# The game has to have RECORDED it. Without this every game grows every row, and a breathing
		# row on a sorting game says "not yet" forever.
		var seen: bool = false
		for rec: Dictionary in sessions:
			# (Night Wire's aim is 0 on a real keyboard: there was no tap to measure)
			if rec.has(metric) and not (metric == "dist_pct" and float(rec[metric]) <= 0.0):
				seen = true
				break
		# (StatsBaseline.for_task has already worked out the accuracy where a game keeps only what it is made of)
		if not seen:
			continue
		# A SPREAD needs samples. "Consistency" is rt_cv, the variability of the answer times
		# within a session -- and Apprentice asks three questions a session, so it was a standard
		# deviation over three numbers presented as a finding.
		#
		# SessionStats.MIN_TRIALS_FOR_TREND exists for exactly this and StatsBaseline.for_task()
		# enforces it, but reads `n_trials` with a default of "enough" and almost no game writes
		# one -- so the guard has been inert everywhere except the yes/no games. Gated here per
		# METRIC rather than per session, because a session too short for a spread can still be
		# perfectly good for accuracy: three answers out of three is a real three answers.
		# A SPREAD needs both comparable rounds and enough of them. Apprentice asks three
		# questions a session, so its row was a standard deviation over three numbers; Change
		# has more, but each board is a different amount of arithmetic, so the spread is about
		# the boards. Gated per METRIC rather than per session: a session too short for a spread
		# can still be perfectly good for accuracy — three answers out of three is a real three.
		if metric.ends_with("_cv"):
			if not EVEN_ROUNDS.has(folder):
				continue
			if _typical_n(sessions, metric.trim_suffix("_cv") + "_n") \
					< SessionStats.MIN_TRIALS_FOR_TREND:
				continue
		# ONE ROW PER NAME. missed_breaths and missed_cycles are both "Rhythm" -- different games
		# count a different thing and only one of them is ever real for a given game -- so a record
		# carrying both (a game that changed its columns, or seeded data) drew the row twice.
		if shown_names.has(str(SUMMARY_ROWS[metric])):
			continue
		shown_names.append(str(SUMMARY_ROWS[metric]))
		var higher_better: bool = bool(StatsOverview.METRICS[metric])
		var st: Dictionary = StatsBaseline.state_for(sessions, metric, higher_better)
		var vals: Array = _z_for(sessions, metric)
		var last: float = NAN
		for k: int in range(sessions.size() - 1, -1, -1):
			if (sessions[k] as Dictionary).has(metric):
				last = float(sessions[k][metric])
				break
		out.append({"name": str(SUMMARY_ROWS[metric]), "vals": vals, "metric": metric, "last": last,
			"band": StatsBaseline.band(sessions, metric), "higher_better": higher_better,
			"state": int(st.get("state", StatsBaseline.State.UNKNOWN))})
	return out

# One metric's recent sessions as "how far from your usual", in the metric's OWN direction.
#
# This used to flip the sign of every lower-is-better metric so that up always meant better -- and
# every row is named after the quantity, not the goodness. So a player letting fewer crumbs through
# saw a RISING line under "Crumbs that got past you", and a player getting faster saw "Speed" with
# a line that disagreed with its own name. The line now shows the number named on the row, and the
# verdict word beside it says whether that is good.
# Empty when there is no baseline yet, which is the honest answer -- a flat line at zero would read
# as "exactly average" for a player the app has barely met.
static func _z_for(sessions: Array, metric: String) -> Array:
	var b: Dictionary = StatsBaseline.band(sessions, metric)
	if not bool(b.get("ok", false)) or float(b.get("sd", 0.0)) <= 0.0:
		return []
	var out: Array = []
	for rec: Dictionary in sessions:
		if not rec.has(metric):
			continue
		var z: float = (float(rec[metric]) - float(b["mean"])) / float(b["sd"])
		out.append(z)
	if out.size() > SUMMARY_SPARK_LEN:
		out = out.slice(out.size() - SUMMARY_SPARK_LEN)
	return out

# THE SUMMARY TAB: what this game says about how you are doing. Its type was raised a few steps
# (the verdict 16 -> 21, the notes and readout 12-15 -> 14-18): at the old sizes the tab was a few
# small lines over a mostly empty card.
#
# The verdict and the difficulty note first, because they are the answer to the question people
# open this for. Then anything the game measures that is NOT a chart — a confusion matrix, the
# four-cell breakdown, a readout of its own counters. The charts live with the charts.
static func summary_for(folder: String) -> Control:
	var gu: GenericGameUtil = GenericGameUtil.new(folder, folder, 0, 5, 0)
	var all: Array = gu.read_sessions()
	var sessions: Array = StatsBaseline.for_task(all, StatsBaseline.busiest_task(all))
	# Everything here is about ONE level -- the one played most, so there is a usual to compare with -- and
	# says which: "a harder level" and "your usual" meant nothing without it (2026-12-04).
	var where: String = _level_of(folder, all, sessions)
	var v: Dictionary = StatsBaseline.verdict(sessions, where, folder)

	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", int(MainGlobals.ui_font_size(8)))

	# THE VERDICT, as the book's top card: a badge of its state, the sentence, the difficulty note.
	var air: Control = Control.new()
	air.custom_minimum_size = Vector2(0, MainGlobals.ui_font_size(2))
	col.add_child(air)
	col.add_child(_verdict_card(int(v["state"]), str(v["trend"]), str(v["challenge"])))

	# THE BREAKDOWN BEHIND IT: one card per metric of this game, its recent sessions against its usual
	# range. The verdict above is a single sentence drawn from these.
	var made: Array = _metric_rows(folder)
	if not made.is_empty():
		col.add_child(ScoreBook._day_header("Your last play" + ((" at " + where) if where != "" else "")))
		var tiles: GridContainer = GridContainer.new()
		tiles.columns = 2 if made.size() > 1 else 1
		tiles.add_theme_constant_override("h_separation", int(MainGlobals.ui_font_size(8)))
		tiles.add_theme_constant_override("v_separation", int(MainGlobals.ui_font_size(8)))
		tiles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for m: Dictionary in made:
			tiles.add_child(_metric_tile(m, folder))
		col.add_child(tiles)

	# Where the game's own picture is a CHART it is not repeated here -- it is a metric in the Charts
	# tab. Its headline is worth a card of prose, though, since that is the finding.
	if has_chart(folder):
		var lines: Array = _findings(folder, gu, sessions, where)
		if not lines.is_empty():
			col.add_child(ScoreBook._day_header("What your plays show"))
			for line: String in lines:
				col.add_child(_finding_card(line))
		return col

	# (A "Your last 5 sessions" list stood here, 2026-12-05: it summed the same measures as the tiles above, which
	# already show the last play against the player's usual -- dropped as a repeat.)
	return col

# The level the given sessions were played at, by its name on the ladder ("Level 4"), or "" where the sessions
# are not one level (the breathing games' tasks are a pattern and a length).
static func _level_of(folder: String, all: Array, sessions: Array) -> String:
	if sessions.is_empty():
		return ""
	var rec: Dictionary = sessions[sessions.size() - 1]
	var task: Dictionary = rec.get("task", {})
	# These plays share one task. Most games' task IS the level; one described by its settings (Dino, Weris, Mosaic...)
	# is named too when every play of it was at that one level (they went unnamed until 2026-12-24).
	if not rec.has("level"):
		return ""
	if not task.has("level"):
		for r: Dictionary in sessions:
			if int(r.get("level", -1)) != int(rec["level"]):
				return ""
	var res: Dictionary = LevelProgress.for_game(folder, all)
	var order: Dictionary = res.get("order", {})
	var lid: int = int(rec["level"])
	if not order.has(lid):
		return ""
	return LevelProgress.level_name(res, int(order[lid]))

static func _state_kind(state: int) -> int:
	match state:
		StatsBaseline.State.STEADY:
			return 1
		StatsBaseline.State.IMPROVING:
			return 2
		StatsBaseline.State.WATCH:
			return 3
	return 0

static func _text_label(text: String, color: Color, desktop_size: int) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_override("font", MainGlobals.get_text_font())
	MainGlobals.set_font_size(l, desktop_size)
	l.add_theme_color_override("font_color", color)
	return l

static func _padded(inner: Control, pad: int) -> MarginContainer:
	var mc: MarginContainer = MarginContainer.new()
	mc.add_theme_constant_override("margin_left", pad)
	mc.add_theme_constant_override("margin_right", pad)
	mc.add_theme_constant_override("margin_top", int(pad * 0.8))
	mc.add_theme_constant_override("margin_bottom", int(pad * 0.8) + 2)
	mc.add_child(inner)
	return mc

static func _verdict_card(state: int, trend: String, challenge: String) -> Control:
	var card: ScoreBook.Card = ScoreBook.Card.new()
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", int(MainGlobals.ui_font_size(12)))
	var mark: ScoreBook.StateMark = ScoreBook.StateMark.new()
	mark.kind = _state_kind(state)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(mark)
	var txt: VBoxContainer = VBoxContainer.new()
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	txt.add_theme_constant_override("separation", 2)
	txt.add_child(_text_label(trend, ScoreBook.TEXT, 19))
	if challenge != "":
		txt.add_child(_text_label(challenge, ScoreBook.MUTED, 15))
	h.add_child(txt)
	card.add_child(_padded(h, int(MainGlobals.ui_font_size(12))))
	return card

# A measure's number as people read it: [number, unit]. Times in seconds, spreads and rates in percent.
static func _metric_text(metric: String, v: float) -> Array:
	if is_nan(v):
		return ["--", ""]
	if metric.ends_with("_cv"):
		return ["%d" % int(round(v * 100.0)), "%"]
	# every time in SECONDS (2026-12-05, plain words: "ms" was a unit to decode)
	if metric in ["rt_median", "rt_sd"] or metric.ends_with("_mean") or metric.ends_with("_ms"):
		var sec: float = v / 1000.0
		return ["%.2f" % sec if sec < 10.0 else "%.1f" % sec, "s"]
	if metric.ends_with("_pct") or metric in ["pct_correct", "mistake_rate", "session_ps"]:
		return ["%d" % int(round(v)), "%"]
	if metric == "speed_cpm":
		return ["%d" % int(round(v)), "per min"]
	if metric == "wpm":
		return ["%d" % int(round(v)), "a minute"]
	if absf(v - round(v)) < 0.05 or absf(v) >= 10.0:      # ("717.2 crumbs": a tenth says nothing there)
		return ["%d" % int(round(v)), ""]
	return ["%.1f" % v, ""]

# One measure as a tile: its name and what it is, how the last play compares in words, then two labeled
# numbers: "Last play" and "Your usual". Real numbers, not a line of distances from an average nobody was shown.
# [above, below] for a measure: the words that say which way a number moved, about the number itself.
static func _side_words(metric: String) -> Array:
	if metric in ["rt_mean", "react_mean", "rt_median"]:
		return ["slower", "faster"]
	if metric.ends_with("_ms") or metric == "wait_mean":
		return ["longer", "shorter"]
	return ["higher", "lower"]

static func _metric_tile(m: Dictionary, folder: String = "") -> Control:
	var card: ScoreBook.Plain = ScoreBook.Plain.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", int(MainGlobals.ui_font_size(3)))
	var metric: String = str(m["metric"])
	var last: float = float(m["last"])
	var row_name: String = str(m["name"])
	var head: String = row_name
	var note: String = ""
	var open_at: int = row_name.find(" (")
	if open_at > 0 and row_name.ends_with(")"):
		head = row_name.substr(0, open_at)
		note = row_name.substr(open_at + 2, row_name.length() - open_at - 3)
	# what the measure IS, in a player's words ("typical" under "Answer time" read as the number's label)
	note = str(TILE_NOTES.get(metric, note))
	if metric in ["rt_mean", "react_mean"] and TIME_WORDS.has(folder):
		head = str(TIME_WORDS[folder][0])
		note = str(TIME_WORDS[folder][1])
	# The verdict ON THE NUMBER SHOWN, in its own words: "slower than usual" beside a time, never a rating
	# ("lower than usual" beside a time that had gone UP read backwards). A gauge with a band and a dot was
	# tried and nobody could read it (2026-12-04).
	var b: Dictionary = m["band"]
	var known: bool = bool(b.get("ok", false)) and not is_nan(last)
	var pill: ScoreBook.Tag = ScoreBook.Tag.new()
	if known:
		var side: int = 0
		if last > float(b["hi"]):
			side = 1
		elif last < float(b["lo"]):
			side = -1
		var words: Array = _side_words(metric)
		if side == 0:
			pill.text = "as usual"
			pill.color = ScoreBook.GREEN
		else:
			pill.text = str(words[0] if side > 0 else words[1]) + " than usual"
			var better: bool = (side > 0) == bool(m["higher_better"])
			pill.color = ScoreBook.GREEN if better else ScoreBook.ORANGE
	else:
		pill.text = "not yet"
		pill.color = ScoreBook.MUTED
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	var hl: Label = _text_label(head, ScoreBook.TEXT, 16)
	# A wide pill beside a long name left the name a letter's width on a phone ("Mistak / es"): there it stands under it.
	# (the pill sizes itself only once it is in the tree: its width is worked out here, as Tag does)
	var tag_fs: int = MainGlobals.ui_font_size(12)
	var pill_w: float = MainGlobals.get_text_font().get_string_size(pill.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tag_fs).x + float(tag_fs) * 1.3
	var longest: float = 0.0
	for word: String in head.split(" "):
		longest = maxf(longest, MainGlobals.get_text_font().get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1,
			MainGlobals.ui_font_size(16)).x)
	top.add_child(hl)
	v.add_child(top)
	if longest + 8.0 + pill_w > MainGlobals.full_screen_size.x * 0.5 - 60.0:
		pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		v.add_child(pill)
	else:
		top.add_child(pill)
	if note != "":
		v.add_child(_text_label(note, ScoreBook.MUTED, 12))
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.custom_minimum_size = Vector2(0, MainGlobals.ui_font_size(4))
	v.add_child(spacer)
	# TWO LABELED NUMBERS, nothing left to guess: "Last play" and "Your usual", one under the other
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", int(MainGlobals.ui_font_size(12)))
	grid.add_theme_constant_override("v_separation", int(MainGlobals.ui_font_size(2)))
	grid.add_child(_row_caption("Last play"))
	grid.add_child(_row_value(_value_text(metric, last), ScoreBook.TEXT, 18))
	grid.add_child(_row_caption("Your usual"))
	if known:
		grid.add_child(_row_value(_value_text(metric, float(b["mean"]) if metric == "faster_pct" else maxf(0.0, float(b["mean"]))), ScoreBook.TEXT, 18))
	else:
		# (wraps: on a phone, in one line, two tiles side by side were wider than the screen and the page was cut at both sides)
		var few: Label = _row_value("a few more plays", ScoreBook.MUTED, 14)
		few.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		few.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(few)
	v.add_child(grid)
	card.add_child(_padded(v, int(MainGlobals.ui_font_size(11))))
	return card

# WHAT A GAME'S TIME IS (2026-12-24): "Answer time: how long you take to answer" over the 50 s a truck needs for its round
# meant nothing. [name, what it is]; a game not here asks questions, and its time is an answer's.
const TIME_WORDS: Dictionary = {
	"aliens": ["Time to pick one up", "from its landing until you take it"],
	"ants": ["Time to block a road", "from seeing a new road until you act on it"],
	"change": ["Time to pay", "for one payment"],
	"couples": ["Time to find the pair", "for one board"],
	"delemfp": ["Time for a round trip", "until the truck's last delivery"],
	"deliverem": ["Time for a truck", "from setting off to its last delivery"],
	"gorilla": ["Time to a rescue", "from a baby's first cry"],
	"guidem": ["Time for a car", "from arriving until it is parked"],
	"lightsout": ["Time to the goal", "for one run"],
	"mmm": ["Time to find the room", "for one question"],
	"ptbits": ["Time for a ball", "from dropping until it is in"],
	"tipscales": ["Time for a puzzle", ""],
	"weris": ["Time to find the face", "for one crowd"],
	"whack": ["Time to hit", "from its popping up"],
	"wolves": ["Time to reach a stray", "from a sheep's leaving the flock"],
}

static func time_name(folder: String) -> String:
	return str(TIME_WORDS[folder][0]) if TIME_WORDS.has(folder) else "Answer time"

# What each measure is, under its name on a Details tile.
const TILE_NOTES: Dictionary = {
	"rt_mean": "how long you take to answer",
	"faster_pct": "the last round against the first",
	"react_mean": "how long you take to answer",
	"rt_cv": "how much your answer times vary",
	"react_cv": "how much your answer times vary",
	"pct_correct": "answers you got right",
	"mistake_rate": "keys typed wrong",
	"speed_cpm": "letters typed a minute",
	"wpm": "words typed right, a minute",
	"first_time_pct": "letters right without fixing them",
	"dist_pct": "how far from a key's center you tap",
}

static func _value_text(metric: String, x: float) -> String:
	if metric == "faster_pct" and x < 0.0:
		return "%d%% slower" % int(round(-x))      # (Mosaic: "How much faster by the last round: -20%")
	var t: Array = _metric_text(metric, x)
	var unit: String = str(t[1])
	if unit == "":
		return str(t[0])
	return str(t[0]) + ("" if unit == "%" else " ") + unit

static func _row_caption(text: String) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_override("font", MainGlobals.get_text_font())
	MainGlobals.set_font_size(l, 13)
	l.add_theme_color_override("font_color", ScoreBook.MUTED)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l

static func _row_value(text: String, color: Color, desktop_size: int) -> Label:
	# the text face: the display face slashes its zero, and a lone "0" read as a "no" sign
	var l: Label = ScoreBook._label(text, color, desktop_size, true)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l

static func _finding_card(text: String) -> Control:
	var card: ScoreBook.Plain = ScoreBook.Plain.new()
	card.accent = ScoreBook.GOLD
	card.add_child(_padded(_text_label(text, ScoreBook.TEXT, 16), int(MainGlobals.ui_font_size(14))))
	return card

static func _in_card(inner: Control) -> Control:
	var card: ScoreBook.Plain = ScoreBook.Plain.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(_padded(inner, int(MainGlobals.ui_font_size(12))))
	return card

# The divider between two sections of the Summary tab. The FRAME's colour, not a grey: these lines
# sit inside the framed panel, and a grey hairline across it reads as a seam rather than as a
# division the panel itself is making.
static func _rule() -> Control:
	var line: ColorRect = ColorRect.new()
	line.color = ScreenBackdrop.PANEL_FRAME
	line.custom_minimum_size = Vector2(0, 1)
	return line

# The fitted line's headline, in words and rounded to whole units: a person's response has no
# meaningful fraction of a millisecond, and a bare number beside a chart names nothing.
static func _findings(folder: String, gu: GenericGameUtil, sessions: Array, where: String) -> Array:
	var out: Array = []
	var c: Control = null
	if folder == "weris":
		out.append(_rounds_sentence(sessions, where))
		if gu.read_trial_blocks().size() >= MIN_SESSIONS:
			c = _search_slope(gu.read_trials())
	else:
		c = chart_for(folder)
	if c != null:
		out.append(_slope_sentence(folder, c))
		c.free()
	return out.filter(func(line: String) -> bool: return line != "")

# WERIS, the same person round after round: how long the first look takes against the last, and how often each is right.
static func _rounds_sentence(sessions: Array, where: String) -> String:
	var times: Dictionary = {}        # round -> [ms, ...], one a play
	var right: Dictionary = {}
	var asked: Dictionary = {}
	for rec: Dictionary in sessions:
		var ms: Array = rec.get("round_times_ms", [])
		var r: Array = rec.get("round_right", [])
		var a: Array = rec.get("round_asked", [])
		for k in mini(ms.size(), mini(r.size(), a.size())):
			if int(ms[k]) > 0:
				if not times.has(k + 1):
					times[k + 1] = []
				(times[k + 1] as Array).append(float(ms[k]))
			right[k + 1] = int(right.get(k + 1, 0)) + int(r[k])
			asked[k + 1] = int(asked.get(k + 1, 0)) + int(a[k])
	if not times.has(1) or times.size() < 2:
		return ""
	var last: int = 1
	for k: int in times.keys():
		last = maxi(last, k)
	var t1: float = SessionStats.mean(times[1]) / 1000.0
	var t2: float = SessionStats.mean(times[last]) / 1000.0
	var line: String = "%sou find a person in %.1f s the first time you look for them, and in %.1f s in round %d." % [
		("At " + where + " y") if where != "" else "Y", t1, t2, last]
	if int(asked[1]) >= 8 and int(asked[last]) >= 8:
		var p1: int = roundi(100.0 * float(right[1]) / float(asked[1]))
		var p2: int = roundi(100.0 * float(right[last]) / float(asked[last]))
		if absi(p2 - p1) >= 4:
			line += " You pick the right person %d%% of the time in round 1, and %d%% in round %d." % [p1, p2, last]
	return line

static func _slope_sentence(folder: String, body: Control) -> String:
	if not (body is ChartControl):
		return ""
	var m: float = (body as ChartControl).fit_slope()
	match folder:
		"weris":
			return "The bigger the crowd, the longer you look: about %.2f s more for each extra face." % absf(m)
		"dino":
			return "The longer ago you saw a card, the harder it is to remember: about %d%% fewer right for each card shown since." % int(round(absf(m)))
		"gorilla":
			if m < 0.05:
				return ""      # ("about 0.0 s more")
			return "Babies further away take longer to rescue: about %.1f s more for each extra step." % m
	return ""

static func _verdict_color(state: int) -> Color:
	match state:
		StatsBaseline.State.WATCH:
			return ScreenBackdrop.STATS_MARK
		StatsBaseline.State.IMPROVING:
			return ScreenBackdrop.STATS_STEADY
		StatsBaseline.State.STEADY:
			return Color(0.82, 0.85, 0.89, 1.0)
	return Color(0.62, 0.65, 0.70, 1.0)

static func _body_for(folder: String) -> Control:
	var gu: GenericGameUtil = GenericGameUtil.new(folder, folder, 0, 5, 0)
	if not (CHART_GAMES.has(folder) or folder == "polkadots"):
		# No bespoke instrument: the grid where the game records what it asked against what the
		# player answered, and its own recorded numbers otherwise. Routed the same way as
		# chart_for(), so the two cannot disagree about which panel a game gets.
		var grid: Control = _choice_cells(gu, THREE_WAY_GAMES[folder] as Array) \
			if THREE_WAY_GAMES.has(folder) else _four_cells(gu)
		if grid != null:
			return grid
		var readout: Control = _summary(gu)
		if readout != null:
			return readout
		return _waiting("There's nothing from this game to show here yet.")
	if ROUND_GAMES.has(folder):
		var rc: Control = chart_for(folder)
		return rc if rc != null else _waiting("Finish a round and its time shows here.")
	var blocks: Array = gu.read_trial_blocks()
	var sessions: int = blocks.size()
	if sessions < MIN_SESSIONS:
		return _waiting(_sessions_needed_text(MIN_SESSIONS - sessions))

	var trials: Array = gu.read_trials()
	var panel: Control = null
	match folder:
		"dino":
			panel = _lag_curve(trials)
		"polkadots":
			panel = _visibility_split(trials)
		"gorilla":
			panel = _rescue_distance(trials)
		"monkeyc":
			panel = _rule_breakdown(trials)
		"didi", "ddooo", "pop":
			panel = _direction_rose(trials, folder == "didi")
	if panel != null:
		return panel
	# Enough sessions, but not yet the right SPREAD of them. Say which, in the game's own terms.
	return _waiting(_variety_needed_text(folder))

static func _sessions_needed_text(n: int) -> String:
	if n == 1:
		return "One more play and this will start to fill in."
	return "%d more plays and this will start to fill in." % n

# Why a game with enough sessions still cannot draw. Each of these is a real property of the game,
# not a generic "keep playing".
static func _variety_needed_text(folder: String) -> String:
	match folder:
		"dino":
			return ("This compares how well you recognize a card against how long ago you saw it,\n"
				+ "so it needs more rounds where cards come back after different gaps.")
		"polkadots":
			return ("This compares how you do with the options on screen against from memory,\n"
				+ "so it needs a few more rounds of each.")
		"gorilla":
			return ("This compares how long a rescue takes against how far away the baby appeared,\n"
				+ "so it needs more rescues, near and far. Babies appear farther away at higher levels.")
	return "Not enough yet."

static func _waiting(text: String) -> Control:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_override("font", MainGlobals.get_text_font())
	MainGlobals.set_font_size(lbl, 17)
	lbl.add_theme_color_override("font_color", Color(0.62, 0.65, 0.70, 1.0))
	return lbl


# A bucket chart, built on the SAME control the Chart tab uses.
#
# There was briefly a second chart class for these panels. It was a mistake: it had no gridlines and
# no axis titles, so a point at "12" told the reader nothing, and it looked like a different app.
# ChartControl already draws a grid, labels both axes and knows how to plot a numeric x — it only
# needed the axis titles and the fitted line, which every one of these panels wants anyway.
# `y_scale` turns the recorded unit into the shown one (0.001: milliseconds shown as seconds -- plain words, 2026-12-05).
static func _bucket_chart(buckets: Dictionary, x_title: String, y_title: String,
		as_pct: bool, y_scale: float = 1.0) -> Control:
	var keys: Array = buckets.keys()
	keys.sort()
	var pts: Array = []
	for k in keys:
		pts.append(Vector2(float(k), SessionStats.mean(buckets[k]) * y_scale))
	var c: ChartControl = ChartControl.new()
	# "measured", not the y-axis title again: in a legend beside "trend" what matters is which line
	# is the data and which is the fit.
	c.set_series([{"label": "measured", "color": ChartControl.SERIES_COLORS[1], "points": pts}])
	c.x_as_index = true          # the x is a count, not a date
	c.history = false            # a curve over crowd sizes or gaps: no "latest", no "best"
	c.x_title = x_title
	c.y_title = y_title
	c.fit_line = true
	if as_pct:
		c.y_max_override = 100.0
		c.y_integer_only = true
	else:
		c.y_min_padding = 0.12
		# A human response has no meaningful fraction of a millisecond; the decimals were noise (in seconds they are
		# the tenths and hundredths, and stay).
		c.y_integer_only = y_scale >= 1.0
	return c

# MOSAIC, LIGHTHOUSE and WERIS (ROUND_GAMES) -- each level's time per round. A Mosaic level plays one
# picture for several rounds, and a same-sea Lighthouse level one sea, so a line falling from round 1
# to the last is it being learned. A point is the mean over every session at that level of that
# round's time, finished rounds only (`round_solved`): a round that ran out or ran aground has no
# finishing time, and counting what it lasted would draw a time nobody took. Null when no round has
# been finished yet.
static func _round_curves(gu: GenericGameUtil, y_name: String, decimals: int = 0) -> Control:
	var by_level: Dictionary = {}     # level -> {round index: [ms, ...]}
	for rec: Dictionary in gu.read_sessions():
		var times: Array = rec.get("round_times_ms", [])
		var solved: Array = rec.get("round_solved", [])
		var level: int = int(rec.get("level", 0))
		for k in mini(times.size(), solved.size()):
			if not bool(solved[k]) or int(times[k]) <= 0:
				continue
			if not by_level.has(level):
				by_level[level] = {}
			var rounds: Dictionary = by_level[level]
			if not rounds.has(k + 1):
				rounds[k + 1] = []
			(rounds[k + 1] as Array).append(float(times[k]))
	if by_level.is_empty():
		return null
	var levels: Array = by_level.keys()
	levels.sort()
	var series: Array = []
	for si in levels.size():
		var rounds: Dictionary = by_level[levels[si]]
		var ks: Array = rounds.keys()
		ks.sort()
		var pts: Array = []
		for k in ks:
			pts.append(Vector2(float(k), SessionStats.mean(rounds[k])))
		series.append({"label": str(levels[si]), "color": ChartControl.SERIES_COLORS[si % 8], "points": pts})
	var c: ChartControl = ChartControl.new()
	c.set_series(series)
	c.legend_numbers_are_levels = true
	c.x_as_index = true          # the x is a round number, not a date
	c.history = false            # rounds, not plays: no "best" (it marked the SLOWEST round) and no "last"
	c.x_title = "round"
	c.y_title = y_name + " (sec)"
	c.y_label_divisor = 1000.0
	c.y_label_format = "%%.%df" % decimals
	c.y_min_padding = 0.12
	return c

# Drop buckets too thin to average, then require enough of them to have a shape.
static func _usable(buckets: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in buckets.keys():
		if buckets[k].size() >= MIN_PER_BUCKET:
			out[k] = buckets[k]
	return out

# DINO — accuracy against how long ago the card was seen. The shape of forgetting, which no single
# percentage can carry. Only repeats have a lag; first showings are excluded rather than counted as
# lag zero, which would flatten the near end of the curve.
static func _lag_curve(trials: Array) -> Control:
	var buckets: Dictionary = {}
	for t in trials:
		if not (t is Dictionary) or not bool(t.get("seen", false)):
			continue
		var lag: int = int(t.get("lag", -1))
		if lag <= 0:
			continue
		var b: int = 1 if lag <= 2 else (3 if lag <= 5 else (6 if lag <= 10 else 11))
		if not buckets.has(b):
			buckets[b] = []
		buckets[b].append(100.0 if bool(t.get("right", false)) else 0.0)
	var use: Dictionary = _usable(buckets)
	if use.size() < MIN_BUCKETS:
		return null
	return _bucket_chart(use, "cards ago", "% remembered", true)

# WERIS — find time against crowd size. The slope is the cost of each extra face, steadier session
# to session than raw speed.
static func _search_slope(trials: Array) -> Control:
	var buckets: Dictionary = {}
	for t in trials:
		if not (t is Dictionary) or not bool(t.get("right", false)):
			continue    # a wrong or timed-out find says nothing about search time
		if int(t.get("round", 1)) != 1:
			continue    # looked for before: faster because they are remembered, whatever the crowd
		var crowd: int = int(t.get("crowd", 0))
		var ms: int = int(t.get("ms", 0))
		if crowd <= 0 or ms <= 0:
			continue
		if not buckets.has(crowd):
			buckets[crowd] = []
		buckets[crowd].append(float(ms))
	var use: Dictionary = _usable(buckets)
	if use.size() < MIN_BUCKETS:
		return null
	return _bucket_chart(use, "faces in the crowd", "time to find (seconds)", false, 0.001)

# POLKA DOTS — right and wrong with the options on screen, against from memory.
#
# THIS REPLACED A CONFUSION MATRIX, which could not work here for two reasons:
#
#   1. The game PREVENTS the confusions it would have shown. _build_options() excludes the correct
#      character's whole confusable group from the wrong answers, so when "O" is the answer neither
#      "0" nor "Q" is ever offered. The interesting mix-ups cannot occur.
#   2. There is nowhere near enough data. 36 characters against 10-12 rounds a session and five
#      sessions kept is under two showings per character, for a 36x36 grid of 1296 cells.
#
# The visible/hidden split has both. It is two buckets rather than 1296, so every cell fills; and it
# separates a perceptual task from the same task with a memory load on top, which is a real
# difference the game creates deliberately.
static func _visibility_split(trials: Array) -> Control:
	var right: Dictionary = {false: 0, true: 0}
	var total: Dictionary = {false: 0, true: 0}
	var times: Dictionary = {false: [], true: []}
	for t in trials:
		if not (t is Dictionary):
			continue
		var shown: String = str(t.get("shown", ""))
		var chose: String = str(t.get("chose", ""))
		if shown == "" or chose == "":
			continue
		var hid: bool = bool(t.get("hidden", false))
		total[hid] = int(total[hid]) + 1
		if shown == chose:
			right[hid] = int(right[hid]) + 1
		var ms: int = int(t.get("ms", 0))
		if ms > 0:
			times[hid].append(float(ms))
	if int(total[false]) < MIN_PER_BUCKET and int(total[true]) < MIN_PER_BUCKET:
		return null

	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	for hid2: bool in [false, true]:
		if int(total[hid2]) < MIN_PER_BUCKET:
			# Honest about which half is missing, and says how to fill it. A row of zeroes would
			# read as "you get everything wrong from memory".
			box.add_child(_note("From memory: not yet. The choices only disappear from level 4."
				if hid2 else "With the choices on screen: not yet."))
			continue
		box.add_child(_accuracy_row(
			"When choices were hidden" if hid2 else "When choices were visible",
			int(right[hid2]), int(total[hid2]),
			SessionStats.median(times[hid2]) if not times[hid2].is_empty() else 0.0))
	return _captioned(box,
		"On the harder levels the characters on the option buttons disappear part-way through "
		+ "the round, leaving only their numbers, so the same puzzle has to be answered from "
		+ "memory. This is how you did in each kind of round.")

# One condition, as a bar you can compare by length plus the figures behind it.
#
# NOT a 2x2 of counts, which is what this was. A matrix shades each cell by its raw count, so the
# biggest cell -- the CORRECT answers -- came out the hottest red while the worst cell was nearly
# invisible, and the two rows were only comparable when they happened to hold the same number of
# rounds. Which levels you played decides that, so usually they do not: levels 1-3 produce only
# on-screen rounds and 4-8 only hidden ones. A percentage is comparable by construction.
static func _accuracy_row(title: String, n_right: int, n_total: int, median_ms: float) -> Control:
	var pct: float = 100.0 * float(n_right) / float(maxi(1, n_total))
	var row: VBoxContainer = VBoxContainer.new()
	row.add_theme_constant_override("separation", 3)

	var head: HBoxContainer = HBoxContainer.new()
	var name_lbl: Label = Label.new()
	name_lbl.text = title
	name_lbl.add_theme_font_override("font", MainGlobals.get_text_font())
	MainGlobals.set_font_size(name_lbl, 17)
	name_lbl.add_theme_color_override("font_color", Color(0.86, 0.88, 0.92, 1.0))
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_lbl)

	var pct_lbl: Label = Label.new()
	# NAMED, not a bare number. A percentage on its own beside a bar does not say what it is a
	# percentage OF, and the honest guesses -- share of rounds, share of the session, progress --
	# are not the same thing.
	pct_lbl.text = "Accuracy: %d%%" % int(round(pct))
	pct_lbl.add_theme_font_override("font", MainGlobals.get_text_font())
	MainGlobals.set_font_size(pct_lbl, 17)
	pct_lbl.add_theme_color_override("font_color", ScreenBackdrop.ACCENT)
	head.add_child(pct_lbl)
	row.add_child(head)

	# Two rectangles sharing the width in proportion. No drawing code, and it cannot disagree with
	# the number printed beside it, because both come from `pct`.
	var bar: HBoxContainer = HBoxContainer.new()
	bar.add_theme_constant_override("separation", 0)
	bar.custom_minimum_size = Vector2(0, MainGlobals.ui_font_size(10))
	var fill: ColorRect = ColorRect.new()
	fill.color = ScreenBackdrop.STATS_STEADY
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fill.size_flags_stretch_ratio = maxf(0.001, pct)
	bar.add_child(fill)
	var rest: ColorRect = ColorRect.new()
	rest.color = Color(1, 1, 1, 0.10)
	rest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rest.size_flags_stretch_ratio = maxf(0.001, 100.0 - pct)
	bar.add_child(rest)
	row.add_child(bar)

	var detail: String = "Correct in %d out of %d rounds" % [n_right, n_total]
	if median_ms > 0.0:
		detail += " · typically %.1f s" % (median_ms / 1000.0)
	row.add_child(_note(detail))
	return row

static func _note(text: String) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_override("font", MainGlobals.get_text_font())
	MainGlobals.set_font_size(lbl, 14)
	lbl.add_theme_color_override("font_color", Color(0.72, 0.74, 0.78, 1.0))
	return lbl

# A picture plus the one line that says what it is. Four numbers in a 2x2 are not self-explanatory,
# and the reader who has to guess the rows guesses wrong.
static func _captioned(body: Control, text: String) -> Control:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_override("font", MainGlobals.get_text_font())
	MainGlobals.set_font_size(lbl, 15)
	lbl.add_theme_color_override("font_color", Color(0.72, 0.74, 0.78, 1.0))
	box.add_child(lbl)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(body)
	return box

# PINPOINT / WITNESS / GLIMPSE — accuracy by WHERE on the screen it happened.
#
# Every direction asks the same question, so there is no reason to be better at one than another,
# and a corner the player keeps missing is the finding. Drawn where it happened rather than
# listed, and a direction that stands out further than chance explains is outlined — see
# DirectionRose for the threshold and why it is stricter than the baseline band's.
#
# `with_loss` adds Pinpoint's second question: when it went wrong, was it the SHAPE that was
# lost or the PLACE? It taps a cluster in a direction, so the two failures are separable there
# and nowhere else.
static func _direction_rose(trials: Array, with_loss: bool) -> Control:
	var by_slot: Dictionary = {}
	var lost_shape: int = 0
	var lost_place: int = 0
	for t in trials:
		if not (t is Dictionary) or not (t as Dictionary).has("slot"):
			continue
		var d: Dictionary = t as Dictionary
		var slot: int = int(d["slot"])
		if not by_slot.has(slot):
			by_slot[slot] = {"name": str(d.get("dir_name", "?")), "right": 0, "n": 0}
		by_slot[slot]["n"] = int(by_slot[slot]["n"]) + 1
		if bool(d.get("right", false)):
			by_slot[slot]["right"] = int(by_slot[slot]["right"]) + 1
		elif with_loss:
			# Got the place but not the shape, against the other way round. A round that was
			# wrong on both counts says nothing about which one went first.
			if bool(d.get("got_dir", false)) and not bool(d.get("got_shape", false)):
				lost_shape += 1
			elif bool(d.get("got_shape", false)) and not bool(d.get("got_dir", false)):
				lost_place += 1
	if by_slot.is_empty():
		return null

	var rose: DirectionRose = DirectionRose.new()
	rose.set_directions(by_slot)
	rose.custom_minimum_size = Vector2(0, MainGlobals.ui_font_size(200))
	rose.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.add_child(rose)
	var note: String = rose.imbalance_note()
	box.add_child(_note(note if note != ""
		else "Nothing stands out here. No direction is further from your average than "
		+ "you'd expect by chance."))
	if with_loss and lost_shape + lost_place > 0:
		box.add_child(_rule())
		box.add_child(_accuracy_row("Kept the place, lost the shape",
			lost_shape, lost_shape + lost_place, 0.0))
		box.add_child(_note("Of the rounds you got wrong where one half survived, this is how "
			+ "often it was the shape that went rather than the direction."))
	return _captioned(box,
		"Where the dot flashed, and how you did there. The task is the same in every direction, "
		+ "so a weak spot means a direction you tend to miss.")

# APPRENTICE — accuracy per KIND of rule.
#
# This game is watched, not played: the belt speed, how many examples the robot shows and how
# long it takes are all the level's. The player decides exactly three things — which rule they
# name, whether it is right, and how long they take once every option is on screen — so those
# are what is measured, and nothing else is dressed up as if it were theirs.
#
# The overall percentage is the least interesting of the three. Which KINDS of rule go unseen is
# the finding: someone who reads "is it prime?" off four examples but never spots the Stroop rule
# has a specific difficulty, and one number for the session hides it. Worst first, because the
# rule you cannot see is the reason to open this panel.
static func _rule_breakdown(trials: Array, caption: String = "") -> Control:
	var per: Dictionary = {}
	for t in trials:
		if not (t is Dictionary) or not (t as Dictionary).has("right"):
			continue
		var d: Dictionary = t as Dictionary
		var nm: String = str(d.get("rule_name", d.get("rule", "")))
		if nm == "":
			continue
		if not per.has(nm):
			per[nm] = {"n": 0, "right": 0, "ms": []}
		var e: Dictionary = per[nm]
		e["n"] = int(e["n"]) + 1
		if bool(d.get("right", false)):
			e["right"] = int(e["right"]) + 1
		if int(d.get("ms", 0)) > 0:
			(e["ms"] as Array).append(float(d["ms"]))
	if per.is_empty():
		return null

	var names: Array = per.keys()
	names.sort_custom(func(a: String, b: String) -> bool:
		var pa: float = float(per[a]["right"]) / float(maxi(1, int(per[a]["n"])))
		var pb: float = float(per[b]["right"]) / float(maxi(1, int(per[b]["n"])))
		if is_equal_approx(pa, pb):
			return int(per[a]["n"]) > int(per[b]["n"])
		return pa < pb)

	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	var asked: int = 0
	var right: int = 0
	for nm2: String in names:
		var e2: Dictionary = per[nm2]
		asked += int(e2["n"])
		right += int(e2["right"])
		box.add_child(_accuracy_row(nm2, int(e2["right"]), int(e2["n"]),
			SessionStats.median(e2["ms"] as Array)))
	var cap: String = caption
	if cap == "":
		cap = ("Accuracy %d%%, correct %d out of %d rules named. Hardest first; the time is "
			% [int(round(100.0 * float(right) / float(maxi(asked, 1)))), right, asked]
			+ "from the options appearing to your answer.")
	return _captioned(box, cap)

# GORILLA — the time to a rescue against how far away the baby appeared (walking steps through the
# maze, in bands of 4). Only rescues: a lost baby has no rescue time. The slope is what reaching a
# far event costs while the apples still need eating.
const RESCUE_BAND: int = 4
static func _rescue_distance(trials: Array) -> Control:
	var buckets: Dictionary = {}
	for t in trials:
		if not (t is Dictionary) or not bool(t.get("rescued", false)):
			continue
		var dist: int = int(t.get("dist", -1))
		var ms: int = int(t.get("ms", 0))
		if dist < 0 or ms <= 0:
			continue
		var band: int = maxi(1, int(round(float(dist) / float(RESCUE_BAND)))) * RESCUE_BAND
		if not buckets.has(band):
			buckets[band] = []
		buckets[band].append(float(ms))
	var use: Dictionary = _usable(buckets)
	if use.size() < MIN_BUCKETS:
		return null
	return _bucket_chart(use, "steps to the baby", "time to a rescue (seconds)", false, 0.001)


# THE FOUR CELLS, for the six games that ask a yes/no question. Drawn as a 2x2 so the shape of a
# player's answers is visible at once: a column that has grown means they are saying yes more often,
# which a percentage would have hidden entirely.
# ONE TASK AT A TIME, and a way to change which.
#
# The answer panel for every game that records what it was asked against what the player said,
# whether that is a 2x2 or a 3x3. It used to sum every session ever played into one grid and it
# was the only panel that did: the Summary rows, the baseline and the verdict all narrow to
# `busiest_task` first. Pooling a game's levels hides exactly what the matrix is for -- a bias
# that appears at the hard levels is diluted by the easy ones, and the harder a level gets the
# fewer sessions it has to speak with.
#
# Narrowing alone was not enough either: it left one grid covering one level with the player's
# other levels simply absent. The tasks played are a LevelPicker row, the same control typit's
# Keys tab uses.
#
#   fields     the session metrics to sum, INCLUDING no_answer -- a round left unanswered is a
#              round got wrong, so it belongs in the accuracy denominator
#   cells_of   {Vector2i(col, row): count} for one task's totals
#   right_of   how many of those were correct, i.e. the diagonal
static func _answer_panel(gu: GenericGameUtil, fields: Array, rows: Array, cols: Array,
		cells_of: Callable, right_of: Callable) -> Control:
	var per: Dictionary = {}                # task_key -> {field: total, "n": sessions}
	for rec: Dictionary in StatsBaseline.same_rules(gu.read_sessions()):
		var any: bool = false
		for f: String in fields:
			if rec.has(f):
				any = true
				break
		if not any:
			continue
		var k: String = str(rec.get("task_key", ""))
		if not per.has(k):
			var fresh: Dictionary = {"n": 0}
			for f2: String in fields:
				fresh[f2] = 0
			per[k] = fresh
		var e: Dictionary = per[k]
		e["n"] = int(e["n"]) + 1
		for f3: String in fields:
			e[f3] = int(e[f3]) + int(rec.get(f3, 0))
	for k: String in per.keys():
		if _asked(per[k], fields) == 0:
			per.erase(k)
	if per.is_empty():
		return null

	var keys: Array = per.keys()
	keys.sort_custom(func(a: String, b: String) -> bool:
		return _task_order(a) < _task_order(b))
	var sel: int = 0
	for i in keys.size():
		if int(per[keys[i]]["n"]) > int(per[keys[sel]]["n"]):
			sel = i                          # open on the one played most
	var picked: Dictionary = _varying(keys)

	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)

	var m: MatrixControl = MatrixControl.new()
	# MatrixControl draws into whatever rect it is given and declares no minimum of its own, so
	# without this it collapses to nothing inside a VBox and the panel comes up blank.
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var foot: Label = Label.new()
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_theme_font_override("font", MainGlobals.get_system_sans_font())
	foot.add_theme_font_size_override("font_size", LevelPicker.font_size())
	foot.add_theme_color_override("font_color", LevelPicker.TITLE_FG)

	# Under the grid: the same answers broken down by KIND OF RULE, where the game records one.
	# Both sorting games draw their rules from a pool at random, so the grid says which mistake
	# was made and this says on which rules -- neither is the other's answer.
	var extra: VBoxContainer = VBoxContainer.new()
	extra.add_theme_constant_override("separation", 8)

	var buttons: Array = []
	var show: Callable = func(i: int) -> void:
		var e2: Dictionary = per[keys[i]]
		for c: Node in extra.get_children():
			extra.remove_child(c)
			c.queue_free()
		var these: Array = _trials_for_task(gu, keys[i])
		var by_rule: Control = _rule_breakdown(these, "And by the kind of rule, hardest first:") \
			if not these.is_empty() else null
		if by_rule != null:
			extra.add_child(_rule())
			extra.add_child(by_rule)
		elif _keeps_trials(gu):
			# SAYS SO rather than showing nothing. The per-round detail is kept for the last few
			# sessions only (GenericGameUtil.KEEP_TRIAL_SESSIONS), each tagged with the task it
			# was played at — so a level you have not touched lately has a grid and no breakdown
			# under it, and a silent gap reads as a bug rather than as an answer.
			extra.add_child(_rule())
			extra.add_child(_note("No per-round detail for this level yet. It's kept for your "
				+ "last %d plays, and none of them were at this level."
				% GenericGameUtil.KEEP_TRIAL_SESSIONS))
		var split: Control = _memory_split(these,
			["While the rule was on screen", "After it faded, from memory"],
			"The rule is written up until part-way through a level and then goes away, so the "
			+ "same judgment has to come from memory. This is how you did on each kind of round.")
		if split != null:
			extra.add_child(_rule())
			extra.add_child(split)
		m.set_matrix(rows, cols, cells_of.call(e2))
		var right: int = int(right_of.call(e2))
		var asked: int = _asked(e2, fields)
		# The number the grid is for. Reading it off the cells is arithmetic nobody should have
		# to do to answer "how am I doing".
		foot.text = "Accuracy %d%%, correct %d out of %d answers" % [
			int(round(100.0 * float(right) / float(maxi(asked, 1)))), right, asked]
		LevelPicker.select(buttons, i)

	if keys.size() > 1:
		var made: Dictionary = LevelPicker.build(str(picked["title"]) + ":",
			(picked["labels"] as Array), show)
		# APPENDED, never reassigned. A lambda captures the VALUE of a local, and for an Array
		# that value is the reference -- so mutating it in place is visible inside `show`, while
		# `buttons = made["buttons"]` left the closure holding the original empty array and no
		# button was ever lit.
		buttons.append_array(made["buttons"] as Array)
		box.add_child(made["row"])
	else:
		# A single task is not a choice; say which one it is and leave it at that.
		var made2: Dictionary = LevelPicker.build(task_label(keys[0]), [], show)
		box.add_child(made2["row"])
	box.add_child(m)
	box.add_child(foot)
	box.add_child(extra)
	show.call(sel)
	# The grid alone fits its pane; the grid plus a row per rule does not, and a panel that is
	# simply cut off at the bottom looks like a bug rather than like more to read.
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.custom_minimum_size = Vector2(0, MainGlobals.ui_font_size(150))
	scroll.add_child(box)
	return scroll

# BEFORE THE LABELS FADE, AGAINST AFTER. Both sorting games hide the rule part-way through a
# level, and that is the difficulty curve: up to then the rule is on screen to read, after it the
# same judgment has to come from memory. One accuracy for the session averages the two together
# and cannot show which half is slipping.
#
# Generic over the `hidden` flag rather than Polka Dots' `_visibility_split`, which reads a
# shown/chose pair this game does not keep.
static func _memory_split(trials: Array, labels: Array, caption: String) -> Control:
	var right: Dictionary = {false: 0, true: 0}
	var total: Dictionary = {false: 0, true: 0}
	var times: Dictionary = {false: [], true: []}
	for t in trials:
		if not (t is Dictionary) or not (t as Dictionary).has("hidden"):
			continue
		var hid: bool = bool((t as Dictionary).get("hidden", false))
		total[hid] = int(total[hid]) + 1
		if bool((t as Dictionary).get("right", false)):
			right[hid] = int(right[hid]) + 1
		var ms: int = int((t as Dictionary).get("ms", 0))
		if ms > 0:
			(times[hid] as Array).append(float(ms))
	if int(total[false]) < MIN_PER_BUCKET or int(total[true]) < MIN_PER_BUCKET:
		return null                 # both halves, or the comparison is not one

	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	for hid2: bool in [false, true]:
		box.add_child(_accuracy_row(str(labels[1 if hid2 else 0]),
			int(right[hid2]), int(total[hid2]),
			SessionStats.median(times[hid2] as Array)))
	return _captioned(box, caption)

# Whether this game keeps a per-round log at all, so a game that never did is not told it has
# none "yet".
static func _keeps_trials(gu: GenericGameUtil) -> bool:
	return not gu.read_trial_blocks().is_empty()

# This task's trials, grouped by rule. Null where the game records none.
static func _trials_for_task(gu: GenericGameUtil, task_key: String) -> Array:
	var trials: Array = []
	for b: Dictionary in gu.read_trial_blocks():
		if str(b.get("task_key", "")) != task_key:
			continue
		for t in b.get("trials", []):
			if t is Dictionary:
				trials.append(t)
	return trials

static func _asked(e: Dictionary, fields: Array) -> int:
	var n: int = 0
	for f: String in fields:
		n += int(e.get(f, 0))
	return n

# The six yes/no games. Rows are what was true, columns what the player said, so the diagonal is
# "right".
static func _four_cells(gu: GenericGameUtil) -> Control:
	return _answer_panel(gu, ["tp", "fp", "tn", "fn", "no_answer"],
		["Was yes", "Was no"], ["Said yes", "Said no"],
		func(e: Dictionary) -> Dictionary:
			return {
				Vector2i(0, 0): int(e["tp"]), Vector2i(1, 0): int(e["fn"]),
				Vector2i(0, 1): int(e["fp"]), Vector2i(1, 1): int(e["tn"]),
			},
		func(e: Dictionary) -> int:
			return int(e["tp"]) + int(e["tn"]))

# A three-way choice, as nine counts written by GenericGameUtil.record_choice.
static func _choice_cells(gu: GenericGameUtil, labels: Array) -> Control:
	var n: int = labels.size()
	var fields: Array = ["no_answer"]
	for was in n:
		for chose in n:
			fields.append("c%d%d" % [was, chose])
	var rows: Array = []
	var cols: Array = []
	for l: String in labels:
		rows.append("Was " + l.to_lower())
		cols.append("Chose " + l.to_lower())
	return _answer_panel(gu, fields, rows, cols,
		func(e: Dictionary) -> Dictionary:
			var out: Dictionary = {}
			for was in n:
				for chose in n:
					out[Vector2i(chose, was)] = int(e.get("c%d%d" % [was, chose], 0))
			return out,
		func(e: Dictionary) -> int:
			var r: int = 0
			for i in n:
				r += int(e.get("c%d%d" % [i, i], 0))
			return r)

# What actually differs between the tasks played, so the picker can be one short button per value
# instead of the whole signature repeated on each. dino's tasks are four fields wide and usually
# only one of them moves; "Level 1 / Level 2" spelled out in full is the same problem smaller.
static func _varying(keys: Array) -> Dictionary:
	var fields: Dictionary = {}              # field -> {value: true}
	var parsed: Dictionary = {}              # key -> {field: value}
	for k: String in keys:
		var d: Dictionary = {}
		for pair: String in k.split("|"):
			var kv: PackedStringArray = pair.split("=")
			if kv.size() == 2:
				d[kv[0]] = kv[1]
				if not fields.has(kv[0]):
					fields[kv[0]] = {}
				(fields[kv[0]] as Dictionary)[kv[1]] = true
		parsed[k] = d
	var moving: Array = []
	for f: String in fields.keys():
		if (fields[f] as Dictionary).size() > 1:
			moving.append(f)
	moving.sort()
	var labels: Array = []
	for k: String in keys:
		var parts: Array = []
		for f: String in moving:
			parts.append(str((parsed[k] as Dictionary).get(f, "?")))
		labels.append(" · ".join(parts) if not parts.is_empty() else task_label(k))
	var title: String = "Task"
	if moving.size() == 1:
		title = "Level" if moving[0] == "level" else str(METRIC_LABELS.get(moving[0], moving[0]))
	return {"labels": labels, "title": title}

# Sort key for a task, so the buttons read 1, 2, 3 rather than "level=1", "level=10", "level=2".
static func _task_order(key: String) -> float:
	for pair: String in key.split("|"):
		var kv: PackedStringArray = pair.split("=")
		if kv.size() == 2 and kv[1].is_valid_float():
			return float(kv[1])
	return INF

# A task key ("level=3", "duration_min=5|mode=2") as something to put under a panel.
static func task_label(key: String) -> String:
	if key == "":
		return "All plays"
	var parts: Array = []
	for pair: String in key.split("|"):
		var kv: PackedStringArray = pair.split("=")
		if kv.size() != 2 or kv[0] == "pace":      # (only tells plays under new rules from the old: StatsBaseline.NEW_RULE_SETTINGS)
			continue
		parts.append("Level %s" % kv[1] if kv[0] == "level" else "%s %s" % [kv[0], kv[1]])
	return " · ".join(parts) if not parts.is_empty() else key

# A plain readout of the numbers this game keeps, for games with neither a bespoke panel nor a
# yes/no question. Not a chart: these are counts, and a count is best simply stated.
static func _summary(gu: GenericGameUtil) -> Control:
	var sessions: Array = gu.read_sessions()
	if sessions.is_empty():
		return _waiting("Play once and your results will appear here.")
	var totals: Dictionary = {}
	var n: int = 0
	for i in range(maxi(0, sessions.size() - 5), sessions.size()):
		n += 1
		for k in sessions[i].keys():
			if METRIC_LABELS.has(k) and typeof(sessions[i][k]) in [TYPE_INT, TYPE_FLOAT]:
				totals[k] = float(totals.get(k, 0.0)) + float(sessions[i][k])
	# SESSIONS EXIST, nothing here has a label. That is not "play a session" -- the player has, and
	# telling them otherwise under a set of graphs drawn from those very sessions reads as a bug.
	# Null, so the Summary tab simply shows no readout; the Detail tab's caller says something true.
	if totals.is_empty():
		return null

	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var head: Label = Label.new()
	head.text = "Your last %d play%s" % [n, "" if n == 1 else "s"]
	head.add_theme_font_override("font", MainGlobals.get_text_font())
	MainGlobals.set_font_size(head, 18)
	head.add_theme_color_override("font_color", ScreenBackdrop.ACCENT)
	box.add_child(head)

	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	var keys: Array = totals.keys()
	keys.sort()
	# ONE LINE PER NAME, for the same reason the Summary rows need it: missed_breaths and
	# missed_cycles are both "Out of rhythm", so a record carrying both listed it twice with two
	# different numbers beside it -- which reads as a bug in the readout rather than in the data.
	var listed: Array = []
	for k2 in keys:
		if listed.has(str(METRIC_LABELS[k2])):
			continue
		listed.append(str(METRIC_LABELS[k2]))
		var name_lbl: Label = Label.new()
		name_lbl.text = str(METRIC_LABELS[k2])
		name_lbl.add_theme_font_override("font", MainGlobals.get_text_font())
		MainGlobals.set_font_size(name_lbl, 16)
		name_lbl.add_theme_color_override("font_color", Color(0.78, 0.80, 0.84, 1.0))
		grid.add_child(name_lbl)
		var val_lbl: Label = Label.new()
		# Averaged where a total would be meaningless -- a typical answer time is not something to
		# add up across sessions.
		var per_session: bool = AVERAGED.has(str(k2))
		var shown: Array = _metric_text(str(k2), (float(totals[k2]) / float(n)) if per_session else float(totals[k2]))
		val_lbl.text = str(shown[0]) + ((" " + str(shown[1])) if str(shown[1]) != "" else "")
		val_lbl.add_theme_font_override("font", MainGlobals.get_text_font())
		MainGlobals.set_font_size(val_lbl, 16)
		# plain ink: orange is the color that means "lower than usual" on these screens
		val_lbl.add_theme_color_override("font_color", Color(0.90, 0.92, 0.95, 1.0))
		grid.add_child(val_lbl)
	return box
