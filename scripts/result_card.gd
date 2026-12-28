extends RefCounted
class_name ResultCard

# The card behind BOTH end-of-thing dialogs: the level summary (`scripts/level_done_popup.gd`) and
# the between-rounds / pre-level popup (`scripts/game_popup.gd`).
#
# They were two copies of one scene — the same tree, the same script, the same 60px translucent
# border, both tiled with a GRASS texture out of a game's own art folder (matchws/art/, for the
# game most likely to be cut). A player sees them back to back: finish a level, read the summary,
# and the next dialog has to look like it belongs to the same app. Two copies guarantee it stops
# being true the moment one of them is touched, which is exactly what happened.
#
# Everything is built in code because the body is free text whose SHAPE varies per game, and the
# rows have to be created from whatever arrives.
#
# Body conventions, for anyone writing one of these strings:
#   "Label: value"  a FACT. Consecutive facts become one table — as wide as its widest row, no
#                   wider, centered, labels left and values right, a hairline between each pair.
#                   A blank line between two facts is ignored, so `text` + `text_add` still make
#                   one table. COL_GAP sets the space between the two columns.
#   anything else   prose. It wraps to the card, so write sentences and do not hand-break lines.
#                   Keep colons out of a sentence (see stat_split).

const ACCENT: Color = Color(0.976, 0.792, 0.353)   # an outcome: a level summary, a round won
const BRIEF: Color = Color(0.478, 0.749, 0.902)    # a briefing: what THIS level is about to be
const ALERT: Color = Color(0.949, 0.478, 0.353)    # a round lost
const HEADER_INK: Color = Color(0.153, 0.118, 0.043)
const CARD_BG: Color = Color(0.098, 0.118, 0.176, 0.99)
const CARD_EDGE: Color = Color(1.0, 1.0, 1.0, 0.10)
const TEXT: Color = Color(0.929, 0.941, 0.969)
const MUTED: Color = Color(0.929, 0.941, 0.969, 0.60)
const RULE: Color = Color(1.0, 1.0, 1.0, 0.07)
# Clear air between a label and its number. The table is sized from its widest row, so this gap IS
# the table's breathing room — there is no slack anywhere else to provide it.
const COL_GAP: int = 44
const COL_GAP_DESKTOP: int = 34

# Type sizes, phone first. The old dialogs these replaced set 40 for a title and 60 for a button on
# mobile; the first version of this card used 34 and 30, which is a step DOWN on the device where
# the text is furthest from your eyes and the target is a thumb. Every size here is one place, so
# the whole family moves together.
const TITLE_SIZE: int = 46
const TITLE_SIZE_DESKTOP: int = 27
const PROSE_SIZE: int = 32
const PROSE_SIZE_DESKTOP: int = 20
const LABEL_SIZE: int = 30
const LABEL_SIZE_DESKTOP: int = 20
const VALUE_SIZE: int = 32
const VALUE_SIZE_DESKTOP: int = 22
const BUTTON_SIZE: int = 46
const BUTTON_SIZE_DESKTOP: int = 23

# A briefing ("Level 3"), a congratulation ("Well done!") and a loss ("Oh no!") arrive through the
# same call and used to look identical — same gold, same word on the button. They are three
# different moments: one says what is ABOUT to happen, two say what just did.
#
# The tone is read off the title because the title is all the ~10 callers pass, and across the
# whole project it is only ever one of two shapes: "Level %d" for a briefing, or an outcome
# ("Well done!", "Oh no!", "Time's up!"). Anything unrecognized is treated as a briefing, which is
# the safe end: a neutral panel and a "Start" button in front of a level that is about to begin.
enum Tone {BRIEFING, WIN, LOSS}

const LOSS_TITLES: Array = ["oh no", "time's up", "game over", "failed"]
const WIN_TITLES: Array = ["well done", "complete", "nice", "excellent"]

static func tone_for(title: String) -> Tone:
	var low: String = title.to_lower()
	for word in LOSS_TITLES:
		if low.contains(word):
			return Tone.LOSS
	for word in WIN_TITLES:
		if low.contains(word):
			return Tone.WIN
	return Tone.BRIEFING

static func accent_for(title: String) -> Color:
	match tone_for(title):
		Tone.LOSS:
			return ALERT
		Tone.WIN:
			return ACCENT
	return BRIEF

static func has_badge(title: String) -> bool:
	return tone_for(title) == Tone.WIN

# A briefing has not happened yet, so there is nothing to continue.
static func button_for(title: String) -> String:
	return "Start" if tone_for(title) == Tone.BRIEFING else "Continue"

# Builds the whole dialog into `host` and hands back the parts the caller fills in.
# `glyph` picks the emblem's sign (see Emblem); "" reads it off the accent: gold a check, the alert color a
# "try again" arrow, the briefing blue the level's number from the title.
static func build(host: CanvasLayer, accent: Color, badge: bool, button_text: String,
		on_close: Callable, glyph: String = "") -> Dictionary:
	if glyph == "":
		glyph = "check" if accent == ACCENT or badge else ("retry" if accent == ALERT else "number")
	var parts: Dictionary = _shell(host, accent, glyph, on_close)
	parts["foot"].add_child(_button(button_text, accent, bool(parts["mobile"]), on_close))
	return parts

