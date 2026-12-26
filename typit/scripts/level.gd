extends CanvasLayer

# NIGHT WIRE's level (was Typit until 2026-12-05). A telegraph office at night: each telegram comes in on strips of tape
# pasted on a form; the player types it out on the office's keyboard and presses Send before its train leaves (the wall
# clock). A level is `telegrams` of them at the level's pace; then a result card says whether it was passed.
#
# DRAWN IN LAYERS, so a phone draws little each frame (CLAUDE.md "Menu frame rate"):
#   _bg     DrawnOnce: the wall, the picture rail, the desk's wood, the lamp's pool, the keyboard's deck -- redrawn only
#           when the layout changes (a new level's keyboard)
#   _form   the telegram form: its paper is a DrawnOnce, its text a Control redrawn on each key; it SLIDES in from the
#           left and out to the right (its position only)
#   _keys   DrawnOnce: every key at rest; redrawn when Shift or the number layer changes
#   _live   redrawn each frame, and cheap: the pressed key, the caret, the wall clock, the plaque
#
# The taps are measured exactly as Typit measured them (the key's rect, a capsule along its middle for the aim), so
# the Keys tab's tap map and the "off center" numbers carry on.

signal sig_level_saved
@warning_ignore("unused_signal")            # (main.gd listens to it, like every game's)
signal sig_show_main_menu

const ROW0: String = "QWERTYUIOP"
const ROW1: String = "ASDFGHJKL"
const ROW2: String = "ZXCVBNM"
const KEY_GAP: float = 4.0

const OUTLIER_IQR_FACTOR: float = 3.0
const MIN_INTER_KEY_MS: float = 40.0

const SLIDE_MS: float = 420.0
const KEY_ANIM_DUR: float = 90.0
const MISSED_HOLD_MS: float = 900.0       # the stamp stays in view this long before the form goes
const SENT_HOLD_MS: float = 750.0

enum Phase { IDLE, BRIEF, ARRIVE, TYPE, LEAVE, DONE }

# ---- palette ----
const INK: Color = Color(0.11, 0.12, 0.20)
const TAPE_INK: Color = Color(0.16, 0.14, 0.12)
const RED_INK: Color = Color(0.66, 0.16, 0.12)
const PAPER: Color = Color(0.945, 0.925, 0.855)
const TAPE: Color = Color(0.965, 0.945, 0.880)
const BRASS: Color = Color(0.80, 0.63, 0.32)
const IVORY: Color = Color(0.95, 0.92, 0.84)

var game: GenericGameUtil
var _phase: int = Phase.IDLE
var _level: int = 1
var _cfg: Dictionary = {}

# the level's telegrams
var _texts: Array = []
var _tele: int = 0

# this telegram
var _target: String = ""
var _target_pos: int = 0
var _char_correctness: Array = []   # bool per typed position
var _char_pressed: Array = []       # what was actually typed there
var _type_ms: float = 0.0           # time on this telegram (counts only while typing, not paused)
var _deadline_ms: float = 1.0
var _slide_ms: float = 0.0
var _hold_ms: float = 0.0
var _missed: bool = false           # this telegram's train left: the form wears the stamp
var _stamped: bool = false          # the form wears a stamp (sent or missed) as it leaves
var _stamp_note: String = ""        # the stamp's second line: how this telegram went
var _stamp_ok: bool = false         # this telegram passed
var _tele_mistakes: int = 0         # wrong keys on this telegram

# the level's totals
var _lv_correct: int = 0
var _lv_letters: int = 0
var _lv_keystrokes: int = 0
var _lv_mistakes: int = 0
var _lv_ms: float = 0.0
var _lv_late: int = 0
var _lv_passed: int = 0             # telegrams that PASSED: sent before the train, few enough letters wrong
var _inter_key_times: Array = []
var _last_press_ms: float = -1.0
var _clock_ms: float = 0.0          # the level's own clock, for the gaps between keys

# per expected-key hit data (the Keys tab)
var _key_hits: Dictionary = {}
var _key_hit_dists: Dictionary = {}
var _key_taps: Dictionary = {}

# keyboard
var _keys_alpha: Array = []
var _keys_num: Array = []
var _show_num_layer: bool = false
var _key_w: float = 62.0
var _key_h: float = 58.0
var _row_gap: float = 4.0
var _case_sensitive: bool = false
var _shift_on: bool = false

# feedback
var _pressed_label: String = ""
var _key_press_anim_ms: float = 0.0
var _blink_ms: float = 0.0

var _sw: float = 680.0
var _sh: float = 748.0
var _wall_h: float = 110.0
var _form_rect: Rect2 = Rect2()
var _caret_at: Rect2 = Rect2()      # where the caret goes (the form's own space), worked out when the text is drawn
var _tape_mark_at: Vector2 = Vector2.ZERO
var _text_fs: int = 26

var _text_font: Font = null
var _mono_font: Font = null
var _sym_font: Font = null

var _last_tap_wall_ms: int = -100

@onready var _canvas: Control = $TypeCanvas
var _bg: DrawnOnce = null
var _form: Control = null
var _paper: DrawnOnce = null
var _form_text: Control = null
var _keys: DrawnOnce = null
var _live: Control = null

const KEY_AUDIO: AudioStream = preload("res://art/sounds/typit_key.ogg")
const BACK_AUDIO: AudioStream = preload("res://art/sounds/typit_back.ogg")
const MISS_AUDIO: AudioStream = preload("res://art/sounds/typit_miss.ogg")
const DONE_AUDIO: AudioStream = preload("res://art/sounds/typit_done.ogg")
const MISSED_AUDIO: AudioStream = preload("res://art/sounds/typit_missed.ogg")

func _ready() -> void:
	game = TypitG.game
	game.add_sound(self, "key", KEY_AUDIO)
	game.add_sound(self, "back", BACK_AUDIO)
	game.add_sound(self, "miss", MISS_AUDIO)
	game.add_sound(self, "done", DONE_AUDIO)
	game.add_sound(self, "missed", MISSED_AUDIO)
	game.set_sound_volume("key", -11.0)
	game.set_sound_volume("back", -11.0)
	game.set_sound_volume("miss", -8.0)
	game.set_sound_volume("done", -7.0)
	game.set_sound_volume("missed", -5.0)
	_text_font = MainGlobals.get_text_font()
	_sym_font = MainGlobals.get_system_sans_font()
	_mono_font = ResourceLoader.load("res://art/fonts/JetBrainsMono.ttf") as Font
	if _mono_font == null:
		var mf: SystemFont = SystemFont.new()
		mf.font_names = PackedStringArray(["JetBrains Mono", "DejaVu Sans Mono", "Liberation Mono", "monospace"])
		_mono_font = mf

	_bg = DrawnOnce.make(_draw_room)
	_canvas.add_child(_bg)
	_form = Control.new()
	_form.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_form.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.add_child(_form)
	_paper = DrawnOnce.make(_draw_paper)
	_form.add_child(_paper)
	_form_text = Control.new()
	_form_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_form_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	_form_text.draw.connect(_draw_form_text)
	_form.add_child(_form_text)
	_keys = DrawnOnce.make(_draw_keys_rest)
	_canvas.add_child(_keys)
	_live = Control.new()
	_live.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_live.set_anchors_preset(Control.PRESET_FULL_RECT)
	_live.draw.connect(_draw_live)
	_canvas.add_child(_live)

	if not MainGlobals.sig_game_popup_closed.is_connected(_on_brief_closed):
		MainGlobals.sig_game_popup_closed.connect(_on_brief_closed)
	if not MainGlobals.sig_level_done_popup_closed.is_connected(_on_result_closed):
		MainGlobals.sig_level_done_popup_closed.connect(_on_result_closed)

# ---- public ----

func new_game() -> void:
	_level = clampi(TypitG.selected_level, 1, TypitLevelConfig.max_level())
	game.score = 0
	game.playing = true
	_start_level()

func stop() -> void:
	_phase = Phase.IDLE
	game.level_is_ready = false

# ---- the level ----

func _start_level() -> void:
	_cfg = game.endless_cfg(TypitLevelConfig.get_level(_level), TypitLevelConfig.LEVELS, TypitLevelConfig.ENDLESS)
	_case_sensitive = bool(_cfg.get("case_sensitive", false))
	_shift_on = false
	_show_num_layer = false
	_lv_correct = 0
	_lv_letters = 0
	_lv_keystrokes = 0
	_lv_mistakes = 0
	_lv_ms = 0.0
	_lv_late = 0
	_lv_passed = 0
	_inter_key_times = []
	_last_press_ms = -1.0
	_clock_ms = 0.0
	_key_hits = {}
	_key_hit_dists = {}
	_key_taps = {}
	_texts = _pick_texts()
	_tele = 0
	_target = ""
	_layout()
	game.level_label_changed(_level_name())
	game.level_is_done = false
	game.level_is_ready = false
	_phase = Phase.BRIEF
	_form.position.x = -_sw            # no form on the desk until the first telegram arrives
	_live.queue_redraw()
	var facts: String = "Pace: %d words a minute\nTelegrams: %d" % [roundi(float(_cfg["wpm"])), int(_cfg["telegrams"])]
	facts += "\nCapitals: %s" % ("yes" if _case_sensitive else "no")
	facts += "\nNumbers: %s" % ("yes" if str(_cfg["texts"]) == "marks" else "no")
	game.show_game_popup(self, _level_name(), facts)

var _shown_name: String = ""        # the level the plaque shows while its result card is up (the next is not yet begun)

func _level_name() -> String:
	var s: String = "Level %d" % _level
	if _level >= TypitLevelConfig.max_level() and game.top_step > 0:
		s += ", %d %s harder" % [game.top_step, "step" if game.top_step == 1 else "steps"]
	return s

func _on_brief_closed() -> void:
	if _phase != Phase.BRIEF or not visible:
		return
	_next_telegram()

