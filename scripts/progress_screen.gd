extends CanvasLayer

# The across-games progress screen -- the one screen in the app that is not about a single game.
# Built in code and mounted by the game chooser, because it belongs to the app rather than to any game.
#
# Two things about its manner are deliberate:
#   - IT LEADS WITH KINDS OF GAMES, not games. A single game's numbers are too noisy to read month to
#     month; each kind of game is one line in words (2026-12-05; they were sparklines).
#   - IT IS QUIET BY DEFAULT. A kind of game is called "lower than usual" only when several recent plays
#     agree, and the screen says so in its own row -- never as an alarm.
#
# THE LOOK (2026-12-05, the user: "quite ugly now" -- a flat dark box with a gold border, plain lines of text and a
# plain Close button): the stats screens' own look. Their backdrop and gold title, the drawn close X, and every
# block on the score book's lit cards (`ScoreBook.Plain`). The month is a card of three numbers over a strip of
# its thirty days, each lit gold where something was played. Each kind of game is a card with the Details tab's
# state badge. Each game played this month is a card with its picture, a ladder of its levels lit up to yours,
# and the same badges for where your level went since a month ago.

const _ACCENT: Color = ScreenBackdrop.ACCENT
const _TEXT: Color = ScoreBook.TEXT
const _DIM: Color = Color(0.72, 0.74, 0.78, 1.0)
const _MUTED: Color = ScoreBook.MUTED
const _STEADY: Color = ScreenBackdrop.STATS_STEADY
const _WATCH: Color = ScreenBackdrop.STATS_MARK
const _UNKNOWN: Color = ScreenBackdrop.STATS_QUIET

var _bg: Control = null
var _content: VBoxContainer = null
var _scroll: ScrollContainer = null

func _ready() -> void:
	layer = 128
	_build()
	hide()

func open() -> void:
	_refresh()
	show()
	_scroll.scroll_vertical = 0

func close() -> void:
	hide()

func _build() -> void:
	var root: Control = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	_bg = ScreenBackdrop.attach(root)
	_bg.draw.connect(func() -> void:
		ScreenBackdrop.draw(_bg, 0.0, ScreenBackdrop.SCORES_TOP, ScreenBackdrop.SCORES_BOT, _ACCENT, false))
	_bg.resized.connect(_bg.queue_redraw)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 10)
	root.add_child(margin)

	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(col)

	var title: Label = Label.new()
	title.text = "Your progress"
	ScreenBackdrop.style_title(title, _ACCENT)
	MainGlobals.set_font_size(title, 28)
	title.custom_minimum_size.y = MainGlobals.ui_font_size(44)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER     # as every other screen's title
	col.add_child(title)

	# Everything under the title scrolls as one: no nested scroll box. Taps no longer close the screen (they did
	# when nothing on it moved); on a phone a drag to scroll starts with a press.
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_scroll)
	var pad: MarginContainer = MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_right", 14)          # clear of the scroll bar
	pad.add_theme_constant_override("margin_bottom", 12)
	pad.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll.add_child(pad)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 8)
	_content.mouse_filter = Control.MOUSE_FILTER_PASS
	pad.add_child(_content)

	# The stats screens' drawn X, in the title's gold, over the top right corner.
	var x_close: Control = (load("res://scenes/x_close_scene.tscn") as PackedScene).instantiate() as Control
	x_close.set_anchors_preset(Control.PRESET_FULL_RECT)
	x_close.mouse_filter = Control.MOUSE_FILTER_IGNORE
	x_close.set("font_size", 40)
	root.add_child(x_close)
	ScreenBackdrop.style_close(x_close, _ACCENT)
	x_close.connect("button_pressed", close)

func _refresh() -> void:
	# REMOVED before freeing: queue_free() is deferred, and the old cards stayed in the box beside the new ones.
	for c: Node in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	_content.add_child(_month_card(StatsOverview.month_summary()))

	_content.add_child(_spacer(6))
	_content.add_child(ScoreBook._day_header("Each kind of game"))
	_content.add_child(_note("Your last few plays in each, against what is usual for you. One play off your usual "
		+ "doesn't mean much; several in a row are worth a look."))
	for row: Dictionary in StatsOverview.all_rows():
		_content.add_child(_kind_card(row))

	_content.add_child(_spacer(6))
	_content.add_child(ScoreBook._day_header("Your games this month"))
	_fill_games()

# --- the month ---------------------------------------------------------------------------------