# A confirmation: the same card, two buttons. The SAFE choice is the filled one on the right, where
# the thumb already is; the one that loses something is a ghost button, present but not inviting.
static func build_confirm(host: CanvasLayer, ok_text: String, cancel_text: String,
		on_ok: Callable, on_cancel: Callable) -> Dictionary:
	# A tap outside means "no". Canceling is what a stray tap should do when the other option
	# throws away a game in progress.
	# OPAQUE, not a card floating over the game. This dialog is reachable mid-play, and a
	# see-through one would be a free pause: hold the board still, study it through the scrim,
	# then cancel. The old dialog was a full-screen window for exactly that reason.
	var parts: Dictionary = _shell(host, ALERT, "alert", on_cancel, true)
	var mob: bool = bool(parts["mobile"])
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	parts["foot"].add_child(row)
	# Cancel LEFT, confirm RIGHT — where they have always been. Muscle memory on a dialog that
	# throws away a game in progress is not something to redesign. They are told apart by weight
	# instead: the safe one is filled, the one that loses your progress is a ghost.
	var safe: Button = _button(cancel_text, ACCENT, mob, on_cancel)
	safe.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(safe)
	var danger: Button = _button(ok_text, ALERT, mob, on_ok, true)
	danger.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(danger)
	return parts

# A friendly QUESTION, nothing lost either way (the menu's "First time?", 2026-11-22): the card over a see-through
# scrim (it is asked from a menu, nothing is in play), the suggested answer filled and the other a ghost of the same
# color, and a tap outside only closes it (`on_close`).
static func build_choice(host: CanvasLayer, accent: Color, suggested_text: String, other_text: String,
		on_suggested: Callable, on_other: Callable, on_close: Callable) -> Dictionary:
	var parts: Dictionary = _shell(host, accent, "question", on_close)
	var mob: bool = bool(parts["mobile"])
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	parts["foot"].add_child(row)
	var sug: Button = _button(suggested_text, accent, mob, on_suggested)
	sug.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sug)
	var oth: Button = _button(other_text, accent, mob, on_other, true)
	oth.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(oth)
	return parts

# THE CARD (2026-12-11, the author chose it from previews; it was a flat navy panel under a flat colored header band,
# while the stats, Progress, About and help screens had moved on): a LIT card -- deep soft shadow, the body lighter
# toward its top, a fine grain, a bevel, a gold hairline inset -- with an EMBLEM sitting on its top edge (the chooser
# buttons' family: a lit dark disc, a ring and a glyph in the card's tone), the title under it in the tone, in the
# display face, over a rule that fades out to both sides. Buttons are lit pills (CardButton); a count with a limit
# gets a bar (FactBar).
static func _shell(host: CanvasLayer, accent: Color, glyph: String, on_close: Callable,
		opaque: bool = false) -> Dictionary:
	var mob: bool = MainGlobals.is_mobile()
	# Wider on a phone. The card was capped at 560 on a 680 screen, which left 120px of scrim doing
	# nothing while two buttons fought over the room inside it.
	var card_w: float = minf(620.0, float(MainGlobals.screen_size.x) * 0.92) if mob \
		else minf(520.0, float(MainGlobals.screen_size.x) * 0.82)

	var scrim: ColorRect = ColorRect.new()
	scrim.color = Color(0.043, 0.055, 0.086, 1.0) if opaque else Color(0.0, 0.0, 0.0, 0.62)
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.gui_input.connect(func(event: InputEvent) -> void:
		if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
				or (event is InputEventScreenTouch and event.pressed):
			on_close.call()
			host.get_viewport().set_input_as_handled())
	host.add_child(scrim)
	if opaque:
		# covered, but by the app's own backdrop (the menu's gradient and glow), not a flat fill
		var bg: Control = Control.new()
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.draw.connect(func() -> void:
			ScreenBackdrop.draw(bg, 0.0, ScreenBackdrop.MENU_TOP, ScreenBackdrop.MENU_BOT, accent, false))
		scrim.add_child(bg)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrim.add_child(center)

	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	card.custom_minimum_size = Vector2(card_w, 0.0)
	# The card swallows its own taps, so only a tap OUTSIDE it (or the button) dismisses — a
	# mis-tap while reading the numbers used to close the screen the player was reading.
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.draw.connect(func() -> void: _draw_card(card, accent))
	center.add_child(card)

	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	card.add_child(col)

	var title_label: Label = _header(col, accent, glyph, card_w, mob)

	var body: MarginContainer = MarginContainer.new()
	body.add_theme_constant_override("margin_left", 26 if mob else 22)
	body.add_theme_constant_override("margin_right", 26 if mob else 22)
	body.add_theme_constant_override("margin_top", MainGlobals.ui_font_size(12))
	body.add_theme_constant_override("margin_bottom", 8)
	col.add_child(body)

	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 2)
	body.add_child(rows)

	var foot: MarginContainer = MarginContainer.new()
	foot.add_theme_constant_override("margin_left", MainGlobals.ui_font_size(22))
	foot.add_theme_constant_override("margin_right", MainGlobals.ui_font_size(22))
	foot.add_theme_constant_override("margin_top", MainGlobals.ui_font_size(16))
	foot.add_theme_constant_override("margin_bottom", MainGlobals.ui_font_size(22))
	col.add_child(foot)

	_enter(host, scrim, card)
	return {"title": title_label, "rows": rows, "card": card, "foot": foot,
		"width": card_w, "mobile": mob}

