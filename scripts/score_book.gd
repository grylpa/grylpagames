extends RefCounted
class_name ScoreBook
# THE SCORE TABLES (2026-12-04). The Scores tab and the per-level tab (Speed, Levels, ...) were a list
# of identical pills -- a date and a gold number, in UTC, every row the same weight, nothing saying
# which was a best, which level it was or whether it was passed. The author: "outdated and boring".
#
# Both are now one book, built here from plain entries so the scores window only collects them:
#   * a TOP CARD: the best (with a medal), and beside it the last, the typical and the count;
#   * a STRIP of the recent plays as small bars, the record-setting ones in gold;
#   * the list GROUPED BY DAY ("Today", "Yesterday", "Thursday, Nov 12"), in the player's own time;
#   * each row one play: its time, a lit tile per level played in it (passed or not), the number with
#     a bar against the best, and a "Best" ribbon or a "new best" star.
#
# An entry: {"ts": int, "value": float, "text": String, "levels": [{"label": String, "passed": int}],
#            "sub": String (a second, quieter number: "85%"), "record": bool (a new best when played)}
# Options: {"higher_better": bool, "best_label": String, "unit": String, "count_label": String,
#           "count": int (the plays, when the list does not hold them all),
#           "extra": [[label, text], ...] (the card's right-hand rows, after "Last")}

const GOLD: Color = ScreenBackdrop.ACCENT
const GREEN: Color = ScreenBackdrop.STATS_STEADY
const ORANGE: Color = ScreenBackdrop.STATS_MARK
const TEXT: Color = Color(0.90, 0.92, 0.95, 1.0)
const MUTED: Color = Color(0.62, 0.67, 0.74, 1.0)
const ROW_BG: Color = Color(0.125, 0.145, 0.192, 1.0)
const ROW_TOP: Color = Color(0.150, 0.172, 0.224, 1.0)
const TRACK: Color = Color(0.20, 0.23, 0.30, 1.0)
const BAR: Color = Color(0.44, 0.52, 0.66, 1.0)

static func build(entries: Array, opts: Dictionary) -> Control:
	var col: VBoxContainer = VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", int(MainGlobals.ui_font_size(6)))
	if entries.is_empty():
		return col
	var hb: bool = bool(opts.get("higher_better", true))
	# entries come newest first
	var best_i: int = 0
	for i: int in entries.size():
		# a tie goes to the EARLIER play, the one that set it (as the chart's gold mark)
		if not _better(float(entries[best_i]["value"]), float(entries[i]["value"]), hb):
			best_i = i
	var best_v: float = float(entries[best_i]["value"])
	col.add_child(_card(entries, best_i, opts))
	# the recent plays (all of them, oldest first, as [value, record]), when there are enough to be a shape
	var sv: Array = opts.get("strip", [])
	if sv.size() >= 4:
		var top_v: float = best_v
		for pair: Array in sv:
			if _better(float(pair[0]), top_v, hb):
				top_v = float(pair[0])
		col.add_child(_strip_panel(sv, top_v, hb, opts))
	var last_day: String = ""
	for i: int in entries.size():
		var e2: Dictionary = entries[i]
		var day: String = _day_title(int(e2["ts"]))
		if day != last_day:
			last_day = day
			col.add_child(_day_header(day))
		col.add_child(_row(e2, i == best_i, _share(float(e2["value"]), best_v, hb), opts))
	return col

# The strip of recent plays, said in words: what it shows above it, the key beside that, the best as a
# dashed line, and which end is which under it.
static func _strip_panel(sv: Array, top_v: float, hb: bool, opts: Dictionary) -> Control:
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	var where: String = str(opts.get("strip_where", ""))
	var cap: String = "Your last %d plays%s" % [sv.size(), where]
	if not hb:
		cap += " · taller is faster"
	var cl: Label = _label(cap, MUTED, 14, true)
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(cl)
	var key: KeyBar = KeyBar.new()
	key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(key)
	head.add_child(_label("new best", MUTED, 14, true))
	v.add_child(head)
	var strip: Strip = Strip.new()
	for pair2: Array in sv:
		strip.values.append(_share(float(pair2[0]), top_v, hb))
		strip.records.append(bool(pair2[1]))
	v.add_child(strip)
	var foot: HBoxContainer = HBoxContainer.new()
	var e0: Label = _label("earliest", Color(MUTED.r, MUTED.g, MUTED.b, 0.7), 12, true)
	e0.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(e0)
	foot.add_child(_label("latest", Color(MUTED.r, MUTED.g, MUTED.b, 0.7), 12, true))
	v.add_child(foot)
	return v

