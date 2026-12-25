extends CanvasLayer

# Couples gameplay: each board shows an NC x NR grid of dino cards. Exactly ONE image
# appears TWICE (the two copies are placed non-adjacent unless the grid is too small).
# The player finds the pair and taps both cards. Modeled on the Dino game — same dino
# pictures, white zigzag card frame, dino background, phase machine, scoring and level
# flow (per-level time budget that advances the level when it elapses).

var game: GenericGameUtil

var current_level_id: int = 1

# --- level params (from CouplesLevelConfig) ---
var nc: int = 2
var nr: int = 2
var show_time_ms: float = 6000.0
var gap_ms: float = 1000.0
var duration_sec: int = 40

# --- board state ---
var _cards: Array = []          # [{node, img_idx, cell, pos:Vector2, rect:Rect2}]
var _target_cells: Array = []   # the two cell indices holding the duplicated image
var _selected: int = -1         # index into _cards of the currently selected card (-1 none)
var _answered: bool = false

# --- grid area (from _layout) ---
var _grid_left: float = 0.0
var _grid_top: float = 0.0
var _grid_w: float = 200.0
var _grid_h: float = 200.0

# --- phase machine ---
enum Phase { IDLE, SHOW, FEEDBACK, GAP }
var phase: int = Phase.IDLE
var _phase_start_ms: float = 0.0
var _show_start_ms: float = 0.0

# --- per-level stats ---
var total_rounds: int = 0
var total_corrects: int = 0
var times_to_answer: Array = []

# --- ui (built in code) ---
var _bg: TextureRect = null
var _instruction: Label = null
var _feedback: PARTS.Verdict = null
const LIT_BAR: GDScript = preload("res://scripts/lit_bar.gd")
const PARTS: GDScript = preload("res://scripts/card_parts.gd")   # the seal
var _bar_track: ColorRect = null
var _bar_fill: ColorRect = null
var _bar_full_w: float = 200.0
var _bar_h: float = 14.0

const CARD_SCRIPT: GDScript = preload("res://shared/scripts/card.gd")  # shared card (default thin frame)
const CARD_ASPECT: float = 566.0 / 374.0  # uniform card frame aspect: max dino img height / max width
                                          # (cards use FILL fit, so every card is exactly this aspect)
const WHITE: Color = Color(1, 1, 1, 1)
const FEEDBACK_MS: float = 950.0

# Right / wrong made for this game (devtools/make_answer_sounds.py); they replaced an arcade coin and a swoosh.
var correct_audio = preload("res://art/sounds/couples_right.ogg")
var wrong_audio = preload("res://art/sounds/couples_wrong.ogg")

signal sig_level_is_done(didwin: bool)
signal started_playing

func _ready() -> void:
	game = CouplesG.game
	game.sig_time_over.connect(_on_time_over)
	game.add_sound(self, "correct", correct_audio)
	game.add_sound(self, "wrong", wrong_audio)
	game.add_sound(self, "flip", preload("res://art/sounds/card_flip.ogg"))        # (an action sound, 2026-11-19: devtools/make_game_sounds.py)
	_build_ui()
	set_process(true)

# --- UI construction --------------------------------------------------------

func _build_ui() -> void:
	_bg = TextureRect.new()
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wall: ShaderMaterial = ShaderMaterial.new()          # painted on an old wall, lit over the cards (2026-12-24)
	wall.shader = preload("res://scripts/mural.gdshader")
	wall.set_shader_parameter("plaster", preload("res://art/plaster.png"))
	_bg.material = wall
	_bg.resized.connect(func() -> void: wall.set_shader_parameter("wall", _bg.size))
	add_child(_bg)

	_bar_track = ColorRect.new()
	_bar_track.color = Color(0, 0, 0, 0)
	_bar_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_track.draw.connect(func() -> void:
		LIT_BAR.draw(_bar_track, _bar_track.size, _bar_fill.size.x if _bar_fill.visible else 0.0, _bar_fill.color))
	add_child(_bar_track)
	_bar_fill = ColorRect.new()
	_bar_fill.color = Color(0.3, 0.8, 0.4, 1.0)
	_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_fill.visible = false
	_bar_fill.self_modulate.a = 0.0          # (its size and color only: the track draws both)
	_bar_fill.resized.connect(_bar_track.queue_redraw)
	_bar_fill.visibility_changed.connect(_bar_track.queue_redraw)
	add_child(_bar_fill)

	_instruction = _make_label(30, Color(1, 1, 1, 1))
	_instruction.text = "Tap the two matching cards"
	# add_child(_instruction)

	_feedback = PARTS.Verdict.new()
	add_child(_feedback)