const BODY_TOP: Color = Color(0.165, 0.188, 0.247)
const BODY_BOT: Color = Color(0.090, 0.106, 0.149)
static var _grain: Texture2D = null

# a fine grain for the card's face, made once: brushed streaks a little mottled, and a few specks
static func _grain_tex() -> Texture2D:
	if _grain != null:
		return _grain
	var n: FastNoiseLite = FastNoiseLite.new()
	n.seed = 7
	n.frequency = 0.08
	var img: Image = Image.create(128, 128, false, Image.FORMAT_RGBA8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 3
	for y in 128:
		for x in 128:
			var v: float = 0.5 + 0.5 * n.get_noise_2d(float(x), float(y) * 0.35)
			var a: float = 0.05 * v + (0.05 if rng.randf() > 0.985 else 0.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_grain = ImageTexture.create_from_image(img)
	return _grain

static func _rr(ci: CanvasItem, rect: Rect2, radius: float, color: Color) -> void:
	ScoreBook._rr(ci, rect, radius, color)

static func _draw_card(card: Control, accent: Color) -> void:
	var cr: Rect2 = Rect2(Vector2.ZERO, card.size)
	if cr.size.x < 8.0 or cr.size.y < 8.0:
		return
	var u: float = MainGlobals.ui_font_size(10) / 10.0
	var rad: float = 20.0 * u
	# a soft deep shadow, the body lit from above, the grain, the tone's glow from the top
	for k in 10:
		var gk: float = float(k) * 3.0 * u
		_rr(card, Rect2(cr.position + Vector2(-gk, -gk * 0.5 + 12.0 * u), cr.size + Vector2(gk * 2.0, gk * 1.5)), rad + gk, Color(0, 0, 0, 0.07))
	_rr(card, cr, rad, BODY_BOT)
	for k in 18:
		var hh: float = cr.size.y * (1.0 - float(k) / 18.0)
		_rr(card, Rect2(cr.position, Vector2(cr.size.x, maxf(hh, rad * 2.0))), rad, Color(BODY_TOP, 0.10))
	card.draw_texture_rect(_grain_tex(), Rect2(cr.position + Vector2(rad * 0.3, rad * 0.3), cr.size - Vector2(rad * 0.6, rad * 0.6)), true)
	# the tone's glow from the top edge: the lower half of the app's soft round glow (stacked arcs showed bands)
	var glow: Texture2D = MainGlobals.menu_glow_texture()
	if glow != null:
		var gw: float = cr.size.x - rad
		var gs: Vector2 = glow.get_size()
		card.draw_texture_rect_region(glow, Rect2(rad * 0.5, 0.0, gw, minf(gw * 0.42, cr.size.y)),
			Rect2(0.0, gs.y * 0.5, gs.x, gs.y * 0.5), Color(accent, 0.16))
	# a bevel (a light top edge, a dark lower one) and a gold hairline set in from the edge
	_lit_outline(card, cr, rad, Color(1, 1, 1, 0.16), Color(0, 0, 0, 0.45), 1.5)
	_lit_outline(card, cr.grow(-6.0 * u), rad - 6.0 * u, Color(ACCENT, 0.30), Color(ACCENT, 0.16), 1.0)

# a rounded outline lit from above: its upper part in `top`, fading to `bot` below
# ONE LINE WITH ITS COLORS IN IT (2026-12-28, the author: "the circular sides look jagged"): it was a see-through line for every piece of the
# curve, and where two met they were seen twice -- a row of beads round every pill.
static func _lit_outline(ci: CanvasItem, r: Rect2, rad: float, top: Color, bot: Color, w: float) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	var add: Callable = func(p: Vector2) -> void:
		if not pts.is_empty() and pts[pts.size() - 1].distance_squared_to(p) < 0.01:
			return
		pts.append(p)
		colors.append(top.lerp(bot, smoothstep(0.25, 0.75, clampf((p.y - r.position.y) / maxf(r.size.y, 1.0), 0.0, 1.0))))
	var corners: Array = [[Vector2(r.end.x - rad, r.position.y + rad), PI * 1.5], [r.end - Vector2(rad, rad), 0.0],
		[Vector2(r.position.x + rad, r.end.y - rad), PI * 0.5], [r.position + Vector2(rad, rad), PI]]
	var steps: int = clampi(int(rad * 0.55), 8, 28)
	var start: Vector2 = Vector2(r.position.x + r.size.x * 0.5, r.position.y)         # (it closes on a straight stretch)
	add.call(start)
	for q in corners.size():
		for k in steps + 1:
			var a: float = float(corners[q][1]) + PI * 0.5 * float(k) / float(steps)
			add.call((corners[q][0] as Vector2) + Vector2(cos(a), sin(a)) * rad)
		if q == 0 or q == 2:
			# down (or up) a straight side the color goes on changing
			var from: Vector2 = pts[pts.size() - 1]
			for k in range(1, 7):
				add.call(Vector2(from.x, lerpf(from.y, r.end.y - rad if q == 0 else r.position.y + rad, float(k) / 7.0)))
	add.call(start)
	ci.draw_polyline_colors(pts, colors, w, true)

static func _header(parent: Control, accent: Color, glyph: String, card_w: float, _mob: bool) -> Label:
	var u: float = MainGlobals.ui_font_size(10) / 10.0
	var emblem: Emblem = Emblem.new()
	emblem.tone = accent
	emblem.glyph = glyph
	emblem.r = 34.0 * u
	emblem.custom_minimum_size = Vector2(0.0, emblem.r + 12.0 * u)
	parent.add_child(emblem)

	var title_label: Label = Label.new()
	# the display face (the theme's), in the tone, a soft dark shadow under it
	MainGlobals.set_font_size(title_label, TITLE_SIZE_DESKTOP)
	title_label.add_theme_color_override("font_color", accent)
	title_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	title_label.add_theme_constant_override("shadow_offset_x", 0)
	title_label.add_theme_constant_override("shadow_offset_y", 2)
	# An autowrapping Label with nothing constraining its width wraps at effectively ZERO — one
	# character per line — and then reports THAT as its minimum height. Autowrap still has to be on, or
	# a long title reports its full width as a minimum and pushes the card off the screen.
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.custom_minimum_size = Vector2(card_w - 64.0, 0.0)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	parent.add_child(title_label)
	emblem.title = title_label

	# a rule under the title, fading out to both sides, a small lit dot in its center
	var rule: Control = Control.new()
	rule.custom_minimum_size = Vector2(0.0, 18.0 * u)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.draw.connect(func() -> void:
		var c: Vector2 = Vector2(rule.size.x * 0.5, rule.size.y * 0.62)
		var half: float = card_w * 0.30
		var n: int = 30
		for i in n:
			var t0: float = float(i) / float(n)
			var t1: float = float(i + 1) / float(n)
			var col: Color = Color(accent, 0.55 * (1.0 - t0))
			rule.draw_line(c + Vector2(8.0 * u + half * t0, 0), c + Vector2(8.0 * u + half * t1, 0), col, 1.5, true)
			rule.draw_line(c - Vector2(8.0 * u + half * t0, 0), c - Vector2(8.0 * u + half * t1, 0), col, 1.5, true)
		rule.draw_circle(c, 6.0 * u, Color(accent, 0.18), true, -1.0, true)
		rule.draw_circle(c, 3.0 * u, accent, true, -1.0, true))
	parent.add_child(rule)
	return title_label

static func _button(label: String, accent: Color, _mob: bool, on_close: Callable,
		ghost: bool = false) -> Button:
	var btn: CardButton = CardButton.new()
	btn.tone = accent
	btn.ghost = ghost
	btn.text = label
	btn.add_theme_font_override("font", MainGlobals.get_text_font())
	MainGlobals.set_font_size(btn, BUTTON_SIZE_DESKTOP)
	# the button draws its own face and words (CardButton._draw); its own are made invisible but still size it
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		btn.add_theme_color_override(state, Color(0, 0, 0, 0))
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed", "disabled"]:
		var sb: StyleBoxEmpty = StyleBoxEmpty.new()
		sb.content_margin_left = 24.0
		sb.content_margin_right = 24.0
		btn.add_theme_stylebox_override(state, sb)
	btn.custom_minimum_size = Vector2(0.0, float(MainGlobals.ui_font_size(BUTTON_SIZE_DESKTOP)) * 2.25)
	btn.pressed.connect(func() -> void: on_close.call())
	return btn

# THE EMBLEM: a lit dark disc ON the card's top edge (half of it above), a ring in the tone, a glyph drawn in the tone:
# the level's number (a briefing; "i" when the title has none), a check (passed, won), a curved arrow (not passed:
# try again), "!" (a confirmation), "?" (a question). The number is read off the title, which callers set after the
# card is built.
class Emblem extends Control:
	var tone: Color = Color.WHITE
	var glyph: String = "number"
	var r: float = 34.0
	var title: Label = null
	var _shown: String = ""

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_delta: float) -> void:
		if title != null and is_instance_valid(title) and title.text != _shown:
			_shown = title.text
			queue_redraw()

	func _draw() -> void:
		var c: Vector2 = Vector2(size.x * 0.5, 0.0)
		var u: float = r / 34.0
		for k in 6:
			draw_circle(c + Vector2(0, 4.0 * u), r + (2.0 + 2.0 * float(k)) * u, Color(0, 0, 0, 0.06), true, -1.0, true)
		draw_circle(c, r + 3.0 * u, tone.darkened(0.45), true, -1.0, true)
		draw_circle(c, r + 1.5 * u, tone, true, -1.0, true)
		draw_circle(c, r - 2.0 * u, Color(0.10, 0.12, 0.17), true, -1.0, true)
		for k in 10:
			draw_circle(c - Vector2(0, r * 0.30 * float(k) / 10.0), (r - 2.0 * u) * (1.0 - float(k) * 0.07), Color(0.26, 0.29, 0.38, 0.07), true, -1.0, true)
		draw_arc(c, r - 2.0 * u, PI * 1.1, PI * 1.9, 24, Color(1, 1, 1, 0.14), 2.0, true)
		draw_arc(c, r + 1.5 * u, PI * 1.15, PI * 1.85, 24, Color(1, 1, 1, 0.45), 1.5, true)
		var w: float = maxf(3.0, r * 0.14)
		match glyph:
			"check":
				var a: Vector2 = c + Vector2(-r * 0.30, r * 0.01)
				var b: Vector2 = c + Vector2(-r * 0.07, r * 0.24)
				var e: Vector2 = c + Vector2(r * 0.32, -r * 0.25)
				draw_line(a, b, tone, w, true)
				draw_line(b, e, tone, w, true)
				for p: Vector2 in [a, b, e]:
					draw_circle(p, w * 0.5, tone, true, -1.0, true)
			"retry":
				draw_arc(c, r * 0.42, PI * 0.15, PI * 1.65, 32, tone, w * 0.95, true)
				var tip: Vector2 = c + Vector2(cos(PI * 0.15), sin(PI * 0.15)) * r * 0.42
				var d: Vector2 = Vector2(cos(PI * 0.65), sin(PI * 0.65))
				var nrm: Vector2 = Vector2(-d.y, d.x)
				draw_colored_polygon(PackedVector2Array([tip - d * r * 0.26, tip + nrm * r * 0.20, tip - nrm * r * 0.20]), tone)
			"alert":
				var w2: float = maxf(3.0, r * 0.16)
				draw_line(c + Vector2(0, -r * 0.42), c + Vector2(0, r * 0.12), tone, w2, true)
				for p: Vector2 in [c + Vector2(0, -r * 0.42), c + Vector2(0, r * 0.12)]:
					draw_circle(p, w2 * 0.5, tone, true, -1.0, true)
				draw_circle(c + Vector2(0, r * 0.40), w2 * 0.62, tone, true, -1.0, true)
			_:
				var txt: String = "?" if glyph == "question" else _number()
				var font: Font = get_theme_default_font()
				var fs: int = int(r * (1.15 if txt.length() <= 1 else (0.85 if txt.length() == 2 else 0.62)))
				var tw: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var asc: float = font.get_ascent(fs)
				draw_string(font, c + Vector2(-tw * 0.5, asc * 0.36 + 1.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tone)

	# the first whole number in the title ("Level 3" -> "3"), or "i"
	func _number() -> String:
		var t: String = _shown
		var out: String = ""
		for ch in t:
			if ch >= "0" and ch <= "9":
				out += ch
			elif out != "":
				break
		return out if out != "" else "i"

# A BUTTON lit from above: a dark rim, the tone lighter toward its top, a sheen, a shadow under it; brighter under the
# pointer, sunk when pressed. A GHOST (the choice that loses something, or the second answer) is a dark pill ringed in
# the tone, its words in the tone.
class CardButton extends Button:
	var tone: Color = Color.WHITE
	var ghost: bool = false

	func _draw() -> void:
		# the face AND the words are drawn here from the button's own draw state, so they can never part (GameButton's
		# header: a drawn face that followed button_down sank while its label rose), and a press moves them 1 px only
		var dm: int = get_draw_mode()
		var down: bool = dm == DRAW_PRESSED or dm == DRAW_HOVER_PRESSED
		var hot: bool = dm == DRAW_HOVER
		var r: Rect2 = Rect2(Vector2(0, 1.0 if down else 0.0), size)
		var font: Font = get_theme_font("font")
		var fs: int = get_theme_font_size("font_size")
		var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var base: Vector2 = Vector2(r.get_center().x - tw * 0.5, r.get_center().y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5)
		ResultCard.draw_lit_pill(self, r, tone, ghost, hot, down, false)
		if ghost:
			draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tone)
			return
		draw_string(font, base + Vector2(0, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.30))
		draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, HEADER_INK)

