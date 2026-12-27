extends CanvasLayer

var _tutorial_host: Node = null
var _tutorial_game = null

var _bg: Control = null
var _bg_t: float = 0.0

func _ready():
	MainGlobals.set_visible("instructions",true)
	MainGlobals.sig_need_to_close_info_popups.connect(close_window)
	_restyle()

# The third screen to get the drawn ground (scripts/screen_backdrop.gd), in its own color: the menu
# is blue-slate, help is green, instructions are indigo. Three screens a player moves between
# should not be three copies of one photo.
func _restyle() -> void:
	var panel: PanelContainer = $BackgroundPanel
	$BackgroundPanel/TextureRect.texture = null
	_bg = ScreenBackdrop.attach(panel)
	if _bg.draw.get_connections().is_empty():
		_bg.draw.connect(func() -> void:
			ScreenBackdrop.draw(_bg, _bg_t, ScreenBackdrop.INSTR_TOP, ScreenBackdrop.INSTR_BOT,
				ScreenBackdrop.ACCENT))
	var frame: PanelContainer = %Text.get_parent().get_parent() as PanelContainer
	if frame != null:
		frame.add_theme_stylebox_override("panel", ScreenBackdrop.card_style(28))
	ScreenBackdrop.style_title(%Title, ScreenBackdrop.ACCENT)
	ScreenBackdrop.style_close(_find_close(), ScreenBackdrop.ACCENT)
	%Text.add_theme_font_override("font", MainGlobals.get_text_font())
	%Text.add_theme_color_override("font_color", Color(0.929, 0.941, 0.969))
	set_process(true)

func _process(delta: float) -> void:
	if _bg != null and is_instance_valid(_bg) and _bg.is_visible_in_tree():
		_bg_t += delta
		_bg.queue_redraw()

func close_window() -> void:
	MainGlobals.set_visible("instructions",false)
	queue_free()

func set_title(title):
	%Title.text = title

# The game's chooser tile, to the LEFT of the title, inside the title bar.
#
# The same framed tile the tutorial's opening balloon shows (scripts/game_tile.gd), for the same
# reason: this screen names the game in text, and the picture the player tapped to get here says it
# faster and cannot be mistaken for chrome.
#
# Added as a second child of the title's MarginContainer rather than put in an HBox with the title —
# a MarginContainer gives both children the full rect, so the title stays centred on the BAR while
# the tile sits at the left of it. In an HBox the title would be centred only in what the tile left
# over, and would visibly shift right the moment the tile appeared.
func set_game_icon(host: Node) -> void:
	var bar: Control = %Title.get_parent() as Control
	if bar == null:
		return
	# The bar grows if the tile is taller than the text, so the tile is never clipped by it.
	bar.custom_minimum_size.y = maxf(bar.custom_minimum_size.y,
		float(MainGlobals.ui_font_size(ICON_SIDE)) + ICON_PAD * 2.0)
	var holder: Control = Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(holder)
	# Attached BEFORE the picture goes in — GameTile builds its clipper only once it is in the tree,
	# which is what makes the rounded corners work at all.
	var tile: Control = GameTile.attach(holder, ICON_SIDE)
	if tile == null or not GameTile.set_icon(tile, GameTile.folder_of(host)):
		# No icon for this game: drop the box rather than leave an empty frame on the title bar.
		holder.queue_free()
		return
	# Flush with the CARD's left edge, the way "Got it" is flush with its right — the tile's inset is
	# the card's own margin and nothing more. It used to add ICON_PAD on top of that, which left it
	# 8px inside the card and reads as a near-miss rather than a choice.
	holder.resized.connect(func() -> void:
		var s: float = tile.custom_minimum_size.y
		tile.position = Vector2(float(_card_margin("margin_left", 10)),
			(holder.size.y - s) * 0.5)
		tile.size = Vector2(s, s))

const ICON_SIDE: int = 44
# Breathing room above and below the tile, so the title bar grows to hold it rather than cropping it.
# NOT used horizontally: the tile's left inset is the card's own margin, so the two line up exactly.
const ICON_PAD: float = 8.0

func set_text(text):
	%Text.text = text
	_build_steps(str(text))

