extends CanvasLayer
class_name TutorialRunner

# The coach overlay: a caption panel that speaks over a LIVE game, optionally spotlighting what it
# is talking about, and either waiting for a tap or waiting for the player to actually do the thing.
#
# The one trick that makes this work across all 37 games without touching them:
#
#     MainGlobals.set_visible("tutorial", true)  ->  game.paused() == true
#
# Every game's `_can_play()` already checks `game.paused()`, and so does the HUD countdown
# (generic_game_hud.gd), so registering as a visible screen freezes the board AND the clock. And
# because `paused()` accumulates _total_paused_ms, `game_time`-based timers (card deadlines,
# animation phases) resume without jumping. We register only while the coach is TALKING, and
# deregister while the player is acting.
#
# Built in code rather than as a .tscn, following scripts/about_screen.gd — there is no scene state
# worth editing in the editor, and it keeps the whole thing readable in one file.
#
# See docs/tutorials.md for the step schema and the recipe for adding a game.

signal finished(completed: bool)

const LAYER: int = 120                      # under PopupText's 128 blocker
const DIM_COLOR: Color = Color(0, 0, 0, 0.62)
const SPOT_COLOR: Color = Color(1.0, 0.82, 0.15, 1.0)
const PANEL_BG: Color = Color(0.09, 0.13, 0.10, 0.96)
const TEXT_COLOR: Color = Color(1, 1, 1, 1)
const HINT_COLOR: Color = Color(1.0, 0.82, 0.15, 1.0)
const SPOT_PAD: float = 10.0
const DEFAULT_SPOT_RADIUS: float = 60.0
const PANEL_MARGIN: float = 12.0

# The caption's heading. The FIRST step of every tutorial titles itself with the game's name, and at
# the ordinary heading size that is indistinguishable from "Counting", "The gate" or any other step
# heading further in — so the one line telling you which of thirty-seven games you just opened read
# as just another header. It gets its own, larger size.
#
# Desktop numbers; MainGlobals.set_font_size scales them for mobile. The panel measures every label
# from the label itself (_measured_height / _place_labels), so a bigger heading is accounted for
# rather than overflowing — there is no hardcoded heading height anywhere in the layout.
const TITLE_SIZE: int = 22
const FIRST_TITLE_SIZE: int = 32
# The opening balloon also shows the game's OWN chooser icon above its name, and an accent rule
# under it. A bigger heading alone still reads as a heading; the icon is the thing the player
# already associates with the game they picked, and it cannot be mistaken for chrome. Every game
# that has a tutorial has art/game_screen_200.png — checked, all 29.
#
# Desktop sizes; scaled for mobile the same way type is.
const ICON_SIZE: int = 64
const RULE_H: int = 2
const RULE_FRAC: float = 0.34    # of the balloon's inner width

# The icon's frame, copied from the game chooser's LIST rows so the picture is dressed the same way
# in both places: game_chooser.gd::add_game() duplicates game_select_button.tscn's frame stylebox and
# sets exactly these two values over it. The radius is NOT scaled for mobile — it is not scaled in
# the chooser either, so scaling it here would make the two disagree on the device.
const ICON_FRAME_COLOR: Color = Color(155.0 / 255.0, 100.0 / 255.0, 0.0, 1.0)
const ICON_FRAME_WIDTH: int = 2
const ICON_FRAME_RADIUS: int = 8
const PAD_X: float = 18.0        # caption inner padding, left/right
const PAD_Y: float = 14.0        # caption inner padding, top/bottom
const VBOX_SEP: int = 6
const MAX_PANEL_FRAC: float = 0.55       # caption never eats more than this much of the screen
# A tutorial runs on the real level, so it inherits that level's clock — a minute or so in most
# games. Reading the captions and doing the exercises easily outlasts it, and the level ending
# mid-lesson drops a "level complete" popup over the coach. Give it far more room than any
# tutorial needs; end_tutorial() puts the player's own clock back afterwards (time_left_sec and
# _reset_time_left_sec are both in the snapshot).
const TUTORIAL_MINUTES: int = 30
# A SIDE caption is a narrow column pinned to one edge, for games whose action runs down the center
# of the screen: udbr's lane is vertical and centered, and the ball travels its whole height, so a
# full-width caption docked at the bottom sits on top of the very thing the player is watching.
const SIDE_FRAC: float = 0.32            # of screen width
const SIDE_MIN_W: float = 150.0
const SIDE_MAX_FRAC: float = 0.80        # a narrow column wraps taller, so allow more height

var _steps: Array = []
var _idx: int = -1
var _on_done: Callable = Callable()
var _game = null

var _dim: Control = null
var _panel: Panel = null
var _title_label: Label = null
var _icon: Control = null
var _icon_clip: PanelContainer = null
var _icon_tex: TextureRect = null
var _icon_frame: PanelContainer = null
var _rule: ColorRect = null
var _skip_btn: Button = null
var _text_label: Label = null
var _foot_label: Label = null

var _spot_rect: Rect2 = Rect2()
var _has_spot: bool = false
var _blocking: bool = true
# A doing step that asks the player to WATCH rather than act. It stays unfrozen — the board has to
# keep running for the thing being watched to happen — but it dims and swallows input like a
# talking step, so it looks as inert as it behaves. Without it such a step is indistinguishable
# from one inviting a tap.
var _watch_only: bool = false
var _undimmed: bool = false             # a watch-only step whose whole scene is what has to be watched ("undimmed")

# Rects the caption must not sit on while the player is playing: the controls the step is telling
# them to use. Set per game before run() — each entry is a Callable returning a Rect2, a Control,
# or null. A coach bubble that covers the tray you are told to drag coins into, or the New/Seen
# buttons you are told to press, makes the step impossible to carry out.
#
# Set it on the RUNNER (`runner.keep_clear = [...]` in the game's main.gd) for zones that hold for
# the whole tutorial, or per STEP (`"keep_clear": [...]`) for zones that only matter to that step.
# A step that names its own list replaces the runner's for as long as it is up; a step that does
# not, inherits it.
var keep_clear: Array = []
# "top", "bottom", or anything else for centered. Only consulted for a side caption.
var caption_side_align: String = "center"
# The runner-level list, kept so a per-step list can be a temporary override rather than a
# permanent one.
var _base_keep_clear: Array = []
const KEEP_CLEAR_PAD: float = 6.0
# How long the caption stays put after being moved out of the spotlight's way.
const SPOT_FOLLOW_COOLDOWN_MS: int = 700
var _moved_for_spot_ms: int = -100000
var _step_elapsed: float = 0.0
var _diag_ticks: int = 0
var _host: Node = null
var _hint_shown: bool = false
var _await_event: String = ""
var _await_timeout: float = 0.0
var _finished: bool = false
var _pulse: float = 0.0
# When the CURRENT step's demo path started animating. `_pulse` is a free-running clock shared with
# the spotlight pulse, so a demo step that read it directly began at whatever phase the clock
# happened to be at -- the hand's first appearance started partway along the path, usually near the
# end, and only looked right from the second cycle on. Stamped on step entry so every demo opens at
# the start of the route; the spotlight keeps the uninterrupted `_pulse` it needs.
var _demo_t0: float = 0.0
# How long one breath of the spotlight takes, and how far its halo travels before fading out.
const SPOT_PULSE_SEC: float = 1.6
const SPOT_HALO_PX: float = 16.0
var _demo_pts: PackedVector2Array = PackedVector2Array()
# "auto" (default) = the full-width panel, bottom or top. "right" / "left" = a narrow side column.
# Set before run(); a step may override it with its own `caption_side` key.
var caption_side: String = "auto"
# A step's `setup` can cause the very event that step is waiting for — gorilla's setup spawns the
# gorilla the step then waits to be told about. Events arriving during setup are parked here and
# applied once the step is fully entered; otherwise they are dropped and the step waits forever
# for something that already happened.
var _entering: bool = false
var _pending_event: String = ""

# --- Lifecycle --------------------------------------------------------------

func run(parent: Node, steps: Array, game_util, on_done: Callable = Callable()) -> void:
	_steps = steps
	_game = game_util
	_host = parent
	_on_done = on_done
	layer = LAYER
	if get_parent() == null:
		parent.add_child(self)
	if _game != null:
		# The runner owns the non-scoring lifecycle so the two can never come apart: a tutorial
		# that forgot begin_tutorial() would both save scores AND silently drop every
		# tutorial_notify (which no-ops outside tutorial mode), and it would look like it worked.
		if not _game.tutorial_mode:
			_game.begin_tutorial()
		_game.tutorial_runner = self
	_base_keep_clear = keep_clear.duplicate()
	_build()
	_hold_clock()
	_enter_step(0)

