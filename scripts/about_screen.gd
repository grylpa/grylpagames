extends CanvasLayer

# App-level "About" screen, built in code and mounted by the GameChooser (no .tscn). The app's name, icon and
# version, the way into the app Settings (the game font), the developer's contact links, the privacy note and the
# credits.
#
# THE LOOK (2026-12-05, the user: "the about screen needs to be adapted to latest style"): the stats and progress
# screens' own -- their backdrop, a centered gold title, the drawn close X over the top right corner, every block on
# the score book's lit cards (`ScoreBook.Plain`) under the book's gold section headers with their fading rule. The
# things you can TAP are rows like the help screen's (a dark disc with a gold ring and a drawn sign, a name and a
# line saying what it does, a chevron), lit gold under the pointer. It was a flat dark box with a neon-yellow border,
# an "X" in letters, blue underlined links and a stock button.
#
# Taps no longer close it (they did): on a phone a drag to scroll starts with a press. The X or Esc closes it.

signal sig_open_settings

const _ACCENT: Color = ScreenBackdrop.ACCENT
const _TEXT: Color = ScoreBook.TEXT
const _MUTED: Color = ScoreBook.MUTED
const _DIM: Color = Color(0.80, 0.81, 0.84, 1.0)

var _bg: Control = null
var _scroll: ScrollContainer = null
var _version_lbl: Label = null

func _ready() -> void:
	layer = 128
	_build()
	hide()

func open() -> void:
	if _version_lbl != null:
		_version_lbl.text = "Version " + MainGlobals.version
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
	title.text = "About"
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
	content.add_theme_constant_override("separation", 8)
	content.mouse_filter = Control.MOUSE_FILTER_PASS
	pad.add_child(content)

	content.add_child(_hero())

	content.add_child(_spacer(6))
	content.add_child(ScoreBook._day_header("Settings"))
	# The app has no other home for global preferences, and About is the one app-level screen reachable from the
	# chooser -- so Settings hangs off it.
	content.add_child(_action_row("font", "Game font", "The lettering for titles, numbers and buttons",
		_on_settings_pressed, ""))

	content.add_child(_spacer(6))
	content.add_child(ScoreBook._day_header("Get in touch"))
	content.add_child(_action_row("web", "grylpa.com", "Our website, with every game we make",
		func() -> void: OS.shell_open("https://grylpa.com"), "out"))
	content.add_child(_action_row("mail", "info@grylpa.com", "Write to us: a question, an idea, a problem",
		func() -> void: OS.shell_open("mailto:info@grylpa.com"), "out"))

	content.add_child(_spacer(6))
	content.add_child(ScoreBook._day_header("Privacy"))
	var priv: HBoxContainer = HBoxContainer.new()
	priv.add_theme_constant_override("separation", int(MainGlobals.ui_font_size(14)))
	priv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	priv.add_child(_icon("lock"))
	priv.add_child(_para("No account is required to play. Nomizo runs entirely on your device. It sends nothing "
		+ "over the internet, and your scores and settings stay on your device.", _DIM, 15))
	content.add_child(_card(priv, 12))

	content.add_child(_spacer(6))
	content.add_child(ScoreBook._day_header("Credits"))
	var cr: VBoxContainer = VBoxContainer.new()
	cr.add_theme_constant_override("separation", int(MainGlobals.ui_font_size(8)))
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cr.add_child(_credit("Fonts", "Open Sans, Noto Sans Symbols, JetBrains Mono, Exo 2, Orbitron, Baloo 2, "
		+ "Space Grotesk (SIL OFL 1.1); Stormfaze (CC0)"))
	cr.add_child(_credit("Pickpocket's icon", "The pinching hand is from Noto Emoji by Google (Apache License 2.0)."))
	cr.add_child(_credit("Nudge's icon", "The hand is the generic hand model of the WebXR Input Profiles by the W3C "
		+ "Immersive Web Working Group (MIT License)."))
	cr.add_child(_credit("Engine", "Made with the Godot Engine."))
	content.add_child(_card(cr, 12))

	# The stats screens' drawn X, in the title's gold, over the top right corner.
	var x_close: Control = (load("res://scenes/x_close_scene.tscn") as PackedScene).instantiate() as Control
	x_close.set_anchors_preset(Control.PRESET_FULL_RECT)
	x_close.mouse_filter = Control.MOUSE_FILTER_IGNORE
	x_close.set("font_size", 40)
	root.add_child(x_close)
	ScreenBackdrop.style_close(x_close, _ACCENT)
	x_close.connect("button_pressed", close)

