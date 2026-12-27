class_name ChartControl
extends Control

# The chart's own ground. Dark, because the plot lines and the grid are drawn against it — and
# PUBLIC, because the panel that frames the chart has to be filled with exactly this. Any other
# value there shows as a mat of a different color between the frame and the plot.
const GROUND: Color = Color(0.055, 0.067, 0.106, 1.0)

const SERIES_COLORS: Array = [
	Color(0.4, 0.9, 0.5),
	Color(0.4, 0.7, 1.0),
	Color(1.0, 0.6, 0.3),
	Color(0.9, 0.4, 0.4),
	Color(0.8, 0.5, 1.0),
	Color(0.4, 0.95, 0.95),
	Color(1.0, 0.9, 0.3),
	Color(1.0, 0.5, 0.8),
]

var y_label: String = ""
var x_as_index: bool = false
var y_max_override: float = -1.0  # when >= 0, caps y_max to this value
var y_integer_only: bool = false  # when true, snap y ticks to integers and skip duplicates
var y_min_padding: float = 0.0    # when > 0, y_min = data_min - padding * span (instead of 0)
var y_label_divisor: float = 1.0  # divide raw value before formatting y-axis labels
var y_label_format: String = ""   # if set, used instead of _fmt_y for axis labels

# NO "USUAL RANGE" BAND AND NO RINGED POINTS. Both were here: a shaded band of the player's own
# mean +/- 2 sd behind the line, and an orange ring round every session outside it. Neither was
# asked for, and in the Charts tab they did more harm than good -- a ring meant "unusual" in either
# direction, so an unusually GOOD session wore the same orange as the word that means worse; and
# for a game like Ants, whose sessions differ as much by which roads formed where as by the player,
# the band was a claim about normal that the data could not support. The small graphs on the
# Summary tab and the Progress screen keep their band; this is only the full-size chart.

# AXIS TITLES. Without them a chart whose x is not time is unreadable — "12" on the x axis says
# nothing unless something says "faces in the crowd".
var x_title: String = ""
var y_title: String = ""

# A fitted straight line through the points, with its slope stated.
#
# For the per-game panels the SLOPE is the measurement — the cost of each extra face, how fast
# recognition falls off with delay — and leaving the reader to eyeball it defeats the point.
var fit_line: bool = false
var fit_color: Color = ScreenBackdrop.STATS_MARK

var _series: Array = []
# Whether a numeric series label is a LEVEL NUMBER. Set by whoever supplies the series, because
# only they know: a chart's series are levels here, but crowd sizes or lags in a game's own chart,
# where an "L" prefix would be a lie. Affects the legend only -- the labels themselves are used
# elsewhere and are not rewritten.
var legend_numbers_are_levels: bool = false

# Where the key went, for tests: always the heading's right now ("top-right"), or "" with no key.
var _last_legend_corner: String = ""

func _debug_legend_corner() -> String:
	return _last_legend_corner

# Least-squares slope of the first series, in y units per x unit.
func fit_slope() -> float:
	if _series.is_empty():
		return 0.0
	var pts: Array = _series[0].get("points", [])
	if pts.size() < 2:
		return 0.0
	var mx: float = 0.0
	var my: float = 0.0
	for p: Vector2 in pts:
		mx += p.x
		my += p.y
	mx /= float(pts.size())
	my /= float(pts.size())
	var num: float = 0.0
	var den: float = 0.0
	for p2: Vector2 in pts:
		var dx: float = p2.x - mx
		num += dx * (p2.y - my)
		den += dx * dx
	return 0.0 if den == 0.0 else num / den

# What the key will say, in order. Public so it can be checked without rendering.
func legend_entries() -> Array:
	var out: Array = []
	for si: int in range(_series.size()):
		var lbl: String = str(_series[si].get("label", ""))
		# A bare "3" in a key beside a colored line says nothing. Most games fall back to "L3"
		# already; the ones that NAME their levels can name them with digits, and those are the
		# legends this is for. Only the key is rewritten -- the label is used elsewhere.
		if legend_numbers_are_levels and lbl.is_valid_int():
			lbl = "L" + lbl
		out.append({"label": lbl,
			"color": _series[si].get("color", SERIES_COLORS[si % SERIES_COLORS.size()]),
			"dashed": false})
	if fit_line and not _series.is_empty():
		out.append({"label": "trend", "color": fit_color, "dashed": true})
	return out