static func _better(a: float, b: float, higher_better: bool) -> bool:
	return a > b if higher_better else a < b

# How full a row's bar is: the best fills it. For a time, half the speed is half the bar.
static func _share(v: float, best: float, higher_better: bool) -> float:
	if higher_better:
		return clampf(v / best, 0.0, 1.0) if best > 0.0 else 0.0
	return clampf(best / v, 0.0, 1.0) if v > 0.0 else 0.0

# --- the top card ------------------------------------------------------------------------------

static func _card(entries: Array, best_i: int, opts: Dictionary) -> Control:
	var card: Card = Card.new()
	var mc: MarginContainer = MarginContainer.new()
	var pad: int = int(MainGlobals.ui_font_size(12))
	mc.add_theme_constant_override("margin_left", pad)
	mc.add_theme_constant_override("margin_right", pad + 4)
	mc.add_theme_constant_override("margin_top", pad - 2)
	mc.add_theme_constant_override("margin_bottom", pad - 2)
	card.add_child(mc)
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", pad)
	mc.add_child(h)
	var medal: Medal = Medal.new()
	medal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(medal)
	var left: VBoxContainer = VBoxContainer.new()
	left.add_theme_constant_override("separation", -2)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	left.add_child(_label(str(opts.get("best_label", "Best")), MUTED, 15, true))
	var best_e: Dictionary = entries[best_i]
	var num_row: HBoxContainer = HBoxContainer.new()
	num_row.add_theme_constant_override("separation", 6)
	var big: Label = _label(str(best_e["text"]), GOLD, 40, false)
	num_row.add_child(big)
	var unit: String = str(opts.get("unit", ""))
	if unit != "":
		var ul: Label = _label(unit, GOLD.darkened(0.15), 18, true)
		ul.size_flags_vertical = Control.SIZE_SHRINK_END
		num_row.add_child(ul)
	left.add_child(num_row)
	left.add_child(_label(_date_text(int(best_e["ts"])), MUTED, 14, true))
	h.add_child(left)
	# the right column: last, then whatever the tab adds, then the count
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", int(MainGlobals.ui_font_size(10)))
	grid.add_theme_constant_override("v_separation", 0)
	grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var last_text: String = str(opts.get("last", entries[0]["text"]))
	var rows: Array = [["Last", last_text + ((" " + unit) if unit != "" else "")]]
	for x: Variant in opts.get("extra", []):
		rows.append(x)
	rows.append([str(opts.get("count_label", "Plays")), str(int(opts.get("count", entries.size())))])
	for r: Array in rows:
		var k: Label = _label(str(r[0]), MUTED, 14, true)
		k.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(k)
		var v: Label = _label(str(r[1]), TEXT, 17, false)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(v)
	h.add_child(grid)
	return card

# --- the rows ----------------------------------------------------------------------------------

static func _day_header(text: String) -> Control:
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	var top: Control = Control.new()
	top.custom_minimum_size = Vector2(0, MainGlobals.ui_font_size(4))
	v.add_child(top)
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var l: Label = _label(text, GOLD.lerp(TEXT, 0.25), 15, true)
	h.add_child(l)
	var rule: FadeRule = FadeRule.new()
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.size_flags_vertical = Control.SIZE_FILL
	h.add_child(rule)
	v.add_child(h)
	return v