func _month_card(mo: Dictionary) -> Control:
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var head: Label = _cell("The last 30 days", _ACCENT.lerp(_TEXT, 0.25), 15)
	v.add_child(head)
	if int(mo["days"]) == 0:
		v.add_child(_cell("Nothing played yet. The days you play light up here.", _MUTED, 14))
	else:
		var stats: HBoxContainer = HBoxContainer.new()
		stats.add_theme_constant_override("separation", 0)
		var nd: int = mini(30, int(mo["days"]))
		stats.add_child(_stat(str(nd), "day played" if nd == 1 else "days played"))
		var mins: int = int(mo["minutes"])
		if mins >= 120:
			stats.add_child(_stat(str(int(round(float(mins) / 60.0))), "hours"))
		else:
			stats.add_child(_stat(str(mins), "minutes"))
		var ng: int = int(mo["games"])
		stats.add_child(_stat(str(ng), "game" if ng == 1 else "different games"))
		v.add_child(stats)
	# the strip says what it is: a square a day (the user asked "days i played something?" -- unlabeled, it read as a ruler)
	var strip_head: Label = _cell("Days you played: a square for each day, gold if you played", _DIM, 13)
	strip_head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_spacer(2))
	v.add_child(strip_head)
	var strip: DayStrip = DayStrip.new()
	strip.played = _played_days(mo.get("played_days", {}) as Dictionary)
	v.add_child(strip)
	var ends: HBoxContainer = HBoxContainer.new()
	var from_l: Label = _cell("30 days ago", _MUTED, 12)
	from_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ends.add_child(from_l)
	ends.add_child(_cell("today", _MUTED, 12))
	v.add_child(ends)
	return _card(v, 14)

# One number over its name, centered in a third of the card.
func _stat(value: String, what: String) -> Control:
	var v: VBoxContainer = VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", -2)
	var num: Label = _cell(value, _ACCENT, 30)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.45))
	num.add_theme_constant_override("outline_size", 4)
	v.add_child(num)
	var lab: Label = _cell(what, _DIM, 13)
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(lab)
	return v

# Oldest first, today last: true where the local date was played.
func _played_days(days: Dictionary) -> Array:
	var out: Array = []
	var now: int = int(Time.get_unix_time_from_system())
	var bias: int = int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	for i: int in 30:
		var ts: int = now - (29 - i) * 86400
		out.append(days.has(Time.get_date_string_from_unix_time(ts + bias)))
	return out

# --- the kinds of games --------------------------------------------------------------------------

func _kind_card(row: Dictionary) -> Control:
	var state: int = int(row["state"])
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var mark: ScoreBook.StateMark = ScoreBook.StateMark.new()
	mark.kind = GameInstrument._state_kind(state)
	var s: float = MainGlobals.ui_font_size(38)
	mark.custom_minimum_size = Vector2(s, s)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(mark)
	var v: VBoxContainer = VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(_cell(str(row["category"]), _TEXT, 17))
	var words: String = "not enough plays yet"
	var col: Color = _UNKNOWN
	match state:
		StatsBaseline.State.STEADY:
			words = "as usual"
			col = _DIM
		StatsBaseline.State.IMPROVING:
			var up: String = _title_of(str(row.get("up_game", "")))
			words = ("better than usual in " + up) if up != "" else "better than usual"
			col = _STEADY.lightened(0.15)
		StatsBaseline.State.WATCH:
			var low: String = _title_of(str(row.get("worst_game", "")))
			words = ("lower than usual in " + low) if low != "" else "lower than usual"
			var cnt: int = int(row.get("worst_count", 0))
			if cnt > 0:
				words += ", your last %d plays" % cnt
			col = _WATCH.lightened(0.1)
	var w: Label = _cell(words, col, 14)
	w.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(w)
	h.add_child(v)
	return _card(h, 8)

# --- the games -----------------------------------------------------------------------------------

# One card per game played in the last 30 days, the most recent first.
func _fill_games() -> void:
	var cut: int = int(Time.get_unix_time_from_system()) - 30 * 86400
	var rows: Array = []
	for entry in MainCfg.games:
		var folder: String = str(entry[0])
		if MainCfg.is_hidden(folder):
			continue
		var res: Dictionary = LevelProgress.for_game(folder)
		if int(res.get("records", 0)) == 0 or int(res.get("last_ts", 0)) < cut:
			continue
		rows.append(res)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["last_ts"]) > int(b["last_ts"]))
	if rows.is_empty():
		_content.add_child(_note("Games you play show up here, with your level in each."))
		return
	_content.add_child(_note("Your level in each, and an arrow for where it went since a month ago."))
	for res: Dictionary in rows:
		_content.add_child(_game_card(res))

