extends CanvasLayer

signal start_game

# Made for the app (devtools/make_ui_sounds.py): `ui_end_lose` a gentle falling phrase settling on a
# warm low chord, `ui_end_win` a short fanfare with a timpani roll and bells. They replaced two stock
# stings. Finishing is not losing: this panel is shown for both, and it once played the game-over
# sting either way. GameOverAudio is a PLAIN player (it was positional, like every sound in the app
# once was, so its loudness depended on where the camera stood).
var gameover_audio: AudioStream = preload("res://art/sounds/ui_end_lose.ogg")
var finished_audio: AudioStream = preload("res://art/sounds/ui_end_win.ogg")
var game:GenericGameUtil

var _last_countdown_time := 0
var _time_for_countdown := 0
var _countdown_value := 0
var game_already_over := false
var message_transparent_bg: bool = false

func _ready() -> void:
	$Message.hide()
	$StartButton.hide()
	$Reminder.hide()
	$Dispatch.hide()
	$LivesContainer.hide()
	$PacketsContainer.hide()
	$CountdownLabel.hide()
	$CorrectsMistakesContainer.hide()
	# On mobile the bottom button bar is taller, so lift the "Restart Game" button
	# higher (its margin_bottom = 60 in the scene overlaps the bar). grow_vertical is
	# BEGIN, so the container just grows upward to fit — no other offsets needed.
	if MainGlobals.is_mobile():
		$StartButton.add_theme_constant_override("margin_bottom", 115)
	# $TimeLeftLabel.hide()
	update_all()
	$Panel.hide()
	%LevelLabel.hide()
	$GameOverAudio.stream = gameover_audio
	MainGlobals.sig_global_update_hud.connect(_on_update_hud)
	MainGlobals.sig_global_start_countdown.connect(_on_sig_global_start_countdown)
	_clear_top_bar()
	_align_strip()

# NO TOP BAR (2026-11-11): the gray strip with its black line under it is gone from every game -- the
# scene runs on up behind the counters (every game's scene already drew there; the five breathing
# and typing games have no strip at all). The strip's numbers carry a dark outline instead, so they
# hold up over whatever is under them (the dino art, whack's awning, a lawn).
const STRIP_OUTLINE: Color = Color(0.0, 0.0, 0.0, 0.85)

func _clear_top_bar() -> void:
	$BkLabel.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	for path: String in _STRIP_LABELS:
		var lbl: Label = get_node_or_null(path) as Label
		if lbl != null:
			lbl.add_theme_color_override("font_outline_color", STRIP_OUTLINE)
			lbl.add_theme_constant_override("outline_size", 7)

# THE LEVEL LABEL UP IN THE STRIP, for a game whose label otherwise lies on its play area (Pickpocket).
# ONLY in a game WITHOUT a clock: the strip's left end is the clock's, and a level name beside a
# running countdown crowded it (tried in Ants, Nudge, Wolves and Whack, and taken back, 2026-11-11).
# At a fixed 28, centered by its digits like every number there.
var _level_in_strip: bool = false

# THE LEVEL LABEL FADES AWAY, in EVERY game (2026-11-11; first only where it lay on the play area):
# shown in full as a level starts, held for LEVEL_HOLD_S, then slowly gone over LEVEL_FADE_S. Not
# when a game has moved it up into the strip (move_level_label_to_strip), where it stays.
const LEVEL_HOLD_S: float = 4.5      # was 2.5; the author found it went too soon (2026-11-11)
const LEVEL_FADE_S: float = 2.5
var _level_fades: bool = true
# A game may hold its label longer or shorter: hud.set_level_label_hold(seconds) (playing time).
var level_hold_s: float = LEVEL_HOLD_S

func set_level_label_hold(seconds: float) -> void:
	level_hold_s = maxf(0.0, seconds)
var _level_fade_tween: Tween = null

# The hold counts only WHILE THE GAME IS PLAYED -- not paused, no card up. Counted from the moment the
# name was set, it ran out behind the level card ("Level 1"), and the player never saw the label.
var _level_hold_left: float = -1.0

func _start_level_fade() -> void:
	if _level_fade_tween != null and _level_fade_tween.is_valid():
		_level_fade_tween.kill()
	%LevelLabel.modulate.a = 1.0
	_level_hold_left = level_hold_s
	set_process(true)

func _tick_level_fade(delta: float) -> void:
	if _level_hold_left < 0.0:
		return
	if game == null or not game.playing or game.paused():
		return
	_level_hold_left -= delta
	if _level_hold_left <= 0.0:
		_level_hold_left = -1.0
		_level_fade_tween = create_tween()
		_level_fade_tween.tween_property(%LevelLabel, "modulate:a", 0.0, LEVEL_FADE_S).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func move_level_label_to_strip() -> void:
	_level_in_strip = true
	_place_level_in_strip()
	if _level_in_strip:
		# up in the strip it stays, as the rest of the strip does
		_level_fades = false
		if _level_fade_tween != null and _level_fade_tween.is_valid():
			_level_fade_tween.kill()
		_level_hold_left = -1.0
		%LevelLabel.modulate.a = 1.0

func _place_level_in_strip() -> void:
	var lvl: Label = %LevelLabel
	if $TimeLeftLabel.visible:
		push_warning("move_level_label_to_strip: this game has a clock in the strip; the label stays put")
		_level_in_strip = false
		return
	var x0: float = 16.0
	lvl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	lvl.offset_left = x0
	lvl.offset_top = 0.0
	lvl.offset_right = x0 + 200.0
	lvl.offset_bottom = STRIP_H
	lvl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lvl.add_theme_font_override("font", MainGlobals.get_text_font())
	lvl.add_theme_font_size_override("font_size", 28)
	center_digits_in_strip(lvl)