static func _row(e: Dictionary, is_best: bool, share: float, opts: Dictionary) -> Control:
	var row: Row = Row.new()
	row.share = share
	row.is_best = is_best
	row.is_record = bool(e.get("record", false))
	var mc: MarginContainer = MarginContainer.new()
	var pad: int = int(MainGlobals.ui_font_size(10))
	mc.add_theme_constant_override("margin_left", pad)
	mc.add_theme_constant_override("margin_right", pad)
	mc.add_theme_constant_override("margin_top", int(pad * 0.55))
	mc.add_theme_constant_override("margin_bottom", int(pad * 0.55) + 5)
	row.add_child(mc)
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", pad)
	mc.add_child(h)
	var t: Label = _label(_clock_text(int(e["ts"])), MUTED, 16, true)
	t.custom_minimum_size.x = MainGlobals.ui_font_size(50)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(t)
	var mid: HBoxContainer = HBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 8)
	var lv: Array = e.get("levels", [])
	if not lv.is_empty():
		var chips: Chips = Chips.new()
		chips.levels = lv
		chips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mid.add_child(chips)
	if int(e.get("mark", -1)) >= 0:
		var passed: bool = int(e["mark"]) == 1
		var pw: Label = _label("passed" if passed else "not passed", GREEN.lightened(0.15) if passed else MUTED, 15, true)
		pw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mid.add_child(pw)
	if is_best:
		var rib: Ribbon = Ribbon.new()
		rib.text = "Best"
		rib.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mid.add_child(rib)
	elif row.is_record:
		var tag: Tag = Tag.new()
		tag.text = "new best"
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tag.tooltip_text = "Better than every play before it"
		mid.add_child(tag)
	h.add_child(mid)
	var sub: String = str(e.get("sub", ""))
	if sub != "":
		var sl: Label = _label(sub, MUTED, 16, true)
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(sl)
	var num: Label = _label(str(e["text"]), GOLD if (is_best or row.is_record) else TEXT, 24, false)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	num.custom_minimum_size.x = MainGlobals.ui_font_size(64)
	num.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(num)
	var unit: String = str(opts.get("unit", ""))
	if unit != "":
		var ul: Label = _label(unit, MUTED, 14, true)
		ul.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(ul)
	return row

# --- words and times ---------------------------------------------------------------------------

static func _local(ts: int) -> Dictionary:
	var bias: int = int(Time.get_time_zone_from_system().get("bias", 0))
	return Time.get_datetime_dict_from_unix_time(ts + bias * 60)

static func _day_number(ts: int) -> int:
	var bias: int = int(Time.get_time_zone_from_system().get("bias", 0))
	return int(floor(float(ts + bias * 60) / 86400.0))

const MONTHS: Array = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const WEEKDAYS: Array = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

static func _day_title(ts: int) -> String:
	var today: int = _day_number(int(Time.get_unix_time_from_system()))
	var d: int = _day_number(ts)
	if d == today:
		return "Today"
	if d == today - 1:
		return "Yesterday"
	var dt: Dictionary = _local(ts)
	var now_dt: Dictionary = _local(int(Time.get_unix_time_from_system()))
	var s: String = "%s, %s %d" % [WEEKDAYS[int(dt.weekday)], MONTHS[int(dt.month) - 1], int(dt.day)]
	if int(dt.year) != int(now_dt.year):
		s += ", %d" % int(dt.year)
	return s

static func _date_text(ts: int) -> String:
	var t: String = _day_title(ts)
	if t == "Today" or t == "Yesterday":
		return t
	var dt: Dictionary = _local(ts)
	var now_dt: Dictionary = _local(int(Time.get_unix_time_from_system()))
	if int(dt.year) != int(now_dt.year):
		return "%s %d, %d" % [MONTHS[int(dt.month) - 1], int(dt.day), int(dt.year)]
	return "%s %d" % [MONTHS[int(dt.month) - 1], int(dt.day)]

static func _clock_text(ts: int) -> String:
	var dt: Dictionary = _local(ts)
	return "%d:%02d" % [int(dt.hour), int(dt.minute)]