func _make_label(font_size: int, col: Color) -> Label:
	var lbl: Label = Label.new()
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl

func _place(c: Control, x: float, y: float, w: float, h: float) -> void:
	c.position = Vector2(x, y)
	c.size = Vector2(w, h)
	c.custom_minimum_size = Vector2(w, h)

func _layout() -> void:
	var sw: float = float(MainGlobals.screen_size.x)
	var sh: float = float(MainGlobals.screen_size.y)
	var mob: bool = MainGlobals.is_mobile()
	var hh: float = float(MainGlobals.header_height)

	MainGlobals.set_font_size(_instruction, 28)

	# timeout bar just under the header (level label is moved down below it in main.gd)
	_bar_h = 22.0 if mob else 14.0
	var bar_x: float = 22.0
	var bar_y: float = hh + 4.0     # 4 up since the strip lost its 4-unit black line (2026-11-11)
	_bar_full_w = sw - bar_x * 2.0
	_place(_bar_track, bar_x, bar_y, _bar_full_w, _bar_h)
	_bar_fill.position = Vector2(bar_x, bar_y)
	_bar_fill.size = Vector2(_bar_full_w, _bar_h)

	# instruction below the (moved) level number
	var instr_line: float = 50.0 if mob else 38.0
	var text_top: float = hh + (96.0 if mob else 84.0)
	_place(_instruction, 0.0, text_top, sw, instr_line)

	# grid area: from below the instruction down to just above the app bottom button bar.
	# That bar is anchored to the full-canvas bottom and is taller than the footer reserve on
	# mobile (~70px vs ~44px desktop), so screen_size (sh) doesn't fully exclude it — subtract
	# its intrusion so the grid never runs under the bar on any platform.
	_grid_top = text_top + instr_line + (14.0 if mob else 10.0)
	var bar_h: float = 70.0 if mob else 44.0
	var bottom_reserve: float = maxf(20.0, bar_h - float(MainGlobals.footer_height) + 10.0)
	_grid_h = maxf(50.0, (sh - bottom_reserve) - _grid_top)
	var side: float = 16.0
	_grid_left = side
	_grid_w = sw - side * 2.0

	# feedback overlays the (fixed) center of the grid
	_feedback.r = 74.0 if mob else 56.0
	_place(_feedback, 0.0, _grid_top + _grid_h * 0.5 - 160.0, sw, 320.0)

	# reposition an existing board to the (possibly new) area
	if not _cards.is_empty():
		_position_cards()

# --- Level flow -------------------------------------------------------------

func new_game(_from_scratch: bool = true) -> void:
	game.level_is_done = false
	game.level_is_ready = false
	if _from_scratch:
		current_level_id = CouplesG.starting_level_id
	elif game.need_to_increase_level:
		current_level_id = mini(current_level_id + 1, CouplesLevelConfig.max_level())
	game.need_to_increase_level = false
	total_rounds = 0
	total_corrects = 0
	game.corrects = 0
	game.mistakes = 0
	times_to_answer.clear()
	_clear_board()
	_answered = false
	phase = Phase.IDLE
	if _bar_fill != null:
		_bar_fill.visible = false
	_load_level(current_level_id)
	_layout()
	call_deferred("_layout")  # re-apply once the menu->level transition settles (see dino)
	_feedback.hide()

	if game.tutorial_mode:
		# No "Find the two matching cards / Grid 2 x 2 / Board time..." wall in front of the
		# coach's first caption — the tutorial IS that explanation, one beat at a time.
		tutorial_no_deadline = true
		_layout()
		game.level_is_ready = true
		started_playing.emit()
		return
	# The shared briefing card (ResultCard) wraps prose itself and sets "Label: value" lines as a
	# table, so the sentence is written as a sentence.
	if not MainGlobals.sig_game_popup_closed.is_connected(_on_game_popup_closed):
		MainGlobals.sig_game_popup_closed.connect(_on_game_popup_closed)
	game.show_game_popup(self, "Level %d" % current_level_id,
		# parentheses required — `%` binds tighter than `+`
		# the level's facts only: what to find is the instructions screen's (2026-11-12)
		("Grid: %d x %d\n" +
		"Board time: %s\n" +
		"Total: %s") % [
			nc, nr, _fmt_secs(show_time_ms / 1000.0), _fmt_secs(float(duration_sec))
		])