# THE TOP STRIP'S NUMBERS ARE CENTERED BY THEIR INK, not by their boxes (2026-11-11). Every box on
# the strip was centered on it, but a Label centers its LINE (ascent + descent), and a digit sits
# above the baseline, so each size and face put its digits at a different height: the score (40)
# rode 0.6-0.9 units above the counters (36), the clock (26) with it -- measured. Each label is now
# top-aligned, a full strip tall, with a top margin that puts the middle of a "0" exactly on the
# strip's middle, from the face's own metrics (the line's ascent, the glyph's offset and size).
const STRIP_H: float = 56.0
const _STRIP_LABELS: Array = ["Score", "TimeLeftLabel", "LivesContainer/LivesLabel",
	"PacketsContainer/PacketsLabel", "CorrectsMistakesContainer/CorrectsLabel",
	"CorrectsMistakesContainer/SeparatorLabel", "CorrectsMistakesContainer/MistakesLabel"]

func _align_strip() -> void:
	for path: String in _STRIP_LABELS:
		var lbl: Label = get_node_or_null(path) as Label
		if lbl != null:
			center_digits_in_strip(lbl)

# Also for a label a game moves INTO the strip (Pickpocket's level label). `top` is the label's top
# edge relative to the strip's; its box must then run to the strip's bottom (the min size is set).
static func center_digits_in_strip(lbl: Label, top: float = 0.0) -> void:
	var font: Font = lbl.get_theme_font("font")
	var fs: int = lbl.get_theme_font_size("font_size")
	var rids: Array = font.get_rids()
	if rids.is_empty():
		return
	var ts: TextServer = TextServerManager.get_primary_interface()
	var rid: RID = rids[0]
	var g: int = ts.font_get_glyph_index(rid, fs, 48, 0)        # "0"
	var gsz: Vector2 = ts.font_get_glyph_size(rid, Vector2i(fs, 0), g)
	var goff: Vector2 = ts.font_get_glyph_offset(rid, Vector2i(fs, 0), g)
	if gsz.y <= 0.0:
		return
	# the ascent the Label itself lays the line out with
	var probe: TextLine = TextLine.new()
	probe.add_string("0", font, fs)
	var asc: float = probe.get_line_ascent()
	var m: float = STRIP_H * 0.5 - top - asc - (goff.y + gsz.y * 0.5)
	var sb: StyleBox = lbl.get_theme_stylebox("normal")
	var nsb: StyleBox = sb.duplicate() if sb != null else StyleBoxEmpty.new()
	nsb.content_margin_top = m
	nsb.content_margin_bottom = 0.0
	lbl.add_theme_stylebox_override("normal", nsb)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	lbl.custom_minimum_size.y = maxf(lbl.custom_minimum_size.y, STRIP_H - top)

func set_message_transparent_bg(value: bool) -> void:
	message_transparent_bg = value
	var style: StyleBoxFlat = $Message.get_theme_stylebox("normal") as StyleBoxFlat
	if style:
		var a: float = 0.0 if value else 1.0
		var c: Color = style.bg_color
		c.a = a
		style.bg_color = c
		var bc: Color = style.border_color
		bc.a = a
		style.border_color = bc

func hide_message() -> void:
	$Message.hide()

func disp(text, autohide=false):
	$Message.text = text
	$Message.show()
	if autohide:
		$MessageTimer.start()

func reminder(text, autohide=true):
	if $Dispatch.visible:
		return false
	if text is Array:
		$Reminder.bbcode_enabled = true
		$Reminder.clear()
		for line in text:
			var hex_color = line[1].to_html()
			$Reminder.append_text("[color=%s]%s[/color]\n" % [hex_color, line[0]])
	else:
		$Reminder.text = text
		_fit_line_font($Reminder, "normal_font_size", str(text))
	$Reminder.visible = !$Reminder.visible
	if autohide and $Reminder.visible:
		$ReminderTimer.start()
	_sync_top_strip()
	return $Reminder.visible		
		
# A one-line message (the dispatch line, the reminder) steps its type down until it fits the screen's width: with
# 14 docks Headlights' "Deliver to 3,6,9,12,..." ran off both edges (2026-12-05). The scene's size is the most.
func _fit_line_font(lbl: Control, key: String, line: String) -> void:
	if not lbl.has_meta("base_fs"):
		lbl.set_meta("base_fs", lbl.get_theme_font_size(key))
	var fs: int = int(lbl.get_meta("base_fs"))
	var font: Font = lbl.get_theme_font("normal_font" if key == "normal_font_size" else "font")
	var room: float = get_viewport().get_visible_rect().size.x - 28.0
	if font != null:
		while fs > 16 and _widest_row(font, line, fs) > room:
			fs -= 2
	lbl.add_theme_font_size_override(key, fs)
	if key == "normal_font_size":
		for k2: String in ["bold_font_size", "bold_italics_font_size", "italics_font_size", "mono_font_size"]:
			lbl.add_theme_font_size_override(k2, fs)

# `col` tints the line in the color of whatever it is about — the truck a delivery list belongs
# to, for instance. Games with several actors on screen at once need it to say WHICH one the order
# is for; the clue list has always done this (see reminder()), and the dispatch line reading a
# fixed yellow made the two disagree. Omit it and the line keeps the theme color, as before.
var _dispatch_default_col = null

# `at_y` (screen units, optional): where the line's TOP goes -- a game showing a small board in the middle of the screen
# puts its order just above the board (Headlights, 2026-12-09: at the screen's top it was too far from the board to be
# noticed); never above the counters' strip. A list too long for one row at full size goes on TWO ROWS, broken at a
# comma (the author: long delivery strings "look funny" stepped down to a small type); only if two rows still do not
# fit does the type shrink.
var _dispatch_y: float = -1.0
var _dispatch_rows: int = 1