static func _label(text: String, color: Color, desktop_size: int, prose: bool) -> Label:
	var l: Label = Label.new()
	l.text = text
	if prose:
		l.add_theme_font_override("font", MainGlobals.get_text_font())
	MainGlobals.set_font_size(l, desktop_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func _rr(ci: CanvasItem, rect: Rect2, radius: float, color: Color) -> void:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(int(radius))
	sb.corner_detail = clampi(int(radius * 0.5), 8, 20)          # (8 pieces show in a big corner)
	sb.anti_aliasing = true
	ci.draw_style_box(sb, rect)

static func _star_points(c: Vector2, r_out: float, r_in: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in 10:
		var a: float = -PI * 0.5 + float(i) * PI / 5.0
		var r: float = r_out if i % 2 == 0 else r_in
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


# The top card: a raised slate panel, lit from above, with a warm glow behind the medal.
class Card extends PanelContainer:
	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r: float = MainGlobals.ui_font_size(14)
		var rect: Rect2 = Rect2(Vector2.ZERO, size)
		ScoreBook._rr(self, Rect2(rect.position + Vector2(0, 3), rect.size), r, Color(0, 0, 0, 0.35))
		ScoreBook._rr(self, rect, r, Color(0.135, 0.155, 0.205, 1.0))
		# light from above: the upper part a step brighter, fading down in bands
		for i: int in 6:
			var f: float = float(i) / 6.0
			ScoreBook._rr(self, Rect2(rect.position, Vector2(rect.size.x, rect.size.y * (0.62 - f * 0.08))), r,
				Color(0.30, 0.34, 0.44, 0.035))
		# a warm glow round where the medal sits
		var c: Vector2 = Vector2(MainGlobals.ui_font_size(12) + MainGlobals.ui_font_size(28), size.y * 0.5)
		for i: int in 8:
			var rad: float = minf(size.y * 0.47, c.x) * (1.0 - float(i) * 0.1)
			draw_circle(c, rad, Color(GOLD.r, GOLD.g, GOLD.b, 0.022))
		# a gold hairline along the top edge, fading out at both ends
		var n: int = 30
		for i: int in n:
			var t: float = (float(i) + 0.5) / float(n)
			var x0: float = r + (size.x - 2.0 * r) * float(i) / float(n)
			var x1: float = r + (size.x - 2.0 * r) * float(i + 1) / float(n)
			draw_line(Vector2(x0, 1.0), Vector2(x1, 1.0), Color(GOLD.r, GOLD.g, GOLD.b, sin(t * PI) * 0.55), 1.0, true)


# A gold medal on a short ribbon: a struck disc lit from the upper left, a raised rim, a star.
class Medal extends Control:
	func _init() -> void:
		var s: float = MainGlobals.ui_font_size(56)
		custom_minimum_size = Vector2(s, s * 1.12)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w: float = size.x
		var r: float = w * 0.40
		var c: Vector2 = Vector2(w * 0.5, size.y - r - 2.0)
		# the ribbon: two tails in deep blue and red, folded behind the disc
		var top: float = 0.0
		var tail_w: float = w * 0.20
		for side: int in [-1, 1]:
			var x: float = c.x + float(side) * w * 0.13
			var col: Color = Color(0.16, 0.30, 0.62) if side < 0 else Color(0.70, 0.18, 0.20)
			var poly: PackedVector2Array = PackedVector2Array([
				Vector2(x - tail_w * 0.5 - float(side) * w * 0.12, top),
				Vector2(x + tail_w * 0.5 - float(side) * w * 0.12, top),
				Vector2(x + tail_w * 0.5, c.y - r * 0.3),
				Vector2(x - tail_w * 0.5, c.y - r * 0.3)])
			draw_colored_polygon(poly, col)
			# a fold of light down the ribbon's middle
			draw_line(Vector2(x - float(side) * w * 0.12, top), Vector2(x, c.y - r * 0.3), col.lightened(0.25), 1.2, true)
		# a soft shadow under the disc
		draw_circle(c + Vector2(1.5, 2.5), r, Color(0, 0, 0, 0.40))
		# the rim: darker gold, then the face, brighter towards the upper left
		draw_circle(c, r, Color(0.62, 0.44, 0.10))
		draw_circle(c, r * 0.94, Color(0.97, 0.80, 0.34))
		draw_circle(c, r * 0.80, Color(0.80, 0.58, 0.16))
		for i: int in 8:
			var f: float = float(i) / 8.0
			draw_circle(c - Vector2(r, r) * 0.18 * f, r * (0.78 - f * 0.55), Color(1.0, 0.86, 0.45, 0.16))
		# the struck star, its upper faces lit, its lower in shade
		var star: PackedVector2Array = ScoreBook._star_points(c + Vector2(0, r * 0.03), r * 0.50, r * 0.21)
		draw_colored_polygon(ScoreBook._star_points(c + Vector2(0.8, 1.6), r * 0.50, r * 0.21), Color(0.45, 0.30, 0.05, 0.6))
		draw_colored_polygon(star, Color(0.99, 0.88, 0.52))
		for i: int in 5:
			var p0: Vector2 = star[i * 2]
			var p1: Vector2 = star[(i * 2 + 1) % 10]
			var p_prev: Vector2 = star[(i * 2 + 9) % 10]
			var shade: float = 0.5 + 0.5 * cos(float(i) * TAU / 5.0 - PI * 0.25)
			draw_colored_polygon(PackedVector2Array([c, p0, p1]), Color(0.86, 0.62, 0.18, 0.55 * (1.0 - shade)))
			draw_colored_polygon(PackedVector2Array([c, p_prev, p0]), Color(1.0, 0.95, 0.75, 0.35 * shade))
		# a glint on the rim
		draw_arc(c, r * 0.87, PI * 1.05, PI * 1.45, 12, Color(1, 1, 0.9, 0.7), 1.6, true)


# The recent plays as bars, oldest on the left. A play that set a new best is gold and glows.
class Strip extends Control:
	var values: Array = []
	var records: Array = []

	func _init() -> void:
		custom_minimum_size = Vector2(0, MainGlobals.ui_font_size(40))
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var n: int = values.size()
		if n == 0:
			return
		var pad: float = 2.0
		var slot: float = (size.x - 2.0 * pad) / float(maxi(n, 12))
		var w: float = clampf(slot * 0.55, 2.0, MainGlobals.ui_font_size(10))
		var base: float = size.y - 2.0
		var top: float = 6.0
		# the floor
		draw_line(Vector2(pad, base + 0.5), Vector2(size.x - pad, base + 0.5), Color(1, 1, 1, 0.12), 1.0)
		# the best, as a dashed gold line across the top of the tallest bar
		var by: float = top
		var dash: float = 6.0
		var xx: float = pad
		while xx < size.x - pad:
			draw_line(Vector2(xx, by), Vector2(minf(xx + dash, size.x - pad), by), Color(GOLD.r, GOLD.g, GOLD.b, 0.45), 1.0)
			xx += dash * 2.0
		var x0: float = pad + (size.x - 2.0 * pad - slot * float(n)) * 0.5 if n < 12 else pad
		for i: int in n:
			var v: float = clampf(float(values[i]), 0.0, 1.0)
			var h: float = maxf(3.0, (base - top) * v)
			var x: float = x0 + slot * float(i) + (slot - w) * 0.5
			var rect: Rect2 = Rect2(x, base - h, w, h)
			var rad: float = minf(w * 0.4, 4.0)
			if bool(records[i]):
				ScoreBook._rr(self, rect, rad, GOLD.darkened(0.3))
				ScoreBook._rr(self, Rect2(rect.position, Vector2(w * 0.6, h)), rad, GOLD)
			else:
				ScoreBook._rr(self, rect, rad, Color(BAR.r * 0.75, BAR.g * 0.75, BAR.b * 0.75, 0.9))
				ScoreBook._rr(self, Rect2(rect.position, Vector2(w * 0.6, h)), rad, BAR)


# The key's swatch: one small gold bar, drawn as the strip draws one.
class KeyBar extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(MainGlobals.ui_font_size(8), MainGlobals.ui_font_size(14))
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w: float = size.x * 0.7
		var rect: Rect2 = Rect2((size.x - w) * 0.5, 0.0, w, size.y)
		ScoreBook._rr(self, rect, w * 0.4, GOLD.darkened(0.3))
		ScoreBook._rr(self, Rect2(rect.position, Vector2(w * 0.6, size.y)), w * 0.4, GOLD)


# "new best": a small gold-edged pill with gold words -- quieter than the best-ever ribbon.
class Tag extends Control:
	var text: String = "new best"
	var color: Color = GOLD
	var _font: Font = null
	var _fs: int = 12

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		_font = MainGlobals.get_text_font()
		_fs = MainGlobals.ui_font_size(12)

	func _ready() -> void:
		var tw: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs).x
		custom_minimum_size = Vector2(tw + float(_fs) * 1.3, float(_fs) * 1.75)

	func _draw() -> void:
		var h: float = size.y
		var rect: Rect2 = Rect2(Vector2.ZERO, size)
		ScoreBook._rr(self, rect, h * 0.5, Color(color.r, color.g, color.b, 0.14))
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.draw_center = false
		sb.border_color = Color(color.r, color.g, color.b, 0.75)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(int(h * 0.5))
		sb.anti_aliasing = true
		draw_style_box(sb, rect)
		var tw: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs).x
		var asc: float = _font.get_ascent(_fs)
		var desc: float = _font.get_descent(_fs)
		draw_string(_font, Vector2((size.x - tw) * 0.5, (h - (asc + desc)) * 0.5 + asc), text, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs, color.lightened(0.1))


