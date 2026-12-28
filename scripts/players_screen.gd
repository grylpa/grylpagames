extends CanvasLayer

# "WHO'S PLAYING?" (2026-12-28, the author: "always use a default player on install/first run and keep that button with a 'who's playing?'"):
# opened by the round button at the chooser's top left, for people who share a device. A row for every player -- the disc with their
# initial, their name, when they last played -- a tap on it lets them play; its pencil changes the name, its bin deletes the player (asked
# first; the only one too: then a new "Player 1" plays, as after an install). "Add a player" is a button above them that does not scroll: with many players it was lost under the last. Who is
# playing comes first, then the others, the last to play before the rest.
# What a player is, and why a name never touches a file: scripts/players.gd.
#
# It hangs on the opening's painted boards under the ship's window (they were the name screen's, which every new player met before their
# first game; nobody is asked for a name now). Built in code and mounted by the chooser, like the progress screen. The X, Esc or the
# name of who is playing closes it. TYPING A NAME is the same screen with the field in the players' place, high enough to stay clear of
# a phone's keyboard; while it is open the app's one-letter keys are off (a "g" in a name asked for another game).

signal sig_changed                  # another player, or another name: the chooser shows it

const _GLYPH: GDScript = preload("res://scripts/chooser_glyph.gd")
const _PLAYERS: GDScript = preload("res://scripts/players.gd")
const _ACCENT: Color = ScreenBackdrop.ACCENT
const _TEXT: Color = ScoreBook.TEXT
const _NOTE: Color = Color(0.80, 0.83, 0.88, 1.0)
const _MUTED: Color = ScoreBook.MUTED
const _WRONG: Color = Color(1.0, 0.58, 0.50, 1.0)

var _title: Label = null
var _window: TextureRect = null
var _content: VBoxContainer = null         # over the players, never scrolled: "Add a player", or the name's field
var _list: VBoxContainer = null            # the players
var _scroll: ScrollContainer = null
var _field: LineEdit = null
var _message: Label = null
var _editing: String = ""           # whose name is being changed; "" while a player is added
var _typing: bool = false

func _ready() -> void:
	layer = 128
	_build()
	hide()

func open() -> void:
	_show_players()
	show()
	_scroll.scroll_vertical = 0

func close() -> void:
	_stop_typing()
	hide()

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _typing:
			_show_players()
		else:
			close()

func _build() -> void:
	var root: Control = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var wall: TextureRect = TextureRect.new()
	wall.texture = preload("res://art/splash/name_wall.webp")
	wall.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wall.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	wall.set_anchors_preset(Control.PRESET_FULL_RECT)
	wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(wall)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 24 - _SHADOW_ROOM)
	margin.add_theme_constant_override("margin_right", 24 - _SHADOW_ROOM)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 10)
	root.add_child(margin)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(col)

	_title = Label.new()
	ScreenBackdrop.style_title(_title, _ACCENT)
	MainGlobals.set_font_size(_title, 28)
	_title.custom_minimum_size.y = MainGlobals.ui_font_size(44)
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_title)

	_window = TextureRect.new()
	_window.texture = preload("res://art/splash/name_window.webp")
	_window.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_window.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_window.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wide: float = MainGlobals.ui_font_size(190)
	_window.custom_minimum_size = Vector2(wide, wide * _window.texture.get_size().y / _window.texture.get_size().x)
	col.add_child(_window)
	var over: MarginContainer = _room_for_shadows()
	col.add_child(over)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", int(MainGlobals.ui_font_size(8)))
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.add_child(_content)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_scroll)
	var under: MarginContainer = _room_for_shadows()
	_scroll.add_child(under)
	# the bar stands in that room, so the cards are as wide with it as without
	var bar: VScrollBar = _scroll.get_v_scroll_bar()
	bar.visibility_changed.connect(func() -> void:
		under.add_theme_constant_override("margin_right", maxi(0, _SHADOW_ROOM - (int(bar.size.x) if bar.visible else 0))))
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", int(MainGlobals.ui_font_size(8)))
	_list.mouse_filter = Control.MOUSE_FILTER_PASS
	under.add_child(_list)

	var x_close: Control = (load("res://scenes/x_close_scene.tscn") as PackedScene).instantiate() as Control
	x_close.set_anchors_preset(Control.PRESET_FULL_RECT)
	x_close.mouse_filter = Control.MOUSE_FILTER_IGNORE
	x_close.set("font_size", 40)
	root.add_child(x_close)
	ScreenBackdrop.style_close(x_close, _ACCENT)
	x_close.connect("button_pressed", close)

# THE SCROLL CUTS AT ITS EDGE, the cards' soft shadows too: cut straight at both sides, they looked like rectangles behind round cards. So the
# cards stand this far inside it.
const _SHADOW_ROOM: int = 14

func _room_for_shadows() -> MarginContainer:
	var m: MarginContainer = MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.mouse_filter = Control.MOUSE_FILTER_PASS
	m.add_theme_constant_override("margin_left", _SHADOW_ROOM)
	m.add_theme_constant_override("margin_right", _SHADOW_ROOM)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_bottom", _SHADOW_ROOM)
	return m

