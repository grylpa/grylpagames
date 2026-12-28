extends CanvasLayer

signal sig_level_is_done(level_id: int, avg_time_ms: int, pct_correct: int)
signal update_score(delta: int)


# Characters available — uppercase letters and digits
const CHARSET: Array = [
	"A","B","C","D","E","F","G","H","I","J","K","L","M",
	"N","O","P","Q","R","S","T","U","V","W","X","Y","Z",
	"0","1","2","3","4","5","6","7","8","9",
]

# Groups of characters that look too similar to each other; avoid mixing them in options
const CONFUSABLE_GROUPS: Array = [
	["O", "0", "Q"],
	["I", "1"],
	["S", "5"],
	["Z", "2"],
	["B", "8"],
	["G", "6"],
]

var _level: int = 1
var _cfg: Dictionary = {}
const LETTERS: Color = Color(0.98, 0.96, 0.86)
const MOONLIGHT: Color = Color(0.56, 0.76, 1.0)       # the letter, as it comes up behind its fireflies
var _glow: Color = Color(1.0, 0.80, 0.30)             # the level's fireflies
var _timeout_bar: Control = null        # the round's time left, over them all (LIT_BAR)
var _time_left: float = 1.0
var _timeout_duration: float = 0.0

var _correct_char: String = ""
var _option_chars: Array = []
var _option_buttons: Array = []
var _options_hidden: bool = false
var _round_start_time: float = 0.0
var _help_open_time: float = 0.0
var _rounds_done: int = 0
var _rounds_correct: int = 0
var score_at_level_start: int = 0
var rollback_score_on_next_level: bool = false
var _total_response_time_ms: float = 0.0
var _can_click: bool = false
var _round_id: int = 0
var _first_round: bool = true

# THE POND (2026-12-28): fireflies hang over the water in the poster's own night, wherever the round puts them, and the choices float below on lily pads (lily_pad.gd). A big enameled
# board held the dots before ("let go of the big board completely", the author). The same arrangement on a phone and on a computer.
const PAD: GDScript = preload("res://polkadots/scripts/lily_pad.gd")
const CARD_PARTS: GDScript = preload("res://scripts/card_parts.gd")
const LIT_BAR: GDScript = preload("res://scripts/lit_bar.gd")
# the letter is big (it took under a third of the width): LETTER_K times as large as the levels were tuned at, and so are its dots; as many of them
const LETTER_K: float = 1.38
const LETTER_PX: int = int(200.0 * LETTER_K)
const EDGE: float = 41.0                 # the fireflies' own ground is this much smaller each way than the room for it (the board's rim: the levels were tuned at that size)
const BAR_H: float = 14.0
const GAP: float = 16.0
const PAD_MAX: float = 168.0
var _verdict: CARD_PARTS.Verdict = null
var _letter_top: float = 0.0          # where the round's letter begins, in the dots' own units
var _field: Rect2 = Rect2()             # where the fireflies hang

func _ready() -> void:
	$CharViewport.size = Vector2i(256, 256)
	$CharViewport.transparent_bg = true
	$CharViewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	%CharLabel.add_theme_font_override("font", MainGlobals.get_system_sans_font())
	%CharLabel.add_theme_color_override("font_color", Color.WHITE)          # (tinted as it is shown)
	var root_ctrl: Control = $"Root"
	root_ctrl.offset_left = 10.0
	root_ctrl.offset_top = 100.0
	root_ctrl.offset_right = -10.0
	root_ctrl.offset_bottom = -55.0
	if MainGlobals.is_mobile():
		root_ctrl.offset_top = 120.0
		root_ctrl.offset_bottom = -105.0
	# Hide until the first round is fully ready to avoid a flash of unstyled panels
	$"Root/GameArea".hide()
	_setup_timeout_bar()

func _setup_timeout_bar() -> void:
	_timeout_bar = Control.new()
	_timeout_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timeout_bar.draw.connect(func() -> void:
		var col: Color = Color(0.36, 0.80, 0.36).lerp(Color(0.92, 0.24, 0.18), 1.0 - _time_left)
		LIT_BAR.draw(_timeout_bar, _timeout_bar.size, _timeout_bar.size.x * _time_left, col))
	$"Root/GameArea".add_child(_timeout_bar)
	_timeout_bar.modulate.a = 0.0