# One play: a raised row, lit from above, with a thin bar along its foot against the best.
class Row extends PanelContainer:
	var share: float = 0.0
	var is_best: bool = false
	var is_record: bool = false

	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r: float = MainGlobals.ui_font_size(10)
		var rect: Rect2 = Rect2(Vector2.ZERO, size)
		ScoreBook._rr(self, Rect2(rect.position + Vector2(0, 2), rect.size), r, Color(0, 0, 0, 0.30))
		ScoreBook._rr(self, rect, r, ROW_BG)
		ScoreBook._rr(self, Rect2(rect.position, Vector2(rect.size.x, rect.size.y * 0.5)), r, ROW_TOP)
		if is_best:
			# the best play is lit gold from its left end
			# a smooth wash of gold from the left end, gone by the right
			# traced along the row's rounded left end, each point as gold as it is near the left
			var pts: PackedVector2Array = PackedVector2Array()
			for k: int in 9:
				var ang: float = PI + float(k) / 8.0 * PI * 0.5          # top-left quarter
				pts.append(Vector2(r, r) + Vector2(cos(ang), sin(ang)) * r)
			pts.append(Vector2(size.x * 0.85, 0.0))
			pts.append(Vector2(size.x * 0.85, size.y))
			for k2: int in 9:
				var ang2: float = PI * 0.5 + float(k2) / 8.0 * PI * 0.5   # bottom-left quarter
				pts.append(Vector2(r, size.y - r) + Vector2(cos(ang2), sin(ang2)) * r)
			var cols: PackedColorArray = PackedColorArray()
			for pt: Vector2 in pts:
				cols.append(Color(GOLD.r, GOLD.g, GOLD.b, 0.17 * clampf(1.0 - pt.x / (size.x * 0.85), 0.0, 1.0)))
			draw_polygon(pts, cols)
			var sb: StyleBoxFlat = StyleBoxFlat.new()
			sb.draw_center = false
			sb.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.65)
			sb.set_border_width_all(1)
			sb.set_corner_radius_all(int(r))
			sb.anti_aliasing = true
			draw_style_box(sb, rect)
		# the bar: a track across the foot, filled to this play's share of the best
		var inset: float = r * 0.9
		var y: float = size.y - 5.0
		var track_w: float = size.x - 2.0 * inset
		draw_line(Vector2(inset, y), Vector2(inset + track_w, y), TRACK, 3.0, true)
		var col: Color = GOLD if (is_best or is_record) else BAR
		if share > 0.0:
			draw_line(Vector2(inset, y), Vector2(inset + track_w * share, y), col, 3.0, true)
			draw_circle(Vector2(inset + track_w * share, y), 2.6, col.lightened(0.2))