func _game_card(res: Dictionary) -> Control:
	var folder: String = str(res["folder"])
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.add_child(Thumb.new(folder))

	var has_pass: bool = bool(res.get("has_pass", false))
	var lv: int = int(res.get("your_level", 0)) if has_pass else 0
	var n: int = int(res.get("n_levels", 0))
	var v: VBoxContainer = VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var name_l: Label = _cell(_title_of(folder), _TEXT, 16)
	name_l.clip_text = true
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(name_l)
	var lv_row: HBoxContainer = HBoxContainer.new()
	lv_row.add_theme_constant_override("separation", 10)
	if n > 0:
		var ladder: Ladder = Ladder.new()
		ladder.n = n
		ladder.lit = lv
		ladder.working = 0 if has_pass else int(res.get("working_on", 0))
		lv_row.add_child(ladder)
	var lv_text: String = ("Level %d of %d" % [lv, n]) if (lv > 0 and n > 0) else ("Level %d" % lv if lv > 0 else "no level passed yet")
	lv_row.add_child(_cell(lv_text, _ACCENT if lv > 0 else _UNKNOWN, 13))
	v.add_child(lv_row)
	h.add_child(v)

	# Where the level went since a month ago, as the Details tab's badges: up, straight on, a dip.
	var ago: int = int(res.get("level_a_month_ago", -1))
	var s: float = MainGlobals.ui_font_size(30)
	if has_pass and ago >= 0:
		var mark: ScoreBook.StateMark = ScoreBook.StateMark.new()
		var d: int = signi(lv - ago)
		mark.kind = 2 if d > 0 else (1 if d == 0 else 3)
		mark.custom_minimum_size = Vector2(s, s)
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(mark)
	else:
		h.add_child(_spacer_w(s))
	var when: Label = _cell(_ago(int(res.get("last_ts", 0))), _MUTED, 13)
	when.custom_minimum_size.x = MainGlobals.ui_font_size(78)
	when.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(when)
	return _card(h, 7)

# --- pieces --------------------------------------------------------------------------------------

func _card(inner: Control, pad_v: int) -> Control:
	var card: ScoreBook.Plain = ScoreBook.Plain.new()
	var m: MarginContainer = MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", 12)
	m.add_theme_constant_override("margin_right", 12)
	m.add_theme_constant_override("margin_top", pad_v)
	m.add_theme_constant_override("margin_bottom", pad_v)
	m.add_child(inner)
	card.add_child(m)
	return card