func dispatch(text, autohide=true, col=null, at_y: float = -1.0):
	if _dispatch_default_col == null:
		_dispatch_default_col = $Dispatch.get_theme_color("font_color")
	$Reminder.visible = false
	var line: String = str(text)
	_dispatch_rows = 1
	if _too_wide($Dispatch, "font_size", line):
		var two: String = _two_rows(line)
		if two != line:
			line = two
			_dispatch_rows = 2
	$Dispatch.text = line
	_fit_line_font($Dispatch, "font_size", line)
	_dispatch_y = at_y
	# IN THE STRIP it keeps to the gap between the clock and the counters (it ran over the clock): a smaller type,
	# down to 22, and if even that is too wide, just under the strip
	var drop0: float = _TOP_STRIP_DROP if _counters_wanted else 0.0
	if maxf(3.0 + drop0, at_y) < 56.0:
		var gap: float = _strip_gap()
		var font: Font = $Dispatch.get_theme_font("font")
		var fs: int = $Dispatch.get_theme_font_size("font_size")
		var pad: float = 28.0      # the label's own box round its words
		while font != null and fs > 22 and _widest_row(font, line, fs) + pad > gap * 2.0:
			fs -= 2
		$Dispatch.add_theme_font_size_override("font_size", fs)
		if font != null and _widest_row(font, line, fs) + pad > gap * 2.0:
			_dispatch_y = 60.0
	$Dispatch.add_theme_color_override("font_color", col if col != null else _dispatch_default_col)
	$Dispatch.show()
	_sync_top_strip()
	if autohide:
		$DispatchTimer.start()		
	
# How far the strip is free each side of the screen's center line: up to the nearest counter, clock or score showing
# in it. 0 when one of them spans the center.
func _strip_gap() -> float:
	var cx: float = get_viewport().get_visible_rect().size.x * 0.5
	var gap: float = cx
	for n: Control in [$TimeLeftLabel, $Score, $LivesContainer, $CorrectsMistakesContainer, $PacketsContainer]:
		if not n.is_visible_in_tree():
			continue
		var r: Rect2 = n.get_global_rect()
		if r.position.y > 56.0 or r.size.x <= 0.0:
			continue
		var w: float = _ink_width(n)
		var left: float = r.position.x
		var right: float = r.end.x
		if n is Label:
			# a Label's box may be wider than its words: measure the words where its alignment puts them
			var al: int = (n as Label).horizontal_alignment
			if al == HORIZONTAL_ALIGNMENT_RIGHT:
				left = r.end.x - w
			elif al == HORIZONTAL_ALIGNMENT_CENTER:
				left = r.get_center().x - w * 0.5
			right = left + w
		if right <= cx:
			gap = minf(gap, cx - right)
		elif left >= cx:
			gap = minf(gap, left - cx)
		else:
			return 0.0
	return gap

func _ink_width(n: Control) -> float:
	if n is Label:
		var lb: Label = n as Label
		return lb.get_theme_font("font").get_string_size(lb.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			lb.get_theme_font_size("font_size")).x
	return n.get_global_rect().size.x