# THE LIT PILL, shared by the cards' buttons (CardButton) and the app's (GameButton): filled -- a dark rim, the tone
# lighter toward its top, a sheen, a shadow under it, brighter under the pointer, darker pressed; a GHOST -- a dark pill
# ringed in the tone. No words: each caller sets its own.
static func draw_lit_pill(ci: CanvasItem, r: Rect2, tone: Color, ghost: bool, hot: bool, down: bool, disabled: bool) -> void:
	var rad: float = r.size.y * 0.5
	if disabled:
		tone = Color(tone.lerp(Color(0.45, 0.47, 0.52), 0.6), tone.a)
	if ghost:
		_rr(ci, Rect2(r.position + Vector2(0, 2), r.size), rad, Color(0, 0, 0, 0.30))
		_rr(ci, r, rad, Color(0.08, 0.09, 0.13, 0.88) if not hot else Color(0.12, 0.13, 0.18, 0.92))
		_pill_light(ci, r.grow(-1.0), func(f: float) -> Color: return Color(1, 1, 1, 0.045 * (1.0 - smoothstep(0.15, 0.75, f))))
		if down:
			_rr(ci, r, rad, Color(tone, 0.10))
		_lit_outline(ci, r, rad, Color(tone, 0.85), Color(tone, 0.55), 2.0)
		return
	var face: Color = tone.darkened(0.06)
	if hot:
		face = tone.lightened(0.06)
	if down:
		face = tone.darkened(0.16)
	if not down:
		_rr(ci, Rect2(r.position + Vector2(0, 4.0), r.size), rad, Color(0, 0, 0, 0.40))
	_rr(ci, r, rad, tone.darkened(0.35))
	var inner: Rect2 = r.grow(-1.5)
	_rr(ci, inner, rad - 1.5, face)
	# the light from above, and a gloss
	_pill_light(ci, inner.grow(-0.75), func(f: float) -> Color: return Color(tone.lightened(0.20), 1.0 - pow(0.91, clampf((1.0 - f) / 0.08, 0.0, 10.0))))
	var sh: Rect2 = Rect2(inner.position + Vector2(rad * 0.7, inner.size.y * 0.09), Vector2(inner.size.x - rad * 1.4, inner.size.y * 0.28))
	if sh.size.x > sh.size.y:
		_rr(ci, sh, sh.size.y * 0.5, Color(1, 1, 1, 0.16))