# it comes and goes softly; an empty groove never stands there with nothing to say
func _show_bar(on: bool) -> void:
	var tw: Tween = create_tween()
	tw.tween_property(_timeout_bar, "modulate:a", 1.0 if on else 0.0, 0.15)

# Any screen over the round -- the instructions (I), the scores, a confirmation -- holds the round's
# timers the way the help screen does (main.gd). Pressing I used to leave them running, so the round
# timed out behind the instructions.
var _screen_hold: bool = false

func _process(_delta: float) -> void:
	var covered: bool = MainGlobals.any_screen_visible() and visible
	if covered != _screen_hold:
		_screen_hold = covered
		pause_round(covered)
	if covered:
		return
	if not _can_click or _timeout_duration <= 0.0 or _timeout_bar == null:
		return
	var elapsed: float = Time.get_unix_time_from_system() - _round_start_time
	var progress: float = 1.0 - clamp(elapsed / _timeout_duration, 0.0, 1.0)
	_time_left = progress
	_timeout_bar.queue_redraw()

func new_game(_from_scratch: bool = true) -> void:
	_rounds_done = 0
	_rounds_correct = 0
	_total_response_time_ms = 0.0
	# The HUD's correct/wrong pair belongs to the level being graded too.
	PolkadotsG.game.corrects = 0
	PolkadotsG.game.mistakes = 0
	# The failed level's points go back HERE, with everything else, so the summary card is read
	# against the score the player had while playing it.
	if rollback_score_on_next_level:
		rollback_score_on_next_level = false
		PolkadotsG.game.score = score_at_level_start
	# What the score was before this level. A failed level gives its points back (see main.gd):
	# without that, failing forever is a way to earn forever.
	score_at_level_start = PolkadotsG.game.score
	# Repaint here, where the clearing happens: this game's main.gd does not refresh the HUD
	# after rebuilding the level, so the counters read 0 while the labels still showed the
	# level the player had just failed.
	MainGlobals.global_update_hud()
	_first_round = true
	if _from_scratch:
		_level = PolkadotsG.starting_level
	_load_cfg()
	_apply_layout()
	_start_round()

func advance_level() -> void:
	_level = min(_level + 1, PolkadotsLevelConfig.LEVELS.size())

func get_level() -> int:
	return _level

func _apply_layout() -> void:
	var room: Vector2 = Vector2(MainGlobals.screen_size.x - 20.0, 0.0)
	var root_ctrl: Control = $"Root"
	room.y = float(MainGlobals.full_screen_size.y) + root_ctrl.offset_bottom - root_ctrl.offset_top
	var n: int = int(_cfg["num_options"])
	# five pads in one row are small under a thumb: on a phone they stand in two
	var rows: int = 2 if n > 4 and room.y > room.x * 1.3 else 1
	var in_row: int = ceili(float(n) / float(rows))
	var across: float = minf(minf((room.x - GAP * float(in_row - 1)) / float(in_row), PAD_MAX), room.y * (0.21 if rows == 1 else 0.145))
	var below: float = across * float(rows) + GAP * 0.7 * float(rows - 1)
	var tray: Vector2 = Vector2(room.x, room.y - BAR_H - below - GAP * 2.6)
	tray.y = minf(tray.y, tray.x * 1.12)
	tray.x = minf(tray.x, tray.y * 1.16)
	var top: float = maxf((room.y - (BAR_H + GAP + tray.y + GAP * 1.6 + below)) * 0.4, 0.0)
	_timeout_bar.position = Vector2((room.x - tray.x) * 0.5 + 24.0, top)
	_timeout_bar.size = Vector2(tray.x - 48.0, BAR_H)
	var middle: Vector2 = Vector2(room.x * 0.5, top + BAR_H + GAP + tray.y * 0.5)
	_field = Rect2(middle - tray * 0.5, tray).grow(-EDGE)
	%DotsDisplay.position = _field.position
	%DotsDisplay.size = _field.size
	%DotsDisplay.letter_color = MOONLIGHT
	# (the water's edge, where their light begins to lie on it: main.gd's picture and pond.gdshader)
	%DotsDisplay.shore = float(MainGlobals.full_screen_size.y) * (0.545 if MainGlobals.is_mobile() else 0.565) - root_ctrl.offset_top - _field.position.y
	_ensure_option_buttons_count(n)
	for i in n:
		var row: int = i / in_row
		var here: int = mini(in_row, n - row * in_row)
		var gap: float = minf((room.x - across * float(here)) / float(here), 60.0)
		var left: float = (room.x - across * float(here) - gap * float(here - 1)) * 0.5
		var btn: Button = _option_buttons[i]
		btn.size = Vector2(across, across)
		btn.position = Vector2(left + (across + gap) * float(i - row * in_row), middle.y + tray.y * 0.5 + GAP * 1.6 + (across + GAP * 0.7) * float(row))
		(btn.get_meta("pad") as Node2D).call("lay", btn.size * 0.5, across, i)