func _widest_row(font: Font, text: String, fs: int) -> float:
	var w: float = 0.0
	for row: String in text.split("\n"):
		w = maxf(w, font.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	return w

func _too_wide(lbl: Control, key: String, line: String) -> bool:
	var fs: int = int(lbl.get_meta("base_fs")) if lbl.has_meta("base_fs") else lbl.get_theme_font_size(key)
	var font: Font = lbl.get_theme_font("font")
	return font != null and _widest_row(font, line, fs) > get_viewport().get_visible_rect().size.x - 28.0

# "Deliver to 3,6,9,12,5,7,10" -> "Deliver to 3,6,9,12\n5,7,10": broken at the comma nearest the middle
func _two_rows(line: String) -> String:
	var best: int = -1
	for i in line.length():
		if line[i] == "," and (best < 0 or absi(i - line.length() / 2) < absi(best - line.length() / 2)):
			best = i
	if best < 0:
		return line
	return line.substr(0, best + 1) + "\n" + line.substr(best + 1).strip_edges()

func reset():
	_dispatch_y = -1.0
	_dispatch_rows = 1
	$Message.hide()
	$Reminder.hide()
	$Dispatch.hide()
	_sync_top_strip()
	$StartButton.hide()
	$Panel.hide()
	$CountdownLabel.hide()	
	game_already_over = false
	if _final != null and is_instance_valid(_final):
		_final.queue_free()
	_final = null
	# $LivesContainer.hide()

func new_game(from_scratch = true):
	reset()
	if from_scratch:
		game.score = 0
		game.reset_time_left()
		game.reset_lives()
		update_all()
	
func game_over(_didwin: bool, _wasaborted: bool):
	if game_already_over:
		return
	game_already_over = true
	MainGlobals.kill_active_tweens()
	$Panel.add_theme_stylebox_override("panel", _scrim_style())
	$Panel.show()
	$GameOverAudio.stream = finished_audio if _didwin else gameover_audio
	$GameOverAudio.play()
	_style_banner(_didwin)
	_style_restart_button(_didwin)
	if _didwin:
		disp("You Finished!")
	else:
		disp("Game Over")

	# A banner does not just appear: it drops in, overshoots, and settles. Same two tweens as
	# before, but starting from squashed and off-center so it reads as landing rather than growing.
	$Message.pivot_offset = $Message.size / 2
	$Message.scale = Vector2(0.4, 0.4)
	$Message.rotation = deg_to_rad(-7.0 if _didwin else 4.0)
	var tween_scale = MainGlobals.make_tween().bind_node(self)
	tween_scale.tween_property($Message, "scale", Vector2(1.18, 1.18), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween_scale.parallel().tween_property($Message, "rotation", 0.0, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween_scale.tween_property($Message, "scale", Vector2(1.0, 1.0), 0.16)
	_show_final_score.call_deferred(_didwin)
	await MainGlobals.sleep(1)
	$StartButton.show()
	# and the button arrives after it, rising into place
	var btn: Control = $StartButton
	btn.modulate.a = 0.0
	btn.scale = Vector2.ONE
	btn.pivot_offset = btn.size * 0.5
	# One heartbeat at a time. Game over -> restart -> game over would otherwise leave the previous
	# loop running on the same button, and two tweens driving one scale fight each other.
	if _beat != null and _beat.is_valid():
		_beat.kill()
	var rise: Tween = MainGlobals.make_tween().bind_node(self)
	rise.tween_property(btn, "modulate:a", 1.0, 0.22)
	rise.parallel().tween_property(btn, "position:y", btn.position.y, 0.28).from(btn.position.y + 26.0) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# ...and then keeps breathing. A button that is the only thing left to do should look like it
	# wants pressing, not sit there being available.
	# btn.create_tween(), NOT MainGlobals.make_tween(): that one is parented to the scene root, and
	# an endless loop tween made there outlives the HUD it animates. Bound to the button, it dies
	# with it.
	_beat = btn.create_tween()
	_beat.set_loops()
	_beat.tween_property(btn, "scale", Vector2(1.045, 1.045), 0.75).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_beat.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.75).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

# THE FINAL SCORE, under the banner: a small "Score" over the number, which counts up from zero as the
# banner settles, and a gold "New best!" tag when the game reports one. A finish also throws the
# confetti a level-done card throws. The screen used to be the banner and the button over an empty
# dark scrim, and the score was only in the HUD's corner.
var _final: Control = null
var _best_at_ms: int = -100000

func _note_new_best() -> void:
	_best_at_ms = Time.get_ticks_msec()

func _show_final_score(didwin: bool) -> void:
	if not MainGlobals.sig_new_best_score.is_connected(_note_new_best):
		MainGlobals.sig_new_best_score.connect(_note_new_best)
	if _final != null and is_instance_valid(_final):
		_final.queue_free()
	var box: VBoxContainer = VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	move_child(box, $Message.get_index())
	_final = box
	var cap: Label = Label.new()
	cap.text = "Score"
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_theme_font_override("font", MainGlobals.get_text_font())
	cap.add_theme_color_override("font_color", Color(ResultCard.TEXT, 0.6))
	MainGlobals.set_font_size(cap, 20)
	box.add_child(cap)
	var num: Label = Label.new()
	num.text = "0"
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num.add_theme_font_override("font", MainGlobals.get_text_font())
	num.add_theme_color_override("font_color", _WIN_BG if didwin else Color(1.0, 0.93, 0.86))
	num.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	num.add_theme_constant_override("outline_size", 6)
	MainGlobals.set_font_size(num, 64)
	box.add_child(num)
	var tag: Label = Label.new()
	tag.text = "New best!"
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_theme_font_override("font", MainGlobals.get_text_font())
	tag.add_theme_color_override("font_color", ResultCard.HEADER_INK)
	var tsb: StyleBoxFlat = StyleBoxFlat.new()
	tsb.bg_color = _WIN_BG
	tsb.set_corner_radius_all(999)
	tsb.content_margin_left = 16.0
	tsb.content_margin_right = 16.0
	tsb.content_margin_top = 2.0
	tsb.content_margin_bottom = 4.0
	tag.add_theme_stylebox_override("normal", tsb)
	tag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tag.modulate.a = 0.0
	MainGlobals.set_font_size(tag, 20)
	box.add_child(tag)
	# below the banner, halfway to the button
	await get_tree().process_frame
	if not is_instance_valid(box):
		return
	var top: float = $Message.position.y + $Message.size.y * 1.0 + 40.0
	var w: float = float(MainGlobals.screen_size.x)
	box.position = Vector2(0.0, top)
	box.size = Vector2(w, box.get_combined_minimum_size().y)
	box.modulate.a = 0.0
	var score: int = int(game.score) if game != null else 0
	var tw: Tween = box.create_tween()
	tw.tween_interval(0.35)
	tw.tween_property(box, "modulate:a", 1.0, 0.25)
	tw.tween_method(func(v: float) -> void: num.text = str(int(round(v))), 0.0, float(score),
		clampf(0.4 + float(absi(score)) / 2000.0, 0.4, 1.1)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_callback(func() -> void:
		if Time.get_ticks_msec() - _best_at_ms < 4000:
			tag.pivot_offset = tag.size * 0.5
			tag.scale = Vector2(0.6, 0.6)
			var tt: Tween = tag.create_tween()
			tt.tween_property(tag, "modulate:a", 1.0, 0.15)
			tt.parallel().tween_property(tag, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	if didwin:
		var burst: ResultCard.Confetti = ResultCard.Confetti.new()
		burst.origin = $Message.position + Vector2($Message.size.x * 0.5, 0.0)
		burst.spread = $Message.size.x * 0.5
		add_child(burst)

# --- the game-over look ---------------------------------------------------------------------
# This screen used to be a cyan pill with a 4px black border and a default-themed "Restart Game"
# button — the two most-seen controls in the app, and the two least designed. Colors are the app's
# (ResultCard), so it belongs to the same product, but the shapes are heavier: a banner that lands
# and a chunky button with a lip, which is what a game does at the end of a run.

const _WIN_BG: Color = Color(0.976, 0.792, 0.353)      # ResultCard.ACCENT
const _WIN_INK: Color = Color(0.153, 0.118, 0.043)
const _LOSE_BG: Color = Color(0.780, 0.271, 0.243)
const _LOSE_INK: Color = Color(1.0, 0.949, 0.910)

func _scrim_style() -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.043, 0.071, 0.82)
	return sb

# The banner is DRAWN, not a styled rectangle. A rounded box with a 5px rim on three sides and a
# 9px one underneath reads as a rendering mistake — an asymmetric border only says "lip" when the
# rest of the shape supports it. A ribbon does: a body with folded tails behind it, one light
# source, and a burst of rays behind the whole thing turning slowly.
#
# It is a CHILD of the message label with show_behind_parent, so it inherits the label's rect and
# the drop-in tween — the rays and the ribbon land with the text instead of being animated
# separately and drifting out of step.
var _banner_fx: Control = null
var _fx_t: float = 0.0
var _beat: Tween = null

func _style_banner(didwin: bool) -> void:
	var bg: Color = _WIN_BG if didwin else _LOSE_BG
	var ink: Color = _WIN_INK if didwin else _LOSE_INK
	# The label paints text only; everything behind it is the drawn ribbon.
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.content_margin_left = 54.0
	sb.content_margin_right = 54.0
	sb.content_margin_top = 20.0
	sb.content_margin_bottom = 22.0
	$Message.add_theme_stylebox_override("normal", sb)
	$Message.add_theme_color_override("font_color", ink)
	# An outline separates the letters from what is behind them, so it has to contrast with the
	# INK. "Game Over" is cream on crimson and a dark outline sharpens it; "You Finished!" is dark
	# ink on gold, and the same dark outline merged into the letters and turned them to mud. Dark
	# ink takes a LIGHT outline — the same rule as mother's goal labels.
	$Message.add_theme_color_override("font_outline_color",
		bg.lightened(0.72) if didwin else bg.darkened(0.62))
	$Message.add_theme_constant_override("outline_size", 6 if didwin else 10)
	$Message.add_theme_font_override("font", MainGlobals.get_text_font())
	MainGlobals.set_font_size($Message, 46)

	# Restart the show, so the first burst opens just after the banner lands rather than wherever
	# the clock happened to be from a previous game.
	_fx_t = 0.0
	if _banner_fx == null or not is_instance_valid(_banner_fx):
		_banner_fx = Control.new()
		_banner_fx.show_behind_parent = true
		_banner_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_banner_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
		$Message.add_child(_banner_fx)
	var fx: Control = _banner_fx
	for c in fx.draw.get_connections():
		fx.draw.disconnect(c["callable"])
	fx.draw.connect(func() -> void: _draw_banner(fx, bg, didwin))
	set_process(true)

func _process(delta: float) -> void:
	_tick_level_fade(delta)
	if _banner_fx != null and is_instance_valid(_banner_fx) and _banner_fx.is_visible_in_tree():
		_fx_t += delta
		_banner_fx.queue_redraw()

func _draw_banner(fx: Control, bg: Color, didwin: bool) -> void:
	var w: float = fx.size.x
	var h: float = fx.size.y
	if w < 4.0 or h < 4.0:
		return
	var mid: Vector2 = Vector2(w, h) * 0.5

	# Behind the ribbon: fireworks for a win, drifting ash for a loss. NOT a rotating starburst —
	# a wheel turning under fixed text is the one motion the eye cannot ignore or adapt to, and it
	# goes from festive to a headache in about ten seconds. Both of these settle instead: a burst
	# rises, fades and is gone, and the next one is somewhere else.
	# a soft glow of the banner's color, so it stands in light rather than on a flat dark scrim
	var glow_r: float = w * 0.95
	fx.draw_texture_rect(_glow_tex(), Rect2(mid - Vector2(glow_r, glow_r), Vector2(glow_r, glow_r) * 2.0), false,
		Color(bg.r, bg.g, bg.b, 0.30))
	if didwin:
		_draw_fireworks(fx, mid, w, h, bg)
	else:
		_draw_ash(fx, w, h, bg)

	# Folded tails, behind and darker, poking out both sides with a notch cut into the end.
	var tail_w: float = 40.0
	var tail_col: Color = bg.darkened(0.42)
	var ty: float = h * 0.22
	var tb: float = h * 0.78
	fx.draw_colored_polygon(PackedVector2Array([
		Vector2(-tail_w, ty + 10.0), Vector2(18.0, ty), Vector2(18.0, tb),
		Vector2(-tail_w, tb - 10.0), Vector2(-tail_w + 16.0, (ty + tb) * 0.5)]), tail_col)
	fx.draw_colored_polygon(PackedVector2Array([
		Vector2(w + tail_w, ty + 10.0), Vector2(w - 18.0, ty), Vector2(w - 18.0, tb),
		Vector2(w + tail_w, tb - 10.0), Vector2(w + tail_w - 16.0, (ty + tb) * 0.5)]), tail_col)

	# Body: one shadow, one gradient, one sheen, one dark base. Every edge the same weight.
	var body: Rect2 = Rect2(0.0, 0.0, w, h)
	fx.draw_rect(Rect2(body.position + Vector2(0.0, 10.0), body.size), Color(0, 0, 0, 0.45), true)
	fx.draw_rect(Rect2(body.position + Vector2(0.0, h - 12.0), Vector2(w, 12.0)), bg.darkened(0.45), true)
	fx.draw_polygon(PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(w, 0.0), Vector2(w, h - 10.0), Vector2(0.0, h - 10.0)]),
		PackedColorArray([bg.lightened(0.18), bg.lightened(0.18), bg.darkened(0.12), bg.darkened(0.12)]))
	fx.draw_polygon(PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(w, 0.0), Vector2(w, h * 0.34), Vector2(0.0, h * 0.34)]),
		PackedColorArray([Color(1, 1, 1, 0.22), Color(1, 1, 1, 0.22), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0)]))
	# stitch line, the detail that says "ribbon" rather than "rectangle"
	var dash: float = 14.0
	var x: float = 12.0
	while x < w - 12.0:
		fx.draw_line(Vector2(x, 8.0), Vector2(x + dash * 0.55, 8.0), Color(1, 1, 1, 0.30), 2.0)
		fx.draw_line(Vector2(x, h - 18.0), Vector2(x + dash * 0.55, h - 18.0), Color(0, 0, 0, 0.22), 2.0)
		x += dash