# A play's levels, one small tile each: green-lit if passed, dark with an orange edge if not.
class Chips extends Control:
	var levels: Array = []
	var _font: Font = null
	var _fs: int = 14

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_font = MainGlobals.get_text_font()
		_fs = MainGlobals.ui_font_size(13)

	func _tile_w(text: String) -> float:
		return maxf(float(_fs) * 1.7, _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs).x + float(_fs) * 0.9)

	func _ready() -> void:
		var w: float = 0.0
		for lv: Dictionary in levels:
			w += _tile_w(str(lv["label"])) + 4.0
		custom_minimum_size = Vector2(w, float(_fs) * 1.75)

	func _draw() -> void:
		var x: float = 0.0
		var h: float = size.y
		for lv: Dictionary in levels:
			var label: String = str(lv["label"])
			var w: float = _tile_w(label)
			var rect: Rect2 = Rect2(x, 0.0, w, h)
			var passed: int = int(lv.get("passed", -1))
			var rad: float = h * 0.28
			ScoreBook._rr(self, Rect2(rect.position + Vector2(0, 1.5), rect.size), rad, Color(0, 0, 0, 0.35))
			var ink: Color = TEXT
			if passed == 1:
				ScoreBook._rr(self, rect, rad, GREEN.darkened(0.45))
				ScoreBook._rr(self, Rect2(rect.position, Vector2(w, h * 0.55)), rad, GREEN.darkened(0.25))
				ink = Color(0.93, 1.0, 0.94)
			elif passed == 0:
				ScoreBook._rr(self, rect, rad, Color(0.19, 0.21, 0.27))
				var sb: StyleBoxFlat = StyleBoxFlat.new()
				sb.draw_center = false
				sb.border_color = Color(ORANGE.r, ORANGE.g, ORANGE.b, 0.75)
				sb.set_border_width_all(1)
				sb.set_corner_radius_all(int(rad))
				sb.anti_aliasing = true
				draw_style_box(sb, rect)
				ink = Color(0.85, 0.80, 0.74)
			else:
				ScoreBook._rr(self, rect, rad, Color(0.24, 0.27, 0.35))
				ScoreBook._rr(self, Rect2(rect.position, Vector2(w, h * 0.5)), rad, Color(0.28, 0.31, 0.39))
			var ts: Vector2 = _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs)
			var asc: float = _font.get_ascent(_fs)
			var desc: float = _font.get_descent(_fs)
			draw_string(_font, Vector2(x + (w - ts.x) * 0.5, (h - (asc + desc)) * 0.5 + asc), label,
				HORIZONTAL_ALIGNMENT_LEFT, -1, _fs, ink)
			x += w + 4.0


