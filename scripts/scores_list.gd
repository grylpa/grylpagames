extends CanvasLayer

var cell_widths = [300,300,300,300]
var list_row = preload("res://scenes/scores_list_row.tscn")

var user_texture = load("res://art/user_white_16.png")
var no_user_texture = load("res://art/option_button_icon_empty_16.png")

var show_level := false
var show_time := false
var level_as_name := false
var time_col_name: String = "Avg Time"

# Set by GenericGameUtil before the window is shown. False hides the personal-best filter entirely.
var show_monotonic_toggle: bool = true
# Set by GenericGameUtil (see its progress_is_score / show_summary_tab).
var progress_is_score: bool = false
var progress_pct_low_is_better: bool = false
var show_summary_tab: bool = true
# The per-level rows, where a game's records each cover several levels (Storm): [time, score, level].
# Read by the per-level tab and the per-level chart; _raw_scores stays one row per record.
var _level_rows: Array = []
var _has_level_rows: bool = false
# The saved records themselves (2026-12-04), for the score book: the table rows carry a date string and
# lose the rest (the level, whether it was passed, which play a level belonged to).
var _records: Array = []
var _records_by_ts: Dictionary = {}
var _book_mode: bool = false

func set_records(recs: Array) -> void:
	_records = recs
	_records_by_ts.clear()
	for r: Variant in recs:
		if r is Dictionary:
			_records_by_ts[int((r as Dictionary).get("ts", 0))] = r

func set_level_rows(rows: Array) -> void:
	_level_rows = rows
	_has_level_rows = true

# Where the per-level tab and chart read from.
func _progress_rows() -> Array:
	return _level_rows if _has_level_rows else _raw_scores
var progress_mode := false
var initial_progress_mode := false
var initial_chart_mode: bool = false
# The Summary tab, which is present for every game — it holds the verdict, and every game has one.
var initial_inst_mode: bool = false
# THE PROGRESS TAB (2026-12-03, ProgressView): the first tab, where the player stands in the game.
var initial_level_mode: bool = false
var _level_mode: bool = false
var _level_tab_button: Button = null
var _level_area: VBoxContainer = null
var _level_panel: PanelContainer = null
var game_key := ""
# The game's display name, set by GenericGameUtil.open_scores_screen: the title says WHOSE stats
# these are ("Gorilla Stats"), since every game's window looks alike.
var game_title: String = ""
var _raw_scores := []
var _progress_level_pos := -1
var _progress_time_pos := -1
var _progress_pct_pos := -1
var _progress_level_names: Dictionary = {}  # level_id -> display name
var _progress_pct_label: String = "% Correct"
var _progress_pct_format: String = "%d"
var _progress_time_label: String = "Avg Time"
var _progress_time_format: String = "%d"
var _progress_time_is_pct: bool = false
var _progress_tab_name: String = "Speed"
var _progress_score_label: String = "Score"
var _progress_pct_integer: bool = false
var _score_col_font_size: int = 0
var _row_font_size: int = 0  # when > 0, add_line overrides font size for date + level columns

var _chart_mode: bool = false
var _chart_metric: int = 0  # 0=score, 1=avg_time, 2=pct_correct
var _chart_x_mode: int = 1  # 0=by date, 1=by index; default is index
var _chart_tab_button: Button = null
# The game's own instrument, for the four games that have one (see GameInstrument). Absent
# everywhere else, so no game grows an empty fourth tab.
var _inst_tab_button: Button = null
var _inst_area: VBoxContainer = null
var _inst_panel: PanelContainer = null
# The game's verdict, shown under the title on EVERY tab. "Am I improving?" is a question about the
# game, not about whichever tab happens to be open, and burying it in one tab both hid it and made
# that tab look like two unrelated things stapled together.
var _inst_mode: bool = false
var _chart_area: VBoxContainer = null
var _metric_bar: HBoxContainer = null
var _metric_buttons: Array = []
var _x_mode_switch: CheckButton = null
var _pct_metric_btn: Button = null
# The game's own chart, shown in place of the shared one when its metric is selected.
var _own_chart: Control = null
var _chart_control: ChartControl = null
var _header_mc: Node = null

# The screen's colors come from the app's palette rather than from literals scattered through this file.
# The tabs are WORDS with a gold bar under the open one, the chart's choice a rounded switch (2026-12-04; a
# filled gold slab on a dark bar, the same in both rows, was turned down -- see _apply_tab_style).
const GOLD: Color = ScreenBackdrop.ACCENT
const BAR_BG: Color = ResultCard.CARD_BG
# The gap between neighbouring tabs, in both rows.
const TAB_GAP: int = 2
# A phone's tabs, whatever size their words shrink to (a finger's worth: 50 and 47 until 2026-12-27).
const PHONE_TAB_H: float = 74.0
const INK: Color = ResultCard.HEADER_INK
const TEXT: Color = ResultCard.TEXT
const MUTED: Color = ResultCard.MUTED
# The hairline around a tab's content. One line, the accent at a quarter: the panel has to read as
# the tab's own without competing with what is inside it.
const FRAME: Color = ScreenBackdrop.PANEL_FRAME
# What a tab's content sits on. A step LIGHTER than the bar above it: the score rows are drawn with
# a 38%-black backing, so the paler the surface under them the more each row separates from the next
# — on the bar's own color the list read as one slab.
const CONTENT_BG: Color = Color(0.169, 0.196, 0.259)

var _bg: Control = null
var _bg_t: float = 0.0
var _table_panel: PanelContainer = null
var _table_margin: MarginContainer = null
# The per-level table shows ONE level at a time, picked from a LevelPicker row above it -- the same
# control typit's Keys tab and the Answers view use. It used to be every level in one long scroll,
# each under its own heading, so the level you cared about was somewhere down a list of all of them.
var _level_bar_mc: MarginContainer = null
var _table_level: int = -1           # the level the per-level table is showing; -1 = not chosen yet
var _tabs_stack: VBoxContainer = null
# One per tab: the framed panel that tab opens onto. A subclass adding a tab of its own adds its
# panel here, and the stack then knows to claim the screen for it (see _sync_stack_expand) —
# typit's Keys page is the one that does.
var _content_areas: Array = []

