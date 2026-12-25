extends RefCounted
class_name ProgressView
# THE PROGRESS TAB (2026-12-03): where the player stands in one game, said plainly -- the level they
# are at, how a level they keep playing is going against a month ago, the game's own best reading,
# and their level over time as one stepped line. The numbers come from LevelProgress; this only
# lays them out. See docs/game-audit-2026-12.md section 4.1.

const GOLD: Color = ScreenBackdrop.ACCENT
const GREEN: Color = ScreenBackdrop.STATS_STEADY
const ORANGE: Color = ScreenBackdrop.STATS_MARK
const TEXT: Color = Color(0.90, 0.92, 0.95, 1.0)
const MUTED: Color = Color(0.66, 0.70, 0.76, 1.0)

static func build(folder: String) -> Control:
	var gu: GenericGameUtil = GenericGameUtil.new(folder, folder, 0, 5, 0)
	var sessions: Array = gu.read_sessions()
	var res: Dictionary = LevelProgress.for_game(folder, sessions)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if int(res.get("records", 0)) == 0:
		col.add_child(_para("Play a level or two and this page will show where you stand: your level, how it is going, and your level over time.", MUTED, 18))
		return col

	# --- your level ----------------------------------------------------------------------------
	var n_levels: int = int(res["n_levels"])
	var lv: int = int(res.get("your_level", 0))
	var best: int = int(res.get("best", 0))
	var has_pass: bool = bool(res.get("has_pass", false))
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var big: VBoxContainer = VBoxContainer.new()
	big.add_theme_constant_override("separation", -4)
	big.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	big.add_child(_line("Your level" if has_pass else "Level played", MUTED, 17, true))
	var num_row: HBoxContainer = HBoxContainer.new()
	num_row.add_theme_constant_override("separation", 8)
	var shown: int = lv if has_pass else int(res.get("working_on", 0))
	var num: Label = _line(str(shown) if shown > 0 else "–", GOLD, 54, false)
	num.add_theme_constant_override("outline_size", 0)
	num_row.add_child(num)
	var of_lbl: Label = _line("of %d" % n_levels, MUTED, 20, true)
	of_lbl.size_flags_vertical = Control.SIZE_SHRINK_END
	num_row.add_child(of_lbl)
	big.add_child(num_row)
	head.add_child(big)
	if has_pass and best > lv:
		var side: VBoxContainer = VBoxContainer.new()
		side.add_theme_constant_override("separation", -2)
		side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var bl: Label = _line("best ever", MUTED, 15, true)
		bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		side.add_child(bl)
		var bn: Label = _line(str(best), TEXT, 30, false)
		bn.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		side.add_child(bn)
		head.add_child(side)
	col.add_child(head)
	var ladder: LevelLadder = LevelLadder.new()
	ladder.n_levels = n_levels
	ladder.level = shown
	ladder.best = best
	ladder.working_on = int(res.get("working_on", 0))
	col.add_child(ladder)
	if has_pass:
		col.add_child(_para(_your_level_sentence(res), TEXT, 17))
	col.add_child(_para(_working_sentence(res), MUTED, 16))

	# --- level over time --------------------------------------------------------------------------
	var hist: Array = LevelProgress.history(folder, res, sessions)
	if hist.size() >= 2:
		col.add_child(_rule())
		col.add_child(_line("Your level over time" if has_pass else "Level played over time", MUTED, 17, true))
		var chart: LevelStepChart = LevelStepChart.new()
		chart.points = hist
		chart.n_levels = n_levels
		chart.show_level_line = has_pass
		col.add_child(chart)
		col.add_child(_legend(has_pass))

	# --- then and now at one level ---------------------------------------------------------------
	col.add_child(_rule())
	var cmp: Dictionary = res.get("compare", {})
	if cmp.is_empty():
		col.add_child(_line("Then and now", MUTED, 17, true))
		col.add_child(_para("Once you have played one level a few times in each of two months, this compares how it went then and now, at that same level.", MUTED, 16))
	else:
		var place: int = int((res["order"] as Dictionary).get(int(cmp["level_id"]), 0))
		var lname: String = LevelProgress.level_name(res, place)
		if lname.begins_with("Level "):
			lname = "level" + lname.substr(5)      # ("Level 5 DP" keeps its tag)
		var hdr: Label = _para("At %s: the last two weeks against the month before" % lname, MUTED, 17)
		col.add_child(hdr)
		# one table, so the numbers stand in a column whatever the names' lengths
		var made: Array = []
		var widest: float = MainGlobals.ui_font_size(120)
		for row: Dictionary in cmp["rows"]:
			var line: Control = _compare_row(row)
			widest = maxf(widest, (line.get_child(0) as Control).get_combined_minimum_size().x)
			made.append(line)
		for line2: Control in made:
			(line2.get_child(0) as Control).custom_minimum_size.x = widest
			col.add_child(line2)

	# --- the game's own reading ------------------------------------------------------------------
	var own: Dictionary = res.get("own", {})
	if not own.is_empty():
		col.add_child(_rule())
		col.add_child(_own_row(own))

	return col

