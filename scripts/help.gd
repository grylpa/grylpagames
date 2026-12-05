extends CanvasLayer

signal close_help
signal help_key(key)

@onready var grid = %GridContainer

@export var label_scene: PackedScene = load("res://scenes/help_label.tscn")
@export var btn_scene: PackedScene = load("res://scenes/help_button.tscn")
@export var btn_label_scene: PackedScene = load("res://scenes/help_button_label.tscn")

var def_help_text = {
	# "G": "Change Game",
	"I": "Instructions",
	"M": "Main Menu",
	# "T": "Mute/Un-Mute",
	# "H,?": "help",
}

var help_text
var just_closed: bool = false

var _bg: Control = null
var _bg_t: float = 0.0

func _ready():
	grid.columns = 1
	grid.add_theme_constant_override("v_separation", int(MainGlobals.ui_font_size(8)))
	_restyle()

# Same treatment as the main menu (scripts/screen_backdrop.gd), in GREEN — a player who opens help
# should know at a glance that this is not the menu, and green is the hue this screen has always
# had. Since 2026-12-04 the actions are ROWS (see _make_row), not a key legend.
func _restyle() -> void:
	var panel: PanelContainer = $BackgroundPanel
	var photo: TextureRect = $BackgroundPanel/TextureRect
	photo.texture = null
	_bg = ScreenBackdrop.attach(panel)
	if _bg.draw.get_connections().is_empty():
		_bg.draw.connect(func() -> void:
			ScreenBackdrop.draw(_bg, _bg_t, ScreenBackdrop.HELP_TOP, ScreenBackdrop.HELP_BOT,
				ScreenBackdrop.ACCENT, false))
	# The frame keeps its generous 40px radius; it is a pane now rather than an outline on a photo.
	# no frame round the list: each row is its own raised card (the inset is set in set_texts)
	var title: Label = $BackgroundPanel/VBoxContainer/TitleMargin/Title
	ScreenBackdrop.style_title(title, ScreenBackdrop.ACCENT)
	ScreenBackdrop.style_close(_find_close(), ScreenBackdrop.ACCENT)
	set_process(true)

func _process(delta: float) -> void:
	if _bg != null and is_instance_valid(_bg) and _bg.is_visible_in_tree():
		_bg_t += delta
		_bg.queue_redraw()

func set_texts(_help_text, add_def: bool = true):
	help_text = _help_text.duplicate()
	if not MainCfg.single_game:
		def_help_text["G"] = "Change game"

	if add_def:
		help_text.merge(def_help_text)
	for c: Node in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	# Instructions first, the game's own actions next, the menu, and changing game last (evenly spaced: a gap before
	# the last row looked like a mistake).
	var keys: Array = help_text.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return _rank(str(a)) < _rank(str(b)))
	# the list spans the screen with a margin each side, under the title (a fixed width left it off center)
	var host: PanelContainer = grid.get_parent() as PanelContainer
	host.size_flags_horizontal = Control.SIZE_FILL
	var inset: StyleBoxEmpty = StyleBoxEmpty.new()
	inset.content_margin_left = 32.0
	inset.content_margin_right = 32.0
	host.add_theme_stylebox_override("panel", inset)
	grid.size_flags_horizontal = Control.SIZE_FILL
	for key: Variant in keys:
		grid.add_child(_make_row(str(key), help_text[key]))

# THE HELP SCREEN IS A LIST OF ACTIONS (2026-12-04): a row per action you can TAP -- a drawn icon, the
# action's name in the reading face, a line saying what it does, and on a computer its key as a small keycap
# at the right. It was a key legend: neon-yellow letters in the display face, the letters first, nothing
# saying the rows could be tapped.
const ROW_INFO: Dictionary = {
	"I": ["Instructions", "How to play this game"],
	"N": ["", "Start again"],
	"P": ["Pause", "Stop the game for a moment"],
	"F": ["Faster", "Speed the game up"],
	"L": ["Slower", "Slow the game down"],
	"C": ["Clue", "Get a hint"],
	"R": ["Reminder", "See it again"],
	"Z": ["Zoom out", "See the whole board for a moment"],
	"T": ["Sound", "Turn the sound off or on"],
	"M": ["Main menu", "This game's menu: level and settings"],
	"G": ["Change game", "Back to all the games"],
}
const ROW_ORDER: String = "INPFLCRZTMG"