func _ready():
	$ScoresWindow.size = MainGlobals.full_screen_size
	$ScoresWindow.position = Vector2.ZERO
	$ScoresWindow.unresizable = true
	$ScoresWindow.borderless = true
	_set_title("Scores")
	%TabSpacer.visible = false
	%TabMargin.visible = false
	MainGlobals.set_visible("scores",true)

	# So a second open can see that one is already up — see GenericGameUtil.SCORES_GROUP.
	add_to_group(GenericGameUtil.SCORES_GROUP)
	_header_mc = $ScoresWindow/ColorRect/VBoxContainer/MarginContainer2
	# After _header_mc: the table surface is built around it.
	_apply_look()

	# Add Chart tab button to TabBar alongside Scores/Speed
	var tab_bar: HBoxContainer = %SpeedTabButton.get_parent()
	# A hairline of the bar between neighbouring tabs. They used to butt straight together, which
	# was invisible while the idle ones were transparent; now that every tab is filled, without
	# this their rounded corners meet and the row reads as one continuous block again.
	tab_bar.add_theme_constant_override("separation", TAB_GAP)

	# Wrap TabBar in a PanelContainer for dark bg + top-rounded outer corners
	var tab_bar_panel: PanelContainer = PanelContainer.new()
	tab_bar_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tab_bar_bg: StyleBoxFlat = StyleBoxFlat.new()
	# NO border on the bar. The frame belongs to the CONTENT, underneath the tabs — a border here
	# runs the frame around the tabs as well, which is what a tab is supposed to sit outside of.
	tab_bar_bg.bg_color = Color(0, 0, 0, 0)       # the tabs are words on the screen (see _apply_tab_style)
	tab_bar_panel.add_theme_stylebox_override("panel", tab_bar_bg)
	%TabMargin.add_child(tab_bar_panel)
	tab_bar.reparent(tab_bar_panel)

	_level_tab_button = Button.new()
	_level_tab_button.text = "Progress"
	_level_tab_button.visible = false
	_level_tab_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MainGlobals.set_font_size(_level_tab_button, 20)
	_level_tab_button.pressed.connect(_on_level_tab_pressed)
	tab_bar.add_child(_level_tab_button)
	tab_bar.move_child(_level_tab_button, 0)

	_chart_tab_button = Button.new()
	_chart_tab_button.text = "Charts"
	_chart_tab_button.visible = false
	_chart_tab_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MainGlobals.set_font_size(_chart_tab_button, 20)
	_chart_tab_button.pressed.connect(_on_chart_tab_pressed)
	tab_bar.add_child(_chart_tab_button)

	_inst_tab_button = Button.new()
	_inst_tab_button.text = "Details"
	_inst_tab_button.visible = false
	_inst_tab_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MainGlobals.set_font_size(_inst_tab_button, 20)
	_inst_tab_button.pressed.connect(_on_inst_tab_pressed)
	tab_bar.add_child(_inst_tab_button)

	# Build chart area: metric selector bar + chart control
	_chart_area = VBoxContainer.new()
	_chart_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chart_area.add_theme_constant_override("separation", 0)
	_chart_area.visible = false
	var chart_top_spacer: Control = Control.new()
	chart_top_spacer.custom_minimum_size = Vector2(0, 0)
	_chart_area.add_child(chart_top_spacer)

	var metric_margin: MarginContainer = MarginContainer.new()
	# Was 80/40, which fitted three buttons of desktop type and nothing else. With the mobile type
	# scale the three of them plus the D/# switch wanted more than the 680-unit canvas has, and the
	# row ran off the screen.
	# FOLDER TABS HANGING FROM THE CHART'S PANEL (2026-12-04, the author: the choice must be physically joined to
	# the chart). The row starts right under the panel's bottom border; the chosen tab, in the panel's own fill
	# with no top edge, reaches up over that border (expand_margin_top) and runs on out of the panel; the others
	# hang beside it, darker, all at the same depth. Inset past the panel's rounded corners.
	metric_margin.add_theme_constant_override("margin_left", 16)
	metric_margin.add_theme_constant_override("margin_right", 10)
	metric_margin.add_theme_constant_override("margin_top", 0)
	metric_margin.add_theme_constant_override("margin_bottom", 4)
	var bar_panel: PanelContainer = PanelContainer.new()
	bar_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	bar_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_metric_bar = HBoxContainer.new()
	_metric_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_metric_bar.add_theme_constant_override("separation", 3)
	# The fourth is the game's OWN chart — weris's search slope, dino's recall curve. It belongs
	# beside the other charts rather than in a tab of its own: it is a chart, and a tab that holds
	# one chart while the chart tab holds three is a distinction the player has to learn for nothing.
	var metric_labels: Array = ["Score", "Avg Time", "% Correct", "Detail"]
	for idx: int in range(metric_labels.size()):
		var btn: Button = Button.new()
		btn.text = metric_labels[idx]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		MainGlobals.set_font_size(btn, 16)
		btn.clip_text = false
		var captured_idx: int = idx
		btn.pressed.connect(func(): _on_metric_button_pressed(captured_idx))
		_metric_bar.add_child(btn)
		_metric_buttons.append(btn)
	_pct_metric_btn = _metric_buttons[2]
	bar_panel.add_child(_metric_bar)

	# X-axis mode toggle switch: floats freely to the right, no pill background
	_x_mode_switch = CheckButton.new()
	_x_mode_switch.text = "by date"
	# ON shows the x axis as DATES; off counts the plays (the default). It said "D/#", which nobody could read.
	_x_mode_switch.set_pressed_no_signal(false)
	MainGlobals.set_font_size(_x_mode_switch, 16)
	_x_mode_switch.add_theme_font_override("font", MainGlobals.get_text_font())
	var dark: Color = ScoreBook.MUTED
	_x_mode_switch.add_theme_color_override("font_color", dark)
	_x_mode_switch.add_theme_color_override("font_hover_color", dark)
	# ON, the words brighten with the gold track
	_x_mode_switch.add_theme_color_override("font_pressed_color", TEXT)
	_x_mode_switch.add_theme_color_override("font_hover_pressed_color", TEXT)
	var tex_on: ImageTexture = _make_toggle_texture(true)
	var tex_off: ImageTexture = _make_toggle_texture(false)
	_x_mode_switch.add_theme_icon_override("checked", tex_on)
	_x_mode_switch.add_theme_icon_override("unchecked", tex_off)
	_x_mode_switch.add_theme_icon_override("checked_mirrored", tex_on)
	_x_mode_switch.add_theme_icon_override("unchecked_mirrored", tex_off)
	if MainGlobals.is_mobile():
		_stack_x_mode_words()
	var switch_style: StyleBoxEmpty = StyleBoxEmpty.new()
	_x_mode_switch.add_theme_stylebox_override("normal", switch_style)
	_x_mode_switch.add_theme_stylebox_override("hover", switch_style)
	_x_mode_switch.add_theme_stylebox_override("pressed", switch_style)
	_x_mode_switch.add_theme_stylebox_override("focus", switch_style)
	_x_mode_switch.add_theme_stylebox_override("hover_pressed", switch_style)
	_x_mode_switch.toggled.connect(_on_x_mode_switch_toggled)

	# Outer row: pill panel (expands) + gap + free-floating switch
	var metric_row: HBoxContainer = HBoxContainer.new()
	metric_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	metric_row.add_theme_constant_override("separation", 0)
	metric_row.add_child(bar_panel)
	var gap: Control = Control.new()
	gap.custom_minimum_size = Vector2(12, 0)
	metric_row.add_child(gap)
	_x_mode_switch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	metric_row.add_child(_x_mode_switch)

	metric_margin.add_child(metric_row)

	var chart_panel: PanelContainer = PanelContainer.new()
	chart_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chart_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chart_panel.add_theme_stylebox_override("panel", content_frame())
	_chart_control = ChartControl.new()
	_chart_control.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chart_control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# The game's own chart goes into this column too (_swap_in_own_chart), beside the shared one.
	var chart_col: VBoxContainer = VBoxContainer.new()
	chart_col.name = "ChartCol"
	chart_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chart_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chart_col.add_theme_constant_override("separation", 0)
	chart_col.add_child(_chart_control)
	chart_panel.add_child(chart_col)
	_chart_area.add_child(chart_panel)
	_chart_area.add_child(metric_margin)    # the tabs hang from the panel's foot

	# Into the same gapless stack as the tab bar and the table, so the Chart tab is attached to the
	# chart exactly the way the Scores tab is attached to the list.
	if _tabs_stack != null:
		_tabs_stack.add_child(_chart_area)
	else:
		$ScoresWindow/ColorRect/VBoxContainer.add_child(_chart_area)
	_content_areas.append(_chart_area)

	_update_tab_visuals()
	await get_tree().process_frame
	_update_x_height()

# Cosmetics only: the layout, the tabs, the flow and every number on this screen are untouched.
#
# The ground was `res://art/grass_light.png` — one GAME's art tiled behind an app-level
# screen — under a gold-on-dark tab bar that matched nothing else in the app, including the menu
# this screen is opened from.
# "Gorilla Stats": the game's name before the word, shrunk to fit between the icons at either end
# (a long name -- "Crack the Safe" -- would otherwise run under them).
func _set_title(word: String) -> void:
	var title: Label = %Title
	title.text = word if game_title.is_empty() else "%s %s" % [game_title, word]
	if not title.has_meta("base_fs"):
		title.set_meta("base_fs", title.get_theme_font_size("font_size"))
	var fs: int = int(title.get_meta("base_fs"))
	var font: Font = title.get_theme_font("font")
	var room: float = MainGlobals.full_screen_size.x * 0.66
	while fs > 18 and font.get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
		fs -= 2
	title.add_theme_font_size_override("font_size", fs)

func _apply_look() -> void:
	var ground: TextureRect = $ScoresWindow/ColorRect
	ground.texture = null
	_bg = ScreenBackdrop.attach(ground)
	if _bg.draw.get_connections().is_empty():
		_bg.draw.connect(func() -> void:
			ScreenBackdrop.draw(_bg, _bg_t, ScreenBackdrop.SCORES_TOP, ScreenBackdrop.SCORES_BOT, GOLD, false))
	set_process(true)
	ScreenBackdrop.style_title(%Title, GOLD)
	# The Scores and Speed tabs carry a flat 26 from the scene — a desktop size with no mobile pair,
	# so on a phone they lost the full 34% while the Chart tab beside them is set from the scale.
	for tab: Button in [%ScoresTabButton, %SpeedTabButton]:
		MainGlobals.set_font_size(tab, 20)
	# The strip is re-fitted whenever it is given a width. A deferred call alone was not enough:
	# on the first open the fit ran before layout, measured a bar 0 wide and gave up.
	var strip: HBoxContainer = %ScoresTabButton.get_parent() as HBoxContainer
	if strip != null and not strip.resized.is_connected(fit_tab_fonts):
		strip.resized.connect(fit_tab_fonts)
	ScreenBackdrop.style_close($ScoresWindow/ColorRect/XCloseScene, GOLD)
	%MonotonicCheckButton.modulate = GOLD
	if MainGlobals.is_mobile():
		(%Title.get_parent() as Control).custom_minimum_size.y = 86.0       # the close X's height
		%MonotonicCheckButton.custom_minimum_size.y = 76.0
	# A calm practice has no personal best to chase — see GenericGameUtil.show_monotonic_toggle.
	# Per-tab visibility is decided in _update_tab_visuals.
	_build_table_panel()

# The table needs a SURFACE, for two reasons that turn out to be the same one.
#
# The rows are drawn with a 38%-black background, which was legible over a tiled photo and is
# nearly invisible over a dark gradient — the list came out as text floating on the screen.
#
# And an active tab has to be attached to something. The Chart tab looks right because the chart's
# panel sits directly under it; Scores and Speed had nothing below them, so a filled tab read as a
# pill floating over the background. Giving the header and the list one panel in the tab bar's own
# color, with square top corners against the bar's rounded ones, makes the active tab part of the
# surface it opens — and lands the rows on something solid at the same time.
# THE frame. Every tab opens onto a panel wearing this, so each tab is attached to its own content
# the same way — the Chart tab was the only one that looked right, because the chart was the only
# content with a frame under it.
#
# A hairline of the accent on all four sides, rounded at all four corners.
#
# The frame starts BELOW the tabs: its top edge is the line under the tab row, and the tabs sit
# outside it — which is the arrangement the chart already had and the one the table was missing.
# The TOP corners are rounded because the tab bar is NARROWER than the frame: it is an inset pill
# resting on a full-width panel, so the panel's top corners are in plain view either side of it.
#
# `fill` is the one thing that varies between tabs, because what fills the frame has to be whatever
# the tab's content is drawn on. The chart draws its OWN dark ground inside its rect, so a frame in
# the table's lighter color leaves a mat of a different color showing between the two.
static func content_frame(fill: Color = CONTENT_BG) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = FRAME
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 6.0
	return sb

func _build_table_panel() -> void:
	if _table_panel != null:
		return
	var col: VBoxContainer = $ScoresWindow/ColorRect/VBoxContainer
	var scroll_mc: MarginContainer = %MarginContainer
	_table_panel = PanelContainer.new()
	_table_panel.name = "TablePanel"
	_table_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_table_panel.add_theme_stylebox_override("panel", content_frame())
	# No side inset: the FRAME spans the full width, and the tab bar above it does not — it keeps
	# the 38px margins it always had, so it sits on the frame as an inset pill.
	var table_margin: MarginContainer = MarginContainer.new()
	table_margin.name = "TableMargin"
	table_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	table_margin.add_theme_constant_override("margin_bottom", 10)
	var inner: VBoxContainer = VBoxContainer.new()
	inner.add_theme_constant_override("separation", 0)
	inner.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_table_panel.add_child(inner)
	table_margin.add_child(_table_panel)
	# The tab bar and the table go in ONE container with zero separation, rather than being left as
	# neighbours in the screen's VBox: whatever separation that VBox has would otherwise show as a
	# gap between the bar and the surface, and the two have to read as a single shape.
	var stack: VBoxContainer = VBoxContainer.new()
	stack.name = "TabsAndTable"
	stack.add_theme_constant_override("separation", 0)
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var at: int = %TabMargin.get_index()
	col.add_child(stack)
	col.move_child(stack, at)
	%TabMargin.reparent(stack)
	stack.add_child(table_margin)
	_level_bar_mc = MarginContainer.new()
	_level_bar_mc.name = "LevelBar"
	_level_bar_mc.add_theme_constant_override("margin_top", 8)
	_level_bar_mc.add_theme_constant_override("margin_bottom", 4)
	_level_bar_mc.add_theme_constant_override("margin_left", 8)
	_level_bar_mc.add_theme_constant_override("margin_right", 8)
	_level_bar_mc.visible = false
	inner.add_child(_level_bar_mc)
	_header_mc.reparent(inner)
	scroll_mc.reparent(inner)
	_table_margin = table_margin
	_tabs_stack = stack
	_content_areas.append(table_margin)