# A smooth radial falloff, white at the center to clear at the rim (drawn tinted). Concentric circles
# showed as rings.
static var _glow: GradientTexture2D = null

static func _glow_tex() -> GradientTexture2D:
	if _glow == null:
		var g: Gradient = Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.35))
		_glow = GradientTexture2D.new()
		_glow.gradient = g
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.width = 256
		_glow.height = 256
	return _glow

# Deterministic 0..1 from an integer, so every spark can be recomputed from the clock instead of
# stored. No particle lives anywhere.
static func _rnd(i: int) -> float:
	return fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0)

# THREE small bursts per cycle, each about a second, then a pause. Modest is the point: a shell
# goes up, opens, falls and is gone. Nothing loops in place.
const _FW_CYCLE: float = 3.4
const _FW_LIFE: float = 1.15
const _FW_SPARKS: int = 13

func _draw_fireworks(fx: Control, mid: Vector2, w: float, h: float, bg: Color) -> void:
	var tints: Array = [bg.lightened(0.30), Color(1.0, 0.98, 0.92), bg.lightened(0.05)]
	for b in 3:
		var seed_i: int = b * 7 + 1
		var start: float = float(b) * 0.62
		var t: float = fposmod(_fx_t - start, _FW_CYCLE)
		if t > _FW_LIFE:
			continue
		# a different spot each cycle, spread around the banner rather than on top of the text
		var cycle: int = int((_fx_t - start) / _FW_CYCLE)
		var origin: Vector2 = mid + Vector2(
			(_rnd(seed_i + cycle * 31) - 0.5) * w * 1.5,
			(_rnd(seed_i + cycle * 57) - 0.5) * h * 1.9 - h * 0.35)
		var fade: float = clampf(1.0 - t / _FW_LIFE, 0.0, 1.0)
		var col: Color = tints[b % tints.size()]
		# the flash at the moment it opens
		if t < 0.10:
			fx.draw_circle(origin, 9.0 * (1.0 - t / 0.10), Color(1, 1, 1, 0.5))
		for s in _FW_SPARKS:
			var a: float = TAU * float(s) / float(_FW_SPARKS) + _rnd(seed_i + s) * 0.5
			var speed: float = 95.0 + _rnd(seed_i * 13 + s) * 65.0
			var p: Vector2 = origin + Vector2(cos(a), sin(a)) * speed * t
			p.y += 150.0 * t * t          # they fall
			var r: float = 3.4 * fade
			if r < 0.4:
				continue
			fx.draw_circle(p, r, Color(col.r, col.g, col.b, fade * fade * 0.9))
			# a short trail back toward where it came from
			fx.draw_line(p, p - Vector2(cos(a), sin(a)) * speed * t * 0.16,
				Color(col.r, col.g, col.b, fade * 0.28), 2.0)