# THE TEXT IS SET, NOT DUMPED. Numbered "1. ... 2. ..." lines become STEPS -- a gold number badge
# and the line beside it, wrapping under itself -- with what comes before the list as a lead
# paragraph (%Text) and what follows it as a closing one. Any other text is set as PARAGRAPHS: the
# first is the lead, a step larger and brighter, and each one after it gets a small gold marker. Set
# as one block of text the steps ran together into a wall, and a short text sat at the top of a
# full-height empty card; the card now fits its text (_fit_card) and stands centered.
# %Text then shows only the lead; the whole string is kept in its "full_text" meta (set_font_size
# rebuilds the body from it at the new size).
var _steps_box: VBoxContainer = null
var _tail_label: Label = null
const BODY_INK: Color = Color(0.929, 0.941, 0.969)
const LEAD_INK: Color = Color(1.0, 0.97, 0.90)

func _ensure_wrap() -> void:
	if _steps_box != null:
		return
	var scroll: ScrollContainer = %Text.get_parent() as ScrollContainer
	var _wrap_box: VBoxContainer = VBoxContainer.new()
	_wrap_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wrap_box.add_theme_constant_override("separation", 14)
	scroll.add_child(_wrap_box)
	%Text.reparent(_wrap_box)
	%Text.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_steps_box = VBoxContainer.new()
	_steps_box.add_theme_constant_override("separation", 12)
	_wrap_box.add_child(_steps_box)
	_tail_label = Label.new()
	_tail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tail_label.add_theme_font_override("font", MainGlobals.get_text_font())
	_tail_label.add_theme_color_override("font_color", Color(0.80, 0.82, 0.88))
	_wrap_box.add_child(_tail_label)
	_wrap_box.resized.connect(func() -> void: _fit_card.call_deferred())

func _body_label(text: String, fs: int, ink: Color) -> Label:
	var body: Label = Label.new()
	body.text = text
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_font_override("font", MainGlobals.get_text_font())
	body.add_theme_font_size_override("font_size", fs)
	body.add_theme_color_override("font_color", ink)
	return body

func _build_steps(text: String) -> void:
	var rx: RegEx = RegEx.new()
	rx.compile("^\\s*(\\d+)[.)]\\s+(.*)$")
	var lead: Array = []
	var steps: Array = []        # [number, text]
	var tail: Array = []
	for line: String in text.split("\n"):
		var m: RegExMatch = rx.search(line)
		if m != null:
			for t: String in tail:          # a loose line between steps belongs to the step above
				if not steps.is_empty():
					steps[-1][1] = str(steps[-1][1]) + " " + t
			tail.clear()
			steps.append([m.get_string(1), m.get_string(2)])
		elif steps.is_empty():
			lead.append(line)
		elif line.strip_edges() != "":
			tail.append(line)
	_ensure_wrap()
	for c: Node in _steps_box.get_children():
		c.queue_free()
	# the body size, kept apart from %Text's own (the lead is set a step larger than it)
	if not %Text.has_meta("base_fs"):
		%Text.set_meta("base_fs", %Text.get_theme_font_size("font_size"))
	var fs: int = int(%Text.get_meta("base_fs"))
	%Text.add_theme_font_size_override("font_size", fs)
	%Text.set_meta("full_text", text)
	if steps.size() < 2:
		_build_paragraphs(text, fs)
		return
	var lead_text: String = "\n".join(lead).strip_edges()
	%Text.visible = lead_text != ""
	%Text.text = lead_text
	%Text.add_theme_color_override("font_color", LEAD_INK)
	_tail_label.text = "\n".join(tail).strip_edges()
	_tail_label.visible = _tail_label.text != ""
	_tail_label.add_theme_font_size_override("font_size", fs)
	for st: Array in steps:
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var badge: PanelContainer = PanelContainer.new()
		var bs: StyleBoxFlat = StyleBoxFlat.new()
		bs.bg_color = ScreenBackdrop.ACCENT
		bs.set_corner_radius_all(999)
		bs.anti_aliasing = true
		badge.add_theme_stylebox_override("panel", bs)
		var side: float = float(fs) * 1.45
		badge.custom_minimum_size = Vector2(side, side)
		badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var num: Label = Label.new()
		num.text = str(st[0])
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		num.add_theme_font_override("font", MainGlobals.get_text_font())
		num.add_theme_font_size_override("font_size", int(float(fs) * 0.8))
		num.add_theme_color_override("font_color", ResultCard.HEADER_INK)
		badge.add_child(num)
		row.add_child(badge)
		row.add_child(_body_label(str(st[1]), fs, BODY_INK))
		_steps_box.add_child(row)