func _load_cfg() -> void:
	var diff: int = clamp(_level - 1, 0, PolkadotsLevelConfig.LEVELS.size() - 1)
	_cfg = PolkadotsG.game.endless_cfg(PolkadotsLevelConfig.LEVELS[diff], PolkadotsLevelConfig.LEVELS, PolkadotsLevelConfig.ENDLESS)	
	# (since 2026-12-28 the choices really fade: not the times of the plays before, StatsBaseline.NEW_RULE_SETTINGS)
	PolkadotsG.game.set_task_signature({"level": int(_cfg["level"]), "pace": 2})
	_pace = 1.0                       # the adaptive pace starts afresh with every level
	_pace_streak = 0
	_glow = _cfg["glow"]

func _start_round() -> void:
	_round_id += 1
	var rid: int = _round_id
	_can_click = false
	_options_hidden = false
	# Clear reveal alpha before changing CharLabel — the texture is live,
	# so any change to the SubViewport would show through if alpha > 0
	%DotsDisplay.clear_reveal()

	_correct_char = CHARSET[randi() % CHARSET.size()]
	_option_chars = _build_options(_correct_char, int(_cfg["num_options"]))

	# Render character at placeholder size; viewport will be resized after layout
	%CharLabel.text = _correct_char
	%CharLabel.add_theme_font_size_override("font_size", LETTER_PX)
	# Ensure the right number of persistent buttons exist; reset their appearance
	for btn: Button in _option_buttons:
		_fade_letter(btn, 0.0, 0.10)
	# Show GameArea before awaiting so Godot computes layout (DotsDisplay.size)
	$"Root/GameArea".show()

	await get_tree().process_frame
	await get_tree().process_frame

	if _round_id != rid or not is_inside_tree():
		return

	# Between rounds: empty styled boxes are already visible; just clear dots and pause
	if not _first_round:
		%DotsDisplay.clear_dots()
		await get_tree().create_timer(0.5).timeout
		if _round_id != rid or not is_inside_tree():
			return

	_first_round = false

	# Resize CharViewport for the letter render
	$CharViewport.size = Vector2i(256, 256)
	%CharLabel.add_theme_font_size_override("font_size", LETTER_PX)
	# Wait TWO frames: one for layout, one for the SubViewport to re-render at the new size
	await get_tree().process_frame
	await get_tree().process_frame
	if _round_id != rid or not is_inside_tree():
		return

	# A character that cannot hold MIN_DOTS dots at this level's dot size is swapped for another (a round
	# of 2 dots could fit several of the options: there was no telling which was meant, 2026-11-13).
	for attempt in range(8):
		var ok: bool = await _generate_and_show_dots(rid, attempt == 7)
		if _round_id != rid or not is_inside_tree():
			return
		if ok:
			break
		var tried: String = _correct_char
		while _correct_char == tried:
			_correct_char = CHARSET[randi() % CHARSET.size()]
		_option_chars = _build_options(_correct_char, int(_cfg["num_options"]))
		%CharLabel.text = _correct_char
		await get_tree().process_frame
		await get_tree().process_frame
		if _round_id != rid or not is_inside_tree():
			return
	_configure_option_buttons()

	_round_start_time = Time.get_unix_time_from_system()
	_can_click = true
	_timeout_duration = _timeout_now()
	_time_left = 1.0
	_timeout_bar.queue_redraw()
	_show_bar(true)

	var opt_sec: float = float(_cfg["option_display_sec"]) * _pace   # (the same share of a round at any pace)
	if opt_sec > 0.0:
		$HideOptionsTimer.wait_time = opt_sec
		$HideOptionsTimer.start()
	else:
		$HideOptionsTimer.stop()

	$TimeoutTimer.wait_time = _timeout_now()
	$TimeoutTimer.start()