# A loss gets EMBERS, not fanfare — the fire is out and what is left is drifting down. The first
# version was a dozen flecks in the banner's own crimson at 0.1 alpha, which on a near-black scrim
# is invisible: it has to be seen to be a mood. These are bigger, hotter, twice as many, each with
# a soft glow behind it, and they breathe as they cool.
#
# Still calm: everything falls slowly in one direction and nothing spins.
const _EMBERS: int = 18

# One ember at a moment in time, so the drawing and the checks agree on where it is.
# Returns [position, radius, alpha, heat] — heat 0 is a cooled fleck, 1 is a live coal.
func _ember(i: int, t: float, w: float, h: float) -> Array:
	var seed_i: int = i * 5 + 3
	# Near embers are bigger, brighter and faster; far ones hang back. One number drives all three,
	# which is what makes it read as depth instead of noise.
	var near: float = _rnd(seed_i * 23)
	var span: float = h * 3.4
	var speed: float = 26.0 + near * 44.0
	var y: float = fposmod(_rnd(seed_i * 3) * span + t * speed, span) - h * 1.2
	var sway: float = sin(t * (0.5 + _rnd(seed_i * 7) * 0.5) + float(i)) * (10.0 + near * 16.0)
	var x: float = (_rnd(seed_i * 11) - 0.5) * w * 2.0 + w * 0.5 + sway
	var flicker: float = 0.82 + 0.18 * sin(t * (1.8 + _rnd(seed_i * 29) * 2.0) + float(i) * 1.7)
	var radius: float = 2.0 + near * 2.2
	var alpha: float = (0.17 + near * 0.25) * flicker
	return [Vector2(x, y), radius, alpha, near * flicker]

func _draw_ash(fx: Control, w: float, h: float, bg: Color) -> void:
	var hot: Color = Color(1.0, 0.612, 0.263)
	var cool: Color = bg.lightened(0.10)
	for i in _EMBERS:
		var e: Array = _ember(i, _fx_t, w, h)
		var pos: Vector2 = e[0]
		var radius: float = e[1]
		var alpha: float = e[2]
		var col: Color = cool.lerp(hot, float(e[3]))
		# One soft halo and the coal. Three stacked circles plus tails on the bright ones turned a
		# quiet fall into a fireworks display of its own, which is the opposite of the point.
		fx.draw_circle(pos, radius * 1.9, Color(col.r, col.g, col.b, alpha * 0.18))
		fx.draw_circle(pos, radius, Color(col.r, col.g, col.b, alpha))