# Paragraphs (split on blank lines): the first is the lead, in %Text, a step larger; each of the
# others is a row with a small gold marker level with its first line.
func _build_paragraphs(text: String, fs: int) -> void:
	var paras: Array = []
	for para: String in text.split("\n\n"):
		var t: String = para.strip_edges()
		if t != "":
			paras.append(t)
	if paras.is_empty():
		return
	%Text.visible = true
	%Text.text = str(paras[0])
	%Text.add_theme_color_override("font_color", LEAD_INK)
	%Text.add_theme_font_size_override("font_size", int(round(float(fs) * 1.08)))
	_tail_label.visible = false
	for k in range(1, paras.size()):
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", int(float(fs) * 0.6))
		var mark: Control = Control.new()
		var line_h: float = float(fs) * 1.4
		mark.custom_minimum_size = Vector2(float(fs) * 0.5, line_h)
		mark.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var r: float = maxf(3.0, float(fs) * 0.17)
		mark.draw.connect(func() -> void:
			mark.draw_circle(Vector2(mark.size.x * 0.5, line_h * 0.55), r, ScreenBackdrop.ACCENT, true, -1.0, true))
		row.add_child(mark)
		row.add_child(_body_label(str(paras[k]), fs, BODY_INK))
		_steps_box.add_child(row)

# The card is as tall as its text and centered in the space it has; a text taller than that space
# fills it and scrolls, as before.
func _fit_card() -> void:
	var scroll: ScrollContainer = %Text.get_parent().get_parent() as ScrollContainer
	if scroll == null:
		return
	var frame: PanelContainer = scroll.get_parent() as PanelContainer
	var holder: Control = frame.get_parent() as Control
	var sb: StyleBox = frame.get_theme_stylebox("panel")
	var pad: float = sb.get_minimum_size().y if sb != null else 0.0
	var room: float = holder.size.y - float(holder.get_theme_constant("margin_bottom")) - pad
	var content: float = (%Text.get_parent() as Control).get_combined_minimum_size().y
	if content + 2.0 < room:
		scroll.custom_minimum_size.y = content + 2.0
		frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	else:
		scroll.custom_minimum_size.y = 0.0
		frame.size_flags_vertical = Control.SIZE_EXPAND_FILL

func _on_x_close_scene_button_pressed() -> void:
	_close_and_go_on()

func _close_and_go_on() -> void:
	var then: Callable = _then
	_then = Callable()
	close_window()
	if then.is_valid():
		then.call_deferred()

func _input(event) -> void:
	if MainGlobals.ignore_keyboard_actions:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("esc"):
		close_window()
		get_viewport().set_input_as_handled()
		return
	elif event is InputEventKey:
		get_viewport().set_input_as_handled()
		return

# ONE footer row holds both buttons: the tutorial offer truly centred, "Got it" pinned right.
#
# A plain Control, not an HBoxContainer — in an HBox the centre child is only centred in the space
# the others leave it, so the tutorial button would sit visibly left of centre once "Got it" took
# room on the right. _layout_footer places each one itself, and the row exists whether one button is
# added or both.
#
# Created on demand by whichever function needs it first, so the call order does not matter.
var _footer: Control = null
var _tut_btn: Button = null
var _close_btn: Button = null

const FOOTER_H: int = 44
# Clear space between the two buttons, and from the row's right edge. Desktop units.
const FOOTER_GAP: int = 20
# This row's own top inset. The card's bottom margin sits above it, so the visible gap over the
# buttons is the two added together — see _footer_row.
const FOOTER_GAP_TOP: int = 6
# The type shrinks to make them fit, but only this far — past it the buttons are unreadable and the
# right answer is a narrower label, not smaller type.
const FOOTER_FONT_MAX: int = 24
const FOOTER_FONT_MIN: int = 13

