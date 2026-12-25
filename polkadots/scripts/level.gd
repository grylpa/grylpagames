extends CanvasLayer

signal sig_level_is_done(level_id: int, avg_time_ms: int, pct_correct: int)
signal update_score(delta: int)

const _FEEDBACK_OK_COLOR: Color = Color(0.25, 1.0, 0.35, 1.0)
const _FEEDBACK_BAD_COLOR: Color = Color(1.0, 0.38, 0.38, 1.0)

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
var _panels_bk_color: Color = Color.ORANGE
var _dots_color: Color = Color.BLACK
var _letters_color: Color = Color.BLACK
var _timeout_bar: ProgressBar = null
var _timeout_fill_style: StyleBoxFlat = null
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
var _style_panel: StyleBoxFlat = null
var _style_normal: StyleBoxFlat = null
var _style_hover: StyleBoxFlat = null
var _style_pressed: StyleBoxFlat = null

func _ready() -> void:
	$CharViewport.size = Vector2i(256, 256)
	$CharViewport.transparent_bg = true
	$CharViewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	%CharLabel.add_theme_font_override("font", MainGlobals.get_system_sans_font())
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
	var style_bg: StyleBoxFlat = StyleBoxFlat.new()
	style_bg.bg_color = Color(0.15, 0.15, 0.15, 0.5)
	_timeout_fill_style = StyleBoxFlat.new()
	_timeout_fill_style.bg_color = Color(0.3, 0.85, 0.3, 1.0)
	_timeout_bar = ProgressBar.new()
	_timeout_bar.max_value = 1.0
	_timeout_bar.value = 1.0
	_timeout_bar.show_percentage = false
	_timeout_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_timeout_bar.offset_top = -4.0
	_timeout_bar.offset_bottom = 0.0
	_timeout_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timeout_bar.z_index = 10
	_timeout_bar.add_theme_stylebox_override("background", style_bg)
	_timeout_bar.add_theme_stylebox_override("fill", _timeout_fill_style)
	$"Root".add_child(_timeout_bar)
	_timeout_bar.hide()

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
	_timeout_bar.value = progress
	_timeout_fill_style.bg_color = Color(0.3, 0.85, 0.3, 1.0).lerp(Color(0.9, 0.2, 0.2, 1.0), 1.0 - progress)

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
	# Build and apply the box style early so it's ready before GameArea is shown
	# THE FORM, not the colors: the panel and letter colors are set per level and are part of the
	# stimulus, so they are untouched. The panels are rounded with a soft shadow, and the options are
	# RAISED tiles -- lifted on a soft shadow, which shrinks when pressed.
	# They had square-ish corners and a bluish border that clashed with every panel color.
	# One light, from the top left, for everything: every shadow falls down and to the right. The
	# options' shadows used to be cut off square by the button's own clip_contents (so each had a
	# square dark block under its rounded bottom), and fell straight down while the light elsewhere
	# in the app comes from the top left.
	_style_panel = StyleBoxFlat.new()
	_style_panel.bg_color = _panels_bk_color
	_style_panel.set_corner_radius_all(5)      # a square of fabric, not a rounded card
	_style_panel.shadow_color = Color(0, 0, 0, 0.40)
	_style_panel.shadow_size = 10
	_style_panel.shadow_offset = Vector2(5, 6)
	_style_panel.anti_aliasing = true
	# ONE shadow per option: a soft drop shadow, no darker lip under it as well (the two read as a
	# double shadow)
	_style_normal = _style_panel.duplicate() as StyleBoxFlat
	_style_normal.shadow_size = 8
	_style_normal.shadow_offset = Vector2(4, 5)
	_style_hover = _style_normal.duplicate() as StyleBoxFlat
	_style_hover.bg_color = _panels_bk_color.lightened(0.08)
	_style_pressed = _style_normal.duplicate() as StyleBoxFlat
	_style_pressed.bg_color = _panels_bk_color.darkened(0.10)
	_style_pressed.shadow_size = 2
	_style_pressed.shadow_offset = Vector2(1, 1)
	%DotsInnerPanel.add_theme_stylebox_override("panel", _style_panel)
	_dress_cloths()

	var dots_panel: Control = $"Root/GameArea/HBox/DotsPanel"
	var opts_panel: Control = $"Root/GameArea/HBox/OptionsPanel"
	var dots_margin: MarginContainer = $"Root/GameArea/HBox/DotsPanel/DotsMargin"

	# the two holders draw nothing: their default pale frame sat round the panels like a mat
	for holder: Control in [dots_panel, opts_panel]:
		holder.add_theme_stylebox_override("panel", StyleBoxEmpty.new())

	# Zero out minimum sizes so large fonts don't push the layout beyond the viewport
	# (not clipped: a clip there cut the panels' and the options' shadows off square)
	dots_panel.custom_minimum_size = Vector2(0, 0)
	opts_panel.custom_minimum_size = Vector2(0, 0)
	%OptionsVBox.custom_minimum_size = Vector2(0, 0)

	dots_panel.size_flags_stretch_ratio = 2.0
	for prop: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		dots_margin.add_theme_constant_override(prop, 10)