func _build() -> void:
	_dim = Control.new()
	_dim.name = "Dim"
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.draw.connect(_draw_dim)
	_dim.gui_input.connect(_on_dim_input)
	add_child(_dim)

	# A plain Panel, NOT a PanelContainer. A Container clamps its size to its combined minimum,
	# and an auto-wrapping Label reports a nonsense minimum height until it has been given a
	# width — which put the caption at y=-1952 with height 2644, i.e. entirely off-screen, so
	# all the player saw was the dim layer. Here the height is measured from the font directly
	# (see _measured_height) and nothing can override it.
	_panel = Panel.new()
	_panel.name = "Caption"
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = PANEL_BG
	sb.set_corner_radius_all(14)
	sb.set_border_width_all(3)
	sb.border_color = SPOT_COLOR
	_panel.add_theme_stylebox_override("panel", sb)
	# Backstop: nothing may render outside the balloon, whatever a label decides its minimum is.
	_panel.clip_contents = true
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)

	# NO container. A VBoxContainer clamps itself to its children's combined minimum size, and an
	# auto-wrapping Label reports a minimum computed from whatever width it happens to have — so
	# the box grew to 2223 px on the opening step and the footer ended up hanging below the
	# balloon. The three labels are positioned by hand in _layout_panel from the same measurements
	# that size the panel, which makes the layout exact and frame-independent.
	var vbox: Control = _panel

	# Above the heading on step 0 only: the game's chooser tile, dressed exactly as the chooser's
	# list rows dress it. That is TWO stacked panels over the picture, not one frame around it —
	# scenes/game_select_button.tscn:
	#
	#   PanelClipper   rounded, borderless, clip_children = CLIP_CHILDREN_ONLY. Its drawn shape is
	#                  the mask, which is what ROUNDS THE PICTURE'S CORNERS.
	#   Texture        fills the clipper, scaled without regard to aspect (ignore_texture_size +
	#                  STRETCH_SCALE), so the tile reaches the frame on every side.
	#   PanelFrame     the bordered panel, drawn ON TOP, so the border sits over the image edge.
	#
	# Inset-and-centre was the first attempt: the tile floated inside the frame instead of filling
	# it, and its square corners cut across the rounding. Both are what those three nodes exist to
	# prevent, so they are reproduced rather than approximated.
	_icon = Control.new()
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.visible = false
	vbox.add_child(_icon)

	_icon_clip = PanelContainer.new()
	_icon_clip.set_anchors_preset(Control.PRESET_FULL_RECT)
	_icon_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	var clip_sb: StyleBoxFlat = StyleBoxFlat.new()
	clip_sb.set_corner_radius_all(ICON_FRAME_RADIUS)
	_icon_clip.add_theme_stylebox_override("panel", clip_sb)
	_icon.add_child(_icon_clip)

	_icon_tex = TextureRect.new()
	_icon_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_icon_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_clip.add_child(_icon_tex)

	_icon_frame = PanelContainer.new()
	_icon_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame: StyleBoxFlat = StyleBoxFlat.new()
	frame.bg_color = Color(0, 0, 0, 0)
	frame.set_border_width_all(ICON_FRAME_WIDTH)
	frame.border_color = ICON_FRAME_COLOR
	frame.border_blend = true
	frame.set_corner_radius_all(ICON_FRAME_RADIUS)
	_icon_frame.add_theme_stylebox_override("panel", frame)
	_icon.add_child(_icon_frame)

	_title_label = Label.new()
	MainGlobals.set_font_size(_title_label, TITLE_SIZE)
	_title_label.add_theme_color_override("font_color", SPOT_COLOR)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Must wrap like the others. Without this a title wider than the caption ("Up Down Breathe",
	# Buoy's name when this was measured, at 30px against a 182px side column) reports its full
	# width as its MINIMUM, the VBox grows past the panel to satisfy it, and the text spills out to
	# the right of the balloon.
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_title_label)

	# Under the heading on step 0 only: it separates the game's NAME from what the step says about
	# it, which is the distinction the opening balloon exists to make.
	_rule = ColorRect.new()
	_rule.color = Color(SPOT_COLOR.r, SPOT_COLOR.g, SPOT_COLOR.b, 0.55)
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rule.visible = false
	vbox.add_child(_rule)

	# The caption and the hint are READING text, so they are set in the text face (Open Sans
	# SemiBold, as the instructions screen's body), not the player's display font: Orbitron or
	# Stormfaze are fine for a title but slow to read across a sentence (2026-11-15). The title and
	# the Skip button keep the display font.
	_text_label = Label.new()
	_text_label.add_theme_font_override("font", MainGlobals.get_text_font())
	MainGlobals.set_font_size(_text_label, 19)
	_text_label.add_theme_color_override("font_color", TEXT_COLOR)
	_text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_text_label)

	_foot_label = Label.new()
	_foot_label.add_theme_font_override("font", MainGlobals.get_text_font())
	MainGlobals.set_font_size(_foot_label, 15)
	_foot_label.add_theme_color_override("font_color", HINT_COLOR)
	_foot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_foot_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_foot_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_foot_label)

	# A way OUT, on every step. Without it the only escape from a tutorial started by accident was
	# to back out to the game chooser. Added after the caption so it draws on top, and it takes
	# input in its own right — on a doing step the dim layer ignores input entirely, so a button
	# parented to the dim would be dead exactly when the player is most likely to want it.
	_skip_btn = Button.new()
	_skip_btn.name = "SkipTutorial"
	_skip_btn.text = "Skip tutorial"
	# 18, not 15: this is the one control on the coach's screen a player hunts for, and at the app's
	# mobile scale a 15 came out at 24 against captions of 30 and 35. 21 and in the app's GOLD since 2026-11-22 (the
	# author: more noticeable; it was white on a faint gray rim): gold words and rim on a dark backing, filled gold under
	# the pointer or a press.
	MainGlobals.set_font_size(_skip_btn, 21)
	var gold: Color = ScreenBackdrop.ACCENT
	var ink: Color = Color(0.153, 0.118, 0.043)
	for state: String in ["font_color", "font_focus_color"]:
		_skip_btn.add_theme_color_override(state, gold)
	for state: String in ["font_hover_color", "font_pressed_color"]:
		_skip_btn.add_theme_color_override(state, ink)
	_skip_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_skip_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_skip_btn.focus_mode = Control.FOCUS_NONE
	var sb_skip: StyleBoxFlat = StyleBoxFlat.new()
	sb_skip.bg_color = Color(0.04, 0.03, 0.02, 0.82)
	sb_skip.set_corner_radius_all(16)
	sb_skip.set_border_width_all(3)
	sb_skip.border_color = Color(gold.r, gold.g, gold.b, 0.95)
	sb_skip.shadow_color = Color(0, 0, 0, 0.45)
	sb_skip.shadow_size = 6
	sb_skip.content_margin_left = 18.0
	sb_skip.content_margin_right = 18.0
	sb_skip.content_margin_top = 8.0
	sb_skip.content_margin_bottom = 8.0
	var sb_skip_hi: StyleBoxFlat = sb_skip.duplicate() as StyleBoxFlat
	sb_skip_hi.bg_color = gold
	_skip_btn.add_theme_stylebox_override("normal", sb_skip)
	_skip_btn.add_theme_stylebox_override("hover", sb_skip_hi)
	_skip_btn.add_theme_stylebox_override("pressed", sb_skip_hi)
	_skip_btn.add_theme_stylebox_override("focus", sb_skip)
	_skip_btn.pressed.connect(_on_skip_pressed)
	load("res://scripts/touch_room.gd").give(_skip_btn)
	add_child(_skip_btn)
	_layout_skip()

# Top-right, clear of the app header.
func _layout_skip() -> void:
	if _skip_btn == null:
		return
	var screen: Vector2 = Vector2(MainGlobals.screen_size)
	var sz: Vector2 = _skip_btn.get_combined_minimum_size()
	_skip_btn.size = sz
	_skip_btn.position = Vector2(screen.x - sz.x - PANEL_MARGIN,
		float(_game.header_height if _game != null else 60) + 6.0)

var _skipped: bool = false

func _on_skip_pressed() -> void:
	_skipped = true
	abort()

# --- Step machine -----------------------------------------------------------