func _footer_row() -> Control:
	if _footer != null and is_instance_valid(_footer):
		return _footer
	var margin: MarginContainer = MarginContainer.new()
	# The SAME side margins as the card above, taken from the card's own container rather than
	# picked — so "Got it"'s right edge lines up with the card's right edge instead of sitting a few
	# pixels inside it. A hardcoded 16 against the card's 10 is exactly the kind of near-miss that
	# reads as sloppy without being obviously wrong.
	var side: int = _card_margin("margin_right", 10)
	margin.add_theme_constant_override("margin_left", side)
	margin.add_theme_constant_override("margin_right", side)
	# Equal air above and below the buttons.
	#
	# The gap ABOVE is not this container's alone: the card's own bottom margin is already there, and
	# the two stack. So the space under the buttons has to match the SUM, or the row sits visibly
	# closer to the bottom edge than to the card — which is what a matching pair of numbers here
	# would have produced.
	var top: int = FOOTER_GAP_TOP
	margin.add_theme_constant_override("margin_top", top)
	margin.add_theme_constant_override("margin_bottom", _card_margin("margin_bottom", 10) + top)
	_footer = Control.new()
	_footer.custom_minimum_size = Vector2(0, maxf(float(MainGlobals.ui_font_size(FOOTER_H)), 80.0 if MainGlobals.is_mobile() else 0.0))
	margin.add_child(_footer)
	%Title.get_parent().get_parent().add_child(margin)
	# Re-run whenever the row's width changes — rotation, a resized window, a different canvas.
	_footer.resized.connect(_layout_footer)
	return _footer

# Place the footer buttons, shrinking the type until they fit.
#
# Anchor PRESETS were the first attempt and they are wrong for this: PRESET_CENTER_RIGHT centres the
# node ON the right edge, so half of "Got it" hung off the screen. Positions are computed here
# instead, from each button's measured minimum width, which is also what makes the fitting possible.
#
# The two must never touch, and the fixed 240/140 widths could not promise that — a narrow screen or
# a larger mobile scale simply overlapped them. So the font drops a point at a time until
#
#     tutorial_width / 2 + FOOTER_GAP + close_width  <=  row_width / 2
#
# which is the real no-overlap condition when one button is centred and the other is right-aligned.
func _layout_footer() -> void:
	if _footer == null or not is_instance_valid(_footer):
		return
	var w: float = _footer.size.x
	if w <= 1.0:
		return
	var gap: float = float(MainGlobals.ui_font_size(FOOTER_GAP))
	var fs: int = FOOTER_FONT_MAX
	var tut_w: float = 0.0
	var close_w: float = 0.0
	while true:
		for b: Button in [_tut_btn, _close_btn]:
			if b != null and is_instance_valid(b):
				MainGlobals.set_font_size(b, fs)
		tut_w = _min_w(_tut_btn)
		close_w = _min_w(_close_btn)
		# Centred button spans w/2 +/- tut_w/2; the right one occupies the last close_w.
		var fits: bool = (tut_w * 0.5 + gap + close_w) <= w * 0.5 and tut_w <= w and close_w <= w
		if fits or fs <= FOOTER_FONT_MIN:
			break
		fs -= 1
	var h: float = _footer.size.y
	if _tut_btn != null and is_instance_valid(_tut_btn):
		var th: float = _tut_btn.get_combined_minimum_size().y
		_tut_btn.size = Vector2(tut_w, th)
		_tut_btn.position = Vector2((w - tut_w) * 0.5, (h - th) * 0.5)
	if _close_btn != null and is_instance_valid(_close_btn):
		var ch: float = _close_btn.get_combined_minimum_size().y
		_close_btn.size = Vector2(close_w, ch)
		# Right edge flush with the row, which the 16px margin already insets from the screen.
		_close_btn.position = Vector2(w - close_w, (h - ch) * 0.5)