static func _your_level_sentence(res: Dictionary) -> String:
	var lv: int = int(res.get("your_level", 0))
	if lv <= 0:
		return "No level passed in your last %d played yet." % LevelProgress.RECENT
	var ago: int = int(res.get("level_a_month_ago", -1))
	var s: String = "The highest level you passed in your last %d." % LevelProgress.RECENT
	if ago > 0 and ago < lv:
		s += " A month ago it was %d." % ago
	elif ago > lv:
		s += " A month ago it was %d." % ago
	elif ago == lv:
		s += " The same as a month ago."
	return s

static func _working_sentence(res: Dictionary) -> String:
	var w: int = int(res.get("working_on", 0))
	var tries: int = int(res.get("work_tries", 0))
	var passes: int = int(res.get("work_passes", 0))
	var nm: String = LevelProgress.level_name(res, w)
	var last: String = _ago(int(res.get("last_ts", 0)))
	if tries == 0:
		return "Last played: %s, %s." % [nm, last]
	if tries == 1:
		return "Last played: %s, %s -- %s." % [nm, last, "passed" if passes == 1 else "not passed this time"]
	return "Last played: %s, %s. Passed %d of your last %d tries there." % [nm, last, passes, tries]

static func _ago(ts: int) -> String:
	if ts <= 0:
		return "some time ago"
	var days: int = int((Time.get_unix_time_from_system() - float(ts)) / LevelProgress.DAY)
	if days <= 0:
		return "today"
	if days == 1:
		return "yesterday"
	if days < 14:
		return "%d days ago" % days
	if days < 60:
		return "%d weeks ago" % int(days / 7.0)
	return "%d months ago" % int(days / 30.0)

static func _compare_row(row: Dictionary) -> Control:
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var name_l: Label = _line(str(row["label"]), TEXT, 17, true)
	name_l.custom_minimum_size.x = MainGlobals.ui_font_size(120)
	h.add_child(name_l)
	var acc: bool = str(row["kind"]) == "acc"
	var metric: String = "pct_correct" if acc else ("rt_mean" if str(row["kind"]) == "speed" else str(row["kind"]))
	var a: String = GameInstrument._value_text(metric, float(row["then"]))
	var b: String = GameInstrument._value_text(metric, float(row["now"]))
	var vals: Label = _line("%s  →  %s" % [a, b], TEXT, 17, true)
	vals.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(vals)
	var verdict: String = str(row["verdict"])
	var vc: Color = GREEN if verdict == "better" else (ORANGE if verdict != "about the same" else MUTED)
	var vl: Label = _line(verdict, vc, 17, true)
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(vl)
	return h