# LIGHT DOWN A PILL: the pill's own shape, its color by the height (`shade` of 0 at the top .. 1 at the foot), one mesh. Flat see-through bands
# stood here, their ends in steps; and a rounded rect shorter than its corners pokes out past the pill's ends as a haze.
static func _pill_light(ci: CanvasItem, r: Rect2, shade: Callable) -> void:
	var rad: float = r.size.y * 0.5
	if rad < 1.0 or r.size.x < r.size.y:
		return
	var rows: int = clampi(int(rad * 0.9), 16, 48)
	var pts: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	var idx: PackedInt32Array = PackedInt32Array()
	for k in rows + 1:
		# rows closer together at the top and the foot, where the ends turn fastest
		var up: float = cos(PI * float(k) / float(rows))
		var half: float = r.size.x * 0.5 - rad + sqrt(maxf(0.0, 1.0 - up * up)) * rad
		var y: float = r.position.y + rad - up * rad
		var c: Color = shade.call((1.0 - up) * 0.5)
		for side: float in [-1.0, 1.0]:
			pts.append(Vector2(r.position.x + r.size.x * 0.5 + side * half, y))
			colors.append(c)
		if k > 0:
			var n: int = k * 2
			idx.append_array(PackedInt32Array([n - 2, n - 1, n, n - 1, n + 1, n]))
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, pts, colors)