# "Best": a small gold ribbon with dark ink and a star.
class Ribbon extends Control:
	var text: String = "Best"
	var _font: Font = null
	var _fs: int = 13

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_font = MainGlobals.get_text_font()
		_fs = MainGlobals.ui_font_size(12)

	func _ready() -> void:
		var tw: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs).x
		custom_minimum_size = Vector2(tw + float(_fs) * 2.4, float(_fs) * 1.75)

	func _draw() -> void:
		var h: float = size.y
		var rect: Rect2 = Rect2(Vector2.ZERO, size)
		ScoreBook._rr(self, Rect2(rect.position + Vector2(0, 1.5), rect.size), h * 0.5, Color(0, 0, 0, 0.35))
		ScoreBook._rr(self, rect, h * 0.5, GOLD.darkened(0.2))
		ScoreBook._rr(self, Rect2(rect.position, Vector2(size.x, h * 0.55)), h * 0.5, GOLD)
		var s: float = h * 0.30
		var c: Vector2 = Vector2(h * 0.52, h * 0.5)
		draw_colored_polygon(ScoreBook._star_points(c, s, s * 0.45), Color(0.24, 0.16, 0.02))
		var asc: float = _font.get_ascent(_fs)
		var desc: float = _font.get_descent(_fs)
		draw_string(_font, Vector2(h * 0.95, (h - (asc + desc)) * 0.5 + asc), text, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs,
			Color(0.17, 0.12, 0.03))


# A thin rule after a day's title, fading out to the right.
class FadeRule extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var y: float = size.y * 0.55
		var n: int = 20
		for i: int in n:
			var x0: float = size.x * float(i) / float(n)
			var x1: float = size.x * float(i + 1) / float(n)
			var a: float = 0.45 * (1.0 - float(i) / float(n))
			draw_line(Vector2(x0, y), Vector2(x1, y), Color(GOLD.r, GOLD.g, GOLD.b, a), 1.0, true)