func _pick_texts() -> Array:
	var pool: Array = TypitLevelConfig.SHORT
	match str(_cfg["texts"]):
		"long":
			pool = TypitLevelConfig.LONG
		"marks":
			pool = TypitLevelConfig.MARKS
	var order: Array = pool.duplicate()
	order.shuffle()
	var out: Array = []
	for i: int in int(_cfg["telegrams"]):
		var s: String = str(order[i % order.size()]).strip_edges()
		s = _truncate_to_words(s, int(_cfg.get("max_len", 0)))
		if str(_cfg["texts"]) != "marks":
			s = _apply_case(s, str(_cfg.get("case", "lower")))
		out.append(s)
	return out

func _next_telegram() -> void:
	_target = str(_texts[_tele])
	_target_pos = 0
	_char_correctness = []
	_char_pressed = []
	_type_ms = 0.0
	_missed = false
	_stamped = false
	_tele_mistakes = 0
	_hold_ms = 0.0
	_deadline_ms = TypitLevelConfig.deadline_sec(_target, float(_cfg["wpm"]), _case_sensitive) * 1000.0
	_show_num_layer = false
	_shift_on = false
	_keys.queue_redraw()
	_fit_text()
	_paper.queue_redraw()
	_form_text.queue_redraw()
	_slide_ms = 0.0
	_form.position.x = -_sw
	_phase = Phase.ARRIVE
	game.level_is_ready = false

func _send() -> void:
	if _phase != Phase.TYPE or _target_pos == 0:
		return
	var right: int = _right_so_far()
	_lv_correct += right
	_lv_letters += _target.length()          # sent early, the letters never typed count as wrong
	_lv_ms += _type_ms
	game.play_sound("done")
	_missed = false
	# EVERY TELEGRAM IS JUDGED AND STAMPED as it goes (2026-12-05, the user: a count of the telegrams that pass, not a
	# running %): it PASSES when sent before its train with at most `_allowed_wrong()` letters wrong or left out
	var bad: int = _target.length() - right
	var ok: bool = bad <= _allowed_wrong()
	if ok:
		_lv_passed += 1
	var parts: Array = []
	if bad > 0:
		parts.append("%d %s WRONG" % [bad, "LETTER" if bad == 1 else "LETTERS"])
	elif _tele_mistakes > 0:
		parts.append("%d %s FIXED" % [_tele_mistakes, "MISTAKE" if _tele_mistakes == 1 else "MISTAKES"])
	else:
		parts.append("CLEAN")
	if not ok:
		parts.append("%d ALLOWED" % _allowed_wrong())
	_stamp_note = " · ".join(parts)
	_stamp_ok = ok
	_stamped = true
	_hold_ms = SENT_HOLD_MS
	_form_text.queue_redraw()
	_slide_ms = 0.0
	_phase = Phase.LEAVE
	game.level_is_ready = false

# THE TRAIN LEFT (2026-12-05, the user: "when late, shouldn't we move on to the next text, since it's a game now"):
# the telegram goes as it is, a red MISSED THE TRAIN stamp comes down on it, and after a moment it slides off. Only
# the letters typed count toward "letters right" -- the miss is its own count (`late_ok` of them allowed).
func _train_left() -> void:
	_lv_correct += _right_so_far()
	_lv_letters += _target_pos
	_lv_ms += _deadline_ms
	_lv_late += 1
	game.play_sound("missed")
	_missed = true
	_stamped = true
	_stamp_note = "%d OF %d LETTERS TYPED" % [_target_pos, _target.length()]
	_stamp_ok = false
	_hold_ms = MISSED_HOLD_MS
	_slide_ms = 0.0
	_phase = Phase.LEAVE
	game.level_is_ready = false
	_form_text.queue_redraw()

# Letters a telegram may have wrong (or left out) and still pass: (100 - pass_pct)% of them, at least one.
func _allowed_wrong() -> int:
	return maxi(1, floori(float(_target.length()) * float(100 - int(_cfg.get("pass_pct", 95))) / 100.0))

# Telegrams a level needs to pass: all but `late_ok` of them.
func _need_passed() -> int:
	return maxi(1, _texts.size() - int(_cfg.get("late_ok", 1)))

func _right_so_far() -> int:
	var right: int = 0
	for ok: bool in _char_correctness:
		if ok:
			right += 1
	return right

func _after_leave() -> void:
	_tele += 1
	if _tele < _texts.size():
		_next_telegram()
	else:
		_level_done()

func _level_done() -> void:
	_phase = Phase.DONE
	game.level_is_done = true
	var minutes: float = maxf(_lv_ms, 1000.0) / 60000.0
	var wpm: float = (float(_lv_correct) / 5.0) / minutes
	var acc: int = roundi(100.0 * float(_lv_correct) / float(maxi(1, _lv_letters)))
	var mistake_rate: int = roundi(100.0 * float(_lv_mistakes) / float(maxi(1, _lv_keystrokes)))
	var dist_pct: int = roundi(_dist_pct())
	var passed: bool = _lv_passed >= _need_passed()
	_shown_name = _level_name()
	MainGlobals.global_level_is_done(passed)
	game.score = roundi(wpm)
	game.score_was_changed = _lv_correct > 0
	# [4]=level [5]=correct [6]=letters [7]=mistakes [8]=wpm [9]=dist_pct [10]=mistake_rate [11]=first_time_pct
	# [12]=late [13]=key_size
	game.save_score([_level, _lv_correct, _lv_letters, _lv_mistakes, roundi(wpm), dist_pct, mistake_rate,
		100 - mistake_rate, _lv_late, TypitG.key_size])
	_save_key_data()
	sig_level_saved.emit()
	var at_top: bool = _level >= TypitLevelConfig.max_level()
	# a count and, in brackets, its bar, as on Air Tubes' and Valet's cards: "(5 required)" (2026-12-08; it was "(need 5)")
	var lines: String = "Telegrams passed: %d of %d (%d required)\nWords a minute: %d (pace %d)\nLetters right: %d%%\n\n" % [
		_lv_passed, _texts.size(), _need_passed(), roundi(wpm), roundi(float(_cfg["wpm"])), acc]
	if not passed:
		lines += "A telegram passes when it is sent before its train with no more than 1 letter in 20 wrong."
	elif at_top:
		lines += "This is the top level: the next one is a step harder."
	else:
		lines += "Level passed. On to level %d." % (_level + 1)
	var played: int = _level
	if passed and not at_top:
		_level += 1
	# the card's own text (not added to the generic "Total score / Time left", which meant nothing here)
	game.show_level_done_popup(self, "", lines, played, "", passed)

func _on_result_closed() -> void:
	if _phase != Phase.DONE or not visible:
		return
	_start_level()

# ---- frame ----

func _process(delta: float) -> void:
	if _phase == Phase.IDLE or game.paused():
		return
	var ms: float = delta * 1000.0
	_blink_ms += ms
	if _key_press_anim_ms > 0.0:
		_key_press_anim_ms -= ms
	match _phase:
		Phase.ARRIVE:
			_slide_ms += ms
			var t: float = clampf(_slide_ms / SLIDE_MS, 0.0, 1.0)
			_form.position.x = -_sw * pow(1.0 - t, 3.0)          # eases in, settles
			if t >= 1.0:
				_form.position.x = 0.0
				_phase = Phase.TYPE
				game.level_is_ready = true
		Phase.TYPE:
			_type_ms += ms
			_clock_ms += ms
			if _type_ms >= _deadline_ms:
				_type_ms = _deadline_ms
				_train_left()
		Phase.LEAVE:
			if _hold_ms > 0.0:
				_hold_ms -= ms
				_live.queue_redraw()
				return
			_slide_ms += ms
			var t2: float = clampf(_slide_ms / SLIDE_MS, 0.0, 1.0)
			_form.position.x = _sw * 1.05 * t2 * t2              # lifts away, quickening
			if t2 >= 1.0:
				_after_leave()
	_live.queue_redraw()

# ---- input ----

func _input(event: InputEvent) -> void:
	if _phase != Phase.TYPE or game.paused():
		return
	var touch_pos: Vector2 = Vector2.ZERO
	var got_touch: bool = false
	if event is InputEventScreenTouch:
		var e: InputEventScreenTouch = event as InputEventScreenTouch
		if e.pressed:
			touch_pos = e.position
			got_touch = true
	elif event is InputEventMouseButton:
		var e2: InputEventMouseButton = event as InputEventMouseButton
		if e2.pressed and e2.button_index == MOUSE_BUTTON_LEFT:
			touch_pos = e2.position
			got_touch = true
	if not got_touch:
		return
	# only a touch ON A KEY is taken: the bottom bar (menu, mute) must still work
	var hit_key: Dictionary = _find_key(touch_pos, _keys_num if _show_num_layer else _keys_alpha)
	if hit_key.is_empty():
		return
	# emulate_touch_from_mouse sends a touch AND a mouse event for one tap; 30 ms apart drops the second
	var now: int = Time.get_ticks_msec()
	get_viewport().set_input_as_handled()
	if now - _last_tap_wall_ms < 30:
		return
	_last_tap_wall_ms = now
	_handle_keypress(hit_key, touch_pos)

func _find_key(pos: Vector2, keys: Array) -> Dictionary:
	for k: Dictionary in keys:
		var hw: float = float(k.hit_w) * 0.5
		var hh: float = float(k.hit_h) * 0.5
		if pos.x >= k.cx - hw and pos.x <= k.cx + hw and pos.y >= k.cy - hh and pos.y <= k.cy + hh:
			return k
	return {}

