extends Control
class_name MenuSwitch

# AN ON/OFF SWITCH for a main-menu row (main_menu.gd add_switch_entry), drawn in the menu's own
# colors: a pill track, dark when off and the menu's gold when on, with a shaded ball for a knob
# that slides across. A yes/no setting used to be a dropdown with "Off"/"On" in it, or a two-step
# slider -- neither of which reads as a switch.

signal toggled(is_on: bool)

const SLIDE_TIME: float = 0.14
# THE STATS SCREEN'S "by date" SWITCH, live (2026-12-04, the author: "much nicer than the switches in the main menu"):
# a grooved track with a rim and a shaded BALL for a knob -- ON a gold track with a deep navy ball, OFF a dark track
# with a dimmed gold ball. OFF must still read on a phone over a poster (2026-11-17: the menu's contrast was too
# low), so its rim is brighter than the stats screen's.
const TRACK_OFF: Color = Color(0.11, 0.12, 0.17, 0.95)
const TRACK_ON: Color = Color(0.976, 0.792, 0.353)   # main_menu.gd ACCENT
const RIM_OFF: Color = Color(1.0, 1.0, 1.0, 0.42)
const RIM_ON: Color = Color(0.70, 0.55, 0.22)
const BALL_OFF: Color = Color(0.70, 0.56, 0.24)
const BALL_OFF_LIT: Color = Color(1.0, 0.88, 0.55)
const BALL_ON: Color = Color(0.09, 0.12, 0.21)
const BALL_ON_LIT: Color = Color(0.34, 0.42, 0.64)

var on: bool = false
var _k: float = 0.0          # 0 = off .. 1 = on, animated
var _tw: Tween = null

func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var h: float = 44.0 if not MainGlobals.is_mobile() else 56.0
	custom_minimum_size = Vector2(h * 1.9, h)
	size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	size_flags_vertical = Control.SIZE_SHRINK_CENTER

# Set without a signal (the menu showing a saved value).
func set_on(v: bool) -> void:
	on = v
	_k = 1.0 if v else 0.0
	queue_redraw()

# a finger's width of room round it on a phone (scripts/touch_room.gd)
const TouchRoom = preload("res://scripts/touch_room.gd")
func _has_point(at: Vector2) -> bool:
	return TouchRoom.reaches(self, at)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		on = not on
		if _tw != null and _tw.is_valid():
			_tw.kill()
		_tw = create_tween()
		_tw.tween_method(_set_k, _k, 1.0 if on else 0.0, SLIDE_TIME) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		accept_event()
		toggled.emit(on)

func _set_k(v: float) -> void:
	_k = v
	queue_redraw()

func _draw() -> void:
	var h: float = size.y
	var r: float = h * 0.5
	var w: float = size.x
	var track: Color = TRACK_OFF.lerp(TRACK_ON, _k)
	_capsule(Rect2(0, 0, w, h), track)
	# the groove: the track's lower part a touch lighter, so its top edge sits in shade
	_capsule(Rect2(2.0, 3.5, w - 4.0, h - 5.0), track.lightened(0.07))
	_capsule(Rect2(2.0, 5.0, w - 4.0, h - 7.0), track)
	# the rim
	var rim: Color = RIM_OFF.lerp(RIM_ON, _k)
	var rb: StyleBoxFlat = StyleBoxFlat.new()
	rb.draw_center = false
	rb.border_color = rim
	rb.set_border_width_all(2)
	rb.set_corner_radius_all(int(r))
	rb.anti_aliasing = true
	draw_style_box(rb, Rect2(0, 0, w, h))
	# the ball: a soft shadow on the track, then shaded from its dark edge to the lit upper left, a rim and a glint
	var kr: float = r - 4.5
	var kc: Vector2 = Vector2(lerpf(r, w - r, _k), r)
	for k: int in 3:
		draw_circle(kc + Vector2(0, 2.0), kr + 2.0 - float(k), Color(0, 0, 0, 0.12), true, -1.0, true)
	var ball: Color = BALL_OFF.lerp(BALL_ON, _k)
	var lit: Color = BALL_OFF_LIT.lerp(BALL_ON_LIT, _k)
	var steps: int = 10
	for k: int in steps:
		var f: float = float(k) / float(steps)
		draw_circle(kc + Vector2(-0.22, -0.28) * kr * f, kr * (1.0 - f * 0.72), ball.lerp(lit, f * f), true, -1.0, true)
	draw_arc(kc, kr - 0.6, 0.0, TAU, 40, ball.darkened(0.35), 1.2, true)
	var gl: Vector2 = kc + Vector2(-0.34, -0.40) * kr
	for k: int in 4:
		draw_circle(gl, kr * (0.30 - float(k) * 0.06), Color(1, 1, 1, 0.10 + float(k) * 0.08), true, -1.0, true)

func _capsule(rc: Rect2, col: Color) -> void:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(rc.size.y * 0.5 + 0.5))
	sb.anti_aliasing = true
	draw_style_box(sb, rc)