func _on_game_popup_closed() -> void:
	if not game.level_is_done and not game.level_is_ready:
		_layout()
		game.level_is_ready = true
		started_playing.emit()

func stop_level() -> void:
	_clear_board()
	phase = Phase.IDLE
	_answered = true
	if _feedback != null:
		_feedback.hide()
	if _bar_fill != null:
		_bar_fill.visible = false

func _load_level(id: int) -> void:
	var def: Dictionary = game.endless_cfg(CouplesLevelConfig.get_level(id), CouplesLevelConfig.LEVELS, CouplesLevelConfig.ENDLESS)
	nc = maxi(2, int(def.get("nc", 2)))
	nr = maxi(2, int(def.get("nr", 2)))
	show_time_ms = float(def.get("show_time_sec", 6.0)) * 1000.0
	_pace_base_ms = show_time_ms
	_pace = 1.0
	_pace_streak = 0
	gap_ms = float(def.get("gap_sec", 1.0)) * 1000.0
	duration_sec = int(def.get("duration_sec", 40))

	var bgpath: String = "res://art/dinos/bk1.jpg"
	if ResourceLoader.exists(bgpath):
		_bg.texture = load(bgpath)

	game.set_reset_time_left(duration_sec)
	game.set_time_left(0, 0, duration_sec)
	game.level_label_changed("Level " + str(def.get("name", id)))

# --- Board construction -----------------------------------------------------

func _show_board() -> void:
	_clear_board()
	_build_board()
	_selected = -1
	_answered = false
	_feedback.hide()
	phase = Phase.SHOW
	_show_start_ms = game.game_time
	_phase_start_ms = game.game_time
	game.tutorial_notify("board_shown")   # no-op outside tutorial mode

func _build_board() -> void:
	var cells: int = nc * nr
	var avail: int = CouplesG.num_dinos()
	var num_distinct: int = mini(cells - 1, avail)

	# distinct dino image indices for this board
	var pool: Array = []
	for i in avail:
		pool.append(i)
	pool.shuffle()
	var imgs: Array = pool.slice(0, num_distinct)

	# one of them is the duplicated image
	var target_img: int = imgs[game.rng.randi_range(0, imgs.size() - 1)]
	_target_cells = _pick_target_cells(nc, nr)

	# fill the cell -> image map
	var content: Array = []
	content.resize(cells)
	content[_target_cells[0]] = target_img
	content[_target_cells[1]] = target_img
	var others: Array = imgs.duplicate()
	others.erase(target_img)
	var free_cells: Array = []
	for c in cells:
		if c != _target_cells[0] and c != _target_cells[1]:
			free_cells.append(c)
	free_cells.shuffle()
	for i in mini(others.size(), free_cells.size()):
		content[free_cells[i]] = others[i]

	# create cards, each with a transparent hit Control on top (GUI handles the coordinate
	# transform automatically — more robust than manual hit-testing in _input).
	for cell in cells:
		var img_idx: int = int(content[cell])
		var card = CARD_SCRIPT.new()
		card.fit = CARD_SCRIPT.Fit.FILL        # uniform frame; image stretched to fill it
		card.fixed_aspect = CARD_ASPECT
		add_child(card)
		card.setup(CouplesG.dino_texture(img_idx), WHITE)
		card.set_photo(true)                   # an old print's frame, not the white zigzag (2026-11-18)
		var idx: int = _cards.size()
		var hit: Control = Control.new()
		hit.mouse_filter = Control.MOUSE_FILTER_STOP
		hit.gui_input.connect(_on_card_gui_input.bind(idx))
		add_child(hit)
		_cards.append({"node": card, "hit": hit, "img_idx": img_idx, "cell": cell, "pos": Vector2.ZERO, "rect": Rect2()})
	# THE COUPLE NEVER SHARE A FRAME (the user: the same frame -- "especially the burn marks" -- would give them away):
	# every print's wear is its own random draw already; the two copies' scorches also go on OPPOSITE edges
	var first_of: Dictionary = {}
	for c in _cards:
		var im: int = int(c["img_idx"])
		if first_of.has(im):
			var side0: int = randi_range(0, 3)
			(first_of[im] as Node2D).set("burn_side", side0)
			(c["node"] as Node2D).set("burn_side", (side0 + 2) % 4)
		else:
			first_of[im] = c["node"]
	_position_cards()
	_deal_in()