func _handle_keypress(key: Dictionary, touch_pos: Vector2) -> void:
	var key_type: String = key.key_type
	_pressed_label = key.label
	_key_press_anim_ms = KEY_ANIM_DUR
	_blink_ms = 0.0
	match key_type:
		"backspace":
			if _target_pos > 0:
				_target_pos -= 1
				_char_correctness.resize(_target_pos)
				_char_pressed.resize(_target_pos)
				game.play_sound("back")
				_form_text.queue_redraw()
			return
		"done":
			_send()
			return
		"num_toggle":
			_show_num_layer = true
			_keys.queue_redraw()
			return
		"alpha_toggle":
			_show_num_layer = false
			_keys.queue_redraw()
			return
		"shift":
			if _case_sensitive:
				_shift_on = not _shift_on
				_keys.queue_redraw()
			return
	if key_type not in ["char", "space"] or _target_pos >= _target.length():
		return

	var pressed_char: String = key.action
	if _case_sensitive and _shift_on:
		pressed_char = pressed_char.to_upper()
	if _shift_on:
		_shift_on = false
		_keys.queue_redraw()
	var expected_char: String = _target[_target_pos]
	if _last_press_ms >= 0.0:
		var ikt: float = _clock_ms - _last_press_ms
		if ikt >= MIN_INTER_KEY_MS:
			_inter_key_times.append(ikt)
	_last_press_ms = _clock_ms
	var is_correct: bool = (pressed_char == expected_char) if _case_sensitive \
		else (pressed_char.to_lower() == expected_char.to_lower())

	# the aim: measured against the EXPECTED key's middle band (a capsule), as Typit measured it
	var expected_lower: String = expected_char.to_lower()
	var exp_key: Dictionary = _find_key_by_char(expected_lower, _keys_alpha)
	if exp_key.is_empty():
		exp_key = _find_key_by_char(expected_lower, _keys_num)
	if not exp_key.is_empty():
		var spine: Vector2 = _spine_nearest(touch_pos, exp_key)
		var dx: float = touch_pos.x - spine.x
		var dy: float = touch_pos.y - spine.y
		var raw_mag: float = sqrt(dx * dx + dy * dy)
		var cap: float = 1.5 * (float(exp_key.h) * 0.5)
		if raw_mag > cap and raw_mag > 0.0:
			dx *= cap / raw_mag
			dy *= cap / raw_mag
		if not _key_hits.has(expected_lower):
			_key_hits[expected_lower] = []
			_key_hit_dists[expected_lower] = []
			_key_taps[expected_lower] = []
		_key_hits[expected_lower].append(Vector2(dx, dy))
		_key_hit_dists[expected_lower].append(raw_mag)
		_key_taps[expected_lower].append(Vector2(touch_pos.x - float(exp_key.cx), touch_pos.y - float(exp_key.cy)))

	_char_correctness.append(is_correct)
	_char_pressed.append(pressed_char)
	_target_pos += 1
	_lv_keystrokes += 1
	if is_correct:
		var click: Node = game.sounds.get("key", null)
		if click != null:
			click.pitch_scale = randf_range(0.94, 1.06)
		game.play_sound("key")
	else:
		_lv_mistakes += 1
		_tele_mistakes += 1
		# NOTHING SAYS "WRONG" but the ink blot under the letter (2026-12-05, the user: no red ring, no other sound):
		# the same strike, the letter in the same ink
		game.play_sound("key")
	_form_text.queue_redraw()

func _find_key_by_char(ch: String, keys: Array) -> Dictionary:
	for k: Dictionary in keys:
		if k.action == ch:
			return k
	return {}

func _truncate_to_words(s: String, max_len: int) -> String:
	if max_len <= 0 or s.length() <= max_len:
		return s.strip_edges()
	var cut: int = s.rfind(" ", max_len)
	if cut > 0:
		return s.substr(0, cut).strip_edges()
	return s.substr(0, max_len).strip_edges()

func _apply_case(s: String, mode: String) -> String:
	if mode == "sentence" and s.length() > 0:
		return s.substr(0, 1).to_upper() + s.substr(1)
	return s

func _spine_nearest(touch: Vector2, key: Dictionary) -> Vector2:
	var half_w: float = float(key.w) * 0.5
	var r: float = float(key.h) * 0.5
	var lx0: float = float(key.cx) - half_w + r
	var lx1: float = float(key.cx) + half_w - r
	if lx0 >= lx1:
		return Vector2(key.cx, key.cy)
	return Vector2(clampf(touch.x, lx0, lx1), key.cy)

# The RMS distance of the taps from their keys' middles, as a % of half a key's height; a tap further than 1.5 half-
# heights out (a different key) is left out.
func _dist_pct() -> float:
	var reject: float = _key_h * 0.5 * 1.5
	var sum_sq: float = 0.0
	var n: int = 0
	for ch: String in _key_hit_dists.keys():
		for d: float in _key_hit_dists[ch]:
			if d <= reject:
				sum_sq += d * d
				n += 1
	if n == 0 or _key_h <= 0.0:
		return 0.0
	return sqrt(sum_sq / float(n)) / (_key_h * 0.5) * 100.0

# ---- the Keys tab's tap data ----
# Per key: [n, sum_dx, sum_dy, sum_dx2, sum_dy2, key_w, key_h, sum_ax, sum_ay, sum_ax2, sum_ay2]. A session is
# filed under its KEYBOARD SIZE ("level" = size + 1, "ks" marks Night Wire's): the tab compares like with like.
func _save_key_data() -> void:
	if _key_hits.is_empty():
		return
	var data: Dictionary = _load_key_data_raw()
	var sessions: Array = data.get("sessions", [])
	var key_data: Dictionary = {}
	for ch: String in _key_hits.keys():
		var hits: Array = _key_hits[ch]
		var taps: Array = _key_taps.get(ch, [])
		var sum_dx: float = 0.0
		var sum_dy: float = 0.0
		var sum_dx2: float = 0.0
		var sum_dy2: float = 0.0
		for v: Vector2 in hits:
			sum_dx += v.x
			sum_dy += v.y
			sum_dx2 += v.x * v.x
			sum_dy2 += v.y * v.y
		var sum_ax: float = 0.0
		var sum_ay: float = 0.0
		var sum_ax2: float = 0.0
		var sum_ay2: float = 0.0
		for v2: Vector2 in taps:
			sum_ax += v2.x
			sum_ay += v2.y
			sum_ax2 += v2.x * v2.x
			sum_ay2 += v2.y * v2.y
		var kd: Dictionary = _find_key_by_char(ch, _keys_alpha)
		key_data[ch] = [hits.size(), sum_dx, sum_dy, sum_dx2, sum_dy2, float(kd.get("w", _key_w)),
			float(kd.get("h", _key_h)), sum_ax, sum_ay, sum_ax2, sum_ay2]
	sessions.append({"ts": int(Time.get_unix_time_from_system()), "level": TypitG.key_size + 1, "ks": true,
		"keys": key_data})
	var max_n: int = TypitG.KEY_STATS_SESSIONS
	if max_n > 0 and sessions.size() > max_n:
		sessions = sessions.slice(sessions.size() - max_n)
	data["sessions"] = sessions
	var file: FileAccess = FileAccess.open(TypitG.get_key_data_path(), FileAccess.WRITE)
	if file:
		file.store_var(data)
		file.close()

func _load_key_data_raw() -> Dictionary:
	var path: String = TypitG.get_key_data_path()
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var data: Variant = file.get_var()
	file.close()
	return data as Dictionary if data is Dictionary else {}

# ---- layout ----

func _layout() -> void:
	_sw = float(MainGlobals.screen_size.x)
	_sh = float(MainGlobals.screen_size.y)
	var ks: Dictionary = TypitG.key_size_cfg()
	if MainGlobals.is_mobile():
		var kb_w: float = float(ks["mobile_w"]) * _sw - 16.0
		_key_w = (kb_w - 9.0 * KEY_GAP) / 10.0
		_key_h = float(ks["mobile_key_h"])
		_row_gap = 12.0
	else:
		_key_w = float(ks["key_w"])
		_key_h = float(ks["key_h"])
		_row_gap = KEY_GAP + 2.0
	_wall_h = clampf(_sh * 0.17, 112.0, 170.0)
	_keys_alpha = _build_alpha_keyboard()
	_keys_num = _build_num_keyboard()
	var kb_top: float = _kb_top_y()
	_form_rect = Rect2(20.0, _wall_h + 26.0, _sw - 40.0, maxf(120.0, kb_top - 34.0 - (_wall_h + 26.0)))
	_bg.queue_redraw()
	_keys.queue_redraw()

func _bottom_reserve() -> float:
	return 78.0 if MainGlobals.is_mobile() else 30.0

func _kb_top_y() -> float:
	return _sh - _bottom_reserve() - (4.0 * _key_h + 3.0 * _row_gap)

# The text's size: the largest that fits the form, the strips above, the ruled lines under them.
func _fit_text() -> void:
	var fs: int = 36 if MainGlobals.is_mobile() else 27
	var inner: Rect2 = _form_inner()
	while fs > 14:
		var rows: int = _wrap(_target, _cols_for(fs, inner.size.x)).size()
		if _block_h(fs, rows) <= inner.size.y:
			break
		fs -= 1
	_text_fs = fs

func _form_inner() -> Rect2:
	var r: Rect2 = _form_rect
	var head: float = clampf(r.size.y * 0.14, 34.0, 62.0)
	return Rect2(r.position.x + 22.0, r.position.y + head + 20.0, r.size.x - 44.0, r.size.y - head - 36.0)