func _process(delta: float) -> void:
	if _bg != null and is_instance_valid(_bg) and _bg.is_visible_in_tree():
		_bg_t += delta
		_bg.queue_redraw()
	_sync_stack_expand()

# The tab bar and its content share one container, and that container must only claim the screen
# while it HAS content on show.
#
# typit adds a Keys page of its own as a sibling, and switches to it by hiding both the table and
# the chart. With the stack still set to expand, it went on holding 357 of the screen's units for a
# tab bar 60 units tall — and the Keys list, expanding into what was left, had no room to scroll in.
#
# Read from the children rather than set at each switch: typit hides the chart AFTER calling
# _show_chart_area(), so no single switch point knows the final answer.
func _sync_stack_expand() -> void:
	if _tabs_stack == null or not is_instance_valid(_tabs_stack):
		return
	var showing: bool = false
	for a in _content_areas:
		if a != null and is_instance_valid(a) and (a as Control).visible:
			showing = true
			break
	var want: int = Control.SIZE_EXPAND_FILL if showing else Control.SIZE_SHRINK_BEGIN
	if _tabs_stack.size_flags_vertical != want:
		_tabs_stack.size_flags_vertical = want

func set_progress_data(raw_scores: Array, level_pos: int, time_pos: int, pct_pos: int = -1, level_names: Dictionary = {}, pct_label: String = "% Correct", pct_format: String = "%d", time_label: String = "Avg Time", time_format: String = "%d", time_is_pct: bool = false, tab_name: String = "", score_label: String = "Score", pct_integer: bool = false) -> void:
	_raw_scores = raw_scores
	_progress_level_pos = level_pos
	_progress_time_pos = time_pos
	_progress_pct_pos = pct_pos
	_progress_level_names = level_names
	_progress_pct_label = pct_label
	_progress_pct_format = pct_format
	_progress_time_label = time_label
	_progress_time_format = time_format
	_progress_time_is_pct = time_is_pct
	_progress_tab_name = tab_name if tab_name != "" else ("Speed" if time_label == "Avg Time" else time_label)
	_progress_score_label = score_label
	_progress_pct_integer = pct_integer
	%ScoresTabButton.text = score_label if score_label != "Score" else "Scores"
	if _metric_buttons.size() > 0:
		_metric_buttons[0].text = score_label
	if saved_table != null:
		_set_header("Score", _progress_score_label, 1, true)
	if _pct_metric_btn != null:
		_pct_metric_btn.text = _progress_pct_label
	if _metric_buttons.size() > 1:
		# A per-level score: its button is named like its tab ("Levels"), beside the plain Score.
		_metric_buttons[1].text = _progress_tab_name if progress_is_score else _progress_time_label
	_set_title("Stats")
	%TabSpacer.visible = true
	%TabMargin.visible = true
	%SpeedTabButton.visible = time_pos >= 0
	%SpeedTabButton.text = _progress_tab_name
	if _chart_tab_button != null:
		_chart_tab_button.visible = true
	# Restore saved x-mode preference (default 1 = by index)
	_chart_x_mode = MainGlobals.chart_x_mode_by_game.get(game_key, 1) if game_key != "" else 1
	# ... and which chart the Charts tab opens on. create_chart() falls back to Score on its own if
	# the remembered one is not available for this game any more, so a stale value is harmless.
	if game_key != "":
		_chart_metric = int(MainGlobals.chart_metric_by_game.get(game_key, 0))
	if _x_mode_switch != null:
		_x_mode_switch.set_pressed_no_signal(_chart_x_mode != 1)
	if initial_chart_mode:
		_chart_mode = true
		progress_mode = false
	elif initial_progress_mode:
		progress_mode = true
	_update_tab_visuals()
	await get_tree().process_frame
	await get_tree().process_frame
	_update_x_height()
	if initial_level_mode and _level_tab_button != null and _level_tab_button.visible:
		_on_level_tab_pressed()
	elif initial_inst_mode:
		# Through the button's own handler, not a copy of it: the Summary tab has to build its
		# panel, hide the chart and the monotonic toggle, and set the tab visuals, and a second
		# version of that sequence here would drift out of step with the first.
		_on_inst_tab_pressed()
	elif initial_chart_mode:
		_show_chart_area()
		create_chart()
	elif initial_progress_mode:
		create_progress_list()

# The header's own reference, NOT its path: it is reparented onto the table surface (see
# _build_table_panel), so `$ScoresWindow/ColorRect/VBoxContainer/MarginContainer2` stopped
# resolving and this threw on every open. Its position is also relative to its new parent now, so
# the close button's tap height is measured in the window's coordinates via get_global_rect().
func _update_x_height() -> void:
	if _header_mc == null or not is_instance_valid(_header_mc):
		return
	var r: Rect2 = (_header_mc as Control).get_global_rect()
	$ScoresWindow/ColorRect/XCloseScene.set_tap_height(r.position.y + r.size.y)

func _set_header(field_name, text, widthidx, _is_panel_visible:=false):
	var panel = %Header.get_node("HBox/" + field_name + "Panel")
	panel.visible = _is_panel_visible
	var label = panel.get_node("Label")
	# The header labels carry a flat 24 from grid_header_label.tscn, which is a DESKTOP size wearing
	# no mobile pair at all — on a phone it lost the full 34%.
	MainGlobals.set_font_size(label, 16)
	label.text = text
	if widthidx < cell_widths.size():
		panel.custom_minimum_size = Vector2(cell_widths[widthidx], 1)

func add_line(texts, is_from_user):
	var row = list_row.instantiate()
	var tex = row.get_node("HBox/TextureIcon")
	var lpanel = row.get_node("HBox/DatePanel")
	var rpanel = row.get_node("HBox/ScorePanel")
	var level_panel = row.get_node("HBox/LevelPanel")
	var level_label = level_panel.get_node("Label")
	var time_panel = row.get_node("HBox/TimePanel")
	var time_label = time_panel.get_node("Label")
	var llabel = lpanel.get_node("Label")
	var rlabel = rpanel.get_node("Label")
	# rlabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if is_from_user:
		tex.texture = user_texture
	else:
		tex.texture = no_user_texture
	tex.hide()
	llabel.text = MainGlobals.cap_first_word(texts[0])
	rlabel.text = MainGlobals.cap_first_word(texts[1])
	# Every cell is sized here, none left to its scene: see create_list().
	MainGlobals.set_font_size(rlabel, _score_col_font_size)
	MainGlobals.set_font_size(llabel, _row_font_size)
	if texts.size() > 2:
		level_label.text = MainGlobals.cap_first_word(texts[2])
	else:
		level_label.text = ""
	MainGlobals.set_font_size(level_label, _row_font_size)
	if texts.size() > 3:
		time_label.text = MainGlobals.cap_first_word(texts[3])
	MainGlobals.set_font_size(time_label, _row_font_size)
	lpanel.custom_minimum_size = Vector2(cell_widths[0], 1)
	rpanel.custom_minimum_size = Vector2(cell_widths[1], 1)
	level_panel.custom_minimum_size = Vector2(cell_widths[2], 1)
	time_panel.custom_minimum_size = Vector2(cell_widths[3], 1)
	level_panel.visible = show_level
	time_panel.visible = show_time
	%GridContainer.add_child(row)

var saved_table = null

func create_list(input_table):
	# The instrument tab has to be decided as the window is filled: it only appears where the game
	# has one AND has been played enough to draw it, so it cannot be settled in the scene.
	call_deferred("_prepare_tabs_on_open")
	var vis_cols: int = 2 + (1 if show_level else 0) + (1 if show_time else 0)
	# DESKTOP sizes; add_line() puts them through the app's type scale. They are never 0 now: a row
	# left to inherit its scene's size took the automatic mobile scale on top of a number written
	# for a desktop (grid_score_label is 40, so 64 on a phone) and burst its line.
	if vis_cols >= 4:
		_row_font_size = 20
		_score_col_font_size = 22
	elif vis_cols == 3:
		_row_font_size = 22
		_score_col_font_size = 24
	else:
		_row_font_size = 26
		_score_col_font_size = 30
	if not _records.is_empty():
		saved_table = input_table
		await _build_book_scores()
		return
	_book_mode = false
	var monotonic: bool = MainGlobals.show_monotonic_scores
	var new_table: Array = []
	for i in range(input_table.size() - 1, -1, -1):
		new_table.insert(0, input_table[i])
	saved_table = new_table
	var table: Array = new_table
	if monotonic:
		var filtered: Array = []
		var best: int = -1
		for i in range(new_table.size() - 1, -1, -1):  # oldest to newest (new_table is newest-first)
			var score: int = int(new_table[i][1])
			if score > best:
				best = score
				filtered.insert(0, new_table[i])
		table = filtered
	var shown_building_msg:bool = false
	if table.size() > 50:
		%OverlayMessage.show()
		%OverlayMessage.disp("Preparing scores list")
		shown_building_msg = true
	var grid = %GridContainer
	for child in grid.get_children():
		child.queue_free()
	await get_tree().process_frame

	var fixed_width = %MarginContainer.get_child(0).get_size().x
	var column_weights = [6,4,2,4]
	var spacing = 0
	var icon_width = 32
	var weight_sum = 0
	if not show_level:
		column_weights[2] = 0
	if not show_time:
		column_weights[3] = 0
	for cw in column_weights:
		weight_sum += cw
	for i in column_weights.size():
		cell_widths[i] = (fixed_width - icon_width - spacing) * column_weights[i] / weight_sum

	_set_header("Date", "Date", 0, true)
	_set_header("Score", _progress_score_label, 1, true)
	_set_header("Level", "Level", 2, show_level)
	_set_header("Time", time_col_name, 3, show_time)

	var N = table.size()
	if N == 0:
		_set_empty_state("No scores saved yet")
		return
	_clear_empty_state()
	var last_update_time = 0
	for i in N:
		var row = table[i]
		# var texts = [row[0], row[1], "score", "time"]
		var texts = row.duplicate(true)
		var is_user_score = false
		add_line(texts, is_user_score)
		if shown_building_msg:
			var now = MainGlobals.timems()
			if now - last_update_time > 160 or i == 20:
				last_update_time = now
				%OverlayMessage.set_progress(int(100 * (i+1) / N))
				await get_tree().process_frame

	%OverlayMessage.hide()

