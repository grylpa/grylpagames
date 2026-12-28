extends Control

# "JUST TAP THE BELT" (2026-12-28): shown to a player who SWIPES here, and to nobody else. A swipe works -- it counts as a tap
# where the finger lands -- so a player who thinks the game is swiped never finds out it is not; only the instructions and the
# tutorial say so, and both are easily skipped. After ENOUGH clean taps in a row it never comes again.

const FAR: float = 60.0            # this far along the screen, a finger's way is a swipe
const ENOUGH: int = 4
const REST_S: float = 6.0          # at the least, from one showing to the next
const STAYS_S: float = 2.2

static var _clean: int = 0

var _from: Dictionary = {}         # finger -> where it landed
var _swiped: Dictionary = {}
var _tw: Tween = null
var _rest: float = 0.0
var _t: float = 0.0
var _words: Label = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	visible = false
	_words = Label.new()
	_words.text = "Just tap the belt"
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_words)


func _ready() -> void:
	_words.add_theme_font_override("font", MainGlobals.get_text_font())
	_words.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85))
	MainGlobals.set_font_size(_words, 24)


# every touch of the board, before the level reads it
func watch(event: InputEvent) -> void:
	if _clean >= ENOUGH:
		return
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			_from[touch.index] = touch.position
			_swiped.erase(touch.index)
		else:
			if _from.has(touch.index) and not _swiped.has(touch.index):
				_clean += 1
			_from.erase(touch.index)
			_swiped.erase(touch.index)
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if _from.has(drag.index) and not _swiped.has(drag.index) and drag.position.distance_to(_from[drag.index]) >= FAR:
			_swiped[drag.index] = true
			_clean = 0
			_show()


func _show() -> void:
	if _rest > 0.0:
		return
	_rest = REST_S
	_t = 0.0
	visible = true
	if _tw != null:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(self, "modulate:a", 1.0, 0.18)
	_tw.tween_interval(STAYS_S)
	_tw.tween_property(self, "modulate:a", 0.0, 0.35)
	_tw.tween_callback(hide)


# centered on `at`, as wide as its words need
func place(at: Vector2) -> void:
	var tall: float = MainGlobals.ui_font_size(50)
	var wide: float = _words.get_minimum_size().x
	size = Vector2(wide + tall * 1.45, tall)
	position = at - size * 0.5
	_words.position = Vector2(tall * 1.02, 0.0)
	_words.size = Vector2(wide, tall)


func _process(delta: float) -> void:
	_rest = maxf(_rest - delta, 0.0)
	if visible:
		_t += delta
		queue_redraw()


# a dark plate with a gold edge, and on it a finger's tap: a dot that dips, a ring going out from it
func _draw() -> void:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.085, 0.13, 0.94)
	sb.border_color = ResultCard.ACCENT
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(int(size.y * 0.5))
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 4)
	sb.anti_aliasing_size = 1.0
	draw_style_box(sb, Rect2(Vector2.ZERO, size))
	var c: Vector2 = Vector2(size.y * 0.58, size.y * 0.5)
	var u: float = fmod(_t, 0.95) / 0.95
	var press: float = smoothstep(0.0, 0.16, u) * (1.0 - smoothstep(0.24, 0.45, u))
	var out: float = clampf((u - 0.14) / 0.62, 0.0, 1.0)
	if out > 0.0 and out < 1.0:
		draw_arc(c, size.y * lerpf(0.13, 0.36, out), 0.0, TAU, 40, Color(ResultCard.ACCENT, 0.9 * (1.0 - out)), size.y * 0.045, true)
	draw_circle(c, size.y * lerpf(0.160, 0.120, press), ResultCard.ACCENT.lerp(Color.WHITE, 0.35 * press), true, -1.0, true)