func _cols_for(fs: int, w: float) -> int:
	var adv: float = _mono_font.get_string_size("M", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	return maxi(1, int(w / adv))

# THE FORM'S TEXT IS TWO BLOCKS (2026-12-05, the user: not a typing line under each strip -- "give the whole text and
# below it the empty input lines"): the telegram as it came, its strips pasted one under another, then a gap, then the
# ruled lines it is typed on, wrapped the same way, so each typed line sits under the strip it copies only in order.
const TAPE_PITCH: float = 1.62      # one strip and the space under it, in font sizes
const SECTION_GAP: float = 0.9      # between the strips and the ruled lines
const TYPED_PITCH: float = 1.6      # one ruled line

func _block_h(fs: int, rows: int) -> float:
	return float(fs) * (float(rows) * (TAPE_PITCH + TYPED_PITCH) + SECTION_GAP)

func _wrap(s: String, cols: int) -> Array:
	var lines: Array = []
	var i: int = 0
	var n: int = s.length()
	while i < n:
		var line_end: int = mini(i + cols, n)
		if line_end < n:
			var brk: int = s.rfind(" ", line_end - 1)
			if brk >= i:
				line_end = brk + 1
		lines.append(Vector2i(i, line_end))
		i = line_end
	return lines

# ---- keyboard ----

func _build_alpha_keyboard() -> Array:
	var keys: Array = []
	var kw: float = _key_w
	var kh: float = _key_h
	var unit: float = kw + KEY_GAP
	var kb_top: float = _kb_top_y()
	var row_ys: Array = []
	for r: int in 4:
		row_ys.append(kb_top + (kh + _row_gap) * float(r) + kh * 0.5)
	var total_w: float = 10.0 * kw + 9.0 * KEY_GAP
	var left: float = (_sw - total_w) * 0.5
	for i: int in 10:
		keys.append(_char_key(ROW0[i].to_lower(), ROW0[i], left + float(i) * unit + kw * 0.5, row_ys[0]))
	for i2: int in 9:
		keys.append(_char_key(ROW1[i2].to_lower(), ROW1[i2], left + 0.5 * unit + float(i2) * unit + kw * 0.5, row_ys[1]))
	var bs_w: float = kw * 1.5
	var shift_w: float = kw * 1.5
	var row2_w: float = 7.0 * kw + 7.0 * KEY_GAP + bs_w + (shift_w + KEY_GAP if _case_sensitive else 0.0)
	var x: float = (_sw - row2_w) * 0.5
	if _case_sensitive:
		keys.append(_special_key("⬆", "shift", "shift", x + shift_w * 0.5, row_ys[2], shift_w))
		x += shift_w + KEY_GAP
	for i3: int in 7:
		keys.append(_char_key(ROW2[i3].to_lower(), ROW2[i3], x + kw * 0.5, row_ys[2]))
		x += kw + KEY_GAP
	keys.append(_special_key("⌫", "backspace", "backspace", x + bs_w * 0.5, row_ys[2], bs_w))
	_bottom_row(keys, "123", "num", "num_toggle", left, total_w, row_ys[3])
	return keys

func _build_num_keyboard() -> Array:
	var keys: Array = []
	var kw: float = _key_w
	var kh: float = _key_h
	var unit: float = kw + KEY_GAP
	var kb_top: float = _kb_top_y()
	var row_ys: Array = []
	for r: int in 4:
		row_ys.append(kb_top + (kh + _row_gap) * float(r) + kh * 0.5)
	var total_w: float = 10.0 * kw + 9.0 * KEY_GAP
	var left: float = (_sw - total_w) * 0.5
	var nums0: String = "1234567890"
	for i: int in 10:
		keys.append(_char_key(nums0[i], nums0[i], left + float(i) * unit + kw * 0.5, row_ys[0]))
	var row1: Array = ["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""]
	for i2: int in row1.size():
		keys.append(_char_key(row1[i2], row1[i2], left + float(i2) * unit + kw * 0.5, row_ys[1]))
	var bs_w: float = kw * 1.5
	var row2: Array = [".", ",", "?", "!", "'", "+", "=", "%", "*"]
	# nine signs and a back key are wider than the ten keys over them: they were centered, so on a phone the first sign and the back
	# key ran off both sides of the screen. The row starts where the others do and its keys give up the difference.
	var kw2: float = (total_w - bs_w - float(row2.size()) * KEY_GAP) / float(row2.size())
	var x: float = left
	for i3: int in row2.size():
		var k: Dictionary = _char_key(row2[i3], row2[i3], x + kw2 * 0.5, row_ys[2])
		k["w"] = kw2
		k["hit_w"] = kw2 + KEY_GAP
		keys.append(k)
		x += kw2 + KEY_GAP
	keys.append(_special_key("⌫", "backspace", "backspace", x + bs_w * 0.5, row_ys[2], bs_w))
	_bottom_row(keys, "ABC", "alpha", "alpha_toggle", left, total_w, row_ys[3])
	return keys

func _bottom_row(keys: Array, toggle_label: String, toggle_action: String, toggle_type: String, left: float,
		total_w: float, y: float) -> void:
	var tw: float = _key_w * 1.6
	var send_w: float = _key_w * 2.2
	var space_w: float = total_w - tw - send_w - 2.0 * KEY_GAP
	var x: float = left
	keys.append(_special_key(toggle_label, toggle_action, toggle_type, x + tw * 0.5, y, tw))
	x += tw + KEY_GAP
	keys.append(_special_key(" ", " ", "space", x + space_w * 0.5, y, space_w))
	x += space_w + KEY_GAP
	keys.append(_special_key("Send", "done", "done", x + send_w * 0.5, y, send_w))

func _char_key(action: String, display: String, cx: float, cy: float) -> Dictionary:
	return {"label": display, "action": action, "key_type": "char", "cx": cx, "cy": cy, "w": _key_w, "h": _key_h,
		"hit_w": _key_w + KEY_GAP, "hit_h": _key_h + _row_gap, "font_size": clampi(int(_key_h * 0.46), 10, 30)}

func _special_key(display: String, action: String, key_type: String, cx: float, cy: float, kw: float) -> Dictionary:
	return {"label": display, "action": action, "key_type": key_type, "cx": cx, "cy": cy, "w": kw, "h": _key_h,
		"hit_w": kw + KEY_GAP, "hit_h": _key_h + _row_gap, "font_size": clampi(int(_key_h * 0.36), 9, 24)}

# ================================================================================================================
# DRAWING
# ================================================================================================================

static func _h01(i: int) -> float:
	var x: int = (i * 1103515245 + 12345) & 0x7fffffff
	x = (x ^ (x >> 13)) * 1274126177 & 0x7fffffff
	return float(x % 10000) / 10000.0

func _rr(ci: CanvasItem, r: Rect2, rad: float, col: Color) -> void:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(maxf(0.0, rad)))
	sb.anti_aliasing = true
	ci.draw_style_box(sb, r)

func _rr_line(ci: CanvasItem, r: Rect2, rad: float, col: Color, w: int) -> void:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.draw_center = false
	sb.set_border_width_all(w)
	sb.border_color = col
	sb.set_corner_radius_all(int(maxf(0.0, rad)))
	sb.anti_aliasing = true
	ci.draw_style_box(sb, r)

# ---- the room: drawn once a layout ----

func _draw_room(d: Control) -> void:
	var fw: float = float(MainGlobals.full_screen_size.x)
	var fh: float = float(MainGlobals.full_screen_size.y)
	var wall_h: float = _wall_h
	var lamp: Vector2 = Vector2(fw * 0.22, wall_h + 40.0)
	# THE WALL: deep green paint, darker toward the corners, a faint roller texture; a lighter band where the lamp
	# throws its light up
	d.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(fw, 0), Vector2(fw, wall_h), Vector2(0, wall_h)]),
		PackedColorArray([Color(0.07, 0.12, 0.11), Color(0.06, 0.10, 0.10), Color(0.11, 0.17, 0.15), Color(0.13, 0.19, 0.16)]))
	for i: int in 90:
		var x: float = _h01(i * 7 + 1) * fw
		var y: float = _h01(i * 11 + 3) * wall_h
		d.draw_line(Vector2(x, y), Vector2(x + 10.0 + _h01(i) * 26.0, y + 0.5), Color(1, 1, 1, 0.018), 2.0)
	var glow: Texture2D = MainGlobals.menu_glow_texture()
	if glow != null:
		d.draw_texture_rect(glow, Rect2(lamp.x - 260.0, -150.0, 520.0, 300.0), false, Color(1.0, 0.80, 0.50, 0.16))
	# a picture rail and a wainscot cap: a lit top edge, a shadow under
	var rail_y: float = wall_h * 0.18
	d.draw_rect(Rect2(0, rail_y, fw, 5.0), Color(0.24, 0.15, 0.08))
	d.draw_line(Vector2(0, rail_y), Vector2(fw, rail_y), Color(0.55, 0.38, 0.20, 0.8), 1.0)
	d.draw_rect(Rect2(0, rail_y + 5.0, fw, 4.0), Color(0, 0, 0, 0.25))
	# THE DESK'S BACK EDGE: a thick walnut lip across the foot of the wall, lit along its top
	var lip: float = 18.0
	d.draw_rect(Rect2(0, wall_h - 2.0, fw, 8.0), Color(0, 0, 0, 0.35))
	d.draw_polygon(PackedVector2Array([Vector2(0, wall_h), Vector2(fw, wall_h), Vector2(fw, wall_h + lip), Vector2(0, wall_h + lip)]),
		PackedColorArray([Color(0.36, 0.20, 0.10), Color(0.30, 0.17, 0.09), Color(0.22, 0.12, 0.06), Color(0.26, 0.14, 0.07)]))
	d.draw_line(Vector2(0, wall_h + 1.0), Vector2(fw, wall_h + 1.0), Color(0.80, 0.55, 0.30, 0.55), 1.5)
	# THE DESK TOP: walnut, its grain running across, warmer and lighter in the lamp's pool
	var top: float = wall_h + lip
	d.draw_polygon(PackedVector2Array([Vector2(0, top), Vector2(fw, top), Vector2(fw, fh), Vector2(0, fh)]),
		PackedColorArray([Color(0.27, 0.15, 0.08), Color(0.22, 0.12, 0.07), Color(0.13, 0.07, 0.04), Color(0.16, 0.09, 0.05)]))
	var rng_seed: int = 77
	var gy: float = top + 2.0
	while gy < fh:
		var step: float = 3.0 + _h01(rng_seed) * 7.0
		rng_seed += 1
		var a: float = 0.05 + _h01(rng_seed * 3) * 0.09
		var dark: bool = _h01(rng_seed * 5) < 0.6
		var col: Color = Color(0.05, 0.02, 0.01, a) if dark else Color(0.55, 0.33, 0.17, a * 0.6)
		var pts: PackedVector2Array = PackedVector2Array()
		var ph: float = _h01(rng_seed * 9) * TAU
		var amp: float = 1.0 + _h01(rng_seed * 13) * 3.5
		var x2: float = -10.0
		while x2 <= fw + 10.0:
			pts.append(Vector2(x2, gy + sin(x2 * 0.011 + ph) * amp + sin(x2 * 0.037 + ph * 2.0) * amp * 0.35))
			x2 += 24.0
		d.draw_polyline(pts, col, 1.0 + _h01(rng_seed * 17) * 1.4, true)
		gy += step
	# a knot or two, and the odd pore
	for k: int in 3:
		var kc: Vector2 = Vector2(_h01(k * 31 + 5) * fw, top + 60.0 + _h01(k * 37 + 2) * (fh - top - 120.0))
		for ring: int in 6:
			d.draw_arc(kc, 4.0 + float(ring) * 3.2, 0.0, TAU, 24, Color(0.05, 0.02, 0.01, 0.10), 1.2, true)
	if glow != null:
		d.draw_texture_rect(glow, Rect2(lamp.x - 330.0, top - 120.0, 660.0, 560.0), false, Color(1.0, 0.78, 0.45, 0.20))
	# the corners fall into the dark
	var vw: float = 110.0
	d.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(vw, 0), Vector2(vw, fh), Vector2(0, fh)]),
		PackedColorArray([Color(0, 0, 0, 0.35), Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.35)]))
	d.draw_polygon(PackedVector2Array([Vector2(fw - vw, 0), Vector2(fw, 0), Vector2(fw, fh), Vector2(fw - vw, fh)]),
		PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.35), Color(0, 0, 0, 0.35), Color(0, 0, 0, 0)]))
	_draw_window(d)
	# THE CLOCK'S BODY on the wall (its face and hand are live): a brass bezel with a dark rim and its shadow
	var cc: Vector2 = _clock_center()
	var cr: float = _clock_r()
	d.draw_circle(cc + Vector2(3.0, 5.0), cr + 6.0, Color(0, 0, 0, 0.35))
	d.draw_circle(cc, cr + 6.0, BRASS.darkened(0.45))
	d.draw_circle(cc, cr + 4.5, BRASS.darkened(0.1))
	d.draw_arc(cc, cr + 4.0, PI * 1.05, PI * 1.75, 24, BRASS.lightened(0.45), 1.6, true)
	d.draw_circle(cc, cr + 0.5, BRASS.darkened(0.55))
	# THE PLAQUE for the level and the count: a small brass plate, screwed to the wall
	var pr: Rect2 = _plaque_rect()
	_rr(d, Rect2(pr.position + Vector2(2.0, 3.0), pr.size), 5.0, Color(0, 0, 0, 0.35))
	_rr(d, pr, 5.0, BRASS.darkened(0.25))
	_rr(d, Rect2(pr.position + Vector2(1.5, 1.5), pr.size - Vector2(3.0, 3.0)), 4.0, Color(0.20, 0.16, 0.10))
	for sx: float in [pr.position.x + 8.0, pr.end.x - 8.0]:
		d.draw_circle(Vector2(sx, pr.get_center().y), 2.6, BRASS.darkened(0.2))
		d.draw_line(Vector2(sx - 1.6, pr.get_center().y), Vector2(sx + 1.6, pr.get_center().y), Color(0, 0, 0, 0.5), 1.0)
	# THE KEYBOARD'S DECK: black enamel on the desk, a brass edge lit along its top, a deep shadow under it
	var deck: Rect2 = _deck_rect()
	_rr(d, Rect2(deck.position + Vector2(0, 8.0), deck.size), 18.0, Color(0, 0, 0, 0.45))
	_rr(d, deck.grow(2.0), 19.0, BRASS.darkened(0.35))
	_rr(d, deck, 17.0, Color(0.055, 0.055, 0.065))
	_rr(d, Rect2(deck.position + Vector2(4.0, 4.0), Vector2(deck.size.x - 8.0, deck.size.y * 0.45)), 14.0, Color(1, 1, 1, 0.025))
	d.draw_line(deck.position + Vector2(18.0, 1.0), Vector2(deck.end.x - 18.0, deck.position.y + 1.0), BRASS.lightened(0.3), 1.2, true)
	# a gold pinstripe round the deck, as on an old machine
	_rr_line(d, deck.grow(-6.0), 13.0, Color(BRASS.r, BRASS.g, BRASS.b, 0.45), 1)