func _load_cfg() -> void:
	var diff: int = clamp(_level - 1, 0, PolkadotsLevelConfig.LEVELS.size() - 1)
	_cfg = PolkadotsG.game.endless_cfg(PolkadotsLevelConfig.LEVELS[diff], PolkadotsLevelConfig.LEVELS, PolkadotsLevelConfig.ENDLESS)	
	_pace = 1.0                       # the adaptive pace starts afresh with every level
	_pace_streak = 0
	_panels_bk_color = _cfg.get("bk_color", PolkadotsLevelConfig.default_bk_color)
	_letters_color = _cfg.get("letter_color", PolkadotsLevelConfig.default_letters_color)
	_dots_color = _cfg.get("dot_color", PolkadotsLevelConfig.default_dots_color)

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
	%CharLabel.add_theme_font_size_override("font_size", 200)
	# Ensure the right number of persistent buttons exist; reset their appearance
	%DotsInnerPanel.add_theme_stylebox_override("panel", _style_panel)
	_ensure_option_buttons_count(int(_cfg["num_options"]))
	_dress_cloths()
	for btn in _option_buttons:
		btn.text = ""
		btn.modulate = Color.WHITE
		var glyph: Label = btn.get_meta("glyph")
		glyph.text = ""
		glyph.add_theme_color_override("font_color", _letters_color)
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
	%CharLabel.add_theme_font_size_override("font_size", 200)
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
	_timeout_fill_style.bg_color = Color(0.3, 0.85, 0.3, 1.0)
	_timeout_bar.value = 1.0
	_timeout_bar.show()

	var opt_sec: float = float(_cfg["option_display_sec"])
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
func _count_inside(ch: String, positions: Array, display_size: Vector2, rid: int) -> int:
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
		var px: int = int(pos.x / display_size.x * float(tw))
		var py: int = int(pos.y / display_size.y * float(th))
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

	var display_size: Vector2 = %DotsDisplay.size
	if display_size.x < 10.0 or display_size.y < 10.0:
		display_size = Vector2(260.0, 480.0)

	# Erode in image space: dot_radius screen-px → image-px
	var dot_radius_cfg: float = float(_cfg["dot_radius"])
	var erode_px: int = max(1, int(ceil(dot_radius_cfg * float(iw) / display_size.x)))

	# Collect pixels strictly inside the letter via erosion.
	# If the full erosion radius leaves nothing (e.g. thin strokes at small font sizes),
	# halve the erosion and retry until at least some pixels are found.
	var letter_pixels: Array = []
	var try_erode: int = erode_px
	while letter_pixels.is_empty():
		for y in range(ih):
			for x in range(iw):
				if img.get_pixel(x, y).a > 0.7:
					var ok: bool = true
					for dy in range(-try_erode, try_erode + 1):
						for dx in range(-try_erode, try_erode + 1):
							if dx * dx + dy * dy > try_erode * try_erode:
								continue
							var nx: int = x + dx
							var ny: int = y + dy
							if nx < 0 or ny < 0 or nx >= iw or ny >= ih or img.get_pixel(nx, ny).a <= 0.7:
								ok = false
								break
						if not ok:
							break
					if ok:
						letter_pixels.append(Vector2(float(x) / iw, float(y) / ih))
		if not letter_pixels.is_empty() or try_erode == 0:
			break
		try_erode = max(0, try_erode / 2)

	if letter_pixels.is_empty():
		return force

	var dot_radius: float = float(_cfg["dot_radius"])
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

	var density: float = float(_cfg["dot_density"]) / 100.0
	var total_count: int = max(MIN_DOTS, int(letter_pixels.size() * density))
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
			var inside: int = await _count_inside(cand, positions, display_size, rid)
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
	%DotsDisplay.set_dots(positions, dot_radius, tex, Rect2(Vector2.ZERO, display_size), _dots_color)
	PolkadotsG.game.play_sound("dots")
	return true