# The cards are laid down one after another, all within a fifth of a second (any of them can be tapped at once).
func _deal_in() -> void:
	var step: float = 0.10 / float(maxi(1, _cards.size()))
	for k in _cards.size():
		var card: Node2D = _cards[k]["node"]
		var to_pos: Vector2 = _cards[k]["pos"]
		card.modulate.a = 0.0
		card.position = to_pos - Vector2(0.0, 14.0)
		var tw: Tween = card.create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(card, "modulate:a", 1.0, 0.10).set_delay(step * float(k))
		tw.tween_property(card, "position", to_pos, 0.12).set_delay(step * float(k))
		_cards[k]["move"] = tw

func _position_cards() -> void:
	# Card size is derived purely from the available grid area (`_grid_*`), so it adapts to any
	# platform/screen — no mobile/desktop-specific sizes. Between cards AND at the outer edges
	# we reserve exactly enough room for the enlarge pop: a selected card scales to 1.12, i.e.
	# grows ENLARGE/2 = 0.06 of its size on each side. So two adjacent cards need ENLARGE*size
	# of clear space between them, and an edge card needs ENLARGE/2*size to the area boundary.
	# Small absolute minimums (MIN_GAP/MIN_EDGE) keep un-enlarged cards from visually touching.
	var enlarge: float = 0.12
	var min_gap: float = 4.0
	var min_edge: float = 4.0

	# Largest card that fits each axis once those gaps/edges are reserved. Solving
	#   n*size + (n-1)*(enlarge*size + min_gap) + 2*(enlarge/2*size + min_edge) <= avail
	# gives  size <= (avail - (n-1)*min_gap - 2*min_edge) / (n*(1+enlarge)).
	var wfit: float = (_grid_w - float(nc - 1) * min_gap - 2.0 * min_edge) / (float(nc) * (1.0 + enlarge))
	var hfit: float = (_grid_h - float(nr - 1) * min_gap - 2.0 * min_edge) / (float(nr) * (1.0 + enlarge))
	var card_w: float = maxf(20.0, minf(wfit, hfit / CARD_ASPECT))
	var ch: float = card_w * CARD_ASPECT  # exact: couples cards use FILL fit at CARD_ASPECT

	var gap_x: float = enlarge * card_w + min_gap
	var gap_y: float = enlarge * ch + min_gap
	# a wide grid on a tall phone leaves room above and below: the rows take a share of it between them
	if nr > 1:
		var spare: float = _grid_h - (float(nr) * ch + float(nr - 1) * gap_y)
		gap_y += clampf(spare / float(nr + 1), 0.0, ch * 0.22)

	# Center the block (cards + inter-card gaps) in the grid area; leftover space becomes outer
	# margin, always >= the enlarge/2 edge room the fit reserved (more on the unconstrained axis).
	var block_w: float = float(nc) * card_w + float(nc - 1) * gap_x
	var block_h: float = float(nr) * ch + float(nr - 1) * gap_y
	var left0: float = _grid_left + maxf(0.0, (_grid_w - block_w) * 0.5)
	var top0: float = _grid_top + maxf(0.0, (_grid_h - block_h) * 0.5)

	for entry in _cards:
		var cell: int = entry["cell"]
		var r: int = cell / nc
		var c: int = cell % nc
		var card = entry["node"]
		if not is_instance_valid(card):
			continue
		card.set_width(card_w)
		var cx: float = left0 + float(c) * (card_w + gap_x) + card_w * 0.5
		var cy: float = top0 + float(r) * (ch + gap_y)
		var pos: Vector2 = Vector2(cx, cy)
		card.position = pos
		card.scale = Vector2(1, 1)
		card.z_index = 0
		card.modulate = WHITE
		entry["pos"] = pos
		entry["rect"] = Rect2(cx - card_w * 0.5, cy, card_w, ch)
		var hit = entry.get("hit", null)
		if hit != null and is_instance_valid(hit):
			hit.position = Vector2(cx - card_w * 0.5, cy)
			hit.size = Vector2(card_w, ch)