func _clear(title: String) -> void:
	_stop_typing()
	_title.text = title
	for box: Node in [_content, _list]:
		for c: Node in box.get_children():
			box.remove_child(c)
			c.queue_free()

func _stop_typing() -> void:
	if _typing:
		_typing = false
		MainGlobals.ignore_keyboard_actions = false
		if _field != null and is_instance_valid(_field):
			_field.release_focus()
	_field = null
	_message = null

# --- the players -----------------------------------------------------------------------------------

func _show_players() -> void:
	_clear("Who's playing?")
	var keys: Array = _PLAYERS.all().map(func(p: Dictionary) -> String: return str(p["key"]))
	var order: Dictionary = {}
	for i: int in keys.size():
		order[keys[i]] = [keys[i] != MainGlobals.user_file_key, -_PLAYERS.last_played(keys[i]), i]
	keys.sort_custom(func(a: String, b: String) -> bool: return order[a] < order[b])
	for key: String in keys:
		_list.add_child(_player_row(key, keys))
	# A BUTTON, NOT A CARD: it does something, the cards are people. As a card above the list, with another gap than theirs, it looked like a mistake.
	var add_btn: Button = Button.new()
	add_btn.text = "Add a player"
	GameButton.style(add_btn, _ACCENT, ResultCard.HEADER_INK, int(MainGlobals.ui_font_size(21)), true)
	add_btn.focus_mode = Control.FOCUS_NONE
	add_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_btn.custom_minimum_size = Vector2(MainGlobals.ui_font_size(190), MainGlobals.ui_font_size(50))
	add_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_btn.pressed.connect(func() -> void: _show_name(""), CONNECT_DEFERRED)
	_content.add_child(add_btn)

func _player_row(key: String, keys: Array) -> Control:
	var now: bool = key == MainGlobals.user_file_key
	var row: PanelContainer = _row(func() -> void: _let_play(key), now)
	var h: HBoxContainer = row.get_child(0) as HBoxContainer
	h.add_child(_disc(_GLYPH.Kind.ACCOUNT, _PLAYERS.given_name(key).left(1).to_upper()))
	var last: int = _PLAYERS.last_played(key)
	var when: String = "Nothing played yet"
	if last > 0:
		var day: String = ScoreBook._date_text(last)
		when = "Last played " + (day.to_lower() if day in ["Today", "Yesterday"] else "on " + day)
	h.add_child(_words(_PLAYERS.shown_name(key), "Playing now" if now else when, _ACCENT if now else _MUTED))
	var tools: HBoxContainer = HBoxContainer.new()
	tools.add_theme_constant_override("separation", 0 if MainGlobals.is_mobile() else 6)
	tools.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tools.add_child(_tool(_GLYPH.Kind.PENCIL, "Change the name", func() -> void: _show_name(key)))
	tools.add_child(_tool(_GLYPH.Kind.BIN, "Delete this player", func() -> void: _ask_delete(key, keys)))
	h.add_child(tools)
	return row

func _tool(kind: int, what: String, action: Callable) -> Button:
	var b: Button = Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = what
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var d: float = 74.0 if MainGlobals.is_mobile() else 40.0
	b.custom_minimum_size = Vector2(d, d)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	(_GLYPH.new(kind) as Control).call("attach_to", b, d - (14.0 if MainGlobals.is_mobile() else 4.0))
	b.pressed.connect(action, CONNECT_DEFERRED)          # (it may take its own row away)
	return b

func _ask_delete(key: String, keys: Array) -> void:
	var who: String = _PLAYERS.shown_name(key)
	var what: String = "All of %s's scores and levels will be deleted." % who
	if keys.size() < 2:
		what = "All scores and levels will be deleted, and the app starts again as new."
	MainGlobals.game.show_yesno_dlg(self, "Delete %s?" % who, what + " This cannot be undone.",
		"Delete", "Cancel", _delete.bind(key, keys), Callable())

# the one playing now goes too: the next in the list plays instead, or a new first player
func _delete(key: String, keys: Array) -> void:
	if keys.size() < 2:
		MainGlobals.start_over()
		sig_changed.emit()
		_show_players()
		return
	if key == MainGlobals.user_file_key:
		MainGlobals.switch_player(keys[1] if keys[0] == key else keys[0])
		sig_changed.emit()
	_PLAYERS.remove(key)
	_show_players()

func _let_play(key: String) -> void:
	if key != MainGlobals.user_file_key:
		MainGlobals.switch_player(key)
		sig_changed.emit()
	close()