# --- THE SCORE BOOK (2026-12-04, scripts/score_book.gd) -----------------------------------------

# A level's short name for its tile: the game's own when it is short ("4 P"), its number otherwise.
func _chip_label(level_id: int) -> String:
	var nm: String = str(_progress_level_names.get(level_id, ""))
	if nm == "":
		for lv: Dictionary in LevelProgress.levels_of(game_key):
			if int(lv["id"]) == level_id:
				nm = str(lv["name"])
				break
	return nm if nm != "" and nm.length() <= 4 else str(level_id)

func _book_reset() -> Control:
	_book_mode = true
	var grid: Control = %GridContainer
	for child in grid.get_children():
		child.queue_free()
	if _header_mc != null and is_instance_valid(_header_mc):
		(_header_mc as Control).visible = false
	return grid

# The Scores tab: one row per PLAY. A play saves a record per level, all sharing its `times_run`, so
# consecutive records with the same run (and within a couple of hours) are one play; its score is
# the play's running score at its end.
func _plays() -> Array:
	var recs: Array = []
	for r: Variant in _records:
		if r is Dictionary and (r as Dictionary).has("ts"):
			recs.append(r)
	recs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["ts"]) < int(b["ts"]))
	var plays: Array = []
	var cur: Dictionary = {}
	var has_ladder: bool = LevelProgress.levels_of(game_key).size() >= 2
	for r: Dictionary in recs:
		var run: int = int(r.get("times_run", -1))
		var same: bool = not cur.is_empty() and run >= 0 and run == int(cur["run"]) \
			and int(r["ts"]) - int(cur["last_ts"]) < 2 * 3600
		if not same:
			cur = {"run": run, "ts": int(r["ts"]), "last_ts": int(r["ts"]), "score": 0, "levels": []}
			plays.append(cur)
		cur["last_ts"] = int(r["ts"])
		cur["score"] = maxi(int(cur["score"]), int(r.get("score", 0)))
		# a tile per level, where a level is a step on a ladder -- not the breathing games' encoded
		# (duration, mode) pairs, which have no pass and no order
		if r.has("level") and has_ladder and int(r["level"]) < 100:
			(cur["levels"] as Array).append({"label": _chip_label(int(r["level"])),
				"passed": LevelProgress.passed_of(game_key, r)})
	return plays

func _build_book_scores() -> void:
	await get_tree().process_frame
	var grid: Control = _book_reset()
	var plays: Array = _plays()
	if plays.is_empty():
		_set_empty_state("No scores saved yet")
		return
	_clear_empty_state()
	var best_so_far: int = -1
	for p: Dictionary in plays:
		p["record"] = int(p["score"]) > best_so_far and best_so_far >= 0
		best_so_far = maxi(best_so_far, int(p["score"]))
	var shown: Array = []
	var monotonic: bool = MainGlobals.show_monotonic_scores and show_monotonic_toggle
	var top: int = -1
	for p2: Dictionary in plays:
		if monotonic and int(p2["score"]) <= top:
			continue
		top = maxi(top, int(p2["score"]))
		shown.append(p2)
	var entries: Array = []
	for i: int in range(shown.size() - 1, -1, -1):
		var p3: Dictionary = shown[i]
		entries.append({"ts": p3["ts"], "value": float(p3["score"]), "text": str(p3["score"]),
			"levels": p3["levels"], "record": p3["record"]})
	var recent: Array = []
	for k: int in mini(10, plays.size()):
		recent.append(float(plays[plays.size() - 1 - k]["score"]))
	var strip: Array = []
	for p4: Dictionary in plays.slice(maxi(0, plays.size() - 40)):
		strip.append([float(p4["score"]), bool(p4["record"])])
	var opts: Dictionary = {"higher_better": true, "strip": strip, "last": str(plays[plays.size() - 1]["score"]), "best_label": "Best %s" % _progress_score_label.to_lower(),
		"count_label": "Plays", "extra": [["Average", str(roundi(SessionStats.mean(recent)))]]}
	if monotonic:
		opts["count_label"] = "New bests"
	grid.add_child(ScoreBook.build(entries, opts))

# The per-level tab: the plays of ONE level, with that level's best, typical and passes.
func _build_book_level(in_sec: bool, monotonic: bool, has_pct: bool) -> void:
	await get_tree().process_frame
	var grid: Control = _book_reset()
	var use_levels: bool = _progress_level_pos >= 0
	var hb: bool = progress_is_score or _progress_time_is_pct
	var rows: Array = []
	for row in _progress_rows():
		if row.size() <= _progress_time_pos:
			continue
		var t: int = int(row[_progress_time_pos])
		if t < 0 or (not _progress_time_is_pct and not progress_is_score and t == 0) \
				or (not progress_is_score and t == 9999):
			continue
		if use_levels and _level_of(row) != _table_level:
			continue
		rows.append(row)
	rows.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	if rows.is_empty():
		_set_empty_state("No %s data yet" % _progress_time_label.to_lower())
		return
	_clear_empty_state()
	var time_like: bool = not progress_is_score and not _progress_time_is_pct \
		and (_progress_time_format == "%d ms" or _progress_time_label.to_lower().contains("time"))
	var unit: String = "s" if time_like else ""
	var fmt_v: Callable = func(v: float) -> String:
		if time_like:
			var sec: float = v / 1000.0
			return ("%.2f" % sec) if sec < 10.0 else (("%.1f" % sec) if sec < 60.0 else str(roundi(sec)))
		return _time_text(int(v), in_sec)
	var best_so_far: float = -1.0
	var passes: int = 0
	var judged: int = 0
	# passes over EVERY play here, one without a time included (Gorilla: a level with no baby rescued has none, and "0 of
	# 17" stood beside 24 plays)
	for row3: Array in _progress_rows():
		if use_levels and _level_of(row3) != _table_level:
			continue
		var rec3: Dictionary = _records_by_ts.get(int(row3[0]), {})
		var p3: int = LevelProgress.passed_of(game_key, rec3) if not rec3.is_empty() else -1
		if p3 >= 0:
			judged += 1
			passes += p3
	var entries: Array = []
	var vals: Array = []
	var strip: Array = []
	for row2: Array in rows:
		var v: float = float(row2[_progress_time_pos])
		vals.append(v)
		var rec_flag: bool = best_so_far >= 0.0 and (v > best_so_far if hb else v < best_so_far)
		var keep: bool = not monotonic or best_so_far < 0.0 or rec_flag
		if best_so_far < 0.0 or (v > best_so_far if hb else v < best_so_far):
			best_so_far = v
		strip.append([v, rec_flag])
		var rec: Dictionary = _records_by_ts.get(int(row2[0]), {})
		var passed: int = LevelProgress.passed_of(game_key, rec) if not rec.is_empty() else -1
		if not keep:
			continue
		var e: Dictionary = {"ts": int(row2[0]), "value": v, "text": fmt_v.call(v), "record": rec_flag,
			"mark": passed}
		if has_pct and row2.size() > _progress_pct_pos and int(row2[_progress_pct_pos]) >= 0:
			var pct_txt: String = _progress_pct_format % int(row2[_progress_pct_pos])
			if _progress_pct_label.contains("%"):
				if not pct_txt.ends_with("%"):
					pct_txt += "%"
			else:
				pct_txt += " " + _progress_pct_label.to_lower()
			e["sub"] = pct_txt
		entries.push_front(e)
	var recent: Array = vals.slice(maxi(0, vals.size() - 5))
	recent.sort()
	var typical: float = float(recent[recent.size() >> 1])
	var where: String = ""
	if use_levels:
		var lh: String = _level_header(_table_level)
		where = " at " + (("level" + lh.substr(5)) if lh.begins_with("Level ") else lh)
	var best_label: String = ("Fastest" + where) if time_like else ("Best %s%s" % [_progress_time_label.to_lower(), where])
	var extra: Array = [["Typical", fmt_v.call(typical) + ((" " + unit) if unit != "" else "")]]
	if judged > 0:
		extra.append(["Passed", "%d of %d" % [passes, judged]])
	var opts: Dictionary = {"higher_better": hb, "unit": unit, "best_label": best_label, "strip_where": where, "last": fmt_v.call(vals[vals.size() - 1]), "strip": strip.slice(maxi(0, strip.size() - 40)),
		"count_label": "Plays here" if use_levels else "Plays", "extra": extra}
	# this table holds only the plays with a time to show; the number of plays is ALL of them ("Plays here 17" stood beside
	# "Passed 0 of 24")
	if judged > entries.size() and not monotonic:
		opts["count"] = judged
	if monotonic:
		opts["count_label"] = "New bests"
	grid.add_child(ScoreBook.build(entries, opts))

func _on_x_close_scene_button_pressed() -> void:
	MainGlobals.set_visible("scores",false)
	queue_free()
	# hide()

func _on_check_button_toggled(toggled_on:bool) -> void:
	if progress_mode and not progress_is_score:
		MainGlobals.show_monotonic_speed = toggled_on
	else:
		MainGlobals.show_monotonic_scores = toggled_on
	MainGlobals.save_settings()
	if _chart_mode:
		pass  # chart ignores monotonic filter
	elif progress_mode:
		create_progress_list()
	elif saved_table != null:
		create_list(saved_table)

func _on_scores_tab_pressed() -> void:
	_leave_instrument()
	_chart_mode = false
	progress_mode = false
	_save_tab_pref(GenericGameUtil.TAB_SCORES)
	_update_tab_visuals()
	_show_table_area()
	_show_level_bar([])
	if saved_table != null:
		create_list(saved_table)
	else:
		_set_header("Date", "Date", 0, true)
		_set_header("Score", _progress_score_label, 1, true)
		_set_header("Level", "Level", 2, show_level)
		_set_header("Time", time_col_name, 3, show_time)
		# Without this the card kept whatever the LAST tab had put in it — press Speed once and
		# every tab went on saying "No avg time data yet", including this one.
		_set_empty_state("No scores saved yet")