func _pick_target_cells(cols: int, rows: int) -> Array:
	# two cells with Chebyshev distance >= 2 (not 8-neighbors); fall back to any two
	# distinct cells when that's impossible (e.g. a 2x2 grid).
	var cells: int = cols * rows
	# Only HALF the time require the pair to be non-adjacent (Chebyshev distance >= 2).
	# Always requiring it has odd side effects -- e.g. in a 3x3 the center cell (a neighbor
	# of every other cell) could never be part of the couple. The other half allows any two
	# distinct cells, so the pair is sometimes adjacent.
	if game.rng.randf() < 0.5:
		for _attempt in 300:
			var a: int = game.rng.randi_range(0, cells - 1)
			var b: int = game.rng.randi_range(0, cells - 1)
			if a != b and _cheby(a, b, cols) >= 2:
				return [a, b]
	var x: int = game.rng.randi_range(0, cells - 1)
	var y: int = game.rng.randi_range(0, cells - 1)
	while y == x:
		y = game.rng.randi_range(0, cells - 1)
	return [x, y]

func _cheby(a: int, b: int, cols: int) -> int:
	return maxi(absi(a / cols - b / cols), absi(a % cols - b % cols))

func _clear_board() -> void:
	for entry in _cards:
		var node = entry["node"]
		if is_instance_valid(node):
			_fade_away(node)
		var hit = entry.get("hit", null)
		if hit != null and is_instance_valid(hit):
			hit.queue_free()
	_cards.clear()
	_target_cells = []
	_selected = -1

func _fade_away(node: Node2D) -> void:
	node.z_index = 0
	var tw: Tween = node.create_tween()
	tw.tween_property(node, "modulate:a", 0.0, 0.14)
	tw.tween_callback(node.queue_free)

# --- Selection / resolution -------------------------------------------------

func _highlight(idx: int, on: bool) -> void:
	if idx < 0 or idx >= _cards.size():
		return
	var entry: Dictionary = _cards[idx]
	var card = entry["node"]
	if not is_instance_valid(card):
		return
	var ch: float = (entry["rect"] as Rect2).size.y
	card.z_index = 10 if on else 0
	_ease(entry, Vector2(1.12, 1.12) if on else Vector2.ONE, (entry["pos"] as Vector2) - (Vector2(0.0, ch * 0.06) if on else Vector2.ZERO))
	_halo(entry, _GOLD if on else Color(_GOLD, 0.0))

# A card is picked up and put down, never jumps; one move at a time, the newer one wins.
const _GOLD: Color = Color(1.0, 0.80, 0.34)

func _ease(entry: Dictionary, to_scale: Vector2, to_pos: Vector2) -> void:
	var old: Tween = entry.get("move", null)
	if old != null:
		old.kill()
	var card: Node2D = entry["node"]
	var tw: Tween = card.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "scale", to_scale, 0.14)
	tw.tween_property(card, "position", to_pos, 0.14)
	tw.tween_property(card, "modulate:a", 1.0, 0.10)
	entry["move"] = tw