# The restart button is the app's standard game button (see scripts/game_button.gd), which was
# lifted out of here so the main menu's Start could be the same object.
func _style_restart_button(didwin: bool) -> void:
	var bg: Color = _WIN_BG if didwin else Color(0.976, 0.792, 0.353)
	GameButton.style($StartButton/StartButtonCtrl, bg, _WIN_INK,
		44 if MainGlobals.is_mobile() else 28)

func set_game(_game):
	game = _game
	game.sig_game_is_done.connect(on_game_is_done)
	game.sig_level_label_changed.connect(show_level_label)
	if not game.uses_session_clock:
		$TimeLeftLabel.hide()
	update_all()
	
func on_game_is_done(_didwin: bool, _wasaborted: bool):
	game_over(_didwin,_wasaborted)

func update_score():
	if game == null:
		$Score.text = "0"
		$TimeLeftLabel.text = "00:00:00"
		return
	$Score.text = str(game.score)
	$TimeLeftLabel.text = game.time_left_str()
	
func _on_message_timer_timeout() -> void:
	$Message.hide()

func _on_start_button_pressed() -> void:
	$StartButton.hide()
	$Message.hide()
	start_game.emit()

func _on_reminder_timer_timeout() -> void:
	$Reminder.hide()
	_sync_top_strip()

func _on_dispatch_timer_timeout() -> void:
	$Dispatch.hide()
	_sync_top_strip()

func check_time_run_out():
	if game.did_time_run_out():
		if game.game_over_on_time_out:
			game.playing = false
			$TimeLeftTimer.stop()
			game.sig_time_over.emit()
			_end_lost_play()
		else:
			game.sig_time_over.emit()

func add_score_and_time(add_score: int, add_time: int, is_actual_score:bool = true):
	game.add_score_and_time(add_score, add_time, is_actual_score)
	update_all()
	check_time_run_out()

func restart_time_left_timer():
	# Re-baseline the countdown to the freshly-reset game clock. game.reset() sets
	# game_time back to ~0 each level, but _last_time_left_timer_tick otherwise keeps
	# a stale (larger) value from the menu / previous level, which freezes the
	# countdown until game_time climbs back up to it.
	if game:
		_last_time_left_timer_tick = game.game_time
	$TimeLeftTimer.autostart = true
	$TimeLeftTimer.start()

var _last_time_left_timer_tick := 0.0
func _on_time_left_timer_timeout() -> void:
	var now = game.game_time
	if now - _last_time_left_timer_tick >= 1000:
		_last_time_left_timer_tick = now
		# a game without a session clock (uses_session_clock false) never counts down, even if it starts the
		# timer: Pickpocket did, and its hidden clock would have ended the session after 5 minutes
		if game.playing and not game.paused() and game.uses_session_clock:
			add_score_and_time(0,-1, false)

func delivered_one():
	game.delivered_one()
	update_all()
	check_time_run_out()

func collided():
	game.collided()
	check_time_run_out()
	check_killed_and_lives_run_out()
	update_all()

# A single top-strip counter a game drives ITSELF, in the lives widget's place and look.
#
# Ants counts ants CRUSHED: a number that goes UP, is not a life and is not a packet, and must
# never be decremented by the shared machinery or written into a saved score -- so neither
# lives_left nor packets_left could hold it honestly. The alternative on offer was the PAIRED
# corrects/mistakes counter with one slot given a second job, which is what it used to be: the
# left number showed bait carried home purely so the right one would not sit beside a stuck zero.
var _tally_fn: Callable = Callable()

func show_tally(value_fn: Callable) -> void:
	_tally_fn = value_fn
	$LivesContainer.show()
	update_lives()

func update_lives():
	if _tally_fn.is_valid():
		%LivesLabel.text = str(_tally_fn.call())
		return
	if game and game.count_lives:
		%LivesLabel.text = str(game.lives_left)

func check_killed_and_lives_run_out():
	if game.kill_and_did_lives_run_out():
		game.playing = false
		$TimeLeftTimer.stop()
		game.sig_lives_depleted.emit()
		_end_lost_play()

# A play lost to the clock (or its last life) ENDS LIKE ANY OTHER: through sig_game_is_done, where the game saves its
# level and this screen shows "Game over". Until 2026-12-24 only the screen was shown: nothing was saved, and going back
# to the menu kept the lost level as one the player had LEFT (twelve games). A game may have ended the play itself.
func _end_lost_play() -> void:
	if not game_already_over:
		game.game_is_done(false, false)

func show_lives():
	$LivesContainer.show()

func show_corrects_mistakes():
	_counters_wanted = true
	$CorrectsMistakesContainer.show()
	_sync_top_strip()

func hide_dispatch() -> void:
	$Dispatch.hide()
	$DispatchTimer.stop()
	_sync_top_strip()

# The counters and the transient line (Dispatch/Reminder) are both anchored top-center and their
# rects overlap — counters (256,0)-(424,60), dispatch (216,3)-(463,53). No game had hit it because
# none used both: the 14 games that dispatch never show counters, and none of the 22 that show
# counters dispatch.
#
# The LINE moves, not the counters. The counters are level state — a running tally the player
# watches across the whole level — and the line is per round, so letting the line hide them made
# the tally blink out and back on every single round. A line 60px lower is the cheaper cost.
#
# A game that does not show counters is untouched: the offsets stay exactly as the scene set them.
# THE STRIP IS 56 PX, NOT 60. BkLabel is 60 tall but its bottom 4 were a black border
# (border_width_bottom, blended), so the grey a player sees runs 0-56 and its middle is y=28. Score,
# the clock and the three counter containers are sized 0-56 in the scene to centre on THAT --
# sized to the full 60 they centred on the border's middle as well and every game's HUD sat two
# pixels low. Dispatch and Reminder (3-53) were already right. probe_ants checks all of them.
const _TOP_STRIP_DROP: float = 62.0
var _counters_wanted: bool = false