# THE CLOTH (2026-11-12, the dressmaker's table: polka_cloth.gd): the dot panel is a square of fabric
# pinned at its corners, each option a cloth label with a stitched seam. Under the dots and the letters;
# its color is the level's panel color, never changed (it is part of the stimulus).
var _panel_cloth: PolkaCloth = null
var _thread: ShaderMaterial = null

func _dress_cloths() -> void:
	if _thread == null:
		_thread = ShaderMaterial.new()
		_thread.shader = preload("res://polkadots/scripts/stitched.gdshader")
	if _panel_cloth == null or not is_instance_valid(_panel_cloth):
		_panel_cloth = PolkaCloth.new()
		_panel_cloth.pins = true
		_panel_cloth.inset = 9.0
		%DotsInnerPanel.add_child(_panel_cloth)
		%DotsInnerPanel.move_child(_panel_cloth, 0)
	_panel_cloth.set_cloth(_panels_bk_color)
	for btn in _option_buttons:
		var cl: PolkaCloth = btn.get_node_or_null("Cloth") as PolkaCloth
		if cl == null:
			cl = PolkaCloth.new()
			cl.name = "Cloth"
			cl.inset = 6.0
			btn.add_child(cl)
			btn.move_child(cl, 0)
		cl.set_cloth(_panels_bk_color)

# ── Option buttons ─────────────────────────────────────────────────────────────

# Ensures exactly n persistent buttons exist. Creates new ones if needed; removes extras.
# Does NOT set text or connect signals.
func _ensure_option_buttons_count(n: int) -> void:
	while _option_buttons.size() > n:
		_option_buttons.pop_back().queue_free()
	# Refresh styles on existing buttons in case _apply_layout was called
	for btn in _option_buttons:
		btn.add_theme_stylebox_override("normal", _style_normal)
		btn.add_theme_stylebox_override("hover", _style_hover)
		btn.add_theme_stylebox_override("pressed", _style_pressed)
	while _option_buttons.size() < n:
		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(0, 0)
		# NOT clip_contents: it would cut the shadow off square (the letter is sized to fit anyway)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.add_theme_stylebox_override("normal", _style_normal)
		btn.add_theme_stylebox_override("hover", _style_hover)
		btn.add_theme_stylebox_override("pressed", _style_pressed)
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		# The letter is drawn by a child Label rather than the Button's own text.
		# A Button's minimum height is driven by its text, which would push the
		# size-to-content container chain (VBox → Panel → HBox) past the screen for
		# large fonts. The Label is anchored to the Button center and sized to its
		# own content (grow both ways from the center), so it is always centered,
		# auto-recenters when the letter/font changes, and does NOT contribute to the
		# Button's minimum size. Its size is capped to the button (_configure_option_buttons).
		var glyph: Label = Label.new()
		glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glyph.anchor_left = 0.5
		glyph.anchor_top = 0.5
		glyph.anchor_right = 0.5
		glyph.anchor_bottom = 0.5
		glyph.grow_horizontal = Control.GROW_DIRECTION_BOTH
		glyph.grow_vertical = Control.GROW_DIRECTION_BOTH
		glyph.add_theme_font_override("font", MainGlobals.get_system_sans_font())
		glyph.add_theme_color_override("font_color", _letters_color)
		btn.add_child(glyph)
		glyph.material = _thread
		btn.set_meta("glyph", glyph)
		%OptionsVBox.add_child(btn)
		_option_buttons.append(btn)