# A soft light round a card's edge, behind it: gold for the one picked, green for the couple at the end.
func _halo(entry: Dictionary, col: Color) -> void:
	var glow: Panel = entry.get("glow", null)
	if glow == null:
		if col.a <= 0.0:
			return
		var card: Node2D = entry["node"]
		var sz: Vector2 = (entry["rect"] as Rect2).size
		glow = Panel.new()
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = Color.WHITE
		sb.set_corner_radius_all(6)
		sb.shadow_color = Color(1, 1, 1, 0.55)
		sb.shadow_size = int(maxf(8.0, sz.x * 0.10))
		glow.add_theme_stylebox_override("panel", sb)
		glow.position = Vector2(-sz.x * 0.5 - 4.0, -4.0)
		glow.size = sz + Vector2(8.0, 8.0)
		glow.modulate = Color(col, 0.0)
		card.add_child(glow)
		card.move_child(glow, 0)
		entry["glow"] = glow
	var tw: Tween = glow.create_tween()
	tw.tween_property(glow, "modulate", col, 0.14)

func _on_card_tapped(idx: int) -> void:
	# ignore a too-early tap (e.g. a leftover press as the board appears)
	if game.game_time - _show_start_ms < 150.0:
		return
	game.play_sound("flip")
	if _selected < 0:
		_selected = idx
		_highlight(idx, true)
		game.tutorial_notify("card_selected")
	elif _selected == idx:
		_highlight(idx, false)
		_selected = -1
		game.tutorial_notify("card_deselected")
	else:
		var is_match: bool = int(_cards[_selected]["img_idx"]) == int(_cards[idx]["img_idx"])
		if is_match:
			# correct: enlarge the 2nd card too and leave BOTH enlarged until the board clears
			_highlight(idx, true)
		else:
			_highlight(_selected, false)
		_selected = -1
		_resolve(is_match, false)

func _resolve(is_correct: bool, timed_out: bool) -> void:
	if _answered:
		return
	_answered = true
	var said: String = ""
	total_rounds += 1
	_reveal_target()
	if is_correct:
		total_corrects += 1
		var elapsed: float = game.game_time - _show_start_ms
		times_to_answer.append(maxf(elapsed, 0.0))
		while times_to_answer.size() > GenericGameUtil.MAX_TRIALS_PER_SESSION:
			times_to_answer.remove_at(0)
		var bonus: int = maxi(0, 10 - int(elapsed / 700.0))
		game.add_score_and_time(15 + bonus, 0)
		game.add_correct_or_mistake(1, 0)
		_adapt_pace(true)
		game.play_sound("correct")
		said = "Correct!"
	else:
		var penalty: int = mini(4, maxi(0, game.score))
		game.add_score_and_time(-penalty, 0)
		game.add_correct_or_mistake(0, 1)
		_adapt_pace(false)
		game.play_sound("wrong")
		said = "Too slow" if timed_out else "Wrong"
	_feedback.say(said, is_correct)
	_tutorial_last_right = is_correct
	game.tutorial_notify("answered")
	game.tutorial_notify("answered_right" if is_correct else "answered_wrong")
	MainGlobals.global_update_hud()
	phase = Phase.FEEDBACK
	_phase_start_ms = game.game_time

func _reveal_target() -> void:
	# light the correct pair green so the player always sees the answer
	for entry in _cards:
		if _target_cells.has(entry["cell"]):
			var card = entry["node"]
			if is_instance_valid(card):
				_halo(entry, Color(0.35, 0.95, 0.42))
				card.z_index = 10
				_ease(entry, Vector2(1.12, 1.12), (entry["pos"] as Vector2) - Vector2(0.0, (entry["rect"] as Rect2).size.y * 0.06))

# --- Frame update -----------------------------------------------------------

func _can_play() -> bool:
	return game.playing and not game.paused() and not game.level_is_done and game.level_is_ready