# A WINDOW onto the night, between the plaque and the clock: a sash in dark wood, four panes, a deep blue sky with
# the moon, the town's rooftops with a few lit windows, a station lamp, and rain running down the glass
func _draw_window(d: Control) -> void:
	var pr: Rect2 = _plaque_rect()
	var left: float = pr.end.x + 26.0
	var right: float = _clock_center().x - _clock_r() - 70.0
	if right - left < 90.0:
		return
	var top: float = _wall_h * 0.30
	var bottom: float = _wall_h - 20.0       # its sill on the wall, clear of the desk's back edge
	var win: Rect2 = Rect2(left, top, right - left, bottom - top)
	# the deep reveal and its shadow, then the frame
	_rr(d, Rect2(win.position + Vector2(3.0, 4.0), win.size), 3.0, Color(0, 0, 0, 0.45))
	_rr(d, win.grow(5.0), 3.0, Color(0.20, 0.11, 0.06))
	d.draw_line(win.position + Vector2(-5.0, -5.0), Vector2(win.end.x + 5.0, win.position.y - 5.0), Color(0.55, 0.36, 0.20, 0.7), 1.2)
	var glass: Rect2 = win
	d.draw_polygon(PackedVector2Array([glass.position, Vector2(glass.end.x, glass.position.y), glass.end, Vector2(glass.position.x, glass.end.y)]),
		PackedColorArray([Color(0.03, 0.05, 0.12), Color(0.04, 0.06, 0.14), Color(0.10, 0.12, 0.22), Color(0.09, 0.11, 0.20)]))
	# the moon behind thin cloud
	var mc: Vector2 = Vector2(glass.position.x + glass.size.x * 0.72, glass.position.y + glass.size.y * 0.30)
	var mr: float = glass.size.y * 0.13
	# its halo, kept on the glass (its rings ran out over the frame)
	var halo_max: float = minf(minf(mc.y - glass.position.y, glass.end.x - mc.x), mc.x - glass.position.x) - 1.0
	for i: int in 6:
		d.draw_circle(mc, minf(mr * (1.0 + float(i) * 0.45), halo_max), Color(0.80, 0.85, 1.0, 0.035))
	d.draw_circle(mc, mr, Color(0.93, 0.93, 0.86))
	d.draw_circle(mc + Vector2(mr * 0.25, -mr * 0.2), mr * 0.25, Color(0.80, 0.80, 0.74, 0.6))
	d.draw_line(Vector2(glass.position.x, mc.y + mr * 0.4), Vector2(glass.end.x, mc.y + mr * 0.6), Color(0.35, 0.40, 0.55, 0.35), mr * 0.5)
	# the rooftops: a row of gables and chimneys, near-black, a few warm windows
	# EVERYTHING OUTSIDE IS CLIPPED TO THE GLASS (2026-12-05: the last gable and its lit windows hung out past the frame
	# on the right, the first roof a few pixels past it on the left)
	var glass_poly: PackedVector2Array = PackedVector2Array([glass.position, Vector2(glass.end.x, glass.position.y), glass.end,
		Vector2(glass.position.x, glass.end.y)])
	var base: float = glass.end.y
	var x: float = glass.position.x - 4.0
	var k: int = 0
	while x < glass.end.x:
		var bw: float = glass.size.x * (0.12 + _h01(k * 7 + 3) * 0.14)
		var bh: float = glass.size.y * (0.22 + _h01(k * 11 + 5) * 0.28)
		var col: Color = Color(0.025, 0.03, 0.05).lerp(Color(0.06, 0.07, 0.10), _h01(k * 3))
		var pts: PackedVector2Array = PackedVector2Array([Vector2(x, base), Vector2(x, base - bh), Vector2(x + bw * 0.5, base - bh - bw * 0.35),
			Vector2(x + bw, base - bh), Vector2(minf(x + bw, glass.end.x + 4.0), base)])
		for part: PackedVector2Array in Geometry2D.intersect_polygons(pts, glass_poly):
			d.draw_colored_polygon(part, col)
		if _h01(k * 13) < 0.6:
			var chim: Rect2 = Rect2(x + bw * 0.2, base - bh - bw * 0.3, bw * 0.12, bw * 0.3).intersection(glass)
			if chim.has_area():
				d.draw_rect(chim, col)
		for wi: int in 3:
			if _h01(k * 17 + wi) < 0.45:
				var wx: float = x + bw * (0.2 + 0.25 * float(wi))
				var wy: float = base - bh * (0.35 + 0.3 * _h01(k * 19 + wi))
				var lit: Rect2 = Rect2(wx, wy, bw * 0.10, bw * 0.12)
				var glow_r: float = bw * 0.18
				if not glass.grow(-glow_r * 0.5).encloses(lit):
					continue                                # a lit window only where it, and most of its glow, is on the glass
				d.draw_rect(lit, Color(1.0, 0.78, 0.42, 0.85))
				d.draw_circle(lit.get_center(), glow_r, Color(1.0, 0.75, 0.40, 0.08))
		x += bw * 0.92
		k += 1
	# rain on the glass: fine slanted streaks, and a few drops
	for i2: int in 40:
		var rx: float = glass.position.x + _h01(i2 * 23 + 1) * glass.size.x
		var ln: float = 4.0 + _h01(i2 * 31) * 9.0
		var ry: float = glass.position.y + _h01(i2 * 29 + 2) * maxf(0.0, glass.size.y - ln - 2.0)   # wholly on the glass
		d.draw_line(Vector2(rx, ry), Vector2(rx - ln * 0.18, ry + ln), Color(0.75, 0.82, 1.0, 0.16), 1.0, true)
	for i3: int in 10:
		var dp: Vector2 = glass.position + Vector2(3.0 + _h01(i3 * 37 + 4) * (glass.size.x - 6.0), 3.0 + _h01(i3 * 41 + 6) * (glass.size.y - 6.0))
		d.draw_circle(dp, 1.4 + _h01(i3) * 1.2, Color(0.80, 0.86, 1.0, 0.25))
	# the glass catches the room's lamp: a soft warm sheen across its upper left
	# (a SOFT sheen, fading out from the corner: a hard-edged triangle cut a pale wedge across the lower left pane)
	d.draw_polygon(PackedVector2Array([glass.position, glass.position + Vector2(glass.size.x * 0.45, 0.0),
		glass.position + Vector2(glass.size.x * 0.15, glass.size.y)]),
		PackedColorArray([Color(1.0, 0.85, 0.6, 0.07), Color(1.0, 0.85, 0.6, 0.0), Color(1.0, 0.85, 0.6, 0.0)]))
	# the sash: a frame, a cross of glazing bars, lit on their top edges
	_rr_line(d, glass, 2.0, Color(0.26, 0.15, 0.08), 3)
	var midx: float = glass.get_center().x
	var midy: float = glass.position.y + glass.size.y * 0.5
	d.draw_line(Vector2(midx, glass.position.y), Vector2(midx, glass.end.y), Color(0.26, 0.15, 0.08), 3.0)
	d.draw_line(Vector2(glass.position.x, midy), Vector2(glass.end.x, midy), Color(0.26, 0.15, 0.08), 4.0)
	d.draw_line(Vector2(glass.position.x, midy - 2.0), Vector2(glass.end.x, midy - 2.0), Color(0.55, 0.36, 0.20, 0.6), 1.0)
	# the sill
	_rr(d, Rect2(glass.position.x - 9.0, glass.end.y + 3.0, glass.size.x + 18.0, 5.0), 1.5, Color(0.30, 0.17, 0.09))
	d.draw_line(Vector2(glass.position.x - 9.0, glass.end.y + 3.0), Vector2(glass.end.x + 9.0, glass.end.y + 3.0), Color(0.65, 0.42, 0.22, 0.7), 1.0)