# THE APP ITSELF: its icon as a rounded picture with a soft shadow, the NOMIZO wordmark in Stormfaze gold beside it,
# the one-line description and the version.
func _hero() -> Control:
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", int(MainGlobals.ui_font_size(18)))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s: float = MainGlobals.ui_font_size(92)
	h.add_child(_icon_picture(s))
	var v: VBoxContainer = VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.add_theme_constant_override("separation", int(MainGlobals.ui_font_size(2)))
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var word: Label = Label.new()
	word.text = "NOMIZO"
	var sf: Font = load("res://art/fonts/Stormfaze.otf") as Font
	if sf != null:
		word.add_theme_font_override("font", sf)
	MainGlobals.set_font_size(word, 34)
	word.add_theme_color_override("font_color", _ACCENT)
	word.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.5))
	word.add_theme_constant_override("outline_size", 6)
	word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(word)
	v.add_child(_para("A collection of small, challenging games.", _TEXT, 16))
	_version_lbl = _cell("Version " + MainGlobals.version, _MUTED, 13)
	v.add_child(_version_lbl)
	h.add_child(v)
	return _card(h, 14)

# A rounded picture's shadow goes on a separate panel BEHIND the clipping one (CLAUDE.md): a clipping panel masks
# with everything it draws, its shadow included.
func _icon_picture(s: float) -> Control:
	var holder: Control = Control.new()
	holder.custom_minimum_size = Vector2(s, s)
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rad: int = int(s * 0.22)
	var shadow: Panel = Panel.new()
	var ss: StyleBoxFlat = StyleBoxFlat.new()
	ss.bg_color = Color(0, 0, 0, 0.0)
	ss.set_corner_radius_all(rad)
	ss.shadow_color = Color(0, 0, 0, 0.45)
	ss.shadow_size = int(MainGlobals.ui_font_size(8))
	ss.shadow_offset = Vector2(0, MainGlobals.ui_font_size(3))
	shadow.add_theme_stylebox_override("panel", ss)
	shadow.set_anchors_preset(Control.PRESET_FULL_RECT)
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(shadow)
	var clip: Panel = Panel.new()
	var cs: StyleBoxFlat = StyleBoxFlat.new()
	cs.bg_color = Color(1, 1, 1, 1)
	cs.set_corner_radius_all(rad)
	cs.anti_aliasing = true
	clip.add_theme_stylebox_override("panel", cs)
	clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	clip.set_anchors_preset(Control.PRESET_FULL_RECT)
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(clip)
	var pic: TextureRect = TextureRect.new()
	pic.texture = load("res://art/icon_big.png") as Texture2D
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(pic)
	# a gold hairline round it, over the picture
	var ring: Panel = Panel.new()
	var rs: StyleBoxFlat = StyleBoxFlat.new()
	rs.draw_center = false
	rs.set_border_width_all(1)
	rs.border_color = Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.45)
	rs.set_corner_radius_all(rad)
	rs.anti_aliasing = true
	ring.add_theme_stylebox_override("panel", rs)
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(ring)
	return holder

# The font screen opens ON TOP of About (a layer up); closing it comes back here, where the row shows the new font.
func _on_settings_pressed() -> void:
	sig_open_settings.emit()

var _font_value: Label = null

func _process(_delta: float) -> void:
	if visible and _font_value != null and _font_value.text != MainGlobals.game_font_name():
		_font_value.text = MainGlobals.game_font_name()

# --- pieces --------------------------------------------------------------------------------------