func _process(_dt: float) -> void:
	if not _can_play():
		return
	var now: float = game.game_time
	match phase:
		Phase.IDLE:
			_bar_fill.visible = false
			_show_board()
		Phase.SHOW:
			if tutorial_no_deadline:
				# A tutorial must not lose a board out from under the lesson. The board clock is
				# only 6s on level 1 and the doing steps run unpaused, so a first-timer hunting
				# for the pair times out mid-explanation. The bar stays on screen, held full, so
				# the step that points at it still has something to point at.
				_bar_fill.visible = true
				_bar_fill.size = Vector2(_bar_full_w, _bar_h)
				_bar_fill.color = Color(0.3, 0.8, 0.4, 1.0)
			else:
				var frac: float = clampf(1.0 - (now - _show_start_ms) / show_time_ms, 0.0, 1.0)
				_bar_fill.visible = true
				_bar_fill.size = Vector2(_bar_full_w * frac, _bar_h)
				_bar_fill.color = Color(0.9, 0.3, 0.25, 1.0).lerp(Color(0.3, 0.8, 0.4, 1.0), frac)
				if now - _show_start_ms >= show_time_ms:
					_resolve(false, true)
		Phase.FEEDBACK:
			_bar_fill.visible = false
			if now - _phase_start_ms >= FEEDBACK_MS:
				phase = Phase.GAP
				_phase_start_ms = now
				_feedback.leave()
		Phase.GAP:
			_bar_fill.visible = false
			if now - _phase_start_ms >= gap_ms:
				_show_board()

# --- Input (tap cards) ------------------------------------------------------

func _on_card_gui_input(event: InputEvent, idx: int) -> void:
	# Handle ONLY the mouse-button press. Both mouse->touch and touch->mouse emulation are
	# on, so a single tap fires a mouse event AND a touch event; processing both would
	# select then immediately deselect the card (net nothing). Mouse-button alone covers
	# both mouse and touch.
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		return
	if not _can_play() or phase != Phase.SHOW or _answered:
		return
	get_viewport().set_input_as_handled()
	_on_card_tapped(idx)

# --- Level completion -------------------------------------------------------

func _on_time_over() -> void:
	if game.level_is_done:
		return
	_level_done(true)

func _level_done(didwin: bool) -> void:
	if game.tutorial_mode:
		# duration_sec running out mid-lesson would drop a level-completed popup on the coach.
		return
	if game.level_is_done:
		return
	game.level_is_done = true
	_clear_board()
	_feedback.hide()
	game.sig_level_is_done.emit(didwin)
	if not didwin:
		sig_level_is_done.emit(false)
		return
	var pct: int = pct_correct()
	var need: int = int(CouplesLevelConfig.get_level(current_level_id).get("pass_pct", 70))
	# Passing is a RESULT, not a formality: below the level's own accuracy the SAME level comes
	# round again instead of the next one.
	var passed: bool = pct >= need
	MainGlobals.global_level_is_done(passed)
	if current_level_id >= CouplesLevelConfig.max_level():
		sig_level_is_done.emit(true)
		return
	game.need_to_increase_level = passed   # a failed level is played again
	if not MainGlobals.sig_level_done_popup_closed.is_connected(_on_level_done_popup_closed):
		MainGlobals.sig_level_done_popup_closed.connect(_on_level_done_popup_closed)
	var extra: String = "\n\nAccuracy: %d%%\nMean time: %s\n\n%s" % [
		pct,
		GenericGameUtil.secs(mean_response_time_ms()) if not times_to_answer.is_empty() else "N/A",
		_progress_line(passed, need)
	]
	game.show_level_done_popup(self, "", "", current_level_id, extra, passed)

# What the player gets next, in words.
func _progress_line(passed: bool, need: int) -> String:
	if not passed:
		return "You need at least %d%% accuracy to pass to the next level." % need
	return "Level passed. On to level %d." % (current_level_id + 1)

func _on_level_done_popup_closed() -> void:
	sig_level_is_done.emit(true)

func mean_response_time_ms() -> int:
	if times_to_answer.is_empty():
		return 9999
	var s: float = 0.0
	for t in times_to_answer:
		s += t
	return roundi(s / times_to_answer.size())

func pct_correct() -> int:
	if total_rounds == 0:
		return 0
	return roundi(100.0 * float(total_corrects) / float(total_rounds))

func _fmt_secs(s: float) -> String:
	var t: int = int(round(s))
	if t >= 60:
		return "%d:%02d min" % [t / 60, t % 60]
	return "%d sec" % t