func _enter_step(i: int) -> void:
	_idx = i
	if _idx >= _steps.size():
		_finish(true)
		return
	var step: Dictionary = _steps[_idx]

	# Work out what this step waits for FIRST, so an event caused by its own setup is recognized
	# rather than discarded.
	_await_event = ""
	_await_timeout = 0.0
	var await_spec = step.get("await", null)
	if await_spec is String:
		_await_event = await_spec
	elif await_spec is Dictionary:
		_await_event = String(await_spec.get("event", ""))
		_await_timeout = float(await_spec.get("timeout", 0.0))

	# Talking steps freeze the game and eat input; doing steps let the player play underneath.
	_blocking = _await_event.is_empty()
	_watch_only = bool(step.get("watch_only", false))
	_undimmed = bool(step.get("undimmed", false))

	# Zones this step in particular must not be covered by, falling back to the runner-wide list.
	var step_clear = step.get("keep_clear", null)
	keep_clear = (step_clear as Array) if step_clear is Array else _base_keep_clear

	# `setup` stages the situation this step needs to teach (force the next card to repeat, spawn
	# the gorilla to point at, send an alien to the gate).
	_pending_event = ""
	_entering = true
	if step.has("setup"):
		var setup_call: Callable = step["setup"]
		if setup_call.is_valid():
			setup_call.call()
	_entering = false
	_set_frozen(_blocking)

	_step_elapsed = 0.0
	# BEFORE _apply_dim_filter(): the filter's settle window is measured from this timestamp, so
	# applying it first computes "settling" against the step that just ended — which is always long
	# past, so the overlay dropped out of the way instantly and the second half of the dismissing
	# tap went straight through to the board.
	_step_opened_ms = Time.get_ticks_msec()
	_apply_dim_filter()
	_moved_for_spot_ms = -100000
	_hint_shown = false
	_title_label.text = _resolve_text(step.get("title", ""))
	_title_label.visible = not _title_label.text.is_empty()
	# Set every step, not once at build: the opening step is the only one that names the game, and
	# a run can arrive at step 0 more than once (N restarts the lesson).
	MainGlobals.set_font_size(_title_label, FIRST_TITLE_SIZE if i == 0 else TITLE_SIZE)
	_show_game_badge(i == 0 and not _title_label.text.is_empty())
	_text_label.text = _resolve_text(step.get("text", ""))
	# A step with nothing to say shows no caption at all. Some steps exist only to WAIT for the
	# game to reach a state — didi holds its round until the player taps, then needs a step that
	# simply waits for the flash — and a filler line like "here it comes" appears for a moment and
	# reads as a glitch. With no title and no text, the panel stays hidden and the player just sees
	# the game.
	_panel.visible = not (_title_label.text.is_empty() and _text_label.text.is_empty())
	_update_footer()
	_update_spot()
	_update_demo_path()
	_layout_panel()
	_dim.queue_redraw()

	# The setup already satisfied this step (e.g. it spawned the thing the step waits to hear
	# about). Move on now rather than sitting out the timeout.
	if not _blocking and not _pending_event.is_empty() and _pending_event == _await_event:
		_pending_event = ""
		_advance()

# A step's text may be a plain String or a Callable returning one. The Callable form is evaluated
# when the step OPENS, which is the only way a caption can name something the game decided at run
# time — the actual rule on the gate, the amount being asked for, the color that came up. Getting
# that wrong is worse than saying nothing: aliens once announced "this one matches" over an alien
# that plainly did not match the pass on screen.
# A caption whose `title` or `text` is a Callable is re-read every frame, so it can REACT to what
# the player just did instead of being fixed when the step opened. Lights Out needs this: walking
# into a bomb during the lesson is survivable, but saying nothing about it leaves the player
# wondering why they were sent back — the caption changes to name what happened.
#
# Only a string that actually CHANGED triggers a relayout, or the caption would be re-measured and
# re-placed every frame for no reason.
func _refresh_live_text() -> void:
	if _idx < 0 or _idx >= _steps.size():
		return
	var step: Dictionary = _steps[_idx]
	var changed: bool = false
	if step.get("title", "") is Callable:
		var t: String = _resolve_text(step["title"])
		if t != _title_label.text:
			_title_label.text = t
			_title_label.visible = not t.is_empty()
			changed = true
	if step.get("text", "") is Callable:
		var x: String = _resolve_text(step["text"])
		if x != _text_label.text:
			_text_label.text = x
			changed = true
	if changed:
		_panel.visible = not (_title_label.text.is_empty() and _text_label.text.is_empty())
		_layout_panel()

func _resolve_text(v) -> String:
	if v is Callable:
		if not v.is_valid():
			return ""
		var out = v.call()
		return "" if out == null else String(out)
	return String(v)

# The icon-and-rule treatment that makes the FIRST balloon say which game you are in.
#
# A larger heading alone is still a heading — it was reported as "far from enough", and it is: size
# distinguishes this heading from the next one, but nothing about it says *game*. The chooser icon
# does, because it is the picture the player just tapped to get here.
func _show_game_badge(on: bool) -> void:
	if _icon == null or _rule == null:
		return
	if not on:
		_icon.visible = false
		_rule.visible = false
		return
	if _icon_tex.texture == null:
		_icon_tex.texture = _load_game_icon()
	var side: float = float(MainGlobals.ui_font_size(ICON_SIZE))
	_icon.custom_minimum_size = Vector2(side, side)
	_icon.visible = _icon_tex.texture != null
	_rule.custom_minimum_size = Vector2(0, float(MainGlobals.ui_font_size(RULE_H)))
	_rule.visible = true

# The game's own chooser thumbnail. The folder comes from the HOST'S SCRIPT PATH rather than from
# the game's save prefix or MainCfg: those two happen to equal the folder today, but they are
# independent strings, and this must not be the thing that breaks if a folder is ever renamed.
func _load_game_icon() -> Texture2D:
	if _host == null or not is_instance_valid(_host):
		return null
	var scr: Script = _host.get_script()
	if scr == null:
		return null
	var parts: PackedStringArray = scr.resource_path.replace("res://", "").split("/")
	if parts.size() < 2:
		return null
	var path: String = "res://%s/art/game_screen_200.png" % parts[0]
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D

func _update_footer() -> void:
	# No "3/12" counter. Several steps exist only to unfreeze the game and wait for it to produce
	# something ("here comes the first card", "here comes another pile"); they are satisfied within
	# a frame or two and are never really seen, so the numbers ran 1, 3, 4, 6 … and looked broken.
	# The count is not information the player needs, and any numbering that skips is worse than
	# none. (A continuous progress bar would be the way to show position, if it is ever wanted.)
	var parts: Array = []
	if _blocking:
		# the last step says so when the tap starts the game (the tutorial came from PLAY)
		var to_game: bool = _game != null and _game.after_learning.is_valid() and _idx == _steps.size() - 1
		parts.append("tap to play" if to_game else "tap to continue")
	elif _watch_only:
		# A watch-only step is dimmed and takes no input, exactly like a talking step, but it is
		# NOT waiting on the player, so it cannot say "tap to continue". Left blank it was worse
		# than either: a dimmed board with a caption and no affordance at all, where the only
		# thing that looks actionable is the game itself — which is the tap the step is trying to
		# prevent. Say what is actually happening.
		parts.append("watch")
	var line: String = "        ".join(parts)
	if _hint_shown:
		# No default text: every step that sets `hint_after` supplies its own `hint`, and a generic
		# "take your time" nudge is worse than none — it tells the player nothing they do not know.
		var hint: String = _resolve_text(_steps[_idx].get("hint", ""))
		line = hint if line.is_empty() else hint + "\n" + line
	# TEMPORARY DIAGNOSTIC — remove once the mobile taxi stall is understood. On a DOING step the
	# game must be running; if it is paused, the board is frozen and the step can never be
	# satisfied. game.paused() is four things OR'd together, so this says which one is true.
	if not _blocking and _game != null and _game.paused():
		var why: Array = []
		if bool(_game.get("_pause")):
			why.append("_pause")
		if MainGlobals.any_screen_visible():
			why.append("screens:" + ",".join(MainGlobals.visible_screens.keys()))
		if not bool(_game.get("in_focus")):
			why.append("no focus")
		if not bool(_game.get("playing")):
			why.append("not playing")
		line = "FROZEN: " + ("  ".join(why) if not why.is_empty() else "?")
	_foot_label.text = line
	_foot_label.visible = not line.is_empty()

func _advance() -> void:
	_enter_step(_idx + 1)

# One physical tap arrives as TWO events. Godot's Input layer synthesizes a mouse button from a
# screen touch (input_devices/pointing/emulate_mouse_from_touch, on by default) and a screen touch
# from a mouse button (pointing/emulate_touch_from_mouse=true in project.godot) — so on every
# platform, one tap reaches _on_dim_input twice. accept_event() does not help: it ends propagation
# of the event it is called on, not of the twin that follows.
#
# That cost a step every time two talking steps were adjacent: the tap dismissing the first also
# dismissed the second. gorilla (steps 4-7 all talking) and wolves (7-8) simply never showed their
# last step — the tutorial ended on the tap that was meant to reveal it. Steps followed by a
# player-action step were spared, because _blocking goes false and the twin is dropped below, which
# is why the loss looked arbitrary rather than systematic.
#
# Debounced rather than filtered by event type: dropping InputEventScreenTouch outright would leave
# the tutorial undismissable on any device where mouse emulation is off. The twin lands in the same
# frame or the next, so the window only has to cover ~2 frames — keep it tight. It was 350 ms,
# which is long enough to swallow a real second press from a player tapping quickly; nothing needs
# that much, and on a touch device a swallowed press reads as the screen having gone dead.
const TAP_DEBOUNCE_MS: int = 120
var _last_tap_ms: int = -100000

# A step that has only just opened ignores taps for this long. The tap that COMPLETES a doing step
# is delivered twice (touch + the mouse event synthesized from it): the first goes to the game and
# satisfies the step, the second arrives after the next step has opened and lands on its dim, which
# dismisses it instantly. The debounce above cannot catch that pair, because the first half never
# went through the overlay at all.
#
# In Mind Palace this took the player straight from answering a color to the main menu — the
# closing step was opened and dismissed by the two halves of one tap — and only on mobile, where
# the synthesized event actually reaches the overlay.
const STEP_SETTLE_MS: int = 250
var _step_opened_ms: int = -100000