# ── Character selection ────────────────────────────────────────────────────────

# The correct character and its look-alikes: never offered beside it.
func _lookalikes(correct: String) -> Array:
	var avoid: Array = [correct]
	for group in CONFUSABLE_GROUPS:
		if correct in group:
			avoid = avoid + group
			break
	return avoid

func _build_options(correct: String, count: int) -> Array:
	var avoid: Array = _lookalikes(correct)

	var pool: Array = CHARSET.filter(func(c: String) -> bool: return not (c in avoid))
	pool.shuffle()

	var result: Array = [correct]
	for c in pool:
		if result.size() >= count:
			break
		result.append(c)

	result.shuffle()
	return result

# ── Dot generation ────────────────────────────────────────────────────────────

# EVERY ROUND IS DECIDABLE (2026-11-13). It shows at least MIN_DOTS dots, and every wrong option leaves
# enough of them outside its shape to rule it out (the uniqueness check below): measured over 60 rounds a level, a round could have 2 dots (level 1's big dots
# on a thin character) and one wrong option in 30 or so held EVERY dot (a 3 that was also an 8, an S
# also a 5) -- the check was skipped under 3 dots, its last pass's replacements went unchecked, and the
# replacements could be the correct character's look-alikes. Returns false, showing nothing, when this
# character cannot hold MIN_DOTS dots at this level's size: the round then picks another (unless `force`).
const MIN_DOTS: int = 5
const MIN_OUT: int = 2                  # dots a wrong option must leave outside its shape...
const MIN_OUT_SHARE: float = 0.3        # ...and at least this share of them

# How many of `positions` fall inside `ch` drawn in the character viewport; -1 if the round moved on.
# TWO frames after setting the text: after one the viewport can still hold the previous character.
func _count_inside(ch: String, positions: Array, at: Rect2, rid: int) -> int:
	%CharLabel.text = ch
	await get_tree().process_frame
	await get_tree().process_frame
	if _round_id != rid or not is_inside_tree():
		%CharLabel.text = _correct_char
		return -1
	var test_img: Image = $CharViewport.get_texture().get_image()
	test_img.convert(Image.FORMAT_RGBA8)
	var tw: int = test_img.get_width()
	var th: int = test_img.get_height()
	var inside: int = 0
	for pos in positions:
		var px: int = int((pos.x - at.position.x) / at.size.x * float(tw))
		var py: int = int((pos.y - at.position.y) / at.size.y * float(th))
		if px >= 0 and px < tw and py >= 0 and py < th and test_img.get_pixel(px, py).a > 0.5:
			inside += 1
	return inside