# A tappable row, as on the help screen: an icon, a name and what it does; lit gold under the pointer. At its right
# (`tail`): "out" -- a small arrow out of a box, for a link that opens OUTSIDE the app (the website, the mail app);
# "" -- the current game font's name. No right arrow (2026-12-05, the user: "why do things that don't open to the right
# have a right arrow?"). A press that turns into a drag (scrolling on a phone) does not count as a tap.
func _action_row(kind: String, name_text: String, what: String, action: Callable, tail: String) -> Control:
	var row: PanelContainer = PanelContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var calm: StyleBoxFlat = _row_style(false)
	var lit: StyleBoxFlat = _row_style(true)
	row.add_theme_stylebox_override("panel", calm)
	row.mouse_entered.connect(func() -> void: row.add_theme_stylebox_override("panel", lit))
	row.mouse_exited.connect(func() -> void: row.add_theme_stylebox_override("panel", calm))
	var press_at: Array = [Vector2.INF]
	row.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var mb: InputEventMouseButton = ev as InputEventMouseButton
			if mb.pressed:
				press_at[0] = mb.global_position
			elif (press_at[0] as Vector2).distance_to(mb.global_position) < 14.0 \
					and Rect2(Vector2.ZERO, row.size).has_point(mb.position):
				press_at[0] = Vector2.INF
				action.call())
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", int(MainGlobals.ui_font_size(14)))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(_icon(kind))
	var words: VBoxContainer = VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", 0)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_child(_cell(name_text, _TEXT, 20))
	var desc: Label = _cell(what, _MUTED, 14)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(desc)
	h.add_child(words)
	if tail == "out":
		var mark: OutMark = OutMark.new()
		var cs: float = MainGlobals.ui_font_size(20)
		mark.custom_minimum_size = Vector2(cs, cs)
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(mark)
	else:
		_font_value = _cell(MainGlobals.game_font_name(), _ACCENT, 16)
		h.add_child(_font_value)
	row.add_child(h)
	return row

static func _row_style(lit: bool) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.085 if lit else 0.045)
	var a: Color = ScreenBackdrop.ACCENT
	sb.border_color = Color(a.r, a.g, a.b, 0.55) if lit else Color(1, 1, 1, 0.07)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(16)
	sb.anti_aliasing = true
	sb.shadow_color = Color(0, 0, 0, 0.28)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = MainGlobals.ui_font_size(14)
	sb.content_margin_right = MainGlobals.ui_font_size(16)
	sb.content_margin_top = MainGlobals.ui_font_size(10)
	sb.content_margin_bottom = MainGlobals.ui_font_size(10)
	return sb

func _icon(kind: String) -> Control:
	var ic: AboutIcon = AboutIcon.new()
	ic.kind = kind
	var s: float = MainGlobals.ui_font_size(42)
	ic.custom_minimum_size = Vector2(s, s)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return ic

func _credit(head: String, text: String) -> Control:
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_cell(head, _ACCENT.lerp(_TEXT, 0.35), 14))
	v.add_child(_para(text, _DIM, 14))
	return v

func _card(inner: Control, pad_v: int) -> Control:
	var card: ScoreBook.Plain = ScoreBook.Plain.new()
	var m: MarginContainer = MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", int(MainGlobals.ui_font_size(14)))
	m.add_theme_constant_override("margin_right", int(MainGlobals.ui_font_size(14)))
	m.add_theme_constant_override("margin_top", int(MainGlobals.ui_font_size(pad_v)))
	m.add_theme_constant_override("margin_bottom", int(MainGlobals.ui_font_size(pad_v)))
	m.add_child(inner)
	card.add_child(m)
	return card