# A row to tap; the one playing now edged in gold. A press that turns into a drag (scrolling) is not a tap.
func _row(action: Callable, chosen: bool) -> PanelContainer:
	var row: PanelContainer = PanelContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var calm: StyleBoxFlat = _row_style(false, chosen)
	var lit: StyleBoxFlat = _row_style(true, chosen)
	row.add_theme_stylebox_override("panel", calm)
	if not MainGlobals.is_mobile():
		row.mouse_entered.connect(func() -> void: row.add_theme_stylebox_override("panel", lit))
		row.mouse_exited.connect(func() -> void: row.add_theme_stylebox_override("panel", calm))
	var press_at: Array = [Vector2.INF]
	row.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var mb: InputEventMouseButton = ev as InputEventMouseButton
			if mb.pressed:
				press_at[0] = mb.global_position
			elif (press_at[0] as Vector2).distance_to(mb.global_position) < 14.0 and Rect2(Vector2.ZERO, row.size).has_point(mb.position):
				press_at[0] = Vector2.INF
				action.call_deferred())
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", int(MainGlobals.ui_font_size(14)))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(h)
	return row

# as the About and help screens' rows, but filled: they stand on boards here, not on a plain ground
static func _row_style(lit: bool, chosen: bool) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.125, 0.150, 0.215, 0.97) if lit else Color(0.075, 0.092, 0.145, 0.95)
	var edge: Color = _ACCENT
	sb.border_color = Color(edge.r, edge.g, edge.b, 0.95 if chosen else (0.55 if lit else 0.24))
	sb.set_border_width_all(2 if chosen else 1)
	sb.set_corner_radius_all(16)
	sb.anti_aliasing = true
	sb.shadow_color = Color(0, 0, 0, 0.42)
	sb.shadow_size = 7
	sb.shadow_offset = Vector2(0, 3)
	sb.content_margin_left = MainGlobals.ui_font_size(14)
	sb.content_margin_right = MainGlobals.ui_font_size(12)
	sb.content_margin_top = MainGlobals.ui_font_size(9)
	sb.content_margin_bottom = MainGlobals.ui_font_size(9)
	return sb

func _disc(kind: int, letter: String) -> Control:
	var g: Control = _GLYPH.new(kind) as Control
	g.set("letter", letter)
	var d: float = MainGlobals.ui_font_size(46)
	g.custom_minimum_size = Vector2(d, d)
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return g

func _words(head: String, under: String, under_color: Color) -> Control:
	var v: VBoxContainer = VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top: Label = ScoreBook._label(head, _TEXT, 21, true)
	top.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(top)
	var line: Label = ScoreBook._label(under, under_color, 14, true)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(line)
	return v

# --- a name ----------------------------------------------------------------------------------------

func _show_name(key: String) -> void:
	_clear("Add a player" if key == "" else "Change the name")
	_editing = key
	_typing = true
	MainGlobals.ignore_keyboard_actions = true
	_field = LineEdit.new()
	_field.max_length = _PLAYERS.MAX_NAME
	_field.text = "" if key == "" else _PLAYERS.given_name(key)
	_field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_field.select_all_on_focus = true
	ScreenBackdrop.style_field(_field, _ACCENT)
	for state: String in ["normal", "focus"]:
		(_field.get_theme_stylebox(state) as StyleBoxFlat).bg_color = Color(0.052, 0.066, 0.112, 0.96)
	MainGlobals.set_font_size(_field, 26)
	_field.custom_minimum_size.y = MainGlobals.ui_font_size(56)
	_field.text_submitted.connect(func(_t: String) -> void: _keep_name())
	_field.text_changed.connect(func(_t: String) -> void: _say(""))
	_content.add_child(_field)
	_message = ScoreBook._label("", _NOTE, 16, true)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(_message)
	_say("")
	var air: Control = Control.new()
	air.custom_minimum_size.y = MainGlobals.ui_font_size(6)
	air.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(air)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", int(MainGlobals.ui_font_size(14)))
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for one: Array in [["Cancel", true, _show_players], ["Add" if key == "" else "Save", false, _keep_name]]:
		var b: Button = Button.new()
		b.text = one[0]
		GameButton.style(b, _ACCENT, ResultCard.HEADER_INK, int(MainGlobals.ui_font_size(22)), one[1])
		b.custom_minimum_size = Vector2(MainGlobals.ui_font_size(150), MainGlobals.ui_font_size(50))
		b.pressed.connect(one[2])
		buttons.add_child(b)
	_content.add_child(buttons)
	_scroll.scroll_vertical = 0
	_field.grab_focus.call_deferred()

# under the field: what was wrong with the name, or what a name is for
func _say(wrong: String) -> void:
	if _message == null:
		return
	_message.text = wrong if wrong != "" else ("Everyone keeps their own scores and levels." if _editing == "" else "Only the name changes. The scores and levels stay.")
	_message.add_theme_color_override("font_color", _WRONG if wrong != "" else _NOTE)

func _keep_name() -> void:
	if _field == null:
		return
	var n: String = _PLAYERS.tidy(_field.text)
	if n == "":
		_say("Type a name first.")
		return
	if _PLAYERS.find(n, _editing) != "":
		_say("There is already a player called %s." % n)
		return
	if _editing == "":
		MainGlobals.switch_player(_PLAYERS.add(n))          # (or the unnamed one who has not played yet, named)
		sig_changed.emit()
		close()
		return
	_PLAYERS.rename(_editing, n)
	sig_changed.emit()
	_show_players()