# THE CARD ARRIVES: the scrim fades in and the card pops up from 90% with a small overshoot, a
# quarter of a second. It used to appear all at once, which read as a glitch more than an event.
# Tweens the scrim's MODULATE, not its color, so game_popup's hold() can still set the color.
static func _enter(host: CanvasLayer, scrim: ColorRect, card: Control) -> void:
	scrim.modulate.a = 0.0
	card.modulate.a = 0.0
	card.scale = Vector2(0.9, 0.9)
	card.resized.connect(func() -> void: card.pivot_offset = card.size * 0.5)
	var tw: Tween = host.create_tween()
	tw.tween_property(scrim, "modulate:a", 1.0, 0.16)
	tw.parallel().tween_property(card, "modulate:a", 1.0, 0.20)
	tw.parallel().tween_property(card, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# CONFETTI out of the top of the card, for a level complete: some fifty paper bits in the card colors
# thrown up and out, tumbling and falling under gravity, fading over the last half second.
static func celebrate(host: CanvasLayer, parts: Dictionary) -> void:
	var card: Control = parts.get("card", null)
	if card == null:
		return
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	if not is_instance_valid(card):
		return
	var burst: Confetti = Confetti.new()
	var r: Rect2 = card.get_global_rect()
	burst.origin = Vector2(r.position.x + r.size.x * 0.5, r.position.y + 24.0)
	burst.spread = r.size.x * 0.4
	host.add_child(burst)

class Confetti extends Node2D:
	var origin: Vector2 = Vector2.ZERO
	var spread: float = 200.0
	var _bits: Array = []
	var _age: float = 0.0
	const LIFE: float = 1.9
	const COLORS: Array = [Color(0.976, 0.792, 0.353), Color(0.949, 0.478, 0.353), Color(0.478, 0.749, 0.902),
		Color(0.45, 0.85, 0.60), Color(0.95, 0.95, 0.98), Color(0.80, 0.55, 0.95)]

	func _ready() -> void:
		for i in 56:
			var ang: float = deg_to_rad(randf_range(-160.0, -20.0))
			_bits.append({
				"p": origin + Vector2(randf_range(-spread, spread), 0.0),
				"v": Vector2.from_angle(ang) * randf_range(260.0, 620.0),
				"r": randf() * TAU, "w": randf_range(-9.0, 9.0),
				"c": COLORS[i % COLORS.size()], "s": Vector2(randf_range(11.0, 18.0), randf_range(6.0, 10.0))})

	func _process(delta: float) -> void:
		_age += delta
		if _age > LIFE:
			queue_free()
			return
		for b: Dictionary in _bits:
			b["v"] = (b["v"] as Vector2) * (1.0 - 1.4 * delta) + Vector2(0.0, 900.0 * delta)
			b["p"] = (b["p"] as Vector2) + (b["v"] as Vector2) * delta
			b["r"] = float(b["r"]) + float(b["w"]) * delta
		queue_redraw()

	func _draw() -> void:
		var fade: float = clampf((LIFE - _age) / 0.5, 0.0, 1.0)
		for b: Dictionary in _bits:
			var sz: Vector2 = b["s"]
			# a paper bit turning over: its width swings as it tumbles
			var flip: float = absf(cos(float(b["r"]) * 1.7))
			draw_set_transform(b["p"], float(b["r"]), Vector2(0.25 + 0.75 * flip, 1.0))
			draw_rect(Rect2(-sz * 0.5, sz), Color(b["c"], fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# --- body -----------------------------------------------------------------------------------

# The body arrives as one free-text block, and across the games it is consistently two kinds of
# line: "Label: value" facts, and whole sentences. Splitting them means the numbers can be set as a
# table — label left, value right, hairline between — instead of a centered wall of text where
# "Total score: 240" and "Accuracy: 80%" line up with nothing.
# "Label: value" is how a caller sends a FACT, and the card sets those as a table. Prose is
# everything else — but prose has colons in it too, and a sentence like
# "NOW BOARDING: the ringed alien must be dealt with..." silently became a row with half a sentence
# in the value column. A fact is recognizable: a short label, a short value, and a label that is
# not SHOUTING, since all-caps is how these games mark an instruction and never how they label a
# number. Returns [] when the line is prose.
static func stat_split(line: String) -> Array:
	var sep: int = line.find(": ")
	if sep <= 0 or sep >= line.length() - 2:
		return []
	var label: String = line.substr(0, sep)
	var value: String = line.substr(sep + 2)
	if label.length() > 24 or value.length() > 34:
		return []
	if label.length() > 3 and label == label.to_upper():
		return []
	return [label, value]

static func set_body(parts: Dictionary, text: String, accent: Color) -> void:
	var rows: VBoxContainer = parts["rows"]
	if rows == null or not is_instance_valid(rows):
		return
	# Removed NOW, not just queued: a queued child still counts in get_child_count() until the frame
	# ends, so text set a second time (game_popup.release()) saw the old lines as still there and put
	# a gap above its first line -- the card grew 20 px when Storm's briefing was released.
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	var mob: bool = bool(parts["mobile"])
	var card_w: float = float(parts["width"])
	var blank_run: bool = false
	# Consecutive facts are collected and laid out as ONE table, so the table can be exactly as
	# wide as its widest row instead of as wide as the card.
	var pending: Array = []
	for raw in text.strip_edges().split("\n"):
		var line: String = raw.strip_edges()
		if line == "":
			blank_run = true
			continue
		var stat: Array = stat_split(line)
		if not stat.is_empty():
			# A blank line BETWEEN TWO FACTS is ignored. The body is assembled as `text` +
			# `text_add` by the caller, so "Total score / Time left" and "Accuracy / Mean time"
			# arrive with a blank line between them purely because they were concatenated — and
			# that split the table in half: one gap wider than the rest, with no hairline across
			# it. Facts are one table however they were pasted together. A blank line BEFORE the
			# table still means what it says.
			if pending.is_empty() and blank_run and rows.get_child_count() > 0:
				_add_gap(rows)
			pending.append(stat)
			blank_run = false
			continue
		_flush_table(rows, pending, mob, card_w)
		if blank_run and rows.get_child_count() > 0:
			_add_gap(rows)
		blank_run = false
		_add_prose(rows, line, accent, card_w, mob)
	_flush_table(rows, pending, mob, card_w)

static func _add_gap(rows: VBoxContainer) -> void:
	var gap: Control = Control.new()
	gap.custom_minimum_size = Vector2(0.0, 10.0)
	rows.add_child(gap)

# ONE TABLE, centered: at least most of the card's width (the bars need the room), wider only for a long row; labels
# flush left, values flush right, a hairline between rows. A value's trailing "(12 required)" / "(5 allowed)" is set
# apart in muted type, and a count with such a limit gets a BAR under its row (FactBar): how far it got, a mark where
# it had to reach (or stay under), green when it is on the right side of the mark, the alert color when not.
static func _flush_table(rows: VBoxContainer, pending: Array, mob: bool, card_w: float) -> void:
	if pending.is_empty():
		return
	var holder: CenterContainer = CenterContainer.new()
	var table: VBoxContainer = VBoxContainer.new()
	table.add_theme_constant_override("separation", 2)
	table.custom_minimum_size = Vector2(card_w * (0.80 if mob else 0.76), 0.0)
	holder.add_child(table)
	rows.add_child(holder)
	for i in pending.size():
		if i > 0:
			var rule: ColorRect = ColorRect.new()
			rule.color = RULE
			rule.custom_minimum_size = Vector2(0.0, 1.0)
			table.add_child(rule)
		_add_stat(table, pending[i][0], pending[i][1], mob)
	pending.clear()

# "16 (12 required)" -> ["16", "12 required"]; no trailing bracket -> [value, ""]
static func _split_note(value: String) -> Array:
	var v: String = value.strip_edges()
	if v.ends_with(")"):
		var o: int = v.rfind("(")
		if o > 0:
			return [v.substr(0, o).strip_edges(), v.substr(o + 1, v.length() - o - 2).strip_edges()]
	return [v, ""]

# a number as it is written on a card: "16", "80%", "1:20" (seconds), "1 of 3" (the 1); NAN when it is none
static func _num(t: String) -> float:
	var x: String = t.strip_edges().trim_suffix("%").strip_edges()
	if x.contains(" of "):
		x = x.substr(0, x.find(" of ")).strip_edges()
	if x.contains(":"):
		var bits: PackedStringArray = x.split(":")
		if bits.size() == 2 and bits[0].is_valid_int() and bits[1].is_valid_int():
			return float(int(bits[0]) * 60 + int(bits[1]))
		return NAN
	if x.is_valid_float():
		return float(x)
	return NAN

# [value share, mark share, ok] for a bar, or [] when the row has no limit to draw against
static func _bar_for(main: String, note: String) -> Array:
	var limit: bool = note.ends_with(" allowed")
	if not limit and not note.ends_with(" required"):
		return []
	var v: float = _num(main)
	var k: float = _num(note.substr(0, note.rfind(" ")))
	if is_nan(v) or is_nan(k) or k <= 0.0:
		return []
	var full: float = maxf(v, k) * (1.2 if limit else 1.25)
	if main.contains(" of "):
		full = _num(main.substr(main.find(" of ") + 4))
	elif main.strip_edges().ends_with("%"):
		full = 100.0
	if is_nan(full) or full <= 0.0:
		return []
	var ok: bool = v <= k if limit else v >= k
	return [clampf(v / full, 0.0, 1.0), clampf(k / full, 0.0, 1.0), ok]

static func _add_stat(table: VBoxContainer, label_text: String, value_text: String, mob: bool) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", COL_GAP if mob else COL_GAP_DESKTOP)
	var lab: Label = Label.new()
	lab.text = label_text
	lab.add_theme_font_override("font", MainGlobals.get_text_font())
	MainGlobals.set_font_size(lab, LABEL_SIZE_DESKTOP)
	lab.add_theme_color_override("font_color", MUTED)
	lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lab)
	var parts: Array = _split_note(value_text)
	var vbox: HBoxContainer = HBoxContainer.new()
	vbox.add_theme_constant_override("separation", MainGlobals.ui_font_size(6))
	var val: Label = Label.new()
	val.text = str(parts[0])
	val.add_theme_font_override("font", MainGlobals.get_text_font())
	MainGlobals.set_font_size(val, VALUE_SIZE_DESKTOP)
	val.add_theme_color_override("font_color", TEXT)
	vbox.add_child(val)
	if str(parts[1]) != "":
		var note: Label = Label.new()
		note.text = "(" + str(parts[1]) + ")"
		note.add_theme_font_override("font", MainGlobals.get_text_font())
		MainGlobals.set_font_size(note, LABEL_SIZE_DESKTOP - 2)
		note.add_theme_color_override("font_color", MUTED)
		note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		vbox.add_child(note)
	row.add_child(vbox)
	table.add_child(row)
	var bar: Array = _bar_for(str(parts[0]), str(parts[1]))
	if not bar.is_empty():
		var fb: FactBar = FactBar.new()
		fb.share = float(bar[0])
		fb.mark = float(bar[1])
		fb.ok = bool(bar[2])
		table.add_child(fb)

class FactBar extends Control:
	var share: float = 0.0
	var mark: float = 0.0
	var ok: bool = true

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var u: float = MainGlobals.ui_font_size(10) / 10.0
		custom_minimum_size = Vector2(0.0, 16.0 * u)

	func _draw() -> void:
		var u: float = MainGlobals.ui_font_size(10) / 10.0
		var h: float = 7.0 * u
		var br: Rect2 = Rect2(0.0, 2.0 * u, size.x, h)
		ResultCard._rr(self, br, h * 0.5, Color(0.06, 0.07, 0.10))
		ResultCard._rr(self, Rect2(br.position + Vector2(0, 1), Vector2(br.size.x, br.size.y - 1.0)), h * 0.5, Color(0.20, 0.23, 0.30, 0.6))
		var fc: Color = Color(0.45, 0.82, 0.55) if ok else ALERT
		var fw: float = maxf(h, size.x * share)
		ResultCard._rr(self, Rect2(br.position, Vector2(fw, h)), h * 0.5, fc.darkened(0.15))
		ResultCard._rr(self, Rect2(br.position, Vector2(fw, h * 0.5)), h * 0.25, Color(1, 1, 1, 0.18))
		var mx: float = size.x * mark
		draw_line(Vector2(mx, 0.0), Vector2(mx, br.end.y + 2.0 * u), Color(TEXT, 0.85), 2.0)

static func _add_prose(rows: VBoxContainer, line: String, accent: Color, card_w: float, _mob: bool) -> void:
	var lab: Label = Label.new()
	lab.text = line
	lab.add_theme_font_override("font", MainGlobals.get_text_font())
	MainGlobals.set_font_size(lab, PROSE_SIZE_DESKTOP)
	lab.add_theme_color_override("font_color", accent if line.ends_with("!") else TEXT)
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lab.custom_minimum_size = Vector2(card_w - 56.0, 0.0)
	rows.add_child(lab)