func _para(text: String, color: Color, desktop_size: int) -> Label:
	var l: Label = _cell(text, color, desktop_size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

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


# "Opens outside the app": a box open at its top right corner, an arrow leaving it there.
class OutMark extends Control:
	func _draw() -> void:
		var a: Color = ScreenBackdrop.ACCENT
		var ink: Color = Color(a.r, a.g, a.b, 0.8)
		var w: float = maxf(1.6, size.y * 0.09)
		var s: float = minf(size.x, size.y)
		var o: Vector2 = (size - Vector2(s, s)) * 0.5
		var b0: Vector2 = o + Vector2(s * 0.12, s * 0.30)
		var b1: Vector2 = o + Vector2(s * 0.70, s * 0.88)
		draw_polyline(PackedVector2Array([Vector2(b0.x + s * 0.30, b0.y), b0, Vector2(b0.x, b1.y), b1,
			Vector2(b1.x, b1.y - s * 0.30)]), ink, w, true)
		var tip: Vector2 = o + Vector2(s * 0.90, s * 0.10)
		draw_line(o + Vector2(s * 0.42, s * 0.58), tip, ink, w, true)
		draw_polyline(PackedVector2Array([tip + Vector2(-s * 0.34, 0.0), tip, tip + Vector2(0.0, s * 0.34)]), ink, w, true)


# The help screen's icon (and the close X's): a dark disc, a gold hairline ring, a sign drawn in gold -- "Aa" for the
# font, a globe, an envelope, a padlock.
class AboutIcon extends Control:
	var kind: String = ""

	func _draw() -> void:
		var ink: Color = ScreenBackdrop.ACCENT
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.5 - 1.5
		draw_circle(c + Vector2(0, 1.5), r + 0.5, Color(0, 0, 0, 0.25), true, -1.0, true)
		draw_circle(c, r, Color(0.07, 0.11, 0.10, 0.9), true, -1.0, true)
		draw_arc(c, r - 1.5, PI * 1.08, PI * 1.92, 24, Color(1, 1, 1, 0.07), 2.0, true)
		draw_arc(c, r, 0.0, TAU, 48, Color(ink.r, ink.g, ink.b, 0.5), 1.5, true)
		var u: float = r * 0.56
		var w: float = maxf(1.6, r * 0.11)
		match kind:
			"font":
				var f: Font = MainGlobals.get_text_font()
				var fs: int = int(r * 0.95)
				var tw: float = f.get_string_size("Aa", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				draw_string(f, c + Vector2(-tw * 0.5, f.get_ascent(fs) * 0.36), "Aa", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
			"web":
				# a globe: a ring, the equator and two latitudes, a meridian and an ellipse of longitude
				var gr: float = u * 0.92
				draw_arc(c, gr, 0.0, TAU, 40, ink, w, true)
				draw_line(c + Vector2(-gr, 0), c + Vector2(gr, 0), ink, w * 0.8, true)
				for sy: float in [-0.52, 0.52]:
					var hw: float = gr * sqrt(1.0 - sy * sy)
					draw_line(c + Vector2(-hw, gr * sy), c + Vector2(hw, gr * sy), ink, w * 0.6, true)
				var el: PackedVector2Array = PackedVector2Array()
				for k: int in 41:
					var t: float = TAU * float(k) / 40.0
					el.append(c + Vector2(cos(t) * gr * 0.45, sin(t) * gr))
				draw_polyline(el, ink, w * 0.8, true)
			"mail":
				# an envelope: its body, the flap's V
				var er: Rect2 = Rect2(c - Vector2(u, u * 0.66), Vector2(u * 2.0, u * 1.32))
				draw_rect(er, ink, false, w)
				draw_polyline(PackedVector2Array([er.position, c + Vector2(0, u * 0.12), Vector2(er.end.x, er.position.y)]),
					ink, w, true)
			"lock":
				# a padlock: a shackle over a solid body with a keyhole
				var body: Rect2 = Rect2(c + Vector2(-u * 0.72, -u * 0.12), Vector2(u * 1.44, u * 1.02))
				draw_arc(c + Vector2(0, -u * 0.18), u * 0.46, PI, TAU, 20, ink, w * 1.1, true)
				draw_line(c + Vector2(-u * 0.46, -u * 0.18), c + Vector2(-u * 0.46, -u * 0.08), ink, w * 1.1, true)
				draw_line(c + Vector2(u * 0.46, -u * 0.18), c + Vector2(u * 0.46, -u * 0.08), ink, w * 1.1, true)
				var sb: StyleBoxFlat = StyleBoxFlat.new()
				sb.bg_color = ink
				sb.set_corner_radius_all(int(u * 0.18))
				sb.anti_aliasing = true
				draw_style_box(sb, body)
				var kc: Vector2 = body.get_center() + Vector2(0, -u * 0.08)
				draw_circle(kc, u * 0.15, Color(0.07, 0.11, 0.10), true, -1.0, true)
				draw_line(kc, kc + Vector2(0, u * 0.32), Color(0.07, 0.11, 0.10), u * 0.13, true)