func tick() -> void:
	pass

# --- tutorial staging -------------------------------------------------------
#
# No freeze work is needed for the CAPTIONS: _can_play() requires `not game.paused()`, and the
# board deadline is measured in game.game_time, which excludes paused time — so a caption stops
# the board, the timeout bar and the gap between boards together.
#
# The doing steps are a different matter: those run unpaused, and level 1 gives only 6s per board.
# A first-timer being told to find the matching pair can easily spend longer than that, and losing
# the board to a timeout in the middle of the lesson teaches nothing.
var tutorial_no_deadline: bool = false

# --- things for the coach to point at (all in SCREEN coordinates) -----------

func tutorial_has_board() -> bool:
	return not _cards.is_empty() and phase == Phase.SHOW

func tutorial_grid_rect() -> Rect2:
	var res: Rect2 = Rect2()
	for entry in _cards:
		var r: Rect2 = entry["rect"]
		if r.size.x <= 0.0:
			continue
		res = r if res.size.x <= 0.0 else res.merge(r)
	return res

# The card the player has currently picked up, so the coach can talk about the selection.
func tutorial_selected_rect() -> Rect2:
	if _selected < 0 or _selected >= _cards.size():
		return Rect2()
	return _cards[_selected]["rect"]

func tutorial_has_selection() -> bool:
	return _selected >= 0

# The OTHER half of the pair — the one still to be tapped once the player has picked one up.
# Reads the board, not the tutorial's assumptions, so it cannot disagree with what is on screen.
func tutorial_twin_rect() -> Rect2:
	if _selected < 0 or _selected >= _cards.size():
		return Rect2()
	var want: int = int(_cards[_selected]["img_idx"])
	for i in _cards.size():
		if i != _selected and int(_cards[i]["img_idx"]) == want:
			return _cards[i]["rect"]
	return Rect2()

# Whether the card the player picked up is actually one of the matching pair.
func tutorial_selection_is_pair() -> bool:
	return _selected >= 0 and _target_cells.has(int(_cards[_selected]["cell"]))

# Both halves of the answer, for the step that explains a wrong guess.
func tutorial_pair_rect() -> Rect2:
	var res: Rect2 = Rect2()
	for entry in _cards:
		if not _target_cells.has(int(entry["cell"])):
			continue
		var r: Rect2 = entry["rect"]
		res = r if res.size.x <= 0.0 else res.merge(r)
	return res

# Whether the board just resolved was answered correctly, so the coach can react to what actually
# happened rather than assuming the player got it right.
var _tutorial_last_right: bool = false

func tutorial_last_was_right() -> bool:
	return _tutorial_last_right

# The countdown bar: the deadline a first-timer does not know exists.
func tutorial_bar_rect() -> Rect2:
	if _bar_track == null or not is_instance_valid(_bar_track):
		return Rect2()
	return _bar_track.get_global_rect()

# THE ADAPTIVE PACE (2026-11-15). The level's time limit is only where a player STARTS: three right in a
# row shorten it by PACE_DOWN, any miss lengthens it by PACE_UP, between PACE_MIN and PACE_MAX times the
# level's value. So the game speeds up as the player gets better instead of running every player at
# one fixed pace (the engagement audit: "moves on by itself, never adapts"). The same staircase as
# Pinpoint's flash; not in the tutorial.
const PACE_DOWN: float = 0.85
const PACE_UP: float = 1.20
const PACE_STREAK: int = 3
const PACE_MIN: float = 0.45
const PACE_MAX: float = 1.50
var _pace: float = 1.0
var _pace_streak: int = 0
var _pace_base_ms: float = 0.0

func _adapt_pace(right: bool) -> void:
	if game.tutorial_mode or _pace_base_ms <= 0.0:
		return
	if right:
		_pace_streak += 1
		if _pace_streak >= PACE_STREAK:
			_pace_streak = 0
			_pace = maxf(PACE_MIN, _pace * PACE_DOWN)
	else:
		_pace_streak = 0
		_pace = minf(PACE_MAX, _pace * PACE_UP)
	show_time_ms = _pace_base_ms * _pace