# Which series is drawn in full -- lit, filled under, its points marked -- while the rest stand back as
# thin lines. Six levels drawn alike were a tangle nobody could follow (2026-12-04). -1: the last one.
var focus: int = -1
# Which way is better, for the gold mark on the lit line's best point.
var higher_better: bool = true
# A line of plays over time: its best is marked gold and its latest named. A game's own curve (over crowd
# sizes, gaps) is not a history and has neither.
var history: bool = true
# The key's chips as drawn, [Rect2, series index], for taps.
var _chip_rects: Array = []

func set_series(series_list: Array, focus_idx: int = -1) -> void:
	_series = series_list
	focus = focus_idx
	queue_redraw()

func _focus_index() -> int:
	if _series.is_empty():
		return -1
	return focus if focus >= 0 and focus < _series.size() else _series.size() - 1

# A tap on a chip lights that line.
func _gui_input(event: InputEvent) -> void:
	var at: Vector2 = Vector2(-1, -1)
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		at = (event as InputEventMouseButton).position
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		at = (event as InputEventScreenTouch).position
	if at.x < 0.0:
		return
	for cr: Array in _chip_rects:
		if (cr[0] as Rect2).grow_individual(3.0, 10.0, 3.0, 10.0).has_point(at) and int(cr[1]) >= 0:
			focus = int(cr[1])
			queue_redraw()
			accept_event()
			return

# Round steps for an axis: 1, 2, 2.5 or 5 times a power of ten.
static func nice_step(span: float, ticks: int) -> float:
	if span <= 0.0:
		return 1.0
	var raw: float = span / float(maxi(1, ticks))
	var mag: float = pow(10.0, floor(log(raw) / log(10.0)))
	for m: float in [1.0, 2.0, 2.5, 5.0, 10.0]:
		if raw <= m * mag + 1e-9:
			return m * mag
	return 10.0 * mag

func _value_text(v: float) -> String:
	var dv: float = v / y_label_divisor
	return (y_label_format % dv) if y_label_format != "" else _fmt_y(dv)