func _generate_and_show_dots(rid: int, force: bool = false) -> bool:
	var img: Image = $CharViewport.get_texture().get_image()
	if img == null or img.is_empty():
		return true

	img.convert(Image.FORMAT_RGBA8)
	var iw: int = img.get_width()
	var ih: int = img.get_height()

	var ink_top: float = float(img.get_used_rect().position.y) / float(ih)
	var display_size: Vector2 = %DotsDisplay.size
	if display_size.x < 10.0 or display_size.y < 10.0:
		display_size = Vector2(500.0, 460.0)

	# Erode in image space: dot_radius screen-px → image-px
	var dot_radius_cfg: float = float(_cfg["dot_radius"]) * LETTER_K
	var erode_px: int = max(1, int(ceil(dot_radius_cfg * float(iw) / display_size.x)))

	# The places inside the letter where a whole dot fits: every second pixel each way (STEP), with the letter still there at 16 points a dot's radius
	# off and 8 half as far -- a plain look at the picture's own bytes (2026-12-25; every pixel of the disc round every pixel of the letter was a third
	# of a second on a computer, a round's start). None (thin strokes): half the radius, until some are found.
	const STEP: int = 2
	var bytes: PackedByteArray = img.get_data()
	var letter_pixels: Array = []
	var try_erode: int = erode_px
	while true:
		var ring: PackedInt32Array = PackedInt32Array()
		for k in 24:
			var a: float = TAU * float(k) / (16.0 if k < 16 else 8.0)
			var far: float = float(try_erode) if k < 16 else float(try_erode) * 0.5
			ring.append(roundi(cos(a) * far) + roundi(sin(a) * far) * iw)
		for y in range(try_erode, ih - try_erode, STEP):
			for x in range(try_erode, iw - try_erode, STEP):
				var at: int = y * iw + x
				if bytes[at * 4 + 3] < 179:
					continue
				var fits: bool = true
				for o: int in ring:
					if bytes[(at + o) * 4 + 3] < 179:
						fits = false
						break
				if fits:
					letter_pixels.append(Vector2(float(x) / iw, float(y) / ih))
		if not letter_pixels.is_empty() or try_erode == 0:
			break
		try_erode = try_erode / 2

	if letter_pixels.is_empty():
		return force

	var dot_radius: float = dot_radius_cfg
	var jitter: float = dot_radius * 0.5
	var inset: Vector2 = Vector2(dot_radius, dot_radius)
	var dot_origin: Vector2 = Vector2.ZERO
	var inner_origin: Vector2 = dot_origin + inset
	var inner_size: Vector2 = display_size - 2.0 * inset

	# Stratified 6×6 grid: one dot per cell until 70% of cells are covered,
	# then fill remaining count from leftover pixels.
	const GRID: int = 6
	var cells: Array = []
	cells.resize(GRID * GRID)
	for i in range(cells.size()):
		cells[i] = []
	for np in letter_pixels:
		var gx: int = clamp(int(np.x * float(GRID)), 0, GRID - 1)
		var gy: int = clamp(int(np.y * float(GRID)), 0, GRID - 1)
		cells[gy * GRID + gx].append(np)

	var non_empty: Array = []
	for cell in cells:
		if cell.size() > 0:
			cell.shuffle()
			non_empty.append(cell)
	non_empty.shuffle()

	var density: float = float(_cfg["dot_density"]) / 100.0 / (LETTER_K * LETTER_K)
	var total_count: int = max(MIN_DOTS, int(letter_pixels.size() * STEP * STEP * density))
	var coverage_target: int = int(ceil(float(non_empty.size()) * 0.7))

	var positions: Array = []
	for i in range(min(coverage_target, non_empty.size())):
		var np: Vector2 = non_empty[i].pop_back()
		var pp: Vector2 = inner_origin + np * inner_size
		pp.x += randf_range(-jitter, jitter)
		pp.y += randf_range(-jitter, jitter)
		positions.append(pp.clamp(inner_origin, inner_origin + inner_size))

	var leftovers: Array = []
	for cell in non_empty:
		leftovers.append_array(cell)
	leftovers.shuffle()
	var li: int = 0
	while positions.size() < total_count and li < leftovers.size():
		var np: Vector2 = leftovers[li]
		var pp: Vector2 = inner_origin + np * inner_size
		# pp.x += randf_range(-jitter, jitter)
		# pp.y += randf_range(-jitter, jitter)
		positions.append(pp.clamp(inner_origin, inner_origin + inner_size))
		li += 1

	var non_overlaps = []
	for i in range(positions.size()):
		var p = positions[i]
		var ok_to_use: bool = true
		for q in non_overlaps:
			var d:Vector2 = q - p
			if d.length() < 2.2 * dot_radius:
				ok_to_use = false
				break
		if ok_to_use:
			non_overlaps.append(p)
	positions = non_overlaps
	# too few once the touching ones were dropped: top up from anywhere in the character, still apart
	if positions.size() < MIN_DOTS:
		var spare: Array = letter_pixels.duplicate()
		spare.shuffle()
		for np2 in spare:
			if positions.size() >= MIN_DOTS:
				break
			var pp2: Vector2 = (inner_origin + np2 * inner_size).clamp(inner_origin, inner_origin + inner_size)
			var apart: bool = true
			for q2 in positions:
				if (q2 - pp2).length() < 2.2 * dot_radius:
					apart = false
					break
			if apart:
				positions.append(pp2)
	if positions.size() < MIN_DOTS and not force:
		return false

	# ── Uniqueness check ──────────────────────────────────────────────────────
	# Every wrong option must leave enough of the dots OUTSIDE its shape to be ruled out: at least
	# MIN_OUT of them, and at least MIN_OUT_SHARE. An option that does not is replaced, by trying
	# candidates one at a time -- each one measured -- until one passes; never by the correct character's
	# look-alikes. (The rule used to be "no more than 30% of the dots inside", which nearly any two
	# characters fail -- they share the frame -- so the passes ran out and the last replacements went on
	# screen unchecked: a P whose every dot was also in the 0 beside it.)
	var need_out: int = maxi(MIN_OUT, int(ceil(float(positions.size()) * MIN_OUT_SHARE)))
	var avoid2: Array = _lookalikes(_correct_char)
	for opt_i in range(_option_chars.size()):
		if _option_chars[opt_i] == _correct_char:
			continue
		var pool: Array = CHARSET.filter(func(c: String) -> bool: return not (c in _option_chars) and not (c in avoid2))
		pool.shuffle()
		var cand: String = _option_chars[opt_i]
		var pi: int = 0
		while true:
			var inside: int = await _count_inside(cand, positions, Rect2(inner_origin, inner_size), rid)
			if inside < 0:
				return true                     # the round moved on
			if positions.size() - inside >= need_out:
				break
			if pi >= pool.size():
				break                           # (36 characters: does not happen)
			cand = pool[pi]
			pi += 1
		_option_chars[opt_i] = cand
	# Restore the correct character and let the viewport re-render before set_dots
	%CharLabel.text = _correct_char
	await get_tree().process_frame
	await get_tree().process_frame
	if _round_id != rid or not is_inside_tree():
		return true

	var tex: Texture2D = $CharViewport.get_texture()
	_letter_top = inner_origin.y + ink_top * inner_size.y
	%DotsDisplay.set_dots(positions, dot_radius, tex, Rect2(inner_origin, inner_size), _glow)
	PolkadotsG.game.play_sound("dots")
	return true