func _deck_rect() -> Rect2:
	var kb_top: float = _kb_top_y()
	var total_w: float = 10.0 * _key_w + 9.0 * KEY_GAP
	var kb_h: float = 4.0 * _key_h + 3.0 * _row_gap
	return Rect2((_sw - total_w) * 0.5 - 14.0, kb_top - 14.0, total_w + 28.0, kb_h + 28.0)

func _clock_r() -> float:
	return _wall_h * 0.31

func _clock_center() -> Vector2:
	return Vector2(_sw - _clock_r() - 28.0, _wall_h * 0.57)

func _plaque_rect() -> Rect2:
	var h: float = _wall_h * 0.66
	return Rect2(22.0, _wall_h * 0.57 - h * 0.5, minf(_sw * 0.46, 300.0), h)

# ---- the form's paper: drawn once a layout ----

func _draw_paper(d: Control) -> void:
	var r: Rect2 = _form_rect
	# a soft shadow under the sheet, longer away from the lamp
	for i: int in 5:
		_rr(d, Rect2(r.position + Vector2(2.0 + float(i) * 1.5, 3.0 + float(i) * 2.0), r.size), 6.0, Color(0, 0, 0, 0.07))
	_rr(d, r, 4.0, PAPER)
	# warmer near the lamp (upper left), cooler and greyer away
	d.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([Color(1.0, 0.90, 0.70, 0.10), Color(1.0, 0.90, 0.70, 0.0), Color(0.2, 0.2, 0.3, 0.10), Color(0.4, 0.3, 0.2, 0.04)]))
	# the paper's tooth: fibers and specks
	for i2: int in 140:
		var p: Vector2 = r.position + Vector2(_h01(i2 * 3 + 1) * r.size.x, _h01(i2 * 5 + 2) * r.size.y)
		var ang: float = _h01(i2 * 7) * TAU
		var ln: float = 2.0 + _h01(i2 * 11) * 7.0
		d.draw_line(p, p + Vector2(cos(ang), sin(ang)) * ln, Color(0.45, 0.38, 0.28, 0.10), 1.0, true)
	# the printed form: a red double rule round it, its heading and a dotted field
	var inset: Rect2 = r.grow(-9.0)
	_rr_line(d, inset, 2.0, Color(RED_INK.r, RED_INK.g, RED_INK.b, 0.55), 1)
	_rr_line(d, inset.grow(-3.0), 1.0, Color(RED_INK.r, RED_INK.g, RED_INK.b, 0.30), 1)
	var head: float = clampf(r.size.y * 0.14, 34.0, 62.0)
	var hfs: int = int(clampf(head * 0.42, 14.0, 26.0))
	d.draw_string(_text_font, Vector2(r.position.x + 22.0, r.position.y + 12.0 + head * 0.55), "TELEGRAM",
		HORIZONTAL_ALIGNMENT_LEFT, -1, hfs, Color(RED_INK.r, RED_INK.g, RED_INK.b, 0.85))
	var sub_fs: int = maxi(11, int(float(hfs) * 0.55))
	d.draw_string(_text_font, Vector2(r.position.x + 22.0, r.position.y + 12.0 + head * 0.55 + float(sub_fs) + 4.0),
		"NIGHT SERVICE  ·  RECEIVED BY WIRE", HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs, Color(RED_INK.r, RED_INK.g, RED_INK.b, 0.55))
	var hy: float = maxf(r.position.y + head + 8.0, r.position.y + 12.0 + head * 0.55 + float(sub_fs) * 1.35 + 8.0)          # under its second line: on a desktop it ran through it
	var x: float = r.position.x + 18.0
	while x < r.end.x - 18.0:
		d.draw_line(Vector2(x, hy), Vector2(x + 3.0, hy), Color(RED_INK.r, RED_INK.g, RED_INK.b, 0.45), 1.0)
		x += 6.0
	# a rubber date stamp, faded, at the top right
	var sc: Vector2 = Vector2(r.end.x - 70.0, r.position.y + head * 0.55 + 6.0)
	d.draw_arc(sc, head * 0.42, 0.0, TAU, 32, Color(0.25, 0.30, 0.55, 0.35), 2.0, true)
	d.draw_arc(sc, head * 0.42 - 4.0, 0.0, TAU, 32, Color(0.25, 0.30, 0.55, 0.25), 1.0, true)
	var nfs: int = maxi(9, int(float(sub_fs) * 0.8))
	d.draw_string(_text_font, sc + Vector2(-head * 0.42, float(nfs) * 0.35), "NIGHT", HORIZONTAL_ALIGNMENT_CENTER,
		head * 0.84, nfs, Color(0.25, 0.30, 0.55, 0.45))

# ---- the form's text: the tape strips and the typed lines (redrawn on each key) ----