func _on_speed_tab_pressed() -> void:
	_leave_instrument()
	_chart_mode = false
	progress_mode = true
	_save_tab_pref(GenericGameUtil.TAB_SPEED)
	_update_tab_visuals()
	_show_table_area()
	create_progress_list()

# The game's own chart is built by GameInstrument and dropped into the same panel the shared chart
# lives in, so it inherits the frame, the ground and the size behaviour without knowing about them.
func _swap_in_own_chart() -> void:
	if _chart_control == null or not is_instance_valid(_chart_control):
		return
	var own: Control = GameInstrument.chart_for(game_key)
	if own == null:
		_chart_metric = 0
		create_chart()
		return
	var host: Node = _chart_control.get_parent()
	if _own_chart != null and is_instance_valid(_own_chart):
		_own_chart.queue_free()
	_own_chart = own
	own.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	own.size_flags_vertical = Control.SIZE_EXPAND_FILL
	host.add_child(own)
	_chart_control.visible = false
	own.visible = true

func _restore_shared_chart() -> void:
	if _own_chart != null and is_instance_valid(_own_chart):
		_own_chart.queue_free()
		_own_chart = null
	if _chart_control != null and is_instance_valid(_chart_control):
		_chart_control.visible = true

func _on_chart_tab_pressed() -> void:
	_leave_instrument()
	_chart_mode = true
	progress_mode = false
	_save_tab_pref(GenericGameUtil.TAB_CHART)
	_update_tab_visuals()
	_show_chart_area()
	# The chart draws its own "No data yet" inside the plot; the card would be a second voice.
	%OverlayMessage.hide()
	create_chart()

# The two table tabs, Scores and Speed. Same switch as every other tab -- this used to name the
# surfaces it hid, which is the bug _show_only was written to end: it knew the chart and the
# instrument, so typit's Keys page stayed on screen underneath the score list.
func _show_table_area() -> void:
	_show_only(_table_margin)
	if _header_mc != null:
		_header_mc.visible = not _book_mode

func _show_chart_area() -> void:
	_show_only(_chart_area)

# Exactly one content surface at a time.
#
# Each tab used to hide the surfaces it happened to know about, and the instrument tab knew about
# the chart but not the table — so arriving from Scores left the list on the top half of the window
# with the panel underneath it, while arriving from Chart looked right. Naming the ONE surface that
# should be visible makes that class of mistake impossible.
func _show_only(area: Control) -> void:
	if _header_mc != null:
		_header_mc.visible = false
	%MarginContainer.visible = (area == _table_margin)
	# EVERY registered surface, not the two this function used to name. typit appends a Keys page
	# to _content_areas, and a switch that only knew about the chart and the instrument left the
	# Keys list on screen underneath whichever tab replaced it -- half one tab, half the other.
	# The whole surface goes, not just its contents: an empty panel under the chart tab would
	# leave the tab attached to a blank slab.
	for a: Variant in _content_areas:
		if a != null and is_instance_valid(a):
			(a as Control).visible = (a == area)

func _prepare_tabs_on_open() -> void:
	_prepare_level_tab()
	_prepare_instrument_tab()
	_sync_x_mode_switch()
	# Named and shown as the window is filled, not only when the Charts tab happens to be opened —
	# otherwise the button sits there generically labelled until someone visits that tab.
	_sync_own_metric_button()

# The fourth metric belongs only to games that have a chart of their own.
# The date/index switch chooses how TIME is laid out along the x axis. On the game's own chart the
# x is a crowd size or a lag, so the switch has nothing to act on — greyed there, and live again on
# any chart it can actually change.
func _sync_x_mode_switch() -> void:
	if _x_mode_switch == null or not is_instance_valid(_x_mode_switch):
		return
	var relevant: bool = _chart_metric != 3
	# GREYED, not DISABLED.
	#
	# `disabled` swaps the button to its disabled StyleBox, which carries different content margins
	# and its own font colour — so the switch changed size, shifted position and lost its text. All
	# that is wanted is "you cannot use this right now", so the look stays exactly as it is and only
	# the tint and the input change.
	_x_mode_switch.modulate = Color(1, 1, 1, 1) if relevant else Color(1, 1, 1, 0.35)
	_x_mode_switch.mouse_filter = Control.MOUSE_FILTER_STOP if relevant \
		else Control.MOUSE_FILTER_IGNORE
	# Keyboard and gamepad would otherwise still reach it.
	_x_mode_switch.focus_mode = Control.FOCUS_ALL if relevant else Control.FOCUS_NONE

func _sync_own_metric_button() -> void:
	if _metric_buttons.size() <= 3 or game_key == "":
		return
	var own: bool = GameInstrument.has_own_view(game_key)
	_metric_buttons[3].visible = own
	if own:
		_metric_buttons[3].text = GameInstrument.chart_metric_name(game_key)
	# A long name ("Time to a rescue") ran past its button: a step smaller when it would not fit.
	for b: Button in _metric_buttons:
		MainGlobals.set_font_size(b, 16 if b.text.length() <= 11 else 13)
	if _chart_metric == 3 and not own:
		_chart_metric = 0

func _update_tab_visuals() -> void:
	var scores_active: bool = not progress_mode and not _chart_mode
	var speed_active: bool = progress_mode and not _chart_mode
	var chart_active: bool = _chart_mode and not _inst_mode and not _level_mode
	if _level_tab_button != null:
		_apply_tab_style(_level_tab_button, _level_mode)
	_apply_tab_style(%ScoresTabButton, scores_active)
	_apply_tab_style(%SpeedTabButton, speed_active)
	if _chart_tab_button != null:
		_apply_tab_style(_chart_tab_button, chart_active)
	if _inst_tab_button != null:
		_apply_tab_style(_inst_tab_button, _inst_mode)
	var mono: bool = MainGlobals.show_monotonic_speed if progress_mode and not progress_is_score \
		else MainGlobals.show_monotonic_scores
	%MonotonicCheckButton.set_pressed_no_signal(mono)
	# Only the two table tabs have rows for a "personal best" filter to hide. On the Charts and
	# Summary tabs it sat there doing nothing.
	%MonotonicCheckButton.visible = show_monotonic_toggle and not _chart_mode and not _inst_mode
	# Update metric button pill style
	for i: int in range(_metric_buttons.size()):
		_apply_metric_style(_metric_buttons[i], i == _chart_metric)
	# A tab may have just become visible (Speed appears only when there is speed data), so the
	# strip is re-fitted rather than measured once at build time.
	call_deferred("fit_tab_fonts")

# The tab strip has to hold however many tabs it is given. Four fit at the standard size; typit
# adds a fifth and "Summary" then drew straight over its neighbours, because a Button neither
# shrinks nor clips its text to the width an HBoxContainer hands it. So the size is measured
# against the width actually available and applied to every tab, which keeps them a set -- a
# strip where one tab is a size smaller than the rest is the bug this started as.
const TAB_FONT_DESKTOP: int = 20
const TAB_FONT_MIN_DESKTOP: int = 11