# Give a footer button the CARD's shape, read off the card itself.
#
# The buttons carried no stylebox at all — just a font colour — so they fell back to the project
# theme's default Button look and spoke a different language from the rounded, thin-bordered card
# they sit in.
#
# Copied from the live stylebox rather than restated as numbers here: restyle the card and the
# buttons follow it, which is the only version of this that stays true. The card is the PanelContainer
# wrapping the scrolling text.
func _style_footer_button(btn: Button) -> void:
	var card: Control = %Text.get_parent().get_parent() as Control
	var src: StyleBoxFlat = null
	if card != null:
		src = card.get_theme_stylebox("panel") as StyleBoxFlat
	var normal: StyleBoxFlat = src.duplicate() as StyleBoxFlat if src != null else StyleBoxFlat.new()
	if src == null:
		normal.bg_color = Color(0, 0, 0, 0)
		normal.set_border_width_all(1)
		normal.set_corner_radius_all(20)
	# Room for the label inside the border; the card's own margins are sized for a page of text.
	normal.content_margin_left = 18.0
	normal.content_margin_right = 18.0
	normal.content_margin_top = 8.0
	normal.content_margin_bottom = 8.0
	if MainGlobals.is_mobile():
		btn.custom_minimum_size = Vector2(0.0, 76.0)          # a finger's worth (51 tall until 2026-12-27)
	btn.add_theme_stylebox_override("normal", normal)
	# Pressed and hovered fill faintly with the border's own colour, so the button reacts without
	# introducing a third palette.
	var accent: Color = normal.border_color
	for state: String in ["hover", "focus"]:
		var s: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
		s.bg_color = Color(accent.r, accent.g, accent.b, 0.18)
		btn.add_theme_stylebox_override(state, s)
	var pressed: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(accent.r, accent.g, accent.b, 0.34)
	btn.add_theme_stylebox_override("pressed", pressed)

# The card's own insets, so the footer can share them. The card is the PanelContainer around the
# scrolling text; the margins live on the MarginContainer above it.
func _card_margin(which: String, fallback: int) -> int:
	var card: Node = %Text.get_parent().get_parent()
	var holder: Control = card.get_parent() as Control if card != null else null
	if holder != null and holder.has_theme_constant(which):
		return holder.get_theme_constant(which)
	return fallback

func _min_w(b: Button) -> float:
	if b == null or not is_instance_valid(b):
		return 0.0
	return b.get_combined_minimum_size().x

# "Interactive tutorial" — offered where a player already goes when they have forgotten how a game
# works. Named for what it is rather than for what it does for you: it sits directly under a wall of
# instructions, and the useful distinction to draw there is that this one is played, not read. This
# is the app's only tutorial entry besides the game's own main menu, since the chooser's "How to
# play" picker is gone: on a first visit the menu's "How to play" glows for it (main_menu.gd `_beckon`), and after
# that the offer belongs next to the text it replaces.
#
# `host` is meant to be the game's main scene. Whether it HAS a tutorial is read off the scene — if
# its main.gd defines start_tutorial(), it has one — the same test main_menu.gd uses, so no game
# opts in and a game that gains a tutorial later gets the button for free.
#
# WALKED UP, not trusted. The on-demand route here is `handle_event(event, parent)` and the node a
# game passes there is its own business: five of them pass `$Level`, and for those the test failed
# on a node that was never going to have the method, so Gorilla, Lights Out, Mind Palace, Storm
# and Wolves all silently lost the button. Whose node it is does not matter as long as the game's
# main scene is somewhere above it.
func offer_tutorial(host: Node, game_util) -> void:
	var owner_node: Node = _tutorial_owner(host)
	if owner_node == null:
		return
	_tutorial_host = owner_node
	_tutorial_game = game_util
	_tut_btn = Button.new()
	_tut_btn.text = "Interactive tutorial"
	_tut_btn.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2, 1.0))
	# NO fixed width: _layout_footer measures the button to decide whether the two fit, so a width
	# forced here would defeat the fitting it is measuring for.
	_tut_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_tut_btn.pressed.connect(_on_tutorial_pressed)
	_style_footer_button(_tut_btn)
	_footer_row().add_child(_tut_btn)
	_layout_footer()

# "Got it" — the way OUT, at the end of the text.
#
# The X in the corner was the only way to dismiss this, and on a wall of text it is a small target
# that a reader scanning downwards does not necessarily look for. This sits where their eyes and
# thumb already are when they reach the end.
#
# Tap-anywhere was considered and rejected: the text SCROLLS, so a flick that begins as a tap — or
# the tap people use to stop momentum scrolling — would close the thing they are reading, and it
# would misfire worst on the longest instructions. Tap-outside-the-card was rejected too, because
# BackgroundPanel is anchors_preset 15 with a 10px margin: there is no outside to tap, and a 10px
# strip that dismisses reads as a bug rather than an affordance.
#
# Shares the footer row with the tutorial offer: that one centred, this one hard right.
#
# `then` (only when the text was opened by PLAY's "First time?"): what starts the game. The button then says "Play" and
# it and the X start it; Esc only closes, back to the menu.
var _then: Callable = Callable()