func _draw_form_text() -> void:
	if _target.is_empty():
		return
	var ci: Control = _form_text
	var inner: Rect2 = _form_inner()
	var fs: int = _text_fs
	var adv: float = _mono_font.get_string_size("M", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var lines: Array = _wrap(_target, _cols_for(fs, inner.size.x))
	var block: float = _block_h(fs, lines.size())
	var y0: float = inner.position.y + maxf(0.0, (inner.size.y - block) * 0.38)
	var x0: float = inner.position.x
	_caret_at = Rect2()
	# THE TELEGRAM on ONE STRIP of gummed paper tape, as tall as its lines and as wide as the longest (2026-12-05, the
	# user: a strip per line left a torn right end mid-sentence), its ends torn, the text printed line under line
	var widest: int = 0
	for rg: Vector2i in lines:
		widest = maxi(widest, rg.y - rg.x)
	var tape: Rect2 = Rect2(x0 - 6.0, y0, adv * float(widest) + 12.0,
		float(fs) * (float(lines.size() - 1) * TAPE_PITCH + 1.32))
	_tape(ci, tape, 0)
	for li: int in lines.size():
		var rng: Vector2i = lines[li]
		var count: int = rng.y - rng.x
		var base_y: float = y0 + float(li) * float(fs) * TAPE_PITCH + float(fs) * 1.0
		for c: int in count:
			var gi: int = rng.x + c
			ci.draw_string(_mono_font, Vector2(x0 + float(c) * adv, base_y), _target[gi], HORIZONTAL_ALIGNMENT_CENTER,
				adv, fs, TAPE_INK)
			if gi == _target_pos:
				_tape_mark_at = Vector2(x0 + (float(c) + 0.5) * adv, base_y + float(fs) * 0.32 + 2.0)
	# THE RULED LINES it is typed on: what was typed, in the machine's ink; a wrong letter over an ink blot
	var typed_top: float = y0 + float(fs) * (float(lines.size()) * TAPE_PITCH + SECTION_GAP)
	for li2: int in lines.size():
		var rng2: Vector2i = lines[li2]
		var count2: int = rng2.y - rng2.x
		var typed_y: float = typed_top + float(fs) * (1.0 + float(li2) * TYPED_PITCH)
		ci.draw_line(Vector2(x0 - 4.0, typed_y + 5.0), Vector2(inner.end.x, typed_y + 5.0), Color(0.30, 0.40, 0.60, 0.30), 1.0)
		for c2: int in count2:
			var gi2: int = rng2.x + c2
			var cx: float = x0 + float(c2) * adv
			if gi2 < _char_pressed.size():
				var disp: String = _char_pressed[gi2]
				if not _case_sensitive and _target[gi2] != _target[gi2].to_lower():
					disp = disp.to_upper()
				var ok: bool = gi2 < _char_correctness.size() and _char_correctness[gi2]
				if not ok:
					_blot(ci, Vector2(cx + adv * 0.5, typed_y - float(fs) * 0.30), float(fs) * 0.62, gi2)
					if disp == " ":
						disp = "_"
					# the wrong letter stays READABLE over its blot (2026-12-05, the user could not see it): a rim of
					# paper round it, then the letter in the SAME INK as every other (the blot is the only sign)
					ci.draw_string_outline(_mono_font, Vector2(cx, typed_y), disp, HORIZONTAL_ALIGNMENT_CENTER, adv, fs,
						maxi(3, int(float(fs) * 0.16)), Color(PAPER.r, PAPER.g, PAPER.b, 0.92))
				ci.draw_string(_mono_font, Vector2(cx, typed_y), disp, HORIZONTAL_ALIGNMENT_CENTER, adv, fs, INK)
			if gi2 == _target_pos:
				_caret_at = Rect2(cx, typed_y - float(fs) * 0.82, 2.5, float(fs) * 0.95)
		if rng2.y == _target.length() and _target_pos >= _target.length():
			_caret_at = Rect2(x0 + float(count2) * adv, typed_y - float(fs) * 0.82, 2.5, float(fs) * 0.95)
	if _stamped:
		_draw_stamp(ci)

func _tape(ci: CanvasItem, r: Rect2, seed_i: int) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.append(r.position + Vector2(4.0, 0.0))
	pts.append(Vector2(r.end.x - 4.0, r.position.y))
	# the right end, torn: a ragged edge down
	var steps: int = 6
	for k: int in steps + 1:
		var t: float = float(k) / float(steps)
		pts.append(Vector2(r.end.x - 4.0 + (_h01(seed_i * 31 + k) - 0.5) * 6.0, r.position.y + r.size.y * t))
	pts.append(Vector2(r.position.x + 4.0, r.end.y))
	for k2: int in steps + 1:
		var t2: float = 1.0 - float(k2) / float(steps)
		pts.append(Vector2(r.position.x + 4.0 + (_h01(seed_i * 17 + k2) - 0.5) * 6.0, r.position.y + r.size.y * t2))
	var sh: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in pts:
		sh.append(p + Vector2(1.5, 2.0))
	ci.draw_colored_polygon(sh, Color(0, 0, 0, 0.12))
	ci.draw_colored_polygon(pts, TAPE)
	# its gum shows as a faint yellowing along the edges, and a hairline of the printer's guide along the top
	ci.draw_line(r.position + Vector2(6.0, 2.0), Vector2(r.end.x - 6.0, r.position.y + 2.0), Color(0.70, 0.62, 0.40, 0.25), 1.0)
	ci.draw_line(Vector2(r.position.x + 6.0, r.end.y - 2.0), r.end - Vector2(6.0, 2.0), Color(0.70, 0.62, 0.40, 0.25), 1.0)

# an ink blot: a PALE blue-black stain soaked into the paper (a few overlapping drops, darker at their rims where the
# ink dried), the same shape for the same letter every time it is drawn. Pale, so the letter on it reads.
func _blot(ci: CanvasItem, c: Vector2, r: float, seed_i: int) -> void:
	for k: int in 6:
		var ang: float = _h01(seed_i * 13 + k) * TAU
		var dist: float = _h01(seed_i * 29 + k) * r * 0.55
		var rr: float = r * (0.35 + _h01(seed_i * 7 + k) * 0.35)
		var p: Vector2 = c + Vector2(cos(ang), sin(ang)) * dist
		ci.draw_circle(p, rr, Color(0.16, 0.20, 0.40, 0.10))
		ci.draw_arc(p, rr, 0.0, TAU, 20, Color(0.14, 0.16, 0.34, 0.16), 1.2, true)
	ci.draw_circle(c, r * 0.5, Color(0.16, 0.20, 0.40, 0.08))
	# a speck or two thrown off
	for k2: int in 2:
		var a2: float = _h01(seed_i * 41 + k2) * TAU
		ci.draw_circle(c + Vector2(cos(a2), sin(a2)) * r * 1.15, r * 0.08, Color(0.14, 0.16, 0.34, 0.35))

# THE STAMP on every telegram as it goes: rubber-stamp ink, a double frame, tilted, a little uneven (the ink thinner in
# places). SENT in blue-violet office ink, MISSED THE TRAIN in red; under it, smaller, how this telegram went.
func _draw_stamp(ci: CanvasItem) -> void:
	var r: Rect2 = _form_rect
	var fs: int = int(clampf(r.size.x * 0.06, 18.0, 40.0))
	var txt: String = "MISSED THE TRAIN" if _missed else ("PASSED" if _stamp_ok else "NOT PASSED")
	var fs2: int = maxi(11, int(float(fs) * 0.48))
	var tw: float = _text_font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var nw: float = _text_font.get_string_size(_stamp_note, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
	var box: Vector2 = Vector2(maxf(tw, nw) + float(fs) * 1.2, float(fs) * 1.9 + float(fs2) * 1.4)
	# in the form's empty lower part, clear of the words
	ci.draw_set_transform(Vector2(r.get_center().x, r.end.y - box.y * 0.5 - r.size.y * 0.07), -0.16 if _missed else -0.10,
		Vector2.ONE)
	var ink: Color = Color(0.24, 0.26, 0.62, 0.80) if _stamp_ok else Color(0.72, 0.12, 0.10, 0.80)
	var br: Rect2 = Rect2(-box * 0.5, box)
	_rr_line(ci, br, 6.0, ink, maxi(3, int(float(fs) * 0.12)))
	_rr_line(ci, br.grow(-float(fs) * 0.22), 4.0, Color(ink.r, ink.g, ink.b, 0.55), 1)
	var ty: float = -box.y * 0.5 + float(fs) * 0.42 + float(fs) * 0.9
	ci.draw_string(_text_font, Vector2(-tw * 0.5, ty), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
	ci.draw_string(_text_font, Vector2(-nw * 0.5, ty + float(fs2) * 1.55), _stamp_note, HORIZONTAL_ALIGNMENT_LEFT, -1,
		fs2, ink)
	# where the stamp took less ink: pale flecks of paper through it
	for k: int in 26:
		var p: Vector2 = Vector2((_h01(k * 5 + 3) - 0.5) * box.x, (_h01(k * 7 + 1) - 0.5) * box.y)
		ci.draw_circle(p, 0.8 + _h01(k) * 1.6, Color(PAPER.r, PAPER.g, PAPER.b, 0.55))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# ---- the keys at rest: drawn once until Shift or the layer changes ----

func _draw_keys_rest(d: Control) -> void:
	for k: Dictionary in (_keys_num if _show_num_layer else _keys_alpha):
		_draw_key(d, k, false)

func _draw_key(ci: CanvasItem, k: Dictionary, down: bool) -> void:
	var c: Vector2 = Vector2(k.cx, k.cy)
	var kw: float = float(k.w)
	var kh: float = float(k.h)
	var drop: float = 2.5 if down else 0.0
	var kt: String = str(k.key_type)
	if kt == "char":
		# A ROUND TYPEWRITER KEY: a chrome ring on a short stem, an ivory cap inside it, the letter in black
		var r: float = minf(kw, kh) * 0.5 - 1.0
		ci.draw_circle(c + Vector2(1.0, 4.0), r, Color(0, 0, 0, 0.45 if not down else 0.25))
		var rc: Vector2 = c + Vector2(0, drop)
		ci.draw_circle(rc, r, Color(0.30, 0.31, 0.34))
		ci.draw_circle(rc - Vector2(0, r * 0.06), r * 0.96, Color(0.62, 0.64, 0.68))
		ci.draw_arc(rc, r * 0.90, PI * 1.05, PI * 1.95, 20, Color(1, 1, 1, 0.55), 1.4, true)
		ci.draw_circle(rc, r * 0.80, Color(0.12, 0.12, 0.13))
		var cap: Color = IVORY.darkened(0.08 if down else 0.0)
		ci.draw_circle(rc + Vector2(0, r * 0.03), r * 0.76, cap.darkened(0.18))
		ci.draw_circle(rc - Vector2(0, r * 0.03), r * 0.71, cap)
		ci.draw_circle(rc - Vector2(r * 0.18, r * 0.24), r * 0.30, Color(1, 1, 1, 0.18))
		var lbl: String = str(k.label)
		if _case_sensitive and lbl.length() == 1 and lbl != lbl.to_lower():
			lbl = lbl.to_upper() if _shift_on else lbl.to_lower()
		var fs: int = int(k.font_size)
		var font: Font = _text_font
		var w: float = font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		ci.draw_string(font, Vector2(rc.x - w * 0.5, rc.y + float(fs) * 0.36), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color(0.10, 0.09, 0.08))
		return
	# A BAR KEY (space, back, shift, the layer switch, Send): a chrome-rimmed bar, an enamel face
	var rect: Rect2 = Rect2(c.x - kw * 0.5 + 1.0, c.y - kh * 0.5 + 2.0, kw - 2.0, kh - 4.0)
	var rad: float = rect.size.y * 0.5
	var face: Color = Color(0.16, 0.16, 0.18)
	var ink: Color = IVORY
	if kt == "space":
		face = IVORY.darkened(0.05)
		ink = Color(0.1, 0.1, 0.1)
	elif kt == "done":
		face = Color(0.62, 0.13, 0.10)
	elif kt == "shift" and _shift_on:
		face = Color(0.20, 0.30, 0.48)
	ci.draw_style_box(_box(Rect2(rect.position + Vector2(1.0, 4.0), rect.size), rad, Color(0, 0, 0, 0.45 if not down else 0.2)), Rect2(rect.position + Vector2(1.0, 4.0), rect.size))
	var rr: Rect2 = Rect2(rect.position + Vector2(0, drop), rect.size)
	_rr(ci, rr, rad, Color(0.30, 0.31, 0.34))
	_rr(ci, rr.grow(-1.0), rad - 1.0, Color(0.64, 0.66, 0.70))
	var fr: Rect2 = rr.grow(-3.5)
	_rr(ci, fr, rad - 3.5, face.darkened(0.25 if not down else 0.35))
	_rr(ci, Rect2(fr.position, Vector2(fr.size.x, fr.size.y - 2.0)), rad - 3.5, face.darkened(0.08 if down else 0.0))
	_rr(ci, Rect2(fr.position + Vector2(fr.size.y * 0.3, 2.0), Vector2(fr.size.x - fr.size.y * 0.6, fr.size.y * 0.32)),
		fr.size.y * 0.16, Color(1, 1, 1, 0.10))
	if kt == "space":
		return
	var txt: String = str(k.label)
	var fs2: int = int(k.font_size)
	var sym: bool = txt in ["⌫", "⬆"]
	var f: Font = _sym_font if sym else _text_font
	if sym:
		fs2 = int(float(fs2) * 1.25)
	var w2: float = f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
	var cy: float = fr.get_center().y
	ci.draw_string(f, Vector2(fr.get_center().x - w2 * 0.5, cy + float(fs2) * (0.30 if sym else 0.36)), txt,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, ink)

func _box(r: Rect2, rad: float, col: Color) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(minf(rad, r.size.y * 0.5)))
	sb.anti_aliasing = true
	return sb

# ---- live: each frame ----

func _draw_live() -> void:
	var ci: Control = _live
	# the pressed key, drawn down over its resting self (the deck's black first, so the raised key does not show round it)
	if _key_press_anim_ms > 0.0:
		for k: Dictionary in (_keys_num if _show_num_layer else _keys_alpha):
			if str(k.label) == _pressed_label:
				var c: Vector2 = Vector2(k.cx, k.cy)
				if str(k.key_type) == "char":
					ci.draw_circle(c + Vector2(0, 1.0), minf(float(k.w), float(k.h)) * 0.5 + 1.5, Color(0.055, 0.055, 0.065))
				else:
					_rr(ci, Rect2(c.x - float(k.w) * 0.5, c.y - float(k.h) * 0.5, float(k.w), float(k.h) + 3.0),
						float(k.h) * 0.5, Color(0.055, 0.055, 0.065))
				_draw_key(ci, k, true)
				break
	# the caret on the form, and a small red mark under the letter it is waiting for on the tape (only while typing)
	if _phase == Phase.TYPE and _caret_at.has_area():
		var off: Vector2 = _form.position
		if fmod(_blink_ms, 1000.0) < 600.0:
			ci.draw_rect(Rect2(_caret_at.position + off, _caret_at.size), Color(0.62, 0.14, 0.10, 0.9))
		if _target_pos < _target.length():
			var m: Vector2 = _tape_mark_at + off
			ci.draw_colored_polygon(PackedVector2Array([m, m + Vector2(-5.0, 7.0), m + Vector2(5.0, 7.0)]), Color(0.62, 0.14, 0.10, 0.85))
	_draw_clock(ci)
	_draw_plaque(ci)

# THE WALL CLOCK: a cream face, twelve marks, and a RED WEDGE for the time this telegram has left before its train;
# a single hand at the wedge's edge. Late, the face goes amber and says so.
const HAND_LEN: float = 0.66      # the clock hand's reach, and the colored wedge's, as a share of the face's radius

func _draw_clock(ci: CanvasItem) -> void:
	var cc: Vector2 = _clock_center()
	var cr: float = _clock_r()
	var typing: bool = _phase == Phase.TYPE or _phase == Phase.LEAVE
	var frac: float = 1.0
	if typing:
		frac = clampf(1.0 - _type_ms / maxf(1.0, _deadline_ms), 0.0, 1.0)
	ci.draw_circle(cc, cr, Color(0.93, 0.89, 0.78))
	ci.draw_circle(cc + Vector2(-cr * 0.25, -cr * 0.3), cr * 0.6, Color(1, 1, 1, 0.10))
	if frac > 0.0 and typing:
		var pts: PackedVector2Array = PackedVector2Array([cc])
		var n: int = maxi(2, int(40.0 * frac))
		for i: int in n + 1:
			var ang: float = -PI * 0.5 + TAU * frac * float(i) / float(n)
			pts.append(cc + Vector2(cos(ang), sin(ang)) * cr * HAND_LEN)     # the wedge reaches exactly as far as the hand
		# THE TIME LEFT goes from a quiet sage GREEN through amber to brick RED as it runs out (2026-12-05, the user:
		# red from the start was wrong; nothing neon) -- old enamel colors, a little stronger at the end
		var wc: Color = Color(0.40, 0.60, 0.38).lerp(Color(0.86, 0.62, 0.22), clampf((1.0 - frac) * 2.0, 0.0, 1.0))
		if frac < 0.5:
			wc = Color(0.86, 0.62, 0.22).lerp(Color(0.76, 0.22, 0.15), clampf((0.5 - frac) * 2.0, 0.0, 1.0))
		ci.draw_colored_polygon(pts, Color(wc.r, wc.g, wc.b, 0.42 if frac > 0.25 else 0.55))
		# its curved edge drawn smooth (a polygon's edge is not antialiased)
		ci.draw_arc(cc, cr * HAND_LEN - 0.5, -PI * 0.5, -PI * 0.5 + TAU * frac, n, Color(wc.r, wc.g, wc.b, 0.42 if frac > 0.25 else 0.55),
			1.2, true)
	for i2: int in 12:
		var a2: float = TAU * float(i2) / 12.0
		var dir: Vector2 = Vector2(cos(a2), sin(a2))
		var long: bool = i2 % 3 == 0
		ci.draw_line(cc + dir * cr * (0.78 if long else 0.84), cc + dir * cr * 0.93, Color(0.12, 0.10, 0.08),
			2.2 if long else 1.2, true)
	# THE HAND: a slender lance ending in a SHARP POINT (2026-12-05: a plain line ended square), widest a little out from
	# the hub, a short tail behind it; it stops short of the hour marks, at HAND_LEN, where the wedge ends too
	var hand_ang: float = -PI * 0.5 + TAU * frac
	var hd: Vector2 = Vector2(cos(hand_ang), sin(hand_ang))
	var hp: Vector2 = Vector2(-hd.y, hd.x)
	var hw: float = maxf(2.0, cr * 0.055)
	var lance: PackedVector2Array = PackedVector2Array([cc - hd * cr * 0.16, cc + hd * cr * 0.10 + hp * hw,
		cc + hd * cr * HAND_LEN, cc + hd * cr * 0.10 - hp * hw])
	var shade: PackedVector2Array = PackedVector2Array()
	for q: Vector2 in lance:
		shade.append(q + Vector2(1.0, 1.5))
	ci.draw_colored_polygon(shade, Color(0, 0, 0, 0.25))
	ci.draw_colored_polygon(lance, Color(0.10, 0.08, 0.07))
	var rim: PackedVector2Array = lance.duplicate()
	rim.append(lance[0])
	ci.draw_polyline(rim, Color(0.10, 0.08, 0.07), 1.0, true)        # smooth edges
	ci.draw_circle(cc, cr * 0.09, BRASS.darkened(0.3))
	ci.draw_circle(cc, cr * 0.05, BRASS.lightened(0.2))
	# glass: a curved glint
	ci.draw_arc(cc, cr * 0.82, PI * 1.12, PI * 1.45, 12, Color(1, 1, 1, 0.35), 2.0, true)
	# under it, in words
	var words: String = ""
	if _phase == Phase.TYPE:
		words = "%d s" % ceili((_deadline_ms - _type_ms) / 1000.0)
	if words != "":
		var fs: int = int(clampf(cr * 0.42, 13.0, 26.0))
		var w: float = _text_font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var px: float = cc.x - cr - 14.0 - w
		ci.draw_string_outline(_text_font, Vector2(px, cc.y + float(fs) * 0.36), words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			5, Color(0, 0, 0, 0.6))
		ci.draw_string(_text_font, Vector2(px, cc.y + float(fs) * 0.36), words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color(0.95, 0.90, 0.80))

# THE PLAQUE: the level, engraved, and which telegram this is
func _draw_plaque(ci: CanvasItem) -> void:
	var pr: Rect2 = _plaque_rect()
	var fs: int = int(clampf(pr.size.y * 0.22, 12.0, 24.0))
	var fs2: int = int(float(fs) * 0.82)
	var x: float = pr.position.x + 18.0
	var w: float = pr.size.x - 30.0
	var lh: float = pr.size.y / 3.4
	var y0: float = pr.position.y + lh * 0.55 + float(fs) * 0.5
	var title: String = _level_name() if _phase != Phase.DONE else _shown_name
	ci.draw_string(_text_font, Vector2(x, y0), title, HORIZONTAL_ALIGNMENT_LEFT, w, fs, BRASS.lightened(0.25))
	if _texts.is_empty():
		return
	var n: int = mini(_tele + 1, _texts.size())
	ci.draw_string(_text_font, Vector2(x, y0 + lh), "Telegram %d of %d" % [n, _texts.size()], HORIZONTAL_ALIGNMENT_LEFT,
		w, fs2, Color(0.90, 0.86, 0.76, 0.85))
	# THE LEVEL SO FAR (2026-12-05): the telegrams passed, against the ones the level needs
	var sent: int = _tele + (1 if _phase == Phase.LEAVE or _phase == Phase.DONE else 0)
	var line3: String = "Passed %d of %d" % [_lv_passed, mini(sent, _texts.size())]
	var on_track: bool = sent - _lv_passed <= _texts.size() - _need_passed()
	ci.draw_string(_text_font, Vector2(x, y0 + lh * 2.0), line3, HORIZONTAL_ALIGNMENT_LEFT, w, fs2,
		Color(0.55, 0.85, 0.50) if on_track else Color(1.0, 0.68, 0.32))
	var lw: float = _text_font.get_string_size(line3 + "   ", HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
	ci.draw_string(_text_font, Vector2(x + lw, y0 + lh * 2.0), "need %d of %d" % [_need_passed(), _texts.size()],
		HORIZONTAL_ALIGNMENT_LEFT, w - lw, fs2, Color(0.90, 0.86, 0.76, 0.6))