func _sync_top_strip() -> void:
	var drop: float = _TOP_STRIP_DROP if _counters_wanted else 0.0
	for n: Control in [$Dispatch, $Reminder]:
		n.offset_top = 3.0 + drop
		n.offset_bottom = 53.0 + drop
	var rows_h: float = 50.0 + 42.0 * float(_dispatch_rows - 1)
	var top: float = 3.0 + drop
	if _dispatch_y >= 0.0:
		top = maxf(top, _dispatch_y)
	$Dispatch.offset_top = top
	$Dispatch.offset_bottom = top + rows_h

func add_life():
	game.lives_left += 1
	update_lives()

func show_packets():
	$PacketsContainer.show()

func dec_packet():
	game.dec_packet()

func update_packets():
	if game:
		%PacketsLabel.text = str(game.packets_left)

func update_all():
	update_packets()
	update_lives()
	update_score()
	update_corrects_mistakes()

func _on_update_hud():
	update_all()

func start_countdown(time_sec: int):
	if time_sec < 0:
		_countdown_value = 0
		$CountdownLabel.hide()
		$CountdownLabel.text = ""
		return
	$CountdownLabel.show()
	_time_for_countdown = time_sec
	_countdown_value = time_sec
	_last_countdown_time = MainGlobals.timems()
	update_countdown()
	$CountdownTimer.start()

func _on_countdown_timer_timeout() -> void:
	if game and game.paused():
		return
	var now = MainGlobals.timems()
	if now - _last_countdown_time >= 1000:
		_countdown_value = max(0, _countdown_value - 1)
		if _countdown_value == 0:
			$CountdownLabel.hide()
			$CountdownTimer.stop()
			MainGlobals.global_countdown_finished()
		else:
			_last_countdown_time = now
			update_countdown()

func update_countdown():
	$CountdownLabel.text = str(_countdown_value)
	# $CountdownLabel.pivot_offset = $CountdownLabel.size / 2
	var tween_scale = MainGlobals.make_tween().bind_node(self)
	var sf := 1.1
	tween_scale.tween_property($CountdownLabel, "scale", Vector2(sf,sf), 0.2)
	tween_scale.tween_property($CountdownLabel, "scale", Vector2(1.0,1.0), 0.05)

func _on_sig_global_start_countdown(start_from):
	start_countdown(start_from)

func set_lives_icon(_texture, _scale:Vector2 = Vector2(1,1), _modulate = null):
	%LivesIcon.texture = _texture
	var tex_size = %LivesIcon.texture.get_size()
	var new_sz = tex_size * _scale
	%LivesIcon.set_size(new_sz)
	%LivesIcon.custom_minimum_size = new_sz
	# %LivesIcon.texture.scale = Vector2(_scale,_scale)
	# a game's own icon is tinted the HUD's gold unless it says otherwise (the default icon,
	# art/player_head_icon.png, is drawn in its colors and is not tinted)
	%LivesIcon.modulate = _modulate if _modulate else ScreenBackdrop.ACCENT


# `_modulate` exists because the icon carries a gold tint from the scene, to match the gold
# number beside it. That is right for a one-color pictogram and wrong for an icon made of a game's
# own sprite art, which comes out muddy under it — pneumo's crash icon passes white.
# The two counters on the top strip. Same shape of setter as the lives and packets icons above, and
# the same reason for `_modulate`: the icons carry a gold tint from the scene to match the gold
# number beside them, which is right for a one-color pictogram and wrong for one that brings its own
# colors -- pass Color.WHITE to keep them.
func set_counter_icons(_correct_tex, _mistake_tex, _modulate = null) -> void:
	# Full paths, not % -- these two are the only icons on the strip without unique_name_in_owner
	# set in the scene, so the shorthand finds nothing and errors at runtime.
	var ci: TextureRect = $CorrectsMistakesContainer/CorrectsIcon
	var mi: TextureRect = $CorrectsMistakesContainer/MistakesIcon
	if _correct_tex != null:
		ci.texture = _correct_tex
	if _mistake_tex != null:
		mi.texture = _mistake_tex
	if _modulate != null:
		ci.modulate = _modulate
		mi.modulate = _modulate

func set_packets_icon(_texture, _scale := 1.0, _modulate = null):
	%PacketsIcon.texture = _texture
	var tex_size = %PacketsIcon.texture.get_size()
	%PacketsIcon.custom_minimum_size = tex_size * _scale
	%PacketsIcon.modulate = _modulate if _modulate != null else ScreenBackdrop.ACCENT

func update_corrects_mistakes():
	if game == null:
		%CorrectsLabel.text = "0"
		%MistakesLabel.text = "0"
		return
	%CorrectsLabel.text = str(game.corrects)
	%MistakesLabel.text = str(game.mistakes)

# The label sits over whatever the game draws behind it, and the games are getting drawn boards
# rather than flat tiles — a 63%-alpha yellow over whack's fairground awning was unreadable. Full
# opacity, the app's prose face, and a dark outline so it holds up over anything.
func show_level_label(level_name: String):
	%LevelLabel.text = level_name
	%LevelLabel.modulate = Color(1, 1, 1, 1)
	%LevelLabel.add_theme_font_override("font", MainGlobals.get_text_font())
	%LevelLabel.add_theme_color_override("font_color", ScreenBackdrop.ACCENT)
	%LevelLabel.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	%LevelLabel.add_theme_constant_override("outline_size", 8)
	if _level_in_strip:
		_place_level_in_strip()
	%LevelLabel.show()
	if _level_fades:
		_start_level_fade()