# The overlay swallows input while a caption is up, and gets out of the way on a doing step. But
# it must ALSO keep swallowing for the settle window after a step change, because one physical tap
# is two events (a touch and the mouse event synthesized from it, or vice versa): the first half
# dismisses the caption, the step advances to a doing step, the overlay drops out of the way — and
# the second half lands on the board. In Couples that read as tapping a card, so dismissing "Picked
# up" counted as choosing a wrong card.
#
# STEP_SETTLE_MS is the same window that stops the second half from advancing two steps at once;
# this is the same problem seen from the game's side rather than the overlay's.
func _apply_dim_filter() -> void:
	if _dim == null:
		return
	var settling: bool = Time.get_ticks_msec() - _step_opened_ms < STEP_SETTLE_MS
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP if (_blocking or _watch_only or settling) \
		else Control.MOUSE_FILTER_IGNORE

func _tap_advance() -> void:
	var now: int = Time.get_ticks_msec()
	if now - _step_opened_ms < STEP_SETTLE_MS:
		return
	if now - _last_tap_ms < TAP_DEBOUNCE_MS:
		return
	_last_tap_ms = now
	_advance()

# A game reports that something happened, via game.tutorial_notify("...").
func notify(event_name: String) -> void:
	if _finished:
		return
	if _entering:
		# Mid-_enter_step: park it, do not re-enter the step machine from inside itself.
		if event_name == _await_event:
			_pending_event = event_name
		return
	if _blocking or _await_event.is_empty():
		return
	if event_name == _await_event:
		_advance()

# The node whose start_tutorial() launched this run. Public so a restart does not have to reach
# into _host, and so it survives whatever else the game does with its scene.
func host() -> Node:
	return _host

func abort() -> void:
	_finish(false)

func _finish(completed: bool) -> void:
	if _finished:
		return
	_finished = true
	_set_frozen(false)
	# Records completion (and clears the "running" marker either way), so the How-to-play list can
	# drop a tutorial you have already finished to the bottom.
	MainGlobals.mark_tutorial_done(completed)
	# come from PLAY: finished or skipped, the game starts (GenericGameUtil.after_learning); left by M or Esc, the menu
	var then: Callable = Callable()
	if _game != null:
		then = _game.take_after_learning()
		if not completed and not _skipped:
			then = Callable()
		_game.tutorial_runner = null
		# Silence whatever the tutorial's own session started, however it was started. Not again a moment later when
		# the game starts now: that would silence the game's own sounds.
		if then.is_valid():
			_silence_everything()
		else:
			_silence_now_and_shortly()
		# Restore the real session BEFORE the callback, so whoever resumes the game sees the
		# player's own state rather than the tutorial's.
		_game.end_tutorial()
	if _on_done.is_valid():
		_on_done.call(completed)
	finished.emit(completed)
	if then.is_valid():
		then.call_deferred()        # after the menu's own deferred work, before anything is drawn
	queue_free()

func _exit_tree() -> void:
	# Torn down some other way — scene change, chooser back-out, queue_free from elsewhere. Leaving
	# the app frozen would be bad; leaving `tutorial_mode` stuck true would be far worse, because
	# every guard in generic_game_util.gd would go on suppressing the player's REAL scores.
	_set_frozen(false)
	if not _finished and _game != null:
		_game.tutorial_runner = null
		_silence_now_and_shortly()
		_game.end_tutorial()
		_finished = true