func fit_tab_fonts() -> void:
	var anchor: Node = get_node_or_null("%ScoresTabButton")
	if anchor == null or not is_instance_valid(anchor):
		return                                  # the window is going away
	var bar: HBoxContainer = anchor.get_parent() as HBoxContainer
	if bar == null or not is_instance_valid(bar):
		return
	var tabs: Array[Button] = []
	for c: Node in bar.get_children():
		if c is Button and (c as Button).visible:
			tabs.append(c as Button)
	if tabs.is_empty():
		return
	# Measure the CONTAINER, never the strip. The strip's width comes from the buttons' own
	# minimum sizes -- the very thing this function sets -- so reading it back made the fit chase
	# its own tail, settling on 13px one frame and 32px the next. Same shape of mistake as the
	# progress dialog measuring a grid it then wrote a minimum size into. TabMargin is a
	# full-rect child of a fullscreen, unresizable window: its width is the screen's, and
	# nothing the tabs do can move it.
	var host: MarginContainer = get_node_or_null("%TabMargin") as MarginContainer
	if host == null or not is_instance_valid(host):
		return
	var avail: float = host.size.x \
		- float(host.get_theme_constant("margin_left")) \
		- float(host.get_theme_constant("margin_right"))
	if avail <= 1.0:
		return                                  # laid out yet? the resized signal brings us back
	var share: float = (avail - float(TAB_GAP) * float(tabs.size() - 1)) / float(tabs.size())
	share -= 10.0                               # the button's own horizontal padding
	var tab_font: Font = MainGlobals.get_text_font()
	var fs: int = MainGlobals.ui_font_size(TAB_FONT_DESKTOP)
	var fs_floor: int = MainGlobals.ui_font_size(TAB_FONT_MIN_DESKTOP)
	while fs > fs_floor:
		var widest: float = 0.0
		for b: Button in tabs:
			widest = maxf(widest, tab_font.get_string_size(
				b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		if widest <= share:
			break
		fs -= 1
	for b: Button in tabs:
		b.add_theme_font_size_override("font_size", fs)

# THE TWO ROWS LOOK DIFFERENT ON PURPOSE (2026-12-04, the author: the tabs on top and the chart's buttons under it
# were the same control twice, and neither was pretty). The TABS are words on the screen with a gold bar under the
# open one, resting on the panel's top edge; the CHART'S CHOICE is a row of folder tabs hanging from the chart
# panel's foot (_apply_metric_style).
func _apply_tab_style(btn: Button, is_active: bool) -> void:
	btn.custom_minimum_size.y = PHONE_TAB_H if MainGlobals.is_mobile() else 0.0
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.content_margin_top = 18 if MainGlobals.is_mobile() else 6
	style.content_margin_bottom = 18 if MainGlobals.is_mobile() else 8
	style.content_margin_left = 4
	style.content_margin_right = 4
	btn.add_theme_font_override("font", MainGlobals.get_text_font())
	if is_active:
		style.border_color = GOLD
		style.border_width_bottom = 3
		style.corner_radius_top_left = 2
		style.corner_radius_top_right = 2
		btn.add_theme_color_override("font_color", GOLD)
		btn.add_theme_color_override("font_hover_color", GOLD)
		btn.add_theme_color_override("font_pressed_color", GOLD)
		btn.add_theme_color_override("font_focus_color", GOLD)
	else:
		btn.add_theme_color_override("font_color", MUTED)
		btn.add_theme_color_override("font_hover_color", TEXT)
		btn.add_theme_color_override("font_pressed_color", TEXT)
		btn.add_theme_color_override("font_focus_color", MUTED)
	var hover: StyleBoxFlat = style.duplicate() as StyleBoxFlat
	if not is_active:
		# a faint bar under a tab the pointer is on: it can be opened
		hover.border_color = Color(TEXT.r, TEXT.g, TEXT.b, 0.25)
		hover.border_width_bottom = 2
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", style)
	btn.add_theme_stylebox_override("hover_pressed", style)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

# A hanging folder tab (see the chart area's build): the chosen one is the panel's own surface run on out of it --
# its fill, its frame down the sides and round the foot, no top edge -- with its name in gold; the others hang
# beside it, darker and just as deep, their tops right under the panel's border.
func _apply_metric_style(btn: Button, is_active: bool) -> void:
	btn.custom_minimum_size.y = PHONE_TAB_H if MainGlobals.is_mobile() else 0.0
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.corner_radius_bottom_left = 12
	style.corner_radius_bottom_right = 12
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 17 if MainGlobals.is_mobile() else 5       # the same depth, chosen or not: the fill marks it
	style.content_margin_bottom = 19 if MainGlobals.is_mobile() else 6
	style.anti_aliasing = true
	style.border_width_top = 0
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	btn.add_theme_font_override("font", MainGlobals.get_text_font())
	if is_active:
		style.bg_color = CONTENT_BG
		style.border_color = FRAME
		style.expand_margin_top = 1      # over the panel's border line exactly, never past it: one surface
		btn.add_theme_color_override("font_color", GOLD)
		btn.add_theme_color_override("font_hover_color", GOLD)
		btn.add_theme_color_override("font_pressed_color", GOLD)
		btn.add_theme_color_override("font_focus_color", GOLD)
	else:
		style.bg_color = CONTENT_BG.darkened(0.42)
		style.border_color = Color(FRAME.r, FRAME.g, FRAME.b, FRAME.a * 0.55)
		btn.add_theme_color_override("font_color", MUTED)
		btn.add_theme_color_override("font_hover_color", TEXT)
		btn.add_theme_color_override("font_pressed_color", TEXT)
		btn.add_theme_color_override("font_focus_color", MUTED)
	# The panel's border is softened over two pixel rows and the tab's edge over one: a faint line still crossed the
	# chosen tab's top. A strip of the panel's fill, drawn over the button between its side lines, wipes it.
	btn.set_meta("metric_on", is_active)
	if not btn.has_meta("join_patch"):
		btn.set_meta("join_patch", true)
		btn.draw.connect(func() -> void:
			if bool(btn.get_meta("metric_on", false)):
				btn.draw_rect(Rect2(1.5, -2.5, btn.size.x - 3.0, 4.0), CONTENT_BG))
	btn.queue_redraw()
	var hover: StyleBoxFlat = style.duplicate() as StyleBoxFlat
	if not is_active:
		hover.bg_color = CONTENT_BG.darkened(0.25)
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", style)
	btn.add_theme_stylebox_override("hover_pressed", style)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

func _save_tab_pref(tab: String) -> void:
	if game_key == "":
		return
	if str(MainGlobals.progress_tab_by_game.get(game_key, "")) == tab:
		return          # restoring a tab re-enters its handler; that is not a change to save
	MainGlobals.progress_tab_by_game[game_key] = tab
	MainGlobals.save_settings()

func create_chart() -> void:
	if _chart_control == null:
		return
	# Put the shared chart back before drawing anything else. Doing this in the button handler
	# instead left the game's own chart sitting on top of every other metric once it had been
	# selected — and a tab switch, which also lands here, would not have cleaned it up either.
	if _chart_metric != 3:
		_restore_shared_chart()
	_sync_x_mode_switch()
	var has_time: bool = _progress_time_pos >= 0
	var has_level: bool = _progress_level_pos >= 0 and has_time
	if _metric_buttons.size() > 1:
		_metric_buttons[1].visible = has_time
	if _pct_metric_btn != null:
		_pct_metric_btn.visible = has_level and _progress_pct_pos >= 0
	_sync_own_metric_button()
	if _chart_metric == 1 and not has_time:
		_chart_metric = 0
	if _chart_metric == 2 and _progress_pct_pos < 0:
		_chart_metric = 0
	_update_tab_visuals()
	# All three shared metrics split their series by level; the game's own chart (metric 3) does
	# not, and takes its own path below.
	_chart_control.legend_numbers_are_levels = _progress_level_pos >= 0
	var series_list: Array = []
	match _chart_metric:
		0:
			# A game whose per-level scores are their own tab (progress_is_score) charts each PLAY's
			# score here as one line -- a play is not at one level -- and its levels on the next button.
			if _progress_level_pos >= 0 and not progress_is_score:
				var level_pts: Dictionary = {}
				for row in _raw_scores:
					if row.size() <= 1 or int(row[1]) < 0:
						continue
					var level: int = _level_of(row)
					if not level_pts.has(level):
						level_pts[level] = []
					level_pts[level].append(Vector2(float(row[0]), float(row[1])))
				var levels: Array = level_pts.keys()
				levels.sort()
				for si: int in range(levels.size()):
					var level: int = levels[si]
					var lname: String = _progress_level_names.get(level, "L%d" % level)
					series_list.append({"label": lname, "color": ChartControl.SERIES_COLORS[si % 8], "points": level_pts[level]})
			else:
				var pts: Array = []
				for row in _raw_scores:
					if row.size() > 1 and int(row[1]) >= 0:
						pts.append(Vector2(float(row[0]), float(row[1])))
				if not pts.is_empty():
					series_list.append({"label": _progress_score_label, "color": ChartControl.SERIES_COLORS[0], "points": pts})
			_chart_control.y_label = _progress_score_label
		1:
			if _progress_level_pos >= 0:
				var level_pts: Dictionary = {}
				for row in _progress_rows():
					if row.size() <= _progress_time_pos:
						continue
					var time_ms: int = row[_progress_time_pos]
					if progress_is_score:
						if time_ms < 0:
							continue
					elif time_ms <= 0 or time_ms == 9999:
						continue
					var level: int = _level_of(row)
					if not level_pts.has(level):
						level_pts[level] = []
					level_pts[level].append(Vector2(float(row[0]), float(time_ms)))
				var levels: Array = level_pts.keys()
				levels.sort()
				for si: int in range(levels.size()):
					var level: int = levels[si]
					var lname: String = _progress_level_names.get(level, ("Level %d" if progress_is_score else "L%d") % level)
					series_list.append({"label": lname, "color": ChartControl.SERIES_COLORS[si % 8], "points": level_pts[level]})
			else:
				var pts: Array = []
				for row in _raw_scores:
					if row.size() <= _progress_time_pos:
						continue
					var time_ms: int = row[_progress_time_pos]
					if time_ms < 0 or (not _progress_time_is_pct and time_ms == 0) or time_ms == 9999:
						continue
					pts.append(Vector2(float(row[0]), float(time_ms)))
				if not pts.is_empty():
					series_list.append({"label": _progress_time_label, "color": ChartControl.SERIES_COLORS[0], "points": pts})
			_chart_control.y_label = _progress_time_label
		2:
			if _progress_pct_pos < 0:
				return
			var level_pts: Dictionary = {}
			for row in _raw_scores:
				if row.size() <= _progress_pct_pos:
					continue
				# a play with nothing right has no time to show (0 or 9999), but its 0% is a play all the same: it was left
				# out, so the worst plays were missing from the line (2026-12-24). Nothing timed AND 0% may be no play at all.
				var time_ms: int = row[_progress_time_pos]
				var pct: int = int(row[_progress_pct_pos])
				if pct < 0 or (time_ms <= 0 and pct == 0 and not _progress_time_format.ends_with("%")):
					continue
				var level: int = _level_of(row)
				if not level_pts.has(level):
					level_pts[level] = []
				level_pts[level].append(Vector2(float(row[0]), float(pct)))
			var levels: Array = level_pts.keys()
			levels.sort()
			for si: int in range(levels.size()):
				var level: int = levels[si]
				var lname: String = _progress_level_names.get(level, "L%d" % level)
				series_list.append({"label": lname, "color": ChartControl.SERIES_COLORS[si % 8], "points": level_pts[level]})
			_chart_control.y_label = _progress_pct_label
			_chart_control.y_max_override = 100.0
	if (_chart_metric == 2 and not _progress_pct_integer) or (_chart_metric == 1 and _progress_time_is_pct):
		_chart_control.y_max_override = 100.0
	else:
		_chart_control.y_max_override = -1.0
	_chart_control.y_integer_only = (_chart_metric == 2 and _progress_pct_integer)
	_chart_control.higher_better = not (_chart_metric == 1 and not _progress_time_is_pct and not progress_is_score) \
			and not (_chart_metric == 2 and progress_pct_low_is_better)
	_chart_control.y_min_padding = 0.1 if (_chart_metric == 1 and not _progress_time_is_pct) else 0.0
	if _chart_metric == 1 and not _progress_time_is_pct and _progress_time_format == "%d ms":
		_chart_control.y_label_divisor = 1000.0
		# Whole seconds once every time is ten seconds or more: a tenth of a second on a
		# 40-second rebuild is noise.
		_chart_control.y_label_format = "%.0f" if _min_time_ms() >= 10000 else "%.1f"
	else:
		_chart_control.y_label_divisor = 1.0
		_chart_control.y_label_format = ""
	# The game's own curve: a different picture, plotted the same way and framed the same way.
	if _chart_metric == 3:
		_swap_in_own_chart()
		return

	# EVERY chart names its axes, not just the game's own. y_label is already the metric's name;
	# the x depends on what the date/index switch is showing.
	_chart_control.y_title = _chart_control.y_label
	# The unit goes in the title, once, not after every tick. A chart of an ms column is drawn in
	# seconds (the divisor above).
	if _chart_metric == 1 and not _progress_time_is_pct and _progress_time_format == "%d ms":
		_chart_control.y_title += " (sec)"
	# Named for what the number now means. With one series per level and each counting from 1, a
	# bare "session" would still read as the global count this used to be.
	if _chart_x_mode != 1:
		_chart_control.x_title = "date"
	elif progress_is_score:
		# A point is a whole play on the Score chart, and a finished level on the per-level one.
		_chart_control.x_title = "play" if _chart_metric == 0 else "time through this level"
	elif series_list.size() > 1:
		_chart_control.x_title = "play at this level"
	else:
		_chart_control.x_title = "play"
	_chart_control.x_as_index = (_chart_x_mode == 1)
	# The line lit by default: the level played last (the latest timestamp), before the renumbering.
	var lit: int = -1
	var lit_ts: float = -1.0
	for si0: int in range(series_list.size()):
		for p0: Vector2 in series_list[si0]["points"]:
			if p0.x > lit_ts:
				lit_ts = p0.x
				lit = si0
	if _chart_x_mode == 1:
		# EACH LEVEL COUNTS ITS OWN SESSIONS, from 1.
		#
		# This used to be a single global index across every series, so that an older session always
		# sat further left whichever level it belonged to. That reads as a timeline -- which is what
		# the DATE mode is for. Numbered globally, a level's line is a sparse scatter strung across
		# the whole width with a gap wherever another level's sessions fell, and your third session
		# at level 4 sits at x=27 for no reason a player can see.
		#
		# Counting per level puts the question the chart is for back on the x axis: how you did on
		# your 1st, 2nd, 3rd try AT THAT LEVEL. It also lines the levels up against each other, so a
		# level that starts where the previous one ended is visible at a glance.
		for si: int in range(series_list.size()):
			var pts: Array = series_list[si]["points"]
			pts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
			var renum: Array = []
			for i: int in range(pts.size()):
				renum.append(Vector2(float(i + 1), (pts[i] as Vector2).y))
			series_list[si]["points"] = renum
	_chart_control.set_series(series_list, lit)

func _on_metric_button_pressed(idx: int) -> void:
	_chart_metric = idx
	if game_key != "":
		MainGlobals.chart_metric_by_game[game_key] = _chart_metric
		MainGlobals.save_settings()
	_update_tab_visuals()
	create_chart()

func _on_x_mode_switch_toggled(toggled_on: bool) -> void:
	_chart_x_mode = 0 if toggled_on else 1
	if game_key != "":
		MainGlobals.chart_x_mode_by_game[game_key] = _chart_x_mode
		MainGlobals.save_settings()
	_update_tab_visuals()
	create_chart()

# The heading over one level's block of rows.
#
# A game may name its levels, and some name them with digits -- polkadots hands over str(level),
# and any level_config whose "name" is a number does the same. A bare "3" sitting above a block of
# scores is not a heading; it reads as data that has lost its column. Only the DISPLAY is changed,
# never the stored name, and a name that is not purely a number is left exactly as the game wrote
# it. The chart legend has the same rule but abbreviates to "L3", because a key has to stay narrow.
# A row's level id, or 0 where the row is too short to have one.
#
# Rows are positional and a game may ADD a column: _legacy_row() stops at the first name the record
# does not carry, so every session saved before that change is short. Indexing straight into it
# threw. Buoy is the case that found this -- its level became the (duration, mode) pair, which
# lives past the end of every row written before.
func _level_of(row: Array) -> int:
	return int(row[_progress_level_pos]) if row.size() > _progress_level_pos else 0

func _level_header(level: int) -> String:
	var nm: String = str(_progress_level_names.get(level, ""))
	if nm == "":
		return "Level %d" % level
	if nm.is_valid_int():
		return "Level %s" % nm
	return nm

func _fmt_date(unixtime: int) -> String:
	var dt: Dictionary = Time.get_datetime_dict_from_unix_time(unixtime)
	return "%04d/%02d/%02d" % [dt.year, dt.month, dt.day]

func _fmt_datetime(unixtime: int) -> String:
	var dt: Dictionary = Time.get_datetime_dict_from_unix_time(unixtime)
	return "%04d/%02d/%02d %02d:%02d" % [dt.year, dt.month, dt.day, dt.hour, dt.minute]

func _add_centered_message(grid: Control, text: String) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 60)
	grid.add_child(spacer)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_color_override("font_color", GOLD)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.size_flags_horizontal = Control.SIZE_FILL
	grid.add_child(lbl)

# ONE empty state for the whole window.
#
# The Scores tab put up a big centred card while the Speed tab added its own small line inside the
# grid — so switching tabs showed both at once, saying the same thing twice in two different voices,
# with the column headings still standing over a table that was not there.
func _set_empty_state(msg: String) -> void:
	if _header_mc != null and is_instance_valid(_header_mc):
		(_header_mc as Control).visible = false
	_show_level_bar([])
	%OverlayMessage.show()
	%OverlayMessage.disp(msg)

func _clear_empty_state() -> void:
	if _header_mc != null and is_instance_valid(_header_mc):
		(_header_mc as Control).visible = not _book_mode
	%OverlayMessage.hide()

# A time column in ms reads in SECONDS once every time in it is a few seconds or more: "35140 ms"
# is a number to decode, "35 s" is a time. Only for a column the game marks as ms ("%d ms").
const SECONDS_FROM_MS: int = 1          # always seconds (2026-12-05, plain words; was from 3 s)

func _times_in_seconds() -> bool:
	if _progress_time_is_pct or _progress_time_format != "%d ms" or _progress_time_pos < 0:
		return false
	var any: bool = false
	for row in _progress_rows():
		if row.size() <= _progress_time_pos:
			continue
		var t: int = int(row[_progress_time_pos])
		if t <= 0 or t == 9999:
			continue
		if t < SECONDS_FROM_MS:
			return false
		any = true
	return any

func _min_time_ms() -> int:
	var lo: int = -1
	for row in _progress_rows():
		if row.size() <= _progress_time_pos:
			continue
		var t: int = int(row[_progress_time_pos])
		if t > 0 and t != 9999 and (lo < 0 or t < lo):
			lo = t
	return lo

# The column's header with its unit, so the numbers under it can be bare: "Last round (sec)" over
# "14", not "Last round" over "14 s" (a name alone does not say what was measured in what).
func _time_header(in_sec: bool) -> String:
	if _progress_time_format != "%d ms" or _progress_time_is_pct:
		return _progress_time_label
	return _progress_time_label + (" (sec)" if in_sec else " (ms)")

# ONE FORMAT FOR THE WHOLE COLUMN. Each value used to choose its own -- a decimal under 10 s, whole
# seconds above -- so "7.0" sat beside "33". Now the column is all one decimal if any of its times is
# under 10 s (a tenth matters on a 4-second breath), and all whole seconds otherwise (it does not on a
# 40-second crossing). The chart's axis follows the same rule (_min_time_ms).
func _time_text(ms: int, in_sec: bool) -> String:
	if in_sec:
		if _min_time_ms() < 10000:
			return "%.1f" % (ms / 1000.0)
		return "%d" % int(round(ms / 1000.0))
	if _progress_time_format == "%d ms":
		return "%d" % ms
	return _progress_time_format % ms

# Rebuild the level row for `levels` (ascending), lighting _table_level. Empty hides it.
func _show_level_bar(levels: Array) -> void:
	if _level_bar_mc == null or not is_instance_valid(_level_bar_mc):
		return
	for c in _level_bar_mc.get_children():
		c.queue_free()
	_level_bar_mc.visible = not levels.is_empty()
	if levels.is_empty():
		return
	var labels: Array = []
	for lv: int in levels:
		var nm: String = str(_progress_level_names.get(lv, ""))
		# a button is a small square: a level's own name only when it is that short
		labels.append(nm if nm != "" and nm.length() <= 3 else str(lv))
	var made: Dictionary = LevelPicker.build("Level:", labels,
		func(i: int) -> void: _on_table_level_picked(int(levels[i])))
	LevelPicker.select(made["buttons"], levels.find(_table_level))
	# More levels than fit across a phone scroll sideways rather than push the window wider.
	var sc: ScrollContainer = ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row: HBoxContainer = made["row"]
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(row)
	sc.custom_minimum_size.y = 76.0 if MainGlobals.is_mobile() else float(LevelPicker.font_size()) + 18.0
	_level_bar_mc.add_child(sc)

# The level of the newest session among `levels`.
func _latest_level(levels: Array) -> int:
	var best_ts: int = -1
	var out: int = int(levels[levels.size() - 1])
	for row in _progress_rows():
		var lv: int = _level_of(row)
		if levels.has(lv) and int(row[0]) > best_ts:
			best_ts = int(row[0])
			out = lv
	return out

func _on_table_level_picked(lv: int) -> void:
	if lv == _table_level:
		return
	_table_level = lv
	create_progress_list()

func create_progress_list() -> void:
	var has_pct_peek: bool = _progress_pct_pos >= 0
	var vis_cols_p: int = 2 + (1 if has_pct_peek else 0)
	if vis_cols_p >= 4:
		_row_font_size = 20
		_score_col_font_size = 22
	elif vis_cols_p == 3:
		_row_font_size = 22
		_score_col_font_size = 24
	else:
		_row_font_size = 26
		_score_col_font_size = 30
		_score_col_font_size = 32
	var grid = %GridContainer
	for child in grid.get_children():
		child.queue_free()
	await get_tree().process_frame

	if _progress_time_pos < 0 or _progress_rows().is_empty():
		_set_empty_state("No %s data yet" % _progress_time_label.to_lower())
		return

	var has_pct: bool = _progress_pct_pos >= 0
	var use_levels: bool = _progress_level_pos >= 0

	# Collect entries
	var all_entries: Array = []
	var level_data: Dictionary = {}
	for row in _progress_rows():
		if row.size() <= _progress_time_pos:
			continue
		var time_ms: int = row[_progress_time_pos]
		if time_ms < 0 or (not _progress_time_is_pct and not progress_is_score and time_ms == 0) \
				or (not progress_is_score and time_ms == 9999):
			continue
		var date_str: String = _fmt_datetime(row[0])
		var entry: Dictionary = {"date": date_str, "time_ms": time_ms, "pct": -1}
		if has_pct and row.size() > _progress_pct_pos:
			entry["pct"] = int(row[_progress_pct_pos])
		if use_levels:
			var level: int = _level_of(row)
			if not level_data.has(level):
				level_data[level] = []
			level_data[level].append(entry)
		else:
			all_entries.append(entry)

	var is_empty: bool = level_data.is_empty() if use_levels else all_entries.is_empty()
	if is_empty:
		_set_empty_state("No %s data yet" % _progress_time_label.to_lower())
		return
	_clear_empty_state()

	# A per-level SCORE is best high and filtered by the Scores tab's own switch.
	var monotonic: bool = MainGlobals.show_monotonic_scores if progress_is_score \
		else MainGlobals.show_monotonic_speed

	# Compute column widths
	var orig_show_level := show_level
	var orig_show_time := show_time
	show_level = has_pct
	show_time = false
	var fixed_width: float = %MarginContainer.get_child(0).get_size().x
	var column_weights: Array
	if has_pct:
		column_weights = [5, 3, 2, 0]
	else:
		column_weights = [6, 4, 0, 0]
	var icon_width := 32
	var weight_sum := 0
	for cw in column_weights:
		weight_sum += cw
	for i in column_weights.size():
		cell_widths[i] = (fixed_width - icon_width) * column_weights[i] / weight_sum

	_set_header("Date", "Date", 0, true)
	_set_header("Score", _time_header(_times_in_seconds()), 1, true)
	_set_header("Level", _progress_pct_label, 2, has_pct)
	_set_header("Time", "", 3, false)

	var in_sec: bool = _times_in_seconds()
	if use_levels:
		var levels_b: Array = level_data.keys()
		levels_b.sort()
		if not levels_b.has(_table_level):
			_table_level = _latest_level(levels_b)
		_show_level_bar(levels_b)
	else:
		_show_level_bar([])
	_build_book_level(in_sec, monotonic, has_pct)
	show_level = orig_show_level
	show_time = orig_show_time

# The "by date" switch. ON reads as ON at a glance: the track filled gold and the knob a deep navy ball at the right;
# OFF is a dark track with a dimmed gold ball at the left (2026-12-04: both states had the same track and only the dot's
# side changed; then a grey knob was "boring" and a cream one on the gold "invisible"). The knob is shaded like a ball
# (lit from above left, a rim, a soft shadow on the track); every pixel is 4x4 supersampled.
func _make_toggle_texture(checked: bool) -> ImageTexture:
	var W: int = 80 if MainGlobals.is_mobile() else 56
	var H: int = 38 if MainGlobals.is_mobile() else 28
	var img: Image = Image.create(W, H, false, Image.FORMAT_RGBA8)
	var r: float = float(H) * 0.5
	var knob_r: float = r - 3.5
	var kc: Vector2 = Vector2(float(W) - r if checked else r, r)
	var track: Color = GOLD if checked else Color(0.09, 0.10, 0.14)
	var rim: Color = GOLD.darkened(0.35) if checked else Color(0.32, 0.30, 0.26)
	var ball: Color = Color(0.10, 0.13, 0.22) if checked else GOLD.darkened(0.30)
	var ball_lit: Color = Color(0.30, 0.38, 0.58) if checked else GOLD.lightened(0.25)
	var n: int = 4
	for y: int in range(H):
		for x: int in range(W):
			var acc: Color = Color(0, 0, 0, 0)
			for sy: int in n:
				for sx: int in n:
					var pt: Vector2 = Vector2(float(x) + (float(sx) + 0.5) / float(n), float(y) + (float(sy) + 0.5) / float(n))
					var spine: Vector2 = Vector2(clampf(pt.x, r, float(W) - r), r)
					var d_cap: float = pt.distance_to(spine)
					if d_cap > r:
						continue
					var col: Color = track
					# a soft inner shade along the track's top edge: it is a groove
					col = col.darkened(0.18 * (1.0 - clampf(pt.y / (float(H) * 0.45), 0.0, 1.0)))
					if d_cap > r - 1.2:
						col = rim
					# the knob's shadow, a little below it
					var d_sh: float = pt.distance_to(kc + Vector2(0, 1.6))
					if d_sh < knob_r + 1.8:
						col = col.darkened(0.35 * clampf((knob_r + 1.8 - d_sh) / 2.5, 0.0, 1.0))
					var d_k: float = pt.distance_to(kc)
					if d_k <= knob_r:
						# ball shading: lit from the upper left
						var nrm: Vector2 = (pt - kc) / knob_r
						var lit: float = clampf(0.55 + nrm.dot(Vector2(-0.6, -0.8)) * 0.75, 0.0, 1.0)
						col = ball.lerp(ball_lit, lit)
						if d_k > knob_r - 1.0:
							col = col.darkened(0.25)
						var hl: float = pt.distance_to(kc + Vector2(-knob_r * 0.35, -knob_r * 0.4))
						if hl < knob_r * 0.28:
							col = col.lerp(Color(1, 1, 1), 0.35 * (1.0 - hl / (knob_r * 0.28)))
					acc += Color(col.r, col.g, col.b, 1.0)
			var cov: float = acc.a / float(n * n)
			if cov <= 0.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			else:
				img.set_pixel(x, y, Color(acc.r / acc.a, acc.g / acc.a, acc.b / acc.a, cov))
	if MainGlobals.is_mobile():
		# room above the track for its words (_stack_x_mode_words): the button is 74 tall
		var tall: Image = Image.create(W + 8, 74, false, Image.FORMAT_RGBA8)
		tall.blit_rect(img, Rect2i(0, 0, W, H), Vector2i(4, 34))
		return ImageTexture.create_from_image(tall)
	return ImageTexture.create_from_image(img)

# ON A PHONE "by date" stands OVER a bigger switch: beside it there was no room for one a finger can hit.
func _stack_x_mode_words() -> void:
	_x_mode_switch.text = ""
	_x_mode_switch.custom_minimum_size = Vector2(88, 74)
	_x_mode_switch.add_theme_constant_override("h_separation", 0)
	_x_mode_switch.draw.connect(func() -> void:
		var f: Font = MainGlobals.get_text_font()
		var fs: int = 23
		var tw: float = f.get_string_size("by date", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_x_mode_switch.draw_string(f, Vector2((_x_mode_switch.size.x - tw) * 0.5, 24.0), "by date",
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, TEXT if _x_mode_switch.button_pressed else ScoreBook.MUTED))

func on_esc_pressed():
	_on_x_close_scene_button_pressed()

func _on_scores_window_window_input(event:InputEvent) -> void:
	if event.is_action_pressed("esc"):
		on_esc_pressed()
	elif event.is_action_pressed("change game"):
		_on_x_close_scene_button_pressed()
		MainGlobals.stop_active_game()


# --- the game's own instrument -------------------------------------------------------------------

# Shown only where GameInstrument has something for this game AND enough has been played to draw it.
# A tab that opens onto an empty frame is worse than no tab, so both conditions are checked before
# it appears at all.
func _prepare_instrument_tab() -> void:
	if _inst_tab_button == null or game_key == "":
		return
	if not show_summary_tab:
		_inst_tab_button.visible = false
		return
	# There for every game that keeps it: it holds the verdict. "Details" since the Progress tab
	# (2026-12-03) took the plain-words summary; this one keeps the finer readings.
	_inst_tab_button.text = "Details"
	_inst_tab_button.visible = true
	var panel: Control = GameInstrument.summary_for(game_key)
	if panel == null:
		return
	if _inst_area == null:
		_inst_area = VBoxContainer.new()
		_inst_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_inst_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_inst_area.visible = false
		# The SAME framed surface the table and the chart sit on, built from content_frame() so the
		# four tabs cannot drift apart.
		_inst_panel = PanelContainer.new()
		_inst_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_inst_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_inst_panel.add_theme_stylebox_override("panel", content_frame())
		_inst_area.add_child(_inst_panel)
		if _chart_area != null and _chart_area.get_parent() != null:
			_chart_area.get_parent().add_child(_inst_area)
		# REGISTERED, like the chart and the table. _sync_stack_expand() only stretches the stack
		# when one of these is visible; an unregistered surface leaves everything at its minimum.
		_content_areas.append(_inst_area)
	for c in _inst_panel.get_children():
		c.queue_free()
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var margin: MarginContainer = MarginContainer.new()
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 12)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(panel)
	scroll.add_child(margin)
	_inst_panel.add_child(scroll)

func _on_inst_tab_pressed() -> void:
	_leave_level()
	_inst_mode = true
	_chart_mode = true          # the instrument lives in the chart half of the window
	progress_mode = false
	_prepare_instrument_tab()
	# GameInstrument says what this game still needs, in its own words. The card would talk over it.
	%OverlayMessage.hide()
	_show_only(_inst_area)
	_update_tab_visuals()
	_save_tab_pref(GenericGameUtil.TAB_SUMMARY)

# Leaving the instrument for any other tab has to put the chart area back, or the window would show
# an empty pane where the chart used to be.
func _leave_instrument() -> void:
	_leave_level()
	_inst_mode = false
	if _inst_area != null:
		_inst_area.visible = false


# --- The Progress tab ------------------------------------------------------------------------------

# Shown for a game with a level ladder (every game whose level_config.gd the LevelProgress helper finds).
func _prepare_level_tab() -> void:
	if _level_tab_button == null or game_key == "":
		return
	_level_tab_button.visible = show_summary_tab and not LevelProgress.levels_of(game_key).is_empty()

func _build_level_area() -> void:
	if _level_area == null:
		_level_area = VBoxContainer.new()
		_level_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_level_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_level_area.visible = false
		_level_panel = PanelContainer.new()
		_level_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_level_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_level_panel.add_theme_stylebox_override("panel", content_frame(ChartControl.GROUND))
		_level_area.add_child(_level_panel)
		if _chart_area != null and _chart_area.get_parent() != null:
			_chart_area.get_parent().add_child(_level_area)
		_content_areas.append(_level_area)
	for c in _level_panel.get_children():
		c.queue_free()
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var margin: MarginContainer = MarginContainer.new()
	for side: String in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 18)
	for side: String in ["margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 14)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var view: Control = ProgressView.build(game_key)
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(view)
	scroll.add_child(margin)
	_level_panel.add_child(scroll)

func _on_level_tab_pressed() -> void:
	_inst_mode = false
	if _inst_area != null:
		_inst_area.visible = false
	_level_mode = true
	_chart_mode = true          # like the Details tab, it lives in the chart half of the window
	progress_mode = false
	_build_level_area()
	%OverlayMessage.hide()
	_show_only(_level_area)
	_update_tab_visuals()
	_save_tab_pref(GenericGameUtil.TAB_LEVEL)

func _leave_level() -> void:
	_level_mode = false
	if _level_area != null:
		_level_area.visible = false