# ── Option buttons ─────────────────────────────────────────────────────────────

# Ensures exactly n persistent buttons exist. Creates new ones if needed; removes extras.
# Does NOT set text or connect signals.
func _ensure_option_buttons_count(n: int) -> void:
	while _option_buttons.size() > n:
		_option_buttons.pop_back().queue_free()
	while _option_buttons.size() < n:
		var btn: Button = Button.new()
		for look: String in ["normal", "hover", "pressed", "focus"]:
			btn.add_theme_stylebox_override(look, StyleBoxEmpty.new())
		var pad: Node2D = PAD.new()
		btn.add_child(pad)
		btn.button_down.connect(pad.press.bind(true))
		btn.button_up.connect(pad.press.bind(false))
		btn.set_meta("pad", pad)
		# the letter stands on the leaf and goes down with it
		var glyph: Label = Label.new()
		glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glyph.add_theme_font_override("font", MainGlobals.get_system_sans_font())
		glyph.add_theme_constant_override("shadow_offset_x", 1)
		glyph.add_theme_constant_override("shadow_offset_y", 2)
		glyph.modulate.a = 0.0
		pad.add_child(glyph)
		btn.set_meta("glyph", glyph)
		$"%Options".add_child(btn)
		_option_buttons.append(btn)

func _fade_letter(btn: Button, to: float, in_s: float) -> void:
	var tw: Tween = btn.create_tween()
	tw.tween_property(btn.get_meta("glyph"), "modulate:a", to, in_s)