static func _own_row(own: Dictionary) -> Control:
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.add_child(_line(str(own["label"]), MUTED, 17, true))
	var fmt: String = str(own["fmt"])
	var now_s: String = LevelProgress.fmt_value(float(own["now"]), fmt)
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var big: Label = _line(now_s, GOLD, 30, false)
	h.add_child(big)
	if own.has("was"):
		var was: float = float(own["was"])
		var now_v: float = float(own["now"])
		var better: bool = (now_v > was) if bool(own["higher_better"]) else (now_v < was)
		var same: bool = absf(now_v - was) <= maxf(absf(was) * 0.05, 0.005)
		var txt: String = "was %s" % LevelProgress.fmt_value(was, fmt)
		var wl: Label = _line(txt, GREEN if (better and not same) else MUTED, 17, true)
		wl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(wl)
	v.add_child(h)
	v.add_child(_para("Your last five plays, against earlier ones.", MUTED, 14))
	return v

static func _legend(has_pass: bool) -> Control:
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	if has_pass:
		h.add_child(_legend_item(0, "your level"))
		h.add_child(_legend_item(1, "passed"))
		h.add_child(_legend_item(2, "not passed"))
	else:
		h.add_child(_legend_item(1, "a level played"))
	return h

static func _legend_item(kind: int, text: String) -> Control:
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	var sw: LegendSwatch = LegendSwatch.new()
	sw.kind = kind
	h.add_child(sw)
	h.add_child(_line(text, MUTED, 14, true))
	return h

static func _line(text: String, color: Color, desktop_size: int, prose: bool) -> Label:
	var l: Label = Label.new()
	l.text = text
	if prose:
		l.add_theme_font_override("font", MainGlobals.get_text_font())
	MainGlobals.set_font_size(l, desktop_size)
	l.add_theme_color_override("font_color", color)
	return l