const _MONTHS: Array = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	_chip_rects.clear()
	var font: Font = MainGlobals.get_text_font()
	var font_size: int = MainGlobals.ui_font_size(12)
	var title_size: int = MainGlobals.ui_font_size(14)
	var chip_size: int = MainGlobals.ui_font_size(12)
	var label_color: Color = Color(0.62, 0.67, 0.74, 1.0)
	var title_color: Color = Color(0.90, 0.92, 0.95, 1.0)
	var pad: float = 10.0

	# --- the heading: the y title on the left, the key as chips on the right (wrapping under it) ---
	var entries: Array = legend_entries()
	var y_cursor: float = pad + (9.0 if entries.size() >= 2 and MainGlobals.is_mobile() else 0.0)     # room for a phone's taller chips
	var title_w: float = 0.0
	if y_title != "":
		title_w = font.get_string_size(y_title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x
		draw_string(font, Vector2(pad, y_cursor + font.get_ascent(title_size)), y_title,
				HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, title_color)
	var head_h: float = font.get_height(title_size)
	var fi: int = _focus_index()
	if entries.size() >= 2:
		var ch: float = float(chip_size) * (2.7 if MainGlobals.is_mobile() else 1.8)       # a finger's worth on a phone
		var gap: float = 6.0
		var widths: Array = []
		for e: Dictionary in entries:
			widths.append(font.get_string_size(str(e["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, chip_size).x
				+ float(chip_size) * 2.3)
		# rows of chips, right-aligned; the first row shares the title's line when it fits beside it
		var rows: Array = [[]]
		var row_w: float = 0.0
		var first_room: float = w - 2.0 * pad - title_w - 16.0
		var room: float = first_room
		for i: int in entries.size():
			var cw: float = float(widths[i])
			if row_w > 0.0 and row_w + gap + cw > room:
				rows.append([])
				row_w = 0.0
				room = w - 2.0 * pad
			(rows[rows.size() - 1] as Array).append(i)
			row_w += (gap if row_w > 0.0 else 0.0) + cw
		if (rows[0] as Array).is_empty():
			rows.remove_at(0)
		var cy: float = y_cursor + (head_h - ch) * 0.5
		if row_w > first_room and rows.size() == 1:
			cy += head_h + 4.0
		for r: Array in rows:
			var total: float = 0.0
			for i2: int in r:
				total += float(widths[i2]) + gap
			var cx: float = w - pad - (total - gap)
			for i3: int in r:
				var e3: Dictionary = entries[i3]
				var cw3: float = float(widths[i3])
				var rect: Rect2 = Rect2(cx, cy, cw3, ch)
				var series_i: int = i3 if i3 < _series.size() else -1
				var lit: bool = series_i == fi or _series.size() == 1
				var col3: Color = e3["color"]
				_rrect(rect, ch * 0.5, Color(col3.r, col3.g, col3.b, 0.20 if lit else 0.0))
				var sb: StyleBoxFlat = StyleBoxFlat.new()
				sb.draw_center = false
				sb.border_color = Color(col3.r, col3.g, col3.b, 0.85 if lit else 0.30)
				sb.set_border_width_all(1)
				sb.set_corner_radius_all(int(ch * 0.5))
				sb.anti_aliasing = true
				draw_style_box(sb, rect)
				var sx: float = rect.position.x + float(chip_size) * 0.75
				var my: float = rect.position.y + ch * 0.5
				if bool(e3["dashed"]):
					_draw_dashed(Vector2(sx - 4.0, my), Vector2(sx + 6.0, my), col3, 2.0, 3.0, 2.0)
				else:
					draw_circle(Vector2(sx, my), 3.6, Color(col3.r, col3.g, col3.b, 1.0 if lit else 0.55))
				var tcol: Color = title_color if lit else label_color
				draw_string(font, Vector2(sx + float(chip_size) * 0.65,
						my - font.get_height(chip_size) * 0.5 + font.get_ascent(chip_size)),
						str(e3["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, chip_size, tcol)
				_chip_rects.append([rect, series_i])
				cx += cw3 + gap
			cy += ch + 4.0
		y_cursor = maxf(y_cursor + head_h, cy - 4.0)
	else:
		y_cursor += head_h
	_last_legend_corner = "top-right" if entries.size() >= 2 else ""

	# --- the data's extent ---------------------------------------------------------------------
	var all_x: Array = []
	var all_y: Array = []
	for s: Dictionary in _series:
		for pt: Vector2 in s["points"]:
			all_x.append(pt.x)
			all_y.append(pt.y)
	var has_data: bool = not all_x.is_empty()
	var x_min: float = 1.0
	var x_max: float = 10.0
	var y_min: float = 0.0
	var y_max: float = 100.0
	if has_data:
		x_min = all_x.min()
		x_max = all_x.max()
		var data_min: float = all_y.min()
		var data_max: float = all_y.max()
		if y_min_padding > 0.0:
			var span0: float = maxf(data_max - data_min, absf(data_max) * 0.1 + 1e-6)
			y_min = maxf(0.0, data_min - y_min_padding * span0)
			y_max = data_max + y_min_padding * span0
		else:
			y_max = maxf(data_max * 1.08, 1e-6)
		if x_min >= x_max:
			if x_as_index:
				x_min = float(maxi(1, int(x_min) - 1))
				x_max = float(int(x_max) + 1)
			else:
				x_min -= 86400.0
				x_max += 86400.0
	elif not x_as_index:
		x_max = float(Time.get_unix_time_from_system())
		x_min = x_max - 30.0 * 86400.0
	# ROUND TICKS, in the units the labels show: 0 50 100 150, never 47.3 94.6 141.9.
	var div: float = y_label_divisor if y_label_divisor > 0.0 else 1.0
	var step: float = nice_step((y_max - y_min) / div, 5)
	if y_integer_only:
		step = maxf(1.0, round(step))
	# never finer than the labels can say: plays all of about 11 s had an axis reading 11 11 11 11 (2026-12-24)
	step = maxf(step, 1.0 if y_label_format == "%.0f" else (0.01 if y_label_format == "%.2f" else 0.1))
	var lo_t: float = floor(y_min / div / step + 1e-6) * step
	var hi_t: float = ceil(y_max / div / step - 1e-6) * step
	if y_max_override >= 0.0 and y_min_padding <= 0.0:
		hi_t = minf(hi_t, maxf(y_max_override / div, lo_t + step))
	if hi_t <= lo_t:
		hi_t = lo_t + step
	y_min = lo_t * div
	y_max = hi_t * div
	var y_range: float = y_max - y_min

	# --- the plot well ---------------------------------------------------------------------------
	var tick_w: float = 0.0
	var t_val: float = lo_t
	while t_val <= hi_t + step * 0.01:
		tick_w = maxf(tick_w, font.get_string_size(_tick_text(t_val), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
		t_val += step
	var px_left: float = pad + tick_w + 8.0
	var px_right: float = w - pad - 4.0
	var px_top: float = y_cursor + 14.0
	var px_bottom: float = h - pad - font.get_height(font_size) - 6.0 \
		- (font.get_height(font_size) + 2.0 if x_title != "" else 0.0)
	var plot_w: float = px_right - px_left
	var plot_h: float = px_bottom - px_top
	if plot_w <= 0.0 or plot_h <= 0.0:
		return
	var well: Rect2 = Rect2(px_left - 6.0, px_top - 8.0, plot_w + 10.0, plot_h + 12.0)
	# SQUARE, a 2-unit corner at most (2026-12-04): the well's floor is the x axis, and rounded corners bent the two
	# axes into each other at 0 and could cut a point near a corner. The PANEL round it stays rounded.
	_rrect(Rect2(well.position + Vector2(0, 1), well.size), 2.0, Color(1, 1, 1, 0.04))
	_rrect(well, 2.0, Color(0.075, 0.088, 0.125, 1.0))
	# a soft shade under the well's top edge: it is sunk into the panel
	for k: int in 6:
		_rrect(Rect2(well.position.x, well.position.y + float(k) * 2.0, well.size.x, 3.0), 1.0,
			Color(0, 0, 0, 0.07 * (1.0 - float(k) / 6.0)))

	# gridlines and their numbers
	t_val = lo_t
	while t_val <= hi_t + step * 0.01:
		var py: float = px_bottom - (t_val * div - y_min) / y_range * plot_h
		# the bottom gridline: drawn brighter, 4 units over the well's own edge and with ticks
		# hanging through it, it read as a strange extra line above the x axis (2026-12-04). The well's edge is the axis now.
		if absf(t_val - lo_t) >= step * 0.01:      # the bottom one is not drawn: the well's floor is right under it
			draw_line(Vector2(px_left, py), Vector2(px_right, py), Color(1, 1, 1, 0.06), 1.0)
		var tl: String = _tick_text(t_val)
		var ts: Vector2 = font.get_string_size(tl, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		draw_string(font, Vector2(px_left - 8.0 - ts.x, py - font.get_height(font_size) * 0.5 + font.get_ascent(font_size)),
			tl, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, label_color)
		t_val += step

	# the x axis: whole numbers on a count, "Nov 12" on dates
	var x_labels: Array = []
	if x_as_index:
		var xs: float = maxf(1.0, round(nice_step(x_max - x_min, 5)))
		var xv: float = ceil(x_min / xs) * xs
		if xv - x_min >= xs * 0.75:
			x_labels.append([x_min, "%d" % int(round(x_min))])
		while xv <= x_max + 0.01:
			x_labels.append([xv, "%d" % int(round(xv))])
			xv += xs
	else:
		var days: float = (x_max - x_min) / 86400.0
		var ds: float = 1.0
		for cand: float in [1.0, 2.0, 7.0, 14.0, 30.0, 60.0, 90.0]:
			ds = cand
			if days / cand <= 5.0:
				break
		var d0: float = floor(x_min / 86400.0) * 86400.0
		var dv: float = d0
		while dv <= x_max:
			if dv >= x_min - 1.0:
				var dt: Dictionary = Time.get_datetime_dict_from_unix_time(int(dv))
				x_labels.append([dv, "%s %d" % [_MONTHS[int(dt.month) - 1], int(dt.day)]])
			dv += ds * 86400.0
	var last_right: float = -1000.0
	for xl: Array in x_labels:
		var px: float = px_left + (float(xl[0]) - x_min) / (x_max - x_min) * plot_w
		var lbl: String = str(xl[1])
		var ts2: Vector2 = font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var lx: float = clampf(px - ts2.x * 0.5, px_left - 6.0, px_right - ts2.x + 4.0)
		if lx < last_right + 8.0:
			continue
		last_right = lx + ts2.x
		draw_string(font, Vector2(lx, px_bottom + 6.0 + font.get_ascent(font_size)), lbl,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, label_color)
	if x_title != "":
		var xts: Vector2 = font.get_string_size(x_title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		draw_string(font, Vector2(px_left + (plot_w - xts.x) * 0.5, h - pad - font.get_descent(font_size)),
			x_title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(label_color.r, label_color.g, label_color.b, 0.8))

	if not has_data:
		var msg: String = "No data yet"
		var ms: Vector2 = font.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size)
		draw_string(font, Vector2(px_left + (plot_w - ms.x) * 0.5, px_top + plot_h * 0.5), msg,
			HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, label_color)
		return

	# --- the lines: the others thin and quiet first, the lit one over them ----------------------
	var screen_series: Array = []
	for sidx: int in range(_series.size()):
		var raw: Array = (_series[sidx].get("points", []) as Array).duplicate()
		raw.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var sp: PackedVector2Array = []
		for pt2: Vector2 in raw:
			sp.append(Vector2(px_left + (pt2.x - x_min) / (x_max - x_min) * plot_w,
					px_bottom - ((pt2.y - y_min) / y_range) * plot_h))
		screen_series.append([sp, raw])
	for si: int in range(_series.size()):
		if si == fi:
			continue
		var c0: Color = _series[si].get("color", SERIES_COLORS[si % SERIES_COLORS.size()])
		var sp0: PackedVector2Array = screen_series[si][0]
		if sp0.size() > 1:
			draw_polyline(sp0, Color(c0.r, c0.g, c0.b, 0.30), 1.5, true)
		for p0: Vector2 in sp0:
			draw_circle(p0, 2.2, Color(c0.r, c0.g, c0.b, 0.40))
	if fi >= 0:
		var col: Color = _series[fi].get("color", SERIES_COLORS[fi % SERIES_COLORS.size()])
		var sp1: PackedVector2Array = screen_series[fi][0]
		var raw1: Array = screen_series[fi][1]
		if sp1.size() > 1:
			# NO WASH UNDER IT: a filled area read as a quantity ("what is that bright area?", the author)
			draw_polyline(sp1, Color(col.r, col.g, col.b, 0.16), 7.0, true)
			draw_polyline(sp1, col, 2.4, true)
		# the best of the lit line in gold
		var best_i: int = -1
		var hb: bool = higher_better
		for k2: int in raw1.size():
			if best_i < 0 or (((raw1[k2] as Vector2).y > (raw1[best_i] as Vector2).y) if hb \
					else ((raw1[k2] as Vector2).y < (raw1[best_i] as Vector2).y)):
				best_i = k2
		var ground: Color = Color(0.075, 0.088, 0.125, 1.0)
		for k3: int in sp1.size():
			draw_circle(sp1[k3], 4.2, col)
			draw_circle(sp1[k3], 1.9, ground)
		# THE TWO MARKS SAY WHAT THEY ARE (2026-12-04, the author asked what the number and the gold point were): the
		# best play in gold with a gold "best 214" flag, the latest play ringed with a "last 195" flag in the line's
		# color. When the latest IS the best, one gold flag says both.
		var gold: Color = ScreenBackdrop.ACCENT
		var last_i: int = sp1.size() - 1
		var best_rect: Rect2 = Rect2(-1000, -1000, 0, 0)
		var show_best: bool = history and best_i >= 0 and sp1.size() >= 3
		if show_best:
			var bp: Vector2 = sp1[best_i]
			draw_circle(bp, 9.0, Color(gold.r, gold.g, gold.b, 0.18))
			draw_circle(bp, 5.0, gold)
			draw_circle(bp, 2.0, Color(1, 0.97, 0.85))
			if best_i != last_i:
				best_rect = _flag("best " + _value_text((raw1[best_i] as Vector2).y), bp, gold,
					Rect2(-1000, -1000, 0, 0), px_left, px_right, px_top, px_bottom, chip_size)
		if history and sp1.size() >= 1:
			var lp: Vector2 = sp1[last_i]
			draw_arc(lp, 8.0, 0.0, TAU, 32, Color(col.r, col.g, col.b, 0.55), 1.5, true)
			var lt: String = "last " + _value_text((raw1[last_i] as Vector2).y)
			if show_best and best_i == last_i:
				_flag(lt + " \u00b7 best", lp, gold, best_rect, px_left, px_right, px_top, px_bottom, chip_size)
			else:
				_flag(lt, lp, col.darkened(0.15), best_rect, px_left, px_right, px_top, px_bottom, chip_size)

	# the fitted line, dashed: derived, not measured
	if fit_line and not _series.is_empty() and (_series[0].get("points", []) as Array).size() >= 2:
		var ends: PackedVector2Array = _fit_ends(px_left, px_right, px_bottom, plot_h, x_min,
				x_max, y_min, y_range)
		_draw_dashed(ends[0], ends[1], fit_color, 2.0)

# A small rounded flag naming a point: above it, or below when there is no room above or it would cover `avoid`.
func _flag(text: String, at: Vector2, fill: Color, avoid: Rect2, px_left: float, px_right: float, px_top: float,
		px_bottom: float, chip_size: int) -> Rect2:
	var font: Font = MainGlobals.get_text_font()
	var vs: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, chip_size)
	var fh: float = font.get_height(chip_size) + 6.0
	var fw: float = vs.x + 14.0
	var fx: float = clampf(at.x - fw * 0.5, px_left - 4.0, px_right - fw + 2.0)
	var fy: float = at.y - 14.0 - fh
	if fy < px_top - 6.0 or Rect2(fx, fy, fw, fh).grow(4.0).intersects(avoid):
		fy = at.y + 14.0
		if fy + fh > px_bottom + 4.0 or Rect2(fx, fy, fw, fh).grow(4.0).intersects(avoid):
			fy = at.y - 14.0 - fh
	var r: Rect2 = Rect2(fx, fy, fw, fh)
	_rrect(Rect2(fx, fy + 1.5, fw, fh), fh * 0.5, Color(0, 0, 0, 0.35))
	_rrect(r, fh * 0.5, fill)
	draw_string(font, Vector2(fx + 7.0, fy + 3.0 + font.get_ascent(chip_size)), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, chip_size, Color(0.06, 0.07, 0.10))
	return r

func _tick_text(t: float) -> String:
	if y_label_format != "":
		return y_label_format % t
	return _fmt_y(t)

func _rrect(rect: Rect2, radius: float, color: Color) -> void:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(int(minf(radius, minf(rect.size.x, rect.size.y) * 0.5)))
	sb.anti_aliasing = true
	draw_style_box(sb, rect)

# The fitted line's two ends on screen, across the whole plot.
func _fit_ends(px_left: float, px_right: float, px_bottom: float, plot_h: float, x_min: float,
		x_max: float, y_min: float, y_range: float) -> PackedVector2Array:
	var fpts: Array = _series[0].get("points", [])
	var m: float = fit_slope()
	var fmx: float = 0.0
	var fmy: float = 0.0
	for p3: Vector2 in fpts:
		fmx += p3.x
		fmy += p3.y
	fmx /= float(fpts.size())
	fmy /= float(fpts.size())
	var ay: float = px_bottom - ((fmy + m * (x_min - fmx)) - y_min) / y_range * plot_h
	var by: float = px_bottom - ((fmy + m * (x_max - fmx)) - y_min) / y_range * plot_h
	return PackedVector2Array([Vector2(px_left, ay), Vector2(px_right, by)])

func _fmt_y(val: float) -> String:
	if val >= 10000.0:
		return "%dk" % [int(val / 1000.0)]
	elif val == float(int(val)):
		return "%d" % [int(val)]
	else:
		return "%.1f" % [val]


# A dashed straight line. Godot draws only solid ones, and the distinction between a measured line
# and a fitted one is worth the few lines it takes.
func _draw_dashed(from: Vector2, to: Vector2, col: Color, width: float,
		dash: float = 7.0, gap: float = 5.0) -> void:
	var total: float = from.distance_to(to)
	if total <= 0.0:
		return
	var dir: Vector2 = (to - from) / total
	var at: float = 0.0
	while at < total:
		var seg: float = minf(dash, total - at)
		draw_line(from + dir * at, from + dir * (at + seg), col, width)
		at += dash + gap