static func _rank(key: String) -> int:
	var i: int = ROW_ORDER.find(key)
	return i if i >= 0 else 50

# A game may pass [name, what it does] for a key whose action is its own (Lights Out's clue lights the board for a
# blink, Moving Cards' shows the next card): a general "Get a hint" left the player guessing what they would get.
func _make_row(key: String, game_value: Variant) -> Control:
	var info: Array = (ROW_INFO.get(key, ["", ""]) as Array).duplicate()
	var game_text: String = str(game_value)
	if game_value is Array and (game_value as Array).size() >= 2:
		info = [str(game_value[0]), str(game_value[1])]
		game_text = str(game_value[0])
	var title: String = str(info[0])
	if title == "":
		# the game's own words ("New game", "New session"), its capitals tidied ("sLower" marked the key)
		title = game_text.substr(0, 1).to_upper() + game_text.substr(1).to_lower()
	var row: PanelContainer = PanelContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var calm: StyleBoxFlat = _row_style(false)
	var lit: StyleBoxFlat = _row_style(true)
	row.add_theme_stylebox_override("panel", calm)
	row.mouse_entered.connect(func() -> void: row.add_theme_stylebox_override("panel", lit))
	row.mouse_exited.connect(func() -> void: row.add_theme_stylebox_override("panel", calm))
	row.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT \
				and not (ev as InputEventMouseButton).pressed \
				and Rect2(Vector2.ZERO, row.size).has_point((ev as InputEventMouseButton).position):
			_on_button_pressed(key))
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", int(MainGlobals.ui_font_size(14)))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon: HelpIcon = HelpIcon.new()
	icon.kind = key
	var isz: float = MainGlobals.ui_font_size(42)
	icon.custom_minimum_size = Vector2(isz, isz)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(icon)
	var words: VBoxContainer = VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", 0)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_child(_row_label(title, ResultCard.TEXT, 20))
	var desc: String = str(info[1])
	if desc != "":
		words.add_child(_row_label(desc, ResultCard.MUTED, 14))
	h.add_child(words)
	if not MainGlobals.is_mobile():
		# a real KEYCAP: a light face with a deeper lip under it, the letter dark and bold on it (a faint
		# outline of a key was "almost invisible")
		var cap: Label = _row_label(key, Color(0.13, 0.12, 0.10), 17)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cap.custom_minimum_size = Vector2(MainGlobals.ui_font_size(34), MainGlobals.ui_font_size(32))
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var ks: StyleBoxFlat = StyleBoxFlat.new()
		ks.bg_color = Color(0.86, 0.84, 0.78)
		ks.border_color = Color(0.55, 0.52, 0.45)
		ks.border_width_bottom = 4
		ks.set_corner_radius_all(7)
		ks.anti_aliasing = true
		ks.shadow_color = Color(0, 0, 0, 0.35)
		ks.shadow_size = 3
		ks.shadow_offset = Vector2(0, 2)
		cap.add_theme_stylebox_override("normal", ks)
		h.add_child(cap)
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
	sb.content_margin_right = MainGlobals.ui_font_size(14)
	sb.content_margin_top = MainGlobals.ui_font_size(10)
	sb.content_margin_bottom = MainGlobals.ui_font_size(10)
	return sb