static func _para(text: String, color: Color, desktop_size: int) -> Label:
	var l: Label = _line(text, color, desktop_size, true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

static func _rule() -> Control:
	var r: GoldRule = GoldRule.new()
	r.custom_minimum_size = Vector2(0, 9)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return r


# A thin gold hairline that fades out at both ends.
class GoldRule extends Control:
	func _draw() -> void:
		var y: float = size.y * 0.5
		var n: int = 24
		for i: int in n:
			var x0: float = size.x * float(i) / float(n)
			var x1: float = size.x * float(i + 1) / float(n)
			var t: float = (float(i) + 0.5) / float(n)
			var a: float = sin(t * PI) * 0.55
			draw_line(Vector2(x0, y), Vector2(x1, y), Color(GOLD.r, GOLD.g, GOLD.b, a), 1.0, true)


# The ladder: one lit tile per level. Passed levels up to "your level" are gold, the best ever is
# ringed, the level played last carries a small marker under it.
class LevelLadder extends Control:
	var n_levels: int = 1
	var level: int = 0
	var best: int = 0
	var working_on: int = 0

	func _init() -> void:
		custom_minimum_size = Vector2(0, MainGlobals.ui_font_size(30))
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func _draw() -> void:
		var n: int = maxi(1, n_levels)
		var gap: float = clampf(size.x / float(n) * 0.12, 2.0, 6.0)
		var h: float = size.y * 0.62
		var w: float = (size.x - gap * float(n - 1)) / float(n)
		var r: float = minf(h * 0.32, w * 0.4)
		for i: int in n:
			var x: float = float(i) * (w + gap)
			var rect: Rect2 = Rect2(x, 0.0, w, h)
			var lit: bool = i < level
			# a soft drop shadow
			_round_rect(Rect2(rect.position + Vector2(0, 2), rect.size), r, Color(0, 0, 0, 0.35))
			if lit:
				# gold, lit from above: a darker base, a brighter upper half, a thin highlight
				_round_rect(rect, r, GOLD.darkened(0.28))
				_round_rect(Rect2(rect.position, Vector2(w, h * 0.62)), r, GOLD)
				_round_rect(Rect2(rect.position + Vector2(r * 0.6, h * 0.12), Vector2(maxf(1.0, w - r * 1.2), h * 0.16)), h * 0.08, Color(1, 0.97, 0.85, 0.55))
			else:
				_round_rect(rect, r, Color(0.20, 0.23, 0.30, 1.0))
				_round_rect(Rect2(rect.position, Vector2(w, h * 0.5)), r, Color(0.24, 0.27, 0.35, 1.0))
				_round_rect(Rect2(rect.position + Vector2(r * 0.6, h * 0.12), Vector2(maxf(1.0, w - r * 1.2), h * 0.12)), h * 0.06, Color(1, 1, 1, 0.06))
			if i + 1 == best and best > level:
				_ring(rect, r, Color(GOLD.r, GOLD.g, GOLD.b, 0.9))
			if i + 1 == working_on:
				var cx: float = x + w * 0.5
				var ty: float = h + 3.0
				var s: float = minf(size.y - h - 3.0, w * 0.35)
				draw_colored_polygon(PackedVector2Array([Vector2(cx, ty), Vector2(cx - s, ty + s), Vector2(cx + s, ty + s)]),
					Color(0.92, 0.94, 0.97, 0.85))

	func _round_rect(rect: Rect2, radius: float, color: Color) -> void:
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = color
		sb.set_corner_radius_all(int(radius))
		sb.anti_aliasing = true
		draw_style_box(sb, rect)

	func _ring(rect: Rect2, radius: float, color: Color) -> void:
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.draw_center = false
		sb.border_color = color
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(int(radius))
		sb.anti_aliasing = true
		draw_style_box(sb, rect.grow(1.0))


# Your level over time: a stepped gold line over the levels played (a dot each: filled when
# passed, a ring when not). x is the play's place in order, so a busy week is not squashed.
class LevelStepChart extends Control:
	var points: Array = []
	var n_levels: int = 1
	var show_level_line: bool = true

	func _init() -> void:
		custom_minimum_size = Vector2(0, MainGlobals.ui_font_size(190))
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func _draw() -> void:
		var font: Font = MainGlobals.get_text_font()
		var fs: int = MainGlobals.ui_font_size(13)
		var left: float = float(fs) * 2.0
		var plot: Rect2 = Rect2(left, 8.0, size.x - left - 8.0, size.y - 16.0)
		# the ground: a deep panel, a touch lighter at the top
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = ChartControl.GROUND
		sb.set_corner_radius_all(10)
		sb.anti_aliasing = true
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		# the lighter top follows the panel's own outline: straight sides, its rounded top corners (2026-12-05; it was a
		# trapezoid, 10 in at the top and full width lower down, so its sides leaned inward)
		var glow_pts: PackedVector2Array = PackedVector2Array()
		var glow_cols: PackedColorArray = PackedColorArray()
		var lit: Color = Color(0.35, 0.40, 0.55, 0.10)
		var corner_r: float = 10.0
		for i: int in 9:
			var a: float = PI + PI * 0.5 * float(i) / 8.0
			glow_pts.append(Vector2(corner_r, corner_r) + Vector2(cos(a), sin(a)) * corner_r)
			glow_cols.append(lit)
		for i: int in 9:
			var a2: float = PI * 1.5 + PI * 0.5 * float(i) / 8.0
			glow_pts.append(Vector2(size.x - corner_r, corner_r) + Vector2(cos(a2), sin(a2)) * corner_r)
			glow_cols.append(lit)
		glow_pts.append(Vector2(size.x, size.y * 0.6))
		glow_cols.append(Color(lit, 0.0))
		glow_pts.append(Vector2(0, size.y * 0.6))
		glow_cols.append(Color(lit, 0.0))
		draw_polygon(glow_pts, glow_cols)
		# the levels actually reached, with one to spare either side (at least six rows), so a long
		# ladder does not flatten the line into its bottom strip
		var lo_lv: int = n_levels
		var hi_lv: int = 1
		for p0: Dictionary in points:
			for k: String in ["played", "level"]:
				var v0: int = int(p0[k])
				if v0 > 0:
					lo_lv = mini(lo_lv, v0)
					hi_lv = maxi(hi_lv, v0)
		lo_lv = maxi(1, lo_lv - 1)
		hi_lv = mini(maxi(1, n_levels), hi_lv + 1)
		while hi_lv - lo_lv < 5 and (lo_lv > 1 or hi_lv < n_levels):
			if hi_lv < n_levels:
				hi_lv += 1
			if hi_lv - lo_lv < 5 and lo_lv > 1:
				lo_lv -= 1
		_lo = lo_lv
		var n: int = hi_lv - lo_lv + 1
		var step_y: float = plot.size.y / float(n)
		# a faint band for every level, numbered at the left
		var label_every: int = 1 if n <= 10 else (2 if n <= 20 else 5)
		for lv: int in range(lo_lv, hi_lv + 1):
			var y: float = _y(lv, plot, step_y)
			draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Color(1, 1, 1, 0.05), 1.0)
			if lv % label_every == 0 or lv == lo_lv:
				draw_string(font, Vector2(4.0, y + float(fs) * 0.35), str(lv), HORIZONTAL_ALIGNMENT_RIGHT, left - 10.0, fs, Color(0.66, 0.70, 0.76, 0.8))
		var m: int = points.size()
		if m == 0:
			return
		var dx: float = plot.size.x / float(maxi(1, m - 1)) if m > 1 else 0.0
		# the stepped line of "your level", with a soft fill under it and a glow
		if show_level_line:
			var line: PackedVector2Array = PackedVector2Array()
			for i: int in m:
				var lv: int = int(points[i]["level"])
				var x: float = plot.position.x + dx * float(i)
				var y: float = _y(lv, plot, step_y) if lv >= _lo else plot.end.y
				if i > 0:
					line.append(Vector2(x, line[line.size() - 1].y))
				line.append(Vector2(x, y))
			if line.size() >= 2:
				_fill_under(line, plot.end.y)
				draw_polyline(line, Color(GOLD.r, GOLD.g, GOLD.b, 0.18), 7.0, true)
				draw_polyline(line, GOLD, 2.5, true)
		# the levels played
		var rad: float = clampf(dx * 0.32, 2.2, 5.0) if m > 1 else 5.0
		for i: int in m:
			var pl: int = int(points[i]["played"])
			if pl <= 0:
				continue
			var c: Vector2 = Vector2(plot.position.x + dx * float(i), _y(pl, plot, step_y))
			var p: int = int(points[i]["passed"])
			if p == 1 or not show_level_line:
				draw_circle(c + Vector2(0, 1), rad, Color(0, 0, 0, 0.4))
				draw_circle(c, rad, GREEN)
				draw_circle(c - Vector2(rad, rad) * 0.3, rad * 0.4, Color(1, 1, 1, 0.45))
			else:
				draw_arc(c, rad * 0.8, 0.0, TAU, 20, Color(ORANGE.r, ORANGE.g, ORANGE.b, 0.75), 1.4, true)

	var _lo: int = 1

	func _y(lv: int, plot: Rect2, step_y: float) -> float:
		return plot.end.y - (float(lv - _lo) + 0.5) * step_y

	# The area under a stepped line, as one quad per step (a stepped outline is not convex).
	func _fill_under(line: PackedVector2Array, base: float) -> void:
		for i: int in range(line.size() - 1):
			var a: Vector2 = line[i]
			var b: Vector2 = line[i + 1]
			if absf(a.y - b.y) > 0.01:
				continue
			var top: Color = Color(GOLD.r, GOLD.g, GOLD.b, 0.20)
			var bot: Color = Color(GOLD.r, GOLD.g, GOLD.b, 0.02)
			draw_polygon(PackedVector2Array([a, b, Vector2(b.x, base), Vector2(a.x, base)]),
				PackedColorArray([top, top, bot, bot]))


class LegendSwatch extends Control:
	var kind: int = 0

	func _init() -> void:
		custom_minimum_size = Vector2(MainGlobals.ui_font_size(18), MainGlobals.ui_font_size(14))
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		match kind:
			0:
				draw_line(Vector2(0, c.y), Vector2(size.x, c.y), GOLD, 2.5, true)
			1:
				draw_circle(c, 4.5, GREEN)
				draw_circle(c - Vector2(1.4, 1.4), 1.8, Color(1, 1, 1, 0.45))
			_:
				draw_arc(c, 4.0, 0.0, TAU, 20, ORANGE, 1.6, true)