# Sets text, font size, and pressed signal on existing buttons for the current round.
func _configure_option_buttons() -> void:
	for i in _option_buttons.size():
		var btn: Button = _option_buttons[i]
		var glyph: Label = btn.get_meta("glyph")
		glyph.text = _option_chars[i]
		glyph.add_theme_font_size_override("font_size", int(btn.size.y * 0.52))
		glyph.add_theme_color_override("font_color", LETTERS)
		glyph.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
		glyph.add_theme_color_override("font_outline_color", Color(0.010, 0.060, 0.035, 0.85))
		glyph.add_theme_constant_override("outline_size", int(btn.size.y * 0.075))
		glyph.reset_size()
		glyph.size = Vector2.ZERO
		glyph.position = -glyph.get_combined_minimum_size() * 0.5 - Vector2(0.0, btn.size.y * 0.005)
		_fade_letter(btn, 1.0, 0.12)
		(btn.get_meta("pad") as Node2D).call("verdict", 0)
		for conn in btn.pressed.get_connections():
			btn.pressed.disconnect(conn["callable"])
		btn.pressed.connect(_on_option_pressed.bind(i))

# ── Input handling ────────────────────────────────────────────────────────────

func _on_option_pressed(idx: int) -> void:
	if not _can_click:
		return
	_can_click = false
	_show_bar(false)
	$TimeoutTimer.stop()
	$HideOptionsTimer.stop()

	var response_ms: float = (Time.get_unix_time_from_system() - _round_start_time) * 1000.0
	var correct: bool = (_option_chars[idx] == _correct_char)

	_rounds_done += 1
	_total_response_time_ms += response_ms
	# `hidden` reads the FLAG the hide timer sets, not the buttons.
	#
	# It used to ask a helper whether the option buttons were still visible -- and they always are.
	# Hiding the choices does not touch the button: _on_hide_options_timer_timeout() sets the glyph
	# LABEL's font colour to transparent, leaving the button in place with its index number. So the
	# flag was false in every round ever logged and the from-memory half of the Memory view could
	# not fill, on any level.
	PolkadotsG.game.record_trial({"shown": _correct_char, "chose": _option_chars[idx],
		"ms": int(response_ms), "hidden": _options_hidden})
	# Polkadots kept only a running SUM of response times, so it had no distribution to measure
	# spread from. Keeping the individual times is what makes consistency available here at all.
	PolkadotsG.game.record_list("resp_ms", int(response_ms))

	_adapt_pace(correct)
	if correct:
		_rounds_correct += 1
		update_score.emit(10)
		PolkadotsG.game.play_sound("correct")
	else:
		update_score.emit(0)
		PolkadotsG.game.play_sound("wrong")
	_show_result(idx, "+10" if correct else "It was " + _correct_char)

	var rid: int = _round_id
	await %DotsDisplay.reveal_finished
	if _round_id != rid or not is_inside_tree():
		return
	_hide_result()
	_next_or_finish()

func _on_timeout_timer_timeout() -> void:
	if not _can_click:
		return
	_can_click = false
	_show_bar(false)
	$HideOptionsTimer.stop()

	_rounds_done += 1
	_total_response_time_ms += _timeout_now() * 1000.0
	_adapt_pace(false)

	update_score.emit(0)
	PolkadotsG.game.play_sound("wrong")
	_show_result(-1, "Too slow")

	var rid: int = _round_id
	await %DotsDisplay.reveal_finished
	if _round_id != rid or not is_inside_tree():
		return
	_hide_result()
	_next_or_finish()

func _on_hide_options_timer_timeout() -> void:
	_options_hidden = true
	for btn: Button in _option_buttons:
		_fade_letter(btn, 0.0, 0.25)

