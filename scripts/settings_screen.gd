extends CanvasLayer

# The GAME FONT screen, opened from About's "Game font" row. Built in code and mounted by the GameChooser (no .tscn).
# It holds one choice: the theme's default font -- the lettering of titles, numbers, buttons and the HUD (reading text
# keeps the text face, `MainGlobals.get_text_font()`).
#
# THE LOOK (2026-12-05, the author: its X was "the old x", and "why is that screen called settings when it's actually a
# game font screen?"): titled "Game font", in the stats / progress / About screens' own look -- their backdrop, a
# centered gold title, the drawn close X, one lit card per font. Each card is set IN ITS OWN FONT: its name and a
# sample of the characters a display face most often blurs, so a font can be judged without trying it; the chosen one
# has a gold edge and a gold check. It opens ON TOP of About (one layer up) and closing it goes back there.
# The X or Esc closes it; a tap on a card chooses that font.

const _ACCENT: Color = ScreenBackdrop.ACCENT
const _TEXT: Color = ScoreBook.TEXT
const _MUTED: Color = ScoreBook.MUTED
# Deliberately exercises the look-alikes a display font tends to blur. ASCII only: the preview is drawn in the face
# itself, which has no fallbacks, so anything exotic would render as tofu.
const _SAMPLE: String = "0O 1lI 5S 8B 2Z - Level 3 - 25 s"

var _bg: Control = null
var _scroll: ScrollContainer = null
var _rows: Array = []           # [PanelContainer, Check] per font

func _ready() -> void:
	layer = 129     # one above About, which is 128
	_build()
	hide()

func open() -> void:
	_refresh_selection()
	show()
	_scroll.scroll_vertical = 0

func close() -> void:
	hide()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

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
	title.text = "Game font"
	ScreenBackdrop.style_title(title, _ACCENT)
	MainGlobals.set_font_size(title, 28)
	title.custom_minimum_size.y = MainGlobals.ui_font_size(44)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)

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
	var content: VBoxContainer = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", int(MainGlobals.ui_font_size(8)))
	content.mouse_filter = Control.MOUSE_FILTER_PASS
	pad.add_child(content)

	var note: Label = _cell("The lettering of titles, numbers and buttons in every game. Your choice shows at once.",
		_MUTED, 15)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(note)
	content.add_child(_spacer(4))

	for i in MainGlobals.GAME_FONTS.size():
		content.add_child(_font_row(i))

	var x_close: Control = (load("res://scenes/x_close_scene.tscn") as PackedScene).instantiate() as Control
	x_close.set_anchors_preset(Control.PRESET_FULL_RECT)
	x_close.mouse_filter = Control.MOUSE_FILTER_IGNORE
	x_close.set("font_size", 40)
	root.add_child(x_close)
	ScreenBackdrop.style_close(x_close, _ACCENT)
	x_close.connect("button_pressed", close)

# One font: a card set in that font -- its name, and the sample under it -- with a check at the right.
# A press that turns into a drag (scrolling on a phone) does not choose.
func _font_row(i: int) -> Control:
	var preview: Font = MainGlobals.build_game_font(i)
	var row: PanelContainer = PanelContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.mouse_entered.connect(func() -> void: row.set_meta("hot", true); _style_row(i))
	row.mouse_exited.connect(func() -> void: row.set_meta("hot", false); _style_row(i))
	var press_at: Array = [Vector2.INF]
	row.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var mb: InputEventMouseButton = ev as InputEventMouseButton
			if mb.pressed:
				press_at[0] = mb.global_position
			elif (press_at[0] as Vector2).distance_to(mb.global_position) < 14.0 \
					and Rect2(Vector2.ZERO, row.size).has_point(mb.position):
				press_at[0] = Vector2.INF
				_on_font_chosen(i))
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", int(MainGlobals.ui_font_size(12)))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var words: VBoxContainer = VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", int(MainGlobals.ui_font_size(2)))
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nm: Label = _cell(str(MainGlobals.GAME_FONTS[i]["name"]), _TEXT, 22)
	var sample: Label = _cell(_SAMPLE, _MUTED.lerp(_TEXT, 0.35), 16)
	if preview != null:
		nm.add_theme_font_override("font", preview)
		sample.add_theme_font_override("font", preview)
	sample.clip_text = true
	words.add_child(nm)
	words.add_child(sample)
	h.add_child(words)
	var check: Check = Check.new()
	var cs: float = MainGlobals.ui_font_size(30)
	check.custom_minimum_size = Vector2(cs, cs)
	check.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	check.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(check)
	row.add_child(h)
	_rows.append([row, check, nm])
	return row

func _on_font_chosen(idx: int) -> void:
	MainGlobals.set_game_font(idx)
	_refresh_selection()

func _refresh_selection() -> void:
	for i in _rows.size():
		_style_row(i)

func _style_row(i: int) -> void:
	var row: PanelContainer = _rows[i][0]
	var check: Check = _rows[i][1]
	var nm: Label = _rows[i][2]
	var chosen: bool = i == MainGlobals.game_font_idx
	var hot: bool = bool(row.get_meta("hot", false))
	row.add_theme_stylebox_override("panel", _row_style(chosen, hot))
	check.on = chosen
	check.queue_redraw()
	nm.add_theme_color_override("font_color", _ACCENT if chosen else _TEXT)

static func _row_style(chosen: bool, hot: bool) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	var a: Color = ScreenBackdrop.ACCENT
	sb.bg_color = Color(1, 1, 1, 0.09 if chosen else (0.075 if hot else 0.045))
	if chosen:
		sb.border_color = Color(a.r, a.g, a.b, 0.85)
		sb.set_border_width_all(2)
	else:
		sb.border_color = Color(a.r, a.g, a.b, 0.45) if hot else Color(1, 1, 1, 0.07)
		sb.set_border_width_all(1)
	sb.set_corner_radius_all(16)
	sb.anti_aliasing = true
	sb.shadow_color = Color(0, 0, 0, 0.28)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = MainGlobals.ui_font_size(16)
	sb.content_margin_right = MainGlobals.ui_font_size(14)
	sb.content_margin_top = MainGlobals.ui_font_size(10)
	sb.content_margin_bottom = MainGlobals.ui_font_size(10)
	return sb

func _spacer(h: int) -> Control:
	var c: Control = Control.new()
	c.custom_minimum_size = Vector2(0, MainGlobals.ui_font_size(h))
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


# The choice mark: a gold disc with a dark check on it when chosen, a faint ring when not.
class Check extends Control:
	var on: bool = false

	func _draw() -> void:
		var a: Color = ScreenBackdrop.ACCENT
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.5 - 1.5
		if not on:
			draw_arc(c, r, 0.0, TAU, 40, Color(1, 1, 1, 0.22), 1.5, true)
			return
		draw_circle(c + Vector2(0, 1.5), r, Color(0, 0, 0, 0.3), true, -1.0, true)
		draw_circle(c, r, a, true, -1.0, true)
		draw_arc(c, r - 1.0, PI * 1.1, PI * 1.9, 20, Color(1, 1, 1, 0.35), 1.5, true)
		var w: float = maxf(2.0, r * 0.2)
		var ink: Color = Color(0.10, 0.09, 0.07)
		draw_polyline(PackedVector2Array([c + Vector2(-r * 0.45, r * 0.02), c + Vector2(-r * 0.12, r * 0.34),
			c + Vector2(r * 0.48, -r * 0.32)]), ink, w, true)