static func _row_label(text: String, color: Color, desktop_size: int) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_override("font", MainGlobals.get_text_font())
	MainGlobals.set_font_size(l, desktop_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# An action's icon: a dark disc with an accent hairline ring (the close X's own look) and a small drawing in the
# accent -- an "i", a restart arrow, a menu, a grid of games, pause bars, fast forward, a snail, a bulb, an eye, a
# lens, a speaker.
class HelpIcon extends Control:
	var kind: String = ""

	func _draw() -> void:
		var ink: Color = ScreenBackdrop.ACCENT
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.5 - 1.5
		draw_circle(c + Vector2(0, 1.5), r + 0.5, Color(0, 0, 0, 0.25), true, -1.0, true)
		draw_circle(c, r, Color(0.07, 0.11, 0.10, 0.9), true, -1.0, true)
		draw_arc(c, r - 1.5, PI * 1.08, PI * 1.92, 24, Color(1, 1, 1, 0.07), 2.0, true)
		draw_arc(c, r, 0.0, TAU, 48, Color(ink.r, ink.g, ink.b, 0.5), 1.5, true)
		var u: float = r * 0.56          # the drawing's half-size
		var w: float = maxf(2.0, r * 0.13)
		match kind:
			"I":
				draw_circle(c + Vector2(0, -u * 0.72), w * 0.75, ink, true, -1.0, true)
				_stroke(c + Vector2(0, -u * 0.22), c + Vector2(0, u * 0.78), ink, w)
			"N":
				# a restart arrow: a circle open at the top, its head at the upper left pointing on round (clockwise)
				var rr: float = u * 0.70
				var a0: float = -PI * 0.5 + 0.75
				var a1: float = -PI * 0.5 + TAU - 0.62
				draw_arc(c, rr, a0, a1, 40, ink, w, true)
				var p_end: Vector2 = c + Vector2(cos(a1), sin(a1)) * rr
				var tang: Vector2 = Vector2(-sin(a1), cos(a1))
				var rad: Vector2 = Vector2(cos(a1), sin(a1))
				_tri(p_end + tang * w * 2.0, p_end - tang * w * 0.3 + rad * w * 1.6, p_end - tang * w * 0.3 - rad * w * 1.6, ink, w)
			"M":
				for k: int in 3:
					var y: float = (float(k) - 1.0) * u * 0.62
					_stroke(c + Vector2(-u * 0.78, y), c + Vector2(u * 0.78, y), ink, w)
			"G":
				# four solid tiles: all the games
				var q: float = u * 0.74
				for p: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
					var cc: Vector2 = c + p * q * 0.62
					_tile(Rect2(cc - Vector2(q, q) * 0.5, Vector2(q, q)), ink)
			"P":
				_stroke(c + Vector2(-u * 0.32, -u * 0.62), c + Vector2(-u * 0.32, u * 0.62), ink, w * 1.3)
				_stroke(c + Vector2(u * 0.32, -u * 0.62), c + Vector2(u * 0.32, u * 0.62), ink, w * 1.3)
			"F":
				# fast forward: two arrowheads, one on the other's heels
				var hh: float = u * 0.58
				for k3: int in 2:
					var x0: float = -u * 0.78 + float(k3) * u * 0.74
					_tri(c + Vector2(x0 + u * 0.80, 0), c + Vector2(x0, -hh), c + Vector2(x0, hh), ink, w * 0.6)
			"L":
				# a snail: a spiral shell on a long low body, its feelers up
				u *= 1.12
				var foot_y: float = u * 0.58
				_stroke(c + Vector2(-u * 0.95, foot_y), c + Vector2(u * 0.62, foot_y), ink, w * 1.15)
				_stroke(c + Vector2(u * 0.55, foot_y), c + Vector2(u * 0.70, u * 0.12), ink, w * 1.15)
				_stroke(c + Vector2(u * 0.70, u * 0.12), c + Vector2(u * 0.60, -u * 0.36), ink, w * 0.6)
				_stroke(c + Vector2(u * 0.70, u * 0.12), c + Vector2(u * 0.95, -u * 0.28), ink, w * 0.6)
				draw_circle(c + Vector2(u * 0.60, -u * 0.36), w * 0.55, ink, true, -1.0, true)
				draw_circle(c + Vector2(u * 0.95, -u * 0.28), w * 0.55, ink, true, -1.0, true)
				var sc: Vector2 = c + Vector2(-u * 0.22, u * 0.02)
				var sr: float = u * 0.54
				draw_arc(sc, sr, 0.0, TAU, 40, ink, w, true)
				var sp: PackedVector2Array = PackedVector2Array()
				for k4: int in 41:
					var f4: float = float(k4) / 40.0
					var ang4: float = PI * 0.5 - f4 * TAU * 1.35
					sp.append(sc + Vector2(cos(ang4), sin(ang4)) * sr * (1.0 - f4 * 0.86))
				draw_polyline(sp, ink, w * 0.7, true)
			"C":
				# a light bulb with a glow of rays over it
				var bc: Vector2 = c + Vector2(0, -u * 0.20)
				var br: float = u * 0.50
				var open: float = 0.62
				draw_arc(bc, br, PI * 0.5 + open, PI * 2.5 - open, 32, ink, w, true)
				var lft: Vector2 = bc + Vector2(cos(PI * 0.5 + open), sin(PI * 0.5 + open)) * br
				var rgt: Vector2 = bc + Vector2(cos(PI * 0.5 - open), sin(PI * 0.5 - open)) * br
				_stroke(lft, c + Vector2(-u * 0.20, u * 0.48), ink, w)
				_stroke(rgt, c + Vector2(u * 0.20, u * 0.48), ink, w)
				_stroke(c + Vector2(-u * 0.24, u * 0.52), c + Vector2(u * 0.24, u * 0.52), ink, w)
				_stroke(c + Vector2(-u * 0.14, u * 0.78), c + Vector2(u * 0.14, u * 0.78), ink, w)
				for k5: int in 3:
					var ang5: float = -PI * 0.5 + (float(k5) - 1.0) * 0.85
					var dv: Vector2 = Vector2(cos(ang5), sin(ang5))
					_stroke(bc + dv * br * 1.42, bc + dv * br * 1.80, ink, w * 0.7)
			"R":
				# an eye: an almond, the iris a ring, the pupil dark-ringed
				var top: PackedVector2Array = PackedVector2Array()
				var bot: PackedVector2Array = PackedVector2Array()
				for k2: int in 25:
					var xf: float = float(k2) / 24.0 * 2.0 - 1.0
					var yy: float = u * 0.52 * (1.0 - xf * xf)
					top.append(c + Vector2(xf * u * 0.95, -yy))
					bot.append(c + Vector2(xf * u * 0.95, yy))
				draw_polyline(top, ink, w, true)
				draw_polyline(bot, ink, w, true)
				draw_arc(c, u * 0.30, 0.0, TAU, 28, ink, w * 0.8, true)
				draw_circle(c, u * 0.13, ink, true, -1.0, true)
			"Z":
				var lc: Vector2 = c + Vector2(-u * 0.18, -u * 0.18)
				draw_arc(lc, u * 0.58, 0.0, TAU, 32, ink, w, true)
				_stroke(lc + Vector2(u, u) * 0.40, c + Vector2(u, u) * 0.72, ink, w * 1.2)
				_stroke(lc + Vector2(-u * 0.24, 0), lc + Vector2(u * 0.24, 0), ink, w * 0.75)
			"T":
				draw_colored_polygon(PackedVector2Array([c + Vector2(-u * 0.85, -u * 0.3), c + Vector2(-u * 0.45, -u * 0.3),
					c + Vector2(-u * 0.05, -u * 0.7), c + Vector2(-u * 0.05, u * 0.7), c + Vector2(-u * 0.45, u * 0.3),
					c + Vector2(-u * 0.85, u * 0.3)]), ink)
				draw_arc(c + Vector2(-u * 0.05, 0), u * 0.45, -PI * 0.3, PI * 0.3, 12, ink, w * 0.8, true)
				draw_arc(c + Vector2(-u * 0.05, 0), u * 0.8, -PI * 0.3, PI * 0.3, 16, ink, w * 0.8, true)
			_:
				var f: Font = MainGlobals.get_text_font()
				var fs: int = int(r)
				var tw: float = f.get_string_size(kind, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				draw_string(f, c + Vector2(-tw * 0.5, f.get_ascent(fs) * 0.5 - 1.0), kind, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)

	# a round-ended stroke drawn as one capsule shape (a line with dots on its ends showed knobs)
	func _stroke(a: Vector2, b: Vector2, col: Color, w: float) -> void:
		var d: Vector2 = b - a
		var ang: float = d.angle() if d.length() > 0.001 else 0.0
		var hw: float = w * 0.5
		var pts: PackedVector2Array = PackedVector2Array()
		for k: int in 9:
			var t: float = ang + PI * 0.5 - PI * float(k) / 8.0
			pts.append(b + Vector2(cos(t), sin(t)) * hw)
		for k: int in 9:
			var t: float = ang - PI * 0.5 - PI * float(k) / 8.0
			pts.append(a + Vector2(cos(t), sin(t)) * hw)
		draw_colored_polygon(pts, col)
		pts.append(pts[0])
		draw_polyline(pts, col, 1.0, true)

	# a filled triangle with softly rounded corners
	func _tri(a: Vector2, b: Vector2, d: Vector2, col: Color, w: float) -> void:
		draw_colored_polygon(PackedVector2Array([a, b, d]), col)
		draw_polyline(PackedVector2Array([a, b, d, a]), col, maxf(1.0, w * 0.5), true)

	func _tile(rc: Rect2, col: Color) -> void:
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = col
		sb.set_corner_radius_all(int(rc.size.x * 0.28))
		sb.anti_aliasing = true
		draw_style_box(sb, rc)

func _on_close_button_pressed() -> void:
	just_closed = true
	hide()
	close_help.emit()

func sim_action(act):
	MainGlobals.sim_action(act)
	# var e = InputEventAction.new()
	# e.action = act
	# e.pressed = true
	# Input.parse_input_event(e)

	# # e = InputEventAction.new()
	# # e.action = act
	# # e.pressed = false
	# # Input.parse_input_event(e)
	
func _on_button_pressed(key):
	help_key.emit(key)
	_on_close_button_pressed()
	match key:
		"G": 
			if not MainCfg.single_game:
				sim_action("change game")
			# MainGlobals.sig_stop_active_game.emit()	
		"N":
			sim_action("new_board")
		"M":
			sim_action("mainmenu")
		"P":
			sim_action("pause")
		"F":
			sim_action("faster")
		"L":
			sim_action("slower")
		"C":
			sim_action("clue")
		"R":
			sim_action("reminder")
		"Z":
			sim_action("zoom")
		"T":
			sim_action("mute")
		"I":
			sim_action("instructions")
		# "H,?":
		# 	_on_close_button_pressed()
		# "H":
		# 	_on_close_button_pressed()
		# "?":
		# 	_on_close_button_pressed()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_I:
			sim_action("instructions")

func is_just_closed():
	var j = just_closed
	just_closed = false
	return j

func _on_x_close_scene_button_pressed() -> void:
	_on_close_button_pressed()

func _on_visibility_changed() -> void:
	# NEVER OVER A CARD. The help screen and the game's cards (game_popup) share a layer: with both up,
	# the card is DRAWN on top, but the help screen takes the touches -- a card whose button does
	# nothing. The hamburger opens this screen, and pressing it while a round card was up stuck
	# Lighthouse's game. A card is the thing to answer first; help works again once it is closed.
	#
	# Hidden on the NEXT frame, not here: hiding from inside this signal, while show() is still
	# propagating, left the screen invisible but still catching every touch.
	if visible and MainGlobals.is_screen_visible("game_popup"):
		_refuse.call_deferred()
		return
	MainGlobals.set_visible("help",visible)

func _refuse() -> void:
	hide()
	MainGlobals.set_visible("help", false)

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