# Silence the tutorial's session. `stop_all_sounds()` only covers sounds registered through
# GenericGameUtil.add_sound; several games instead play an AudioStreamPlayer that lives in their
# own scene (delemfp's $MotorAudio, pneumo's $DoorAudio), which that registry has never heard of.
# So the game's whole scene is walked as well.
#
# It is also run again a moment later: delemfp starts its motor from
# `MainGlobals.do_after(0.5, ...)`, so a stop at the instant the tutorial ends can be undone by a
# timer that has not fired yet.
func _silence(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is AudioStreamPlayer or node is AudioStreamPlayer2D or node is AudioStreamPlayer3D:
		node.stop()
	for c in node.get_children():
		_silence(c)

func _silence_everything() -> void:
	if _game != null:
		_game.stop_all_sounds()
	_silence(_host)

func _silence_now_and_shortly() -> void:
	_silence_everything()
	# host_node, not host: host() is a method on this class now, and a local of that name shadows it.
	var host_node: Node = _host
	if host_node != null and is_instance_valid(host_node):
		# Deliberately on the HOST, not on this node: the runner frees itself immediately.
		MainGlobals.do_after(0.8, func():
			if is_instance_valid(host_node):
				_silence(host_node))

func _set_frozen(frozen: bool) -> void:
	MainGlobals.set_visible("tutorial", frozen)

# --- Per-frame --------------------------------------------------------------

# Keep the level clock topped up for as long as the tutorial runs.
#
# Setting it once is not enough: several games (wolves, storm) have a new_game() that awaits a
# frame, so the level applies its OWN level time after run() has already set ours — they were left
# on a 120 s clock. Re-applying also covers a level that resets the clock part-way through.
# end_tutorial() restores the player's own values afterwards; both time_left_sec and
# _reset_time_left_sec are in the snapshot, and a real game re-derives its clock from its level
# config on the next new_game() regardless.
func _hold_clock() -> void:
	if _game == null:
		return
	var want: int = TUTORIAL_MINUTES * 60
	if _game.time_left_sec >= want - 5:
		return
	_game.set_reset_time_left(want)
	_game.set_time_left(0, TUTORIAL_MINUTES, 0)

func _process(dt: float) -> void:
	_apply_dim_filter()
	_refresh_live_text()
	# `advance_when`: a talking step that ends ITSELF. A demonstration the player is meant to watch
	# should not also require a tap to get past -- and chopping it into tap-gated pieces destroys
	# the very thing an animated demo exists to convey, which is timing. A tap still skips it.
	if _idx >= 0 and _idx < _steps.size():
		var done_when = _steps[_idx].get("advance_when", null)
		if done_when is Callable and (done_when as Callable).is_valid():
			if bool((done_when as Callable).call()):
				_advance()
				return
	if _finished or _idx < 0 or _idx >= _steps.size():
		return
	_hold_clock()
	# `tick` runs every frame the step is current. It exists so a game can repair a situation the
	# player has broken out from under a step: aliens' "drag this one IN" step is left pointing at
	# an alien that the player dragged OUT instead, and has to get another one to the gate or the
	# step waits forever on something that will never happen.
	var step_now: Dictionary = _steps[_idx]
	if step_now.has("tick"):
		var tick_call: Callable = step_now["tick"]
		if tick_call.is_valid():
			tick_call.call()
		if _finished or _idx < 0 or _idx >= _steps.size():
			return
	_step_elapsed += dt
	_pulse += dt

	if not _blocking and _await_timeout > 0.0 and _step_elapsed >= _await_timeout:
		_advance()
		return

	if not _hint_shown:
		var hint_after: float = float(_steps[_idx].get("hint_after", 0.0))
		if hint_after > 0.0 and _step_elapsed >= hint_after:
			_hint_shown = true
			_update_footer()
			_layout_panel()

	# TEMPORARY DIAGNOSTIC — keep the FROZEN readout current; the footer is otherwise only rebuilt
	# when a step changes or a hint appears.
	if not _blocking and _game != null:
		_diag_ticks += 1
		if _diag_ticks % 20 == 0:
			_update_footer()

	# Re-evaluated every frame so the spotlight tracks a moving target.
	var was: Rect2 = _spot_rect
	var had_spot: bool = _has_spot
	_update_spot()
	# Only move the caption when the spotlight has actually come to sit under it, and then not
	# again for a moment. Re-laying out on every change made the caption chase a moving target
	# across the screen — an alien dragged out of the ring wanders the field, and the bubble
	# jumped after it frame by frame.
	if was != _spot_rect and _has_spot:
		var panel_rect: Rect2 = Rect2(_panel.position, _panel.size)
		var hits: Rect2 = panel_rect.intersection(_spot_rect)
		var overlapping: bool = hits.size.x > 0.0 and hits.size.y > 0.0
		var now_ms: int = Time.get_ticks_msec()
		if overlapping and now_ms - _moved_for_spot_ms >= SPOT_FOLLOW_COOLDOWN_MS:
			_moved_for_spot_ms = now_ms
			_layout_panel()
	elif was != _spot_rect:
		_layout_panel()
	_follow_keep_clear()
	# The frame going AWAY needs a redraw as much as one appearing: without this the last frame
	# drawn stayed on the canvas after the spotlight resolved to nothing, so dragging the marked
	# alien out of the ring left its marker hanging in empty space until something else happened
	# to trigger a redraw.
	if _has_spot or had_spot != _has_spot or not _demo_pts.is_empty() or _has_demo_hand():
		_dim.queue_redraw()

# A keep_clear zone can appear AFTER the caption has been placed. The opening caption is laid out
# before the game has finished building its board, so at that moment there is nothing to avoid —
# and the board then materializes underneath it. mmm's intro caption sat on the coin this way,
# while sixteen clean positions were available.
#
# Same discipline as the spotlight follow above: only when a zone has actually come to sit under
# the caption, only if it is properly buried (a clipped corner is not worth a jump), and never more
# often than the cooldown allows — a caption that re-places itself every frame chases the board
# around the screen.
const KEEP_CLEAR_REFLOW_FRAC: float = 0.5

func _follow_keep_clear() -> void:
	if keep_clear.is_empty():
		return
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _moved_for_spot_ms < SPOT_FOLLOW_COOLDOWN_MS:
		return
	var panel_rect: Rect2 = Rect2(_panel.position, _panel.size)
	for entry in keep_clear:
		var target = entry
		if target is Callable:
			if not (target as Callable).is_valid():
				continue
			target = (target as Callable).call()
		if target == null:
			continue
		var zone: Rect2 = _rect_for(target, DEFAULT_SPOT_RADIUS)
		if zone.size.x <= 0.0 or zone.size.y <= 0.0:
			continue
		var ov: Rect2 = panel_rect.intersection(zone)
		if ov.size.x <= 0.0 or ov.size.y <= 0.0:
			continue
		if ov.get_area() / maxf(zone.get_area(), 1.0) < KEEP_CLEAR_REFLOW_FRAC:
			continue
		_moved_for_spot_ms = now_ms
		_layout_panel()
		return

# Screens that can sit ON TOP of a lesson and own the ESC that closes them. While one of these is
# up, that press belongs to it: pressing ESC once should close the thing you are looking at, exactly
# as it does outside a tutorial, and only the NEXT one should reach the lesson. Without this, opening
# help from the hamburger and pressing ESC ended the whole tutorial and dropped you to the main menu
# with the help screen still floating over it.
#
# "tutorial" is deliberately absent — that is this runner's own freeze marker, registered by
# _set_frozen(), so treating it as an overlay would disable ESC entirely.
const OVERLAYS_OWNING_ESC: Array = ["help", "instructions", "scores", "game_popup",
	"gpa_conf_dlg", "level_done"]

func _overlay_owns_esc() -> bool:
	for screen: String in OVERLAYS_OWNING_ESC:
		if MainGlobals.is_screen_visible(screen):
			return true
	return false

func _input(event: InputEvent) -> void:
	if _finished:
		return
	# ESC leaves the tutorial, on any step — the keyboard equivalent of the Skip button. Unless
	# something is open on top of it, in which case ESC closes that first.
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("esc"):
		if _overlay_owns_esc():
			return
		get_viewport().set_input_as_handled()
		abort()
		return
	if not _blocking:
		return
	if event.is_action_pressed("ui_accept"):
		_tap_advance()
		get_viewport().set_input_as_handled()

func _on_dim_input(event: InputEvent) -> void:
	if _finished or not _blocking:
		return
	var tapped: bool = (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventScreenTouch and event.pressed)
	if tapped:
		_tap_advance()
		_dim.accept_event()

# --- Spotlight --------------------------------------------------------------

func _update_spot() -> void:
	_has_spot = false
	if _idx < 0 or _idx >= _steps.size():
		return
	var step: Dictionary = _steps[_idx]
	if not step.has("spot"):
		return
	var target = step["spot"]
	if target is Callable:
		if not target.is_valid():
			return
		target = target.call()
	var rect: Rect2 = _rect_for(target, float(step.get("spot_radius", DEFAULT_SPOT_RADIUS)))
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	_spot_rect = rect.grow(float(step.get("spot_pad", SPOT_PAD)))
	_has_spot = true

# Accepts a Rect2, a Vector2 center, a Control, or any CanvasItem (Node2D) — all resolved to
# SCREEN coordinates, because a Node2D under a zoomed camera does not live in screen space.
func _rect_for(target, radius: float) -> Rect2:
	if target is Rect2:
		return target
	if target is Vector2:
		return Rect2(target - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
	if target is Control and is_instance_valid(target):
		return (target as Control).get_global_rect()
	if target is CanvasItem and is_instance_valid(target):
		var center: Vector2 = (target as CanvasItem).get_global_transform_with_canvas().origin
		return Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
	return Rect2()

# A step may carry `demo_path`: a Callable returning screen points. The overlay traces them with a
# traveling dot, so a gesture the player has never met can be SHOWN rather than described. Words
# alone were not getting "you can draw a route for the dog to walk" across.
func _update_demo_path() -> void:
	_demo_pts = PackedVector2Array()
	_demo_t0 = _pulse
	if _idx < 0 or _idx >= _steps.size():
		return
	var spec = _steps[_idx].get("demo_path", null)
	if spec == null:
		return
	if spec is Callable:
		if not spec.is_valid():
			return
		spec = spec.call()
	if spec is PackedVector2Array:
		_demo_pts = spec
	elif spec is Array:
		for pt in spec:
			if pt is Vector2:
				_demo_pts.append(pt)

# Demo timing, in seconds. Named rather than inline so the two halves of the animation are
# obviously the same length as each other, and so every hand+dot game -- wolves and storm -- runs
# at one identical speed by construction instead of by coincidence.
const _DEMO_DRAW_SEC: float = 1.25    # the hand tracing the route
const _DEMO_GAP_SEC: float = 0.25     # a beat between the gesture and its effect
const _DEMO_WALK_SEC: float = 1.25    # the character following the same route
const _DEMO_REST_SEC: float = 0.55    # before it loops
# How far through the demo we are: 0..1 is the hand drawing the route, 1..2 is the character
# walking it afterwards. Measured from `_demo_t0`, so a step
# always opens at 0 -- at the start of the path, where the player is.
func _demo_progress() -> float:
	var cycle: float = _DEMO_DRAW_SEC + _DEMO_GAP_SEC + _DEMO_WALK_SEC + _DEMO_REST_SEC
	var phase: float = fmod(maxf(_pulse - _demo_t0, 0.0), cycle)
	if phase < _DEMO_DRAW_SEC:
		return phase / _DEMO_DRAW_SEC
	# During the gap this clamps to exactly 1.0, which parks the HAND at the end of the route --
	# the pause that separates "you swiped" from "it then walked".
	return 1.0 + clampf((phase - _DEMO_DRAW_SEC - _DEMO_GAP_SEC) / _DEMO_WALK_SEC, 0.0, 1.0)

# `demo_hand`: a Callable(elapsed_sec) returning {"pos": Vector2, "down": bool, "path": [Vector2]}.
# Where `demo_path` animates a fixed route on the runner's own clock, this hands the step full
# control of the finger every frame -- which is what it takes to act out a timed gesture, with
# pauses of a specific length, against durations the game itself defines. Returns true if it
# handled the drawing, so the plain demo_path below is skipped.
# A step that animates its own finger has to repaint every frame; nothing else on a talking step
# does. Without this the hand was computed and never drawn -- an invisible demo.
func _has_demo_hand() -> bool:
	if _idx < 0 or _idx >= _steps.size():
		return false
	return _steps[_idx].get("demo_hand", null) is Callable

func _draw_demo_hand() -> bool:
	if _idx < 0 or _idx >= _steps.size():
		return false
	var spec = _steps[_idx].get("demo_hand", null)
	if spec == null or not (spec is Callable) or not (spec as Callable).is_valid():
		return false
	var st = (spec as Callable).call(maxf(_pulse - _demo_t0, 0.0))
	if not (st is Dictionary) or not st.has("pos"):
		return true
	var route = st.get("path", null)
	if route != null:
		var line: PackedVector2Array = PackedVector2Array()
		for p in route:
			if p is Vector2:
				line.append(p)
		if line.size() >= 2:
			_dim.draw_polyline(line, Color(SPOT_COLOR.r, SPOT_COLOR.g, SPOT_COLOR.b, 0.4), 4.0, true)
	# `lift` if the step animates the moment of coming off, else the plain down/up flag.
	var lift: float = 0.0
	if st.has("lift"):
		lift = float(st["lift"])
	elif not bool(st.get("down", true)):
		lift = 1.0
	_draw_hand(st["pos"], lift)
	var badge = st.get("badge", "")
	if badge is String and not (badge as String).is_empty():
		_draw_badge(String(badge), float(st.get("badge_alpha", 1.0)),
			bool(st.get("badge_good", true)), route)
	return true

# A short-lived announcement box, opposite the caption. Something that happens ON the board during
# a talking step is under the dim and easy to miss entirely; this is drawn by the overlay, so it is
# as bright as the hand and lands where nothing else is competing for the eye.
func _draw_badge(text: String, alpha: float, good: bool, avoid = null) -> void:
	var a: float = clampf(alpha, 0.0, 1.0)
	if a <= 0.0:
		return
	var font: Font = MainGlobals.get_text_font()
	if font == null:
		return
	var fs: int = MainGlobals.ui_font_size(19)
	var screen: Vector2 = _dim.size
	var text_w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
	var pad: float = 14.0
	var box_w: float = text_w + pad * 2.0
	var box_h: float = float(fs) + pad * 1.4
	# As near the center of the screen as it can get without touching the gesture. The demo's own
	# path is the obstacle: the box starts just clear of it (plus the room the hand needs when it
	# lifts), and is clamped to the screen if that pushes it too far right.
	var obstacle_right: float = -1.0
	if avoid != null:
		for p in avoid:
			if p is Vector2:
				obstacle_right = maxf(obstacle_right, (p as Vector2).x)
	var x: float = (screen.x - box_w) * 0.5
	if obstacle_right > 0.0:
		x = maxf(x, obstacle_right + _HAND_LIFT_PX + 34.0)
	x = clampf(x, 8.0, maxf(screen.x - box_w - 8.0, 8.0))
	var box: Rect2 = Rect2(x, (screen.y - box_h) * 0.5, box_w, box_h)
	var fill: Color = Color(0.16, 0.42, 0.24, 0.92 * a) if good else Color(0.42, 0.20, 0.20, 0.92 * a)
	var rim: Color = Color(0.45, 0.88, 0.58, a) if good else Color(0.95, 0.55, 0.50, a)
	_dim.draw_rect(box, fill)
	_dim.draw_rect(box, rim, false, 2.0)
	_dim.draw_string(font, Vector2(box.position.x + pad, box.position.y + pad * 0.7 + float(fs) * 0.8),
		text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, Color(1, 1, 1, a))

func _draw_demo_path() -> void:
	if _draw_demo_hand():
		return
	if _demo_pts.size() < 2:
		return
	var trail: Color = Color(SPOT_COLOR.r, SPOT_COLOR.g, SPOT_COLOR.b, 0.55)
	_dim.draw_polyline(_demo_pts, trail, 5.0, true)
	# Total length, so the dot travels at a constant speed rather than per-segment.
	var seg_len: Array = []
	var total: float = 0.0
	for i in range(_demo_pts.size() - 1):
		var d: float = _demo_pts[i].distance_to(_demo_pts[i + 1])
		seg_len.append(d)
		total += d
	if total <= 0.0:
		return
	# Two halves per cycle: the finger draws the route (t 0..1), then the character walks the same
	# route (t 1..2), then a pause. Cause and effect, in that order.
	var t: float = _demo_progress()
	var traveled: float = clampf(fmod(t, 1.0) if t > 1.0 else t, 0.0, 1.0) * total
	if t >= 2.0:
		traveled = total
	var pos: Vector2 = _demo_pts[_demo_pts.size() - 1]
	var acc: float = 0.0
	for i in seg_len.size():
		if traveled <= acc + seg_len[i]:
			var f: float = (traveled - acc) / maxf(seg_len[i], 0.001)
			pos = _demo_pts[i].lerp(_demo_pts[i + 1], f)
			break
		acc += seg_len[i]
	_dim.draw_circle(_demo_pts[0], 9.0, trail, false, 3.0, true)
	# The finger doing the drawing, then the character following it. Showing only a dot left it
	# ambiguous whether the dot WAS the character or the gesture; drawing both, one after the
	# other, is what makes it read as "you swipe, then it walks".
	if t <= 1.0:
		_draw_hand(pos)
	else:
		_dim.draw_circle(pos, 11.0, SPOT_COLOR, true, -1.0, true)
		_dim.draw_arc(pos, 16.0, 0.0, TAU, 24, Color(SPOT_COLOR.r, SPOT_COLOR.g, SPOT_COLOR.b, 0.5), 2.0, true)

# A pointing hand: a closed fist with the index finger extended, fingertip ON the point being
# traced. Drawn rather than typeset so it does not depend on an emoji font being installed (and
# cannot be resized into a blob by one).
#
# It was two stacked rectangles, which at ~14px read as a featureless blob — indistinguishable from
# the dot that follows it, so the "you swipe, then it walks" sequence did not come across.
#
# Outline of a hand pointing UP, in local units, fingertip at the origin and the wrist below it.
# Down the left: finger, knuckle, thumb, heel of the palm. Along the bottom: the wrist. Up the
# right: the folded fingers as three bumps. Closed with a rounded fingertip.
const _HAND_SHAPE: Array = [
	Vector2(-3.5, 0.0), Vector2(-3.5, 13.0),          # index finger, left edge
	Vector2(-8.5, 13.5), Vector2(-11.5, 19.0),        # knuckle and thumb
	Vector2(-9.5, 26.0), Vector2(-7.5, 32.0),
	Vector2(-5.5, 37.0), Vector2(5.5, 37.0),          # heel and wrist
	Vector2(8.5, 32.0), Vector2(9.5, 25.0),           # folded fingers, three bumps
	Vector2(8.5, 19.0), Vector2(5.5, 14.5),
	Vector2(3.5, 13.0), Vector2(3.5, 0.0),            # index finger, right edge
	Vector2(0.0, -3.0),                               # rounded tip
]
const _HAND_SCALE: float = 1.25

# The hand is tilted rather than drawn bolt upright. Straight up, its body lies ALONG a vertical
# path and hides the very line it is tracing; at an angle the body sits beside the line and the
# line stays visible. Negative tilts it anticlockwise on screen, so the finger points up-and-left
# with the wrist below-right -- a right hand reaching in from the corner a phone is actually held
# in. Rotation is about the contact point, so the fingertip stays exactly on the path either way.
const _HAND_TILT_DEG: float = -45.0

# How a lifted finger is drawn: further from the line AND larger, as though raised toward the
# viewer. A hold is the one beat of a breathing pattern with nothing to see, so "not touching" has
# to be visible -- and distance alone reads as the finger having slid sideways rather than come
# off the glass. Growing it is what sells the third dimension on a flat board.
const _HAND_LIFT_PX: float = 48.0
const _HAND_LIFT_SCALE: float = 1.22

# `lift` is 0 (flat on the glass) to 1 (fully raised). It is a float and not a flag so the step can
# animate the moment of coming off: snapping between the two states made the hold look like a
# teleport rather than a movement the player is meant to copy.
func _draw_hand(at: Vector2, lift: float = 0.0) -> void:
	var f: float = clampf(lift, 0.0, 1.0)
	var ink: Color = Color(1, 1, 1, lerpf(0.97, 0.62, f))
	var edge: Color = Color(0.08, 0.08, 0.08, lerpf(0.9, 0.5, f))
	var tilt: float = deg_to_rad(_HAND_TILT_DEG)
	# Raised: the hand backs away along the direction it points AND grows, so it reads as coming
	# off the surface toward the viewer rather than sliding along it.
	var origin: Vector2 = at - Vector2(0.0, -1.0).rotated(tilt) * (_HAND_LIFT_PX * f)
	var hand_scale: float = _HAND_SCALE * lerpf(1.0, _HAND_LIFT_SCALE, f)
	var pts: PackedVector2Array = PackedVector2Array()
	for v in _HAND_SHAPE:
		pts.append(origin + (Vector2(v) * hand_scale).rotated(tilt))
	_dim.draw_colored_polygon(pts, ink)
	var closed: PackedVector2Array = pts.duplicate()
	closed.append(pts[0])
	_dim.draw_polyline(closed, edge, 1.6, true)
	if f < 1.0:
		# The point of contact, on the path itself -- and only while there IS contact. A marker
		# left behind at the lift-off point just litters the line with dots.
		_dim.draw_circle(at, 3.5, Color(SPOT_COLOR.r, SPOT_COLOR.g, SPOT_COLOR.b, 1.0 - f), true, -1.0, true)


func _draw_dim() -> void:
	var full: Rect2 = Rect2(Vector2.ZERO, _dim.size)
	if not _has_spot:
		# On a doing step we must not dim — the player is looking at the board and playing on it.
		# Unless the step is watch-only, where the whole point is that acting is not wanted.
		if _blocking or (_watch_only and not _undimmed):
			for r in dim_rects(full, _holes()):
				_dim.draw_rect(r, DIM_COLOR)
		_draw_demo_path()
		return
	var hole: Rect2 = _spot_rect
	if _blocking or _watch_only:
		for r in dim_rects(full, _holes()):
			_dim.draw_rect(r, DIM_COLOR)
	# The frame has to pull the eye by itself. A caption saying "this is your money" is usually at
	# the other end of the screen from the thing it names, and a steady 3px outline that only dips
	# to 55% opacity does not read as "look over here" — players kept reading the words without
	# ever finding what they pointed at.
	#
	# So: the frame breathes between faint and solid over SPOT_PULSE_SEC, thickening as it
	# brightens, and a second ring expands out of it and fades away — the standard attention pulse.
	# Slow on purpose; a fast blink next to a caption you are trying to read is worse than none.
	var cyc: float = fmod(_pulse, SPOT_PULSE_SEC) / SPOT_PULSE_SEC        # 0..1, sawtooth
	var breathe: float = 0.5 + 0.5 * sin(_pulse * TAU / SPOT_PULSE_SEC)   # 0..1, smooth
	var ring: Color = Color(SPOT_COLOR.r, SPOT_COLOR.g, SPOT_COLOR.b, 0.3 + 0.7 * breathe)
	_dim.draw_rect(hole, ring, false, 3.0 + 2.0 * breathe)
	var halo: Color = Color(SPOT_COLOR.r, SPOT_COLOR.g, SPOT_COLOR.b, (1.0 - cyc) * 0.45)
	_dim.draw_rect(hole.grow(SPOT_HALO_PX * cyc), halo, false, 2.0)
	_draw_demo_path()

# Regions that stay at full brightness on EVERY talking step, not just the one that points at
# them. A game's HUD is at a low CanvasLayer and the overlay is at 120, so anything the player is
# supposed to be reading off the HUD — Headlights and Dispatch's dispatcher line, "Deliver to 2,3" —
# spends the whole tutorial under the dim, unreadable, except on the single step whose spotlight
# happens to fall on it. Part of learning the game is learning WHERE that information appears.
#
# Same accepted types as `spot` and `keep_clear`: Callables returning a Rect2, a Control, or null.
var never_dim: Array = []

# Everything that must stay bright: the spotlight, plus the always-clear regions.
func _holes() -> Array:
	var out: Array = []
	if _has_spot:
		out.append(_spot_rect)
	for entry in never_dim:
		var target = entry
		if target is Callable:
			if not (target as Callable).is_valid():
				continue
			target = (target as Callable).call()
		if target == null:
			continue
		var r: Rect2 = _rect_for(target, DEFAULT_SPOT_RADIUS)
		if r.size.x > 0.0 and r.size.y > 0.0:
			out.append(r.grow(4.0))
	return out

# The dim, as a set of rectangles that covers `full` except for the holes.
#
# It CANNOT be painted as one rect with the holes cleared afterwards: the dim is a translucent
# color composited over the game, so drawing transparent pixels on top of it changes nothing.
# The holes have to be left unpainted in the first place. Slicing on every hole edge and skipping
# the cells that land inside a hole handles any number of holes; the old code special-cased
# exactly one (four rects around it), which is the same result when there is only the spotlight.
static func dim_rects(full: Rect2, holes: Array) -> Array:
	if holes.is_empty():
		return [full]
	var xs: Array = [full.position.x, full.end.x]
	var ys: Array = [full.position.y, full.end.y]
	for h in holes:
		var r: Rect2 = h
		for v in [r.position.x, r.end.x]:
			if v > full.position.x and v < full.end.x and not (v in xs):
				xs.append(v)
		for v2 in [r.position.y, r.end.y]:
			if v2 > full.position.y and v2 < full.end.y and not (v2 in ys):
				ys.append(v2)
	xs.sort()
	ys.sort()
	var out: Array = []
	for i in range(xs.size() - 1):
		for j in range(ys.size() - 1):
			var cell: Rect2 = Rect2(xs[i], ys[j], xs[i + 1] - xs[i], ys[j + 1] - ys[j])
			if cell.size.x <= 0.0 or cell.size.y <= 0.0:
				continue
			var c: Vector2 = cell.get_center()
			var inside: bool = false
			for h2 in holes:
				if (h2 as Rect2).has_point(c):
					inside = true
					break
			if not inside:
				out.append(cell)
	return out

# --- Caption placement ------------------------------------------------------

# Which placement this step wants: its own `caption_side` if it has one, else the runner default.
# Where a SIDE caption sits in its column. Centred by default, which is right when the caption is
# the subject -- and wrong when the step is asking the player to watch the board, because a board
# whose interesting parts run corner to corner has its free space in the corners. Ants' nest is top
# left and its food bottom right, so a centred right-hand column still lies across the diagonal.
func _effective_side_align() -> String:
	if _idx >= 0 and _idx < _steps.size():
		var a = _steps[_idx].get("caption_side_align", "")
		if a is String and not (a as String).is_empty():
			return String(a)
	return caption_side_align

func _effective_side() -> String:
	if _idx >= 0 and _idx < _steps.size():
		var s = _steps[_idx].get("caption_side", "")
		if s is String and not (s as String).is_empty():
			return String(s)
	return caption_side

func _layout_panel() -> void:
	if _panel == null:
		return
	var screen: Vector2 = Vector2(MainGlobals.screen_size)
	# The app's own bottom bar sits below everything and must stay reachable.
	var bottom_bar: float = 70.0 if MainGlobals.is_mobile() else 44.0
	var side: String = _effective_side()
	var is_side: bool = side == "right" or side == "left"

	# Never let this go negative — a negative Rect2 size makes intersects() fail outright.
	var avail_w: float
	if is_side:
		avail_w = clampf(maxf(screen.x * SIDE_FRAC, SIDE_MIN_W), 1.0,
			maxf(screen.x - 2.0 * PANEL_MARGIN, 1.0))
	else:
		avail_w = maxf(screen.x - 2.0 * PANEL_MARGIN, 1.0)
	# A SHORT caption hugs its text, centered, instead of stretching a band across the whole screen
	# (2026-11-09: a one-word "Watch." covered a full-width strip of the board). Only a docked
	# caption whose every line fits well inside the width is narrowed; longer ones keep the width.
	var panel_x: float = PANEL_MARGIN
	if not is_side:
		var natural: float = _natural_text_width() + 2.0 * PAD_X + 8.0
		if natural < avail_w * 0.8:
			var narrow: float = maxf(natural, minf(avail_w, 240.0))
			panel_x = (screen.x - narrow) * 0.5
			avail_w = narrow
	var inner_w: float = maxf(avail_w - 2.0 * PAD_X, 1.0)
	# Wrapping happens at inner_w, so pin the labels there before measuring at the same width.
	for lbl: Label in [_title_label, _text_label, _foot_label]:
		lbl.custom_minimum_size.x = inner_w
	var frac: float = SIDE_MAX_FRAC if is_side else MAX_PANEL_FRAC
	var panel_h: float = minf(_measured_height(inner_w), screen.y * frac)
	_place_labels(inner_w)

	var low_limit: float = screen.y - bottom_bar - PANEL_MARGIN     # lowest the caption may reach
	var bottom_y: float = low_limit - panel_h
	var top_y: float = float(_game.header_height if _game != null else 60) + PANEL_MARGIN
	# Keep clear of the Skip button in the top-right corner. It is NOT decoration: it draws over
	# the caption and takes input in its own right, while a talking step is dismissed by tapping
	# ANYWHERE — so a caption reaching under it turns "tap to continue" into "quit the tutorial"
	# for anyone who taps the top-right of the bubble. A full-width caption spans the button's
	# columns by definition, so it always has to be pushed below; a side caption only when it is
	# the right-hand column. The default top_y is header (60) + margin (12) = 72 against a button
	# at 66..97, so every top-placed caption in the app overlapped it: eight tutorials, sixteen
	# steps.
	# (A narrowed caption that stays clear of the button's columns may sit beside it.)
	var spans_skip: bool = _skip_btn != null and panel_x + avail_w > _skip_btn.position.x - 8.0
	if _skip_btn != null and (spans_skip or is_side) and (not is_side or side == "right"):
		top_y = maxf(top_y, _skip_btn.position.y + _skip_btn.size.y + 8.0)
	if is_side:
		panel_h = minf(panel_h, maxf(low_limit - top_y, 1.0))
		var x_side: float = (screen.x - avail_w - PANEL_MARGIN) if side == "right" else PANEL_MARGIN
		var align: String = _effective_side_align()
		var y_side: float = top_y + maxf(low_limit - top_y - panel_h, 0.0) * 0.5
		if align == "top":
			y_side = top_y
		elif align == "bottom":
			y_side = maxf(low_limit - panel_h, top_y)
		if _has_spot:
			var here: Rect2 = Rect2(x_side, y_side, avail_w, panel_h)
			if here.intersects(_spot_rect):
				# Slide up or down within the column, whichever side of the spotlight has room.
				var above: float = _spot_rect.position.y - top_y
				var below: float = low_limit - _spot_rect.end.y
				if below >= panel_h:
					y_side = low_limit - panel_h
				elif above >= panel_h:
					y_side = _spot_rect.position.y - panel_h
		# Lying on something that matters (Ants' nest and food stand elsewhere on every map), it goes to the clearest place in
		# either column; the one the step asked for is kept unless another covers less.
		var in_way: Array = _obstacles()
		var least: float = _cover_cost(in_way, Rect2(x_side, y_side, avail_w, panel_h))
		if least > 0.5:
			var under_skip: float = top_y
			if _skip_btn != null:
				under_skip = maxf(top_y, _skip_btn.position.y + _skip_btn.size.y + 8.0)
			var lowest: float = maxf(low_limit - panel_h, under_skip)
			for x_try: float in [x_side, screen.x - avail_w - PANEL_MARGIN, PANEL_MARGIN]:
				for y_try: float in [under_skip, (under_skip + lowest) * 0.5, lowest]:
					var c: float = _cover_cost(in_way, Rect2(x_try, y_try, avail_w, panel_h))
					if c < least - 0.5:
						least = c
						x_side = x_try
						y_side = y_try
		_panel.position = Vector2(x_side, y_side)
		_panel.size = Vector2(avail_w, panel_h)
		return

	var obstacles: Array = _obstacles()
	var y: float = _best_y(obstacles, top_y, low_limit, panel_h, bottom_y, avail_w, panel_x)
	# MainGlobals.screen_size already leaves most of the button bar out (footer_height, 40), so `low_limit` leaves a strip
	# free over the bar as well. A caption with nowhere clear to go may use it, down to the bar itself (Headlights' docks on
	# a desktop: the caption lay over the order line).
	if _cover_cost(obstacles, Rect2(panel_x, y, avail_w, panel_h)) > 0.5:
		var foot: float = minf(screen.y, float(MainGlobals.full_screen_size.y) - bottom_bar) - PANEL_MARGIN
		y = _best_y(obstacles, top_y, foot, panel_h, foot - panel_h, avail_w, panel_x)
	_panel.position = Vector2(panel_x, y)
	_panel.size = Vector2(avail_w, panel_h)

# The widest single line of the caption's title, text and footer, unwrapped.
func _natural_text_width() -> float:
	var widest: float = 0.0
	for lbl: Label in [_title_label, _text_label, _foot_label]:
		if lbl == null or not lbl.visible or lbl.text.is_empty():
			continue
		var font: Font = lbl.get_theme_font("font")
		var fs: int = lbl.get_theme_font_size("font_size")
		var txt: String = lbl.text.to_upper() if lbl.uppercase else lbl.text
		for line in txt.split("\n"):
			widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	return widest

# Everything the caption should stay off: the spotlight always (pointing at something and then
# covering it is the one thing a coach must never do), plus `keep_clear` while the player is
# playing.
# Covering the spotlight is worse than covering a keep-clear zone, so it costs more per pixel.
# Without this the two are weighed equally, and since the spotlight is usually ALSO one of the
# keep-clear zones (the thing being pointed at is normally the thing to be used), the same area
# gets counted twice and the placer will happily sit on the subject of its own caption to spare
# some other zone. Headlights hit this: the caption docked across the top of the dock it was
# sending the truck to, because moving off it would have covered the truck instead.
const SPOT_COST_WEIGHT: float = 8.0

func _obstacles() -> Array:
	var out: Array = []
	if _has_spot:
		out.append({"rect": _spot_rect, "weight": SPOT_COST_WEIGHT})
	# keep_clear counts on TALKING steps too, not just when the player has the controls. It began
	# as "what must stay reachable", but a caption that buries the thing the coach is describing is
	# just as broken when the board is frozen — Headlights' caption sat squarely on the truck while
	# telling the player to work out a route from it. Weighting (above) is what keeps this from
	# pushing a caption onto its own spotlight instead.
	for entry in keep_clear:
		var target = entry
		if target is Callable:
			if not (target as Callable).is_valid():
				continue
			target = (target as Callable).call()
		if target == null:
			continue
		var rect: Rect2 = _rect_for(target, DEFAULT_SPOT_RADIUS)
		if rect.size.x > 0.0 and rect.size.y > 0.0:
			out.append({"rect": rect.grow(KEEP_CLEAR_PAD), "weight": 1.0})
	return out

# Where to dock a full-width caption so it covers as little as possible of what matters.
#
# Candidates are the natural bottom dock plus, for each obstacle, flush above and flush below it;
# the winner is whichever overlaps the obstacles least, ties going to the lowest (captions read
# better near the bottom, and that is where every tutorial started out). The panel is never
# shrunk to fit — a clipped instruction is worse than an overlapping one.
#
# This replaced a spotlight-only rule that only ever flipped bottom->top. It could not express
# "clear of the spotlight AND clear of the tray", which is what change needs on the step that says
# to put coins in the tray, and it sat on the tray 94%% of the time.
func _best_y(obstacles: Array, top_y: float, low_limit: float, panel_h: float,
		bottom_y: float, panel_w: float, panel_x: float = PANEL_MARGIN) -> float:
	if obstacles.is_empty():
		return bottom_y
	var lowest: float = maxf(low_limit - panel_h, top_y)
	var cands: Array = [clampf(bottom_y, top_y, lowest), top_y]
	for r in obstacles:
		var rect: Rect2 = r["rect"]
		cands.append(clampf(rect.position.y - PANEL_MARGIN - panel_h, top_y, lowest))
		cands.append(clampf(rect.end.y + PANEL_MARGIN, top_y, lowest))
	var best_y: float = cands[0]
	var best_cost: float = INF
	for c in cands:
		var cy: float = c
		var here: Rect2 = Rect2(panel_x, cy, maxf(panel_w, 1.0), panel_h)
		var cost: float = _cover_cost(obstacles, here)
		# Ties go to the lower position.
		if cost < best_cost - 0.5 or (absf(cost - best_cost) <= 0.5 and cy > best_y):
			best_cost = cost
			best_y = cy
	return best_y

# How much of what matters a caption at `here` would cover.
func _cover_cost(obstacles: Array, here: Rect2) -> float:
	var cost: float = 0.0
	for r in obstacles:
		var ov: Rect2 = here.intersection(r["rect"])
		if ov.size.x > 0.0 and ov.size.y > 0.0:
			cost += ov.get_area() * float(r["weight"])
	return cost

# The caption's height, computed from the font rather than asked of a container. Font metrics are
# available immediately, so the caption is correctly placed on the very first frame it appears —
# no waiting for a layout pass, and nothing to clamp it to a bogus minimum.
# Stack the labels top-down inside the panel using the same per-label heights the panel is sized
# from, so what is drawn and what is reserved can never disagree.
func _place_labels(inner_w: float) -> void:
	# First pass: hand every label its WIDTH. Control.size is clamped to get_combined_minimum_size(),
	# and an auto-wrapping Label computes that minimum from the width it currently has — so on the
	# very first layout, when the labels are still zero-width, the clamp inflated one of them by
	# 1175 px. Once the width is known the minimum is the real wrapped height and the clamp is a
	# no-op.
	for lbl: Label in [_title_label, _text_label, _foot_label]:
		if lbl != null:
			lbl.custom_minimum_size = Vector2(inner_w, 0)
			lbl.size.x = inner_w
	var y: float = PAD_Y
	for row: Control in _rows():
		if row == null:
			continue
		var h: float = _row_height(row, inner_w)
		if h <= 0.0:
			continue
		# The rule is a short centred dash, not a full-width bar: a line spanning the balloon reads
		# as a divider between two sections, and there is only one thing above it. The icon's frame
		# is centred for the same reason — a frame stretched to the balloon's width is a box round
		# the caption, not round the picture.
		if row == _rule or row == _icon:
			var rw: float = (inner_w * RULE_FRAC) if row == _rule else h
			row.position = Vector2(PAD_X + (inner_w - rw) * 0.5, y)
			row.size = Vector2(rw, h)
		else:
			row.position = Vector2(PAD_X, y)
			row.size = Vector2(inner_w, h)
		y += h + float(VBOX_SEP)

# The balloon's rows, top to bottom. Everything that measures or places the caption walks THIS, so
# adding a row cannot leave one of them behind — the icon and the rule were added by appending here.
func _rows() -> Array:
	return [_icon, _title_label, _rule, _text_label, _foot_label]

# A row's height at the balloon's inner width. Labels wrap and have to be measured; the icon and the
# rule are fixed, which is the whole reason they are nodes with a known size rather than drawings.
func _row_height(row: Control, inner_w: float) -> float:
	if row == null or not row.visible:
		return 0.0
	if row is Label:
		return _label_height(row as Label, inner_w)
	return row.custom_minimum_size.y

func _measured_height(inner_w: float) -> float:
	var total: float = 2.0 * PAD_Y
	var shown: int = 0
	for row: Control in _rows():
		var h: float = _row_height(row, inner_w)
		if h > 0.0:
			total += h
			shown += 1
	if shown > 1:
		total += float(VBOX_SEP * (shown - 1))
	return total

func _label_height(lbl: Label, inner_w: float) -> float:
	if lbl == null or not lbl.visible or lbl.text.is_empty():
		return 0.0
	var f: Font = lbl.get_theme_font("font")
	if f == null:
		return 0.0
	var fs: int = lbl.get_theme_font_size("font_size")
	if fs <= 0:
		fs = 16
	var ink: float = f.get_multiline_string_size(lbl.text, HORIZONTAL_ALIGNMENT_CENTER, inner_w, fs).y
	# get_multiline_string_size returns the TEXT's extent; a Label reserves a whole font line per
	# row — ascent + descent + the line_spacing theme constant. The difference is a couple of px
	# per line, which is nothing in a wide caption but stacks up in a narrow column until
	# "tap to continue" hangs below the balloon. Rebuild the height from whole lines instead.
	var line_h: float = maxf(f.get_height(fs), 1.0)
	var n_lines: float = maxf(1.0, round(ink / line_h))
	return n_lines * (line_h + float(lbl.get_theme_constant("line_spacing")))