# Sets text, font size, and pressed signal on existing buttons for the current round.
func _configure_option_buttons() -> void:
	var n: int = _option_buttons.size()
	var sep: float = 8.0
	var vbox_h: float = %OptionsVBox.size.y
	if vbox_h < 50.0:
		vbox_h = 550.0
	var max_btn_h: float = (vbox_h - float(n - 1) * sep) / float(n)
	var letter_size: int = min(int(_cfg["letter_size"]), int(max_btn_h / 1.4))
	for i in range(n):
		var btn: Button = _option_buttons[i]
		var glyph: Label = btn.get_meta("glyph")
		glyph.text = _option_chars[i]
		glyph.add_theme_font_size_override("font_size", letter_size)
		glyph.add_theme_color_override("font_color", _letters_color)
		for conn in btn.pressed.get_connections():
			btn.pressed.disconnect(conn["callable"])
		var idx: int = i
		btn.pressed.connect(func(): _on_option_pressed(idx))

# ── Input handling ────────────────────────────────────────────────────────────

func _on_option_pressed(idx: int) -> void:
	if not _can_click:
		return
	_can_click = false
	_timeout_bar.hide()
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

	var btn: Button = _option_buttons[idx]
	var btn_center: Vector2 = btn.global_position + btn.size * 0.5

	%DotsDisplay.reveal_letter()

	_adapt_pace(correct)
	if correct:
		_rounds_correct += 1
		update_score.emit(10)
		PolkadotsG.game.play_sound("correct")
		_show_feedback_popup(btn_center, "+10", true)
	else:
		update_score.emit(0)
		PolkadotsG.game.play_sound("wrong")
		_show_feedback_popup(btn_center, "→ " + _correct_char, false)

	var rid: int = _round_id
	await %DotsDisplay.reveal_finished
	if _round_id != rid or not is_inside_tree():
		return
	_next_or_finish()

func _on_timeout_timer_timeout() -> void:
	if not _can_click:
		return
	_can_click = false
	_timeout_bar.hide()
	$HideOptionsTimer.stop()

	_rounds_done += 1
	_total_response_time_ms += _timeout_now() * 1000.0
	_adapt_pace(false)

	update_score.emit(0)
	PolkadotsG.game.play_sound("wrong")
	%DotsDisplay.reveal_letter()

	var opts_center: Vector2 = %OptionsVBox.global_position + %OptionsVBox.size * 0.5
	_show_feedback_popup(opts_center, "→ " + _correct_char, false)

	var rid: int = _round_id
	await %DotsDisplay.reveal_finished
	if _round_id != rid or not is_inside_tree():
		return
	_next_or_finish()

func _on_hide_options_timer_timeout() -> void:
	_options_hidden = true
	for btn in _option_buttons:
		var glyph: Label = btn.get_meta("glyph")
		glyph.add_theme_color_override("font_color", Color(0, 0, 0, 0))

func _show_feedback_popup(screen_pos: Vector2, text: String, is_correct: bool) -> void:
	var font_size: int = 44 if is_correct else 60
	var travel: float = 100.0 if is_correct else 130.0
	var duration: float = 0.8 if is_correct else 1.1
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_override("font", MainGlobals.get_system_sans_font())
	label.add_theme_color_override("font_color", _FEEDBACK_OK_COLOR if is_correct else _FEEDBACK_BAD_COLOR)
	label.add_theme_font_size_override("font_size", font_size)
	# a thick dark outline: it rises over panels of any color (red on a red panel was invisible)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.03, 0.9))
	label.add_theme_constant_override("outline_size", 12)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(200, 0)
	label.pivot_offset = Vector2(100, 0)
	label.position = screen_pos - Vector2(100, font_size)
	label.z_index = 20
	add_child(label)
	var tween: Tween = create_tween()
	tween.tween_property(label, "scale", Vector2(1.25, 1.25), 0.08)
	tween.tween_property(label, "scale", Vector2(1.0, 1.0), 0.08)
	tween.parallel().tween_property(label, "position:y", screen_pos.y - travel, duration)
	tween.parallel().tween_property(label, "modulate:a", 0.0, duration)
	tween.tween_callback(label.queue_free)

func _flash_correct_button() -> void:
	var correct_idx: int = _option_chars.find(_correct_char)
	if correct_idx < 0 or correct_idx >= _option_buttons.size():
		return
	var btn: Button = _option_buttons[correct_idx]
	btn.modulate = Color(0.3, 1.0, 0.4, 1.0)
	var tween: Tween = create_tween()
	tween.tween_property(btn, "modulate", Color.WHITE, 0.7)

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