func add_close_button(then: Callable = Callable()) -> void:
	_then = then
	_close_btn = Button.new()
	_close_btn.text = "Play" if _then.is_valid() else "Got it"
	_close_btn.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2, 1.0))
	_close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_close_btn.pressed.connect(_close_and_go_on)
	_style_footer_button(_close_btn)
	# FILLED, in the app's gold: it is what nearly every player presses here, so it is the one
	# button with weight -- the tutorial offer beside it stays an outline
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var sb: StyleBoxFlat = (_close_btn.get_theme_stylebox(state) as StyleBoxFlat).duplicate() as StyleBoxFlat
		sb.bg_color = ScreenBackdrop.ACCENT.darkened(0.14) if state == "pressed" \
			else (ScreenBackdrop.ACCENT.lightened(0.08) if state == "hover" else ScreenBackdrop.ACCENT)
		sb.border_color = sb.bg_color
		sb.content_margin_left = 26.0
		sb.content_margin_right = 26.0
		_close_btn.add_theme_stylebox_override(state, sb)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_close_btn.add_theme_color_override(c, ResultCard.HEADER_INK)
	_footer_row().add_child(_close_btn)
	_layout_footer()

# The nearest node at or above `n` that defines start_tutorial(), or null.
func _tutorial_owner(n: Node) -> Node:
	var at: Node = n
	var guard: int = 0
	while at != null and is_instance_valid(at) and guard < 8:
		if at.has_method("start_tutorial"):
			return at
		at = at.get_parent()
		guard += 1
	return null

func _on_tutorial_pressed() -> void:
	var host: Node = _tutorial_host
	if host == null or not is_instance_valid(host) or not host.has_method("start_tutorial"):
		return
	# Close FIRST: this popup registers itself with MainGlobals.set_visible("instructions"), which
	# is one of the things game.paused() reads — a tutorial started underneath it would begin
	# frozen, and its own freeze/unfreeze would then be fighting a screen the player cannot see.
	close_window()
	if _tutorial_game != null:
		MainGlobals.note_tutorial_started(_tutorial_game.file_names_prefix)
	# Deferred so the tutorial starts on a clean frame, after this popup has actually gone.
	host.call_deferred("start_tutorial")

# ONE size for every game's instructions, scaled for mobile in one place.
#
# It used to be whatever each game passed, and three conventions had grown up: seven games passed a
# hand-written `36 if is_mobile() else 22`, couples passed a bare 30 that never scaled at all, and
# the other ~28 passed nothing and inherited the scene's theme. Couples and weris ended up visibly
# different sizes on the same screen.
#
# The per-game argument survives for a game that genuinely needs its own size, but nothing passes one
# now. Smaller type for longer text is not needed either: this screen scrolls, and the games with the
# longest instructions have a tutorial instead.
const DEFAULT_TEXT_SIZE: int = 22

func set_font_size(_font_size: int):
	# Desktop size in, mobile scaling out — the same rule as everywhere else in the app. The seven
	# hand-written pairs were doing 22 -> 36 by hand, which is 1.64 against the 1.6 this applies.
	MainGlobals.set_font_size(%Text, _font_size if _font_size > 0 else DEFAULT_TEXT_SIZE)
	%Text.set_meta("base_fs", %Text.get_theme_font_size("font_size"))
	if %Text.has_meta("full_text"):
		_build_steps(str(%Text.get_meta("full_text")))

func _on_background_panel_gui_input(_event: InputEvent) -> void:
	pass
	# if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or \
	# 	(event is InputEventScreenTouch and event.pressed):
	# 	close_window()
	# 	get_viewport().set_input_as_handled()
	# 	return

# The close X, wherever this screen keeps it.
func _find_close() -> Node:
	for n in _all_children(self):
		if n.name == "XCloseScene":
			return n
	return null

func _all_children(n: Node) -> Array:
	var out: Array = []
	for c in n.get_children():
		out.append(c)
		out.append_array(_all_children(c))
	return out