# RIGHT OR WRONG IS SAID IN BOTH PLACES A PLAYER MAY BE LOOKING AT (2026-12-28, the author: "i can't see now when i'm right or wrong. the rising score is at the bottom while i am looking at the
# result in the center. though some ppl might be looking at the buttons"): over the pond the letter lights up green or red, a check or a cross just over it with the points; below, the pad
# that was picked has its ring of light, and after a miss the right one a green one. `picked`: -1 for none (too slow).
func _show_result(picked: int, words: String) -> void:
	var right: bool = picked >= 0 and _option_chars[picked] == _correct_char
	%DotsDisplay.reveal_letter(PAD.GOOD if right else PAD.BAD, 0.75 if right else 1.15)
	if _verdict == null:
		_verdict = CARD_PARTS.Verdict.new()
		_verdict.r = 33.0 if MainGlobals.is_mobile() else 23.0
		_verdict.beside = true
		%DotsDisplay.get_parent().add_child(_verdict)
	# JUST OVER THE LETTER, wherever its top is, never on it: at its foot it hid part of the answer (the author)
	_verdict.size = Vector2(_verdict.r * 12.0, _verdict.r * 2.0)
	var over: float = %DotsDisplay.position.y + _letter_top - _verdict.r * 1.45
	_verdict.position = Vector2(_field.get_center().x, maxf(over, _timeout_bar.position.y + BAR_H * 0.5)) - _verdict.size * 0.5
	_verdict.say(words, right)
	for i in _option_buttons.size():
		var is_right: bool = _option_chars[i] == _correct_char
		(_option_buttons[i].get_meta("pad") as Node2D).call("verdict", 1 if is_right else (-1 if i == picked else 0))
		_fade_letter(_option_buttons[i], 1.0 if is_right or i == picked else 0.45, 0.15)

func _hide_result() -> void:
	if _verdict != null:
		_verdict.leave()
	for btn: Button in _option_buttons:
		(btn.get_meta("pad") as Node2D).call("verdict", 0)

func pause_round(paused: bool) -> void:
	$TimeoutTimer.paused = paused
	$HideOptionsTimer.paused = paused
	if paused:
		_help_open_time = Time.get_unix_time_from_system()
	else:
		# (a round that started during the hold only lost the time since it started)
		_round_start_time += Time.get_unix_time_from_system() - maxf(_help_open_time, _round_start_time)

func _next_or_finish() -> void:
	# ROUNDS PLAYED, not rounds won. It used to end the level after `rounds_per_level` CORRECT
	# answers, which meant a wrong answer simply bought another round and the level could not be
	# failed — you always finished on a win. With an accuracy gate deciding whether the player
	# moves on, the level has to be a fixed number of attempts for that percentage to mean
	# anything. (level_config has always described the field this way: "rounds before session
	# ends".)
	if _rounds_done >= int(_cfg["rounds_per_level"]):
		var avg_time_ms: int = int(_total_response_time_ms / max(1, _rounds_done))
		var pct_correct: int = int(100.0 * _rounds_correct / max(1, _rounds_done))
		sig_level_is_done.emit(int(_cfg["level"]), avg_time_ms, pct_correct)
	else:
		_start_round()

# THE ADAPTIVE PACE (2026-11-15). The level's timeout is only where a player STARTS: three right in a
# row shorten it by PACE_DOWN, any miss (a wrong pick or a timeout) lengthens it by PACE_UP, between
# PACE_MIN and PACE_MAX times the level's value. So rounds come faster as the player gets better
# instead of every player at one fixed pace (the engagement audit). Not in the tutorial. Reset with
# the level (_load_cfg).
const PACE_DOWN: float = 0.85
const PACE_UP: float = 1.20
const PACE_STREAK: int = 3
const PACE_MIN: float = 0.45
const PACE_MAX: float = 1.50
var _pace: float = 1.0
var _pace_streak: int = 0

func _timeout_now() -> float:
	return float(_cfg["timeout_sec"]) * _pace

func _adapt_pace(right: bool) -> void:
	if PolkadotsG.game.tutorial_mode:
		return
	if right:
		_pace_streak += 1
		if _pace_streak >= PACE_STREAK:
			_pace_streak = 0
			_pace = maxf(PACE_MIN, _pace * PACE_DOWN)
	else:
		_pace_streak = 0
		_pace = minf(PACE_MAX, _pace * PACE_UP)