# A raised panel, lit from above, like a row but with nothing along its foot: the Details tab's cards.
class Plain extends PanelContainer:
	# A colored bar down the left edge, or transparent for none.
	var accent: Color = Color(0, 0, 0, 0)

	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r: float = MainGlobals.ui_font_size(10)
		var rect: Rect2 = Rect2(Vector2.ZERO, size)
		ScoreBook._rr(self, Rect2(rect.position + Vector2(0, 2), rect.size), r, Color(0, 0, 0, 0.30))
		ScoreBook._rr(self, rect, r, ROW_BG)
		# lit from above as a smooth fall-off: a lit top HALF ends in a hard seam across a tall card
		var steps: int = 12
		for k: int in steps:
			var hh: float = minf(size.y * 0.6, MainGlobals.ui_font_size(90)) * (1.0 - float(k) / float(steps))
			ScoreBook._rr(self, Rect2(0.0, 0.0, size.x, maxf(hh, r * 2.0)), r, Color(ROW_TOP.r, ROW_TOP.g, ROW_TOP.b, 0.09))
		if accent.a > 0.0:
			ScoreBook._rr(self, Rect2(0.0, r * 0.6, 4.0, size.y - r * 1.2), 2.0, accent)


# A verdict as a badge: a lit disc in its color with a sign drawn on it -- a rising arrow (up), an arrow
# straight on (steady; a level line read as the minus the author disliked), a gentle dip (lower than usual), three dots (not yet).
class StateMark extends Control:
	# 0 not yet, 1 steady, 2 up, 3 lower than usual
	var kind: int = 0

	func _init() -> void:
		var s: float = MainGlobals.ui_font_size(44)
		custom_minimum_size = Vector2(s, s)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func color() -> Color:
		match kind:
			1, 2:
				return GREEN
			3:
				return ORANGE
		return Color(0.45, 0.48, 0.55)

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.44
		var col: Color = color()
		for i: int in 5:
			draw_circle(c, r * (1.30 - float(i) * 0.06), Color(col.r, col.g, col.b, 0.05))
		draw_circle(c + Vector2(0, 1.5), r, Color(0, 0, 0, 0.35))
		draw_circle(c, r, col.darkened(0.45))
		draw_circle(c - Vector2(0, r * 0.12), r * 0.86, col.darkened(0.2))
		draw_arc(c, r * 0.93, PI * 1.12, PI * 1.62, 14, Color(1, 1, 1, 0.30), 1.4, true)
		var ink: Color = Color(1, 1, 1, 0.95)
		var lw: float = maxf(2.0, r * 0.16)
		match kind:
			2:
				var a: Vector2 = c + Vector2(-r * 0.42, r * 0.30)
				var b: Vector2 = c + Vector2(r * 0.38, -r * 0.34)
				draw_line(a, b, ink, lw, true)
				draw_polyline(PackedVector2Array([b + Vector2(-r * 0.36, 0.0), b, b + Vector2(0.0, r * 0.36)]), ink, lw, true)
			1:
				# steady: an arrow going straight on
				var b1: Vector2 = c + Vector2(r * 0.46, 0.0)
				draw_line(c + Vector2(-r * 0.46, 0.0), b1, ink, lw, true)
				draw_polyline(PackedVector2Array([b1 + Vector2(-r * 0.28, -r * 0.28), b1, b1 + Vector2(-r * 0.28, r * 0.28)]), ink, lw, true)
			3:
				var pts: PackedVector2Array = PackedVector2Array()
				for k: int in 13:
					var t: float = float(k) / 12.0
					pts.append(c + Vector2((t - 0.5) * r * 0.95, sin(t * PI) * r * 0.30 - r * 0.08))
				draw_polyline(pts, ink, lw, true)
			_:
				for k2: int in 3:
					draw_circle(c + Vector2((float(k2) - 1.0) * r * 0.36, 0.0), lw * 0.7, ink)