func _note(text: String) -> Label:
	var l: Label = _cell(text, _MUTED, 13)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func _spacer(h: int) -> Control:
	var c: Control = Control.new()
	c.custom_minimum_size = Vector2(0, MainGlobals.ui_font_size(h))
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _spacer_w(w: float) -> Control:
	var c: Control = Control.new()
	c.custom_minimum_size = Vector2(w, 0)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _cell(text: String, color: Color, desktop_size: int) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_override("font", MainGlobals.get_text_font())
	MainGlobals.set_font_size(l, desktop_size)
	l.add_theme_color_override("font_color", color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _title_of(folder: String) -> String:
	for entry in MainCfg.games:
		if entry.size() > 1 and entry[0] == folder:
			return str(entry[1])
	return ""

func _ago(ts: int) -> String:
	var days: int = int((Time.get_unix_time_from_system() - float(ts)) / 86400.0)
	if days <= 0:
		return "today"
	if days == 1:
		return "yesterday"
	if days < 14:
		return "%d days ago" % days
	return "%d weeks ago" % int(days / 7.0)

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


# The month's thirty days as a row of small lit tiles: gold where something was played, a dark recess where not,
# today's tile ringed.
class DayStrip extends Control:
	var played: Array = []

	func _init() -> void:
		custom_minimum_size = Vector2(0, MainGlobals.ui_font_size(22))
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var cnt: int = played.size()
		if cnt == 0:
			return
		var gap: float = maxf(2.0, size.x * 0.006)
		var w: float = (size.x - gap * float(cnt - 1)) / float(cnt)
		var h: float = size.y - 3.0
		var r: float = minf(w * 0.3, 4.0)
		for i: int in cnt:
			var cell: Rect2 = Rect2(float(i) * (w + gap), 1.0, w, h)
			if bool(played[i]):
				for k: int in 3:
					ScoreBook._rr(self, cell.grow(1.0 + float(k)), r + 1.0 + float(k), Color(_gold().r, _gold().g, _gold().b, 0.05))
				ScoreBook._rr(self, Rect2(cell.position + Vector2(0, 1.5), cell.size), r, Color(0, 0, 0, 0.35))
				ScoreBook._rr(self, cell, r, _gold().darkened(0.25))
				ScoreBook._rr(self, Rect2(cell.position, Vector2(w, h * 0.55)), r, _gold())
				ScoreBook._rr(self, Rect2(cell.position + Vector2(w * 0.2, 1.5), Vector2(w * 0.6, 1.5)), 0.75,
					Color(1, 1, 1, 0.45))
			else:
				ScoreBook._rr(self, cell, r, Color(0.27, 0.31, 0.39, 1.0))
				ScoreBook._rr(self, Rect2(cell.position, Vector2(w, h - 1.2)), r, Color(0.15, 0.175, 0.23, 1.0))
				ScoreBook._rr(self, Rect2(cell.position, Vector2(w, h * 0.4)), r, Color(0.105, 0.125, 0.165, 1.0))
		var last: Rect2 = Rect2(float(cnt - 1) * (w + gap), 1.0, w, h).grow(1.5)
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.draw_center = false
		sb.border_color = Color(1, 1, 1, 0.75)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(int(r + 1.5))
		sb.anti_aliasing = true
		draw_style_box(sb, last)

	func _gold() -> Color:
		return ScreenBackdrop.ACCENT


# A game's levels as a ladder of small pips, lit gold up to the player's level; the level being worked on, when
# none is passed yet, is ringed.
class Ladder extends Control:
	var n: int = 0
	var lit: int = 0
	var working: int = 0

	func _init() -> void:
		custom_minimum_size = Vector2(MainGlobals.ui_font_size(96), MainGlobals.ui_font_size(10))
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if n <= 0:
			return
		var gap: float = 2.0
		var w: float = (size.x - gap * float(n - 1)) / float(n)
		var gold: Color = ScreenBackdrop.ACCENT
		for i: int in n:
			var cell: Rect2 = Rect2(float(i) * (w + gap), 0.0, w, size.y)
			var r: float = minf(w, size.y) * 0.35
			if i < lit:
				ScoreBook._rr(self, cell, r, gold.darkened(0.3))
				ScoreBook._rr(self, Rect2(cell.position, Vector2(w, size.y * 0.55)), r, gold)
			else:
				# a recess: dark at the top where the rim shades it, a lit lower lip
				ScoreBook._rr(self, cell, r, Color(0.30, 0.34, 0.43, 1.0))
				ScoreBook._rr(self, Rect2(cell.position, Vector2(w, size.y - 1.2)), r, Color(0.17, 0.195, 0.255, 1.0))
				ScoreBook._rr(self, Rect2(cell.position, Vector2(w, size.y * 0.4)), r, Color(0.12, 0.14, 0.185, 1.0))
			if i + 1 == working:
				var sb: StyleBoxFlat = StyleBoxFlat.new()
				sb.draw_center = false
				sb.border_color = Color(gold.r, gold.g, gold.b, 0.8)
				sb.set_border_width_all(1)
				sb.set_corner_radius_all(int(r))
				sb.anti_aliasing = true
				draw_style_box(sb, cell)


# The game's chooser picture, small, rounded, on a soft shadow. The shadow is drawn here, BEHIND the clipping
# panel: a panel that clips its children masks with its own shadow too (CLAUDE.md).
class Thumb extends Control:
	func _init(folder: String) -> void:
		var s: float = MainGlobals.ui_font_size(44)
		custom_minimum_size = Vector2(s, s)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var clip: Panel = Panel.new()
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = Color(0.1, 0.12, 0.16)
		sb.set_corner_radius_all(int(s * 0.2))
		sb.anti_aliasing = true
		clip.add_theme_stylebox_override("panel", sb)
		clip.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		clip.set_anchors_preset(Control.PRESET_FULL_RECT)
		clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(clip)
		var path: String = "res://%s/art/game_screen_200.png" % folder
		if ResourceLoader.exists(path):
			var tex: TextureRect = TextureRect.new()
			tex.texture = load(path) as Texture2D
			tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tex.set_anchors_preset(Control.PRESET_FULL_RECT)
			tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
			clip.add_child(tex)

	func _draw() -> void:
		var r: float = size.x * 0.2
		ScoreBook._rr(self, Rect2(Vector2(0, 2.5), size), r, Color(0, 0, 0, 0.45))
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.draw_center = false
		sb.border_color = Color(ScreenBackdrop.ACCENT.r, ScreenBackdrop.ACCENT.g, ScreenBackdrop.ACCENT.b, 0.35)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(int(r + 1.0))
		sb.anti_aliasing = true
		draw_style_box(sb, Rect2(Vector2.ZERO, size).grow(1.0))
