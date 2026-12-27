extends CanvasLayer
# THE BOOT SPLASH MELTS INTO THE CHOOSER. The engine takes its splash away in one frame, and the frame after it showed the
# chooser before its containers were laid out: every name in one heap, for 1/25 s. This is the same picture in the same
# place, over everything from the first frame, gone in FADE seconds once the chooser stands. It never takes a tap.
# THE CANVAS IS NOT THE WHOLE SCREEN: beside it, or above and below it, the engine leaves black strips, and the splash fills
# those too -- they went black in one frame while the rest still faded. So for that moment the root viewport is made as large as
# the WINDOW, told to the RenderingServer alone (`_widen`): no node hears of it, nothing is laid out again, and what is
# drawn outside the canvas shows. (A viewport of its own for each strip was tried: the engine then shows the screen once PER
# VIEWPORT, by turns, and the opening strobed.)

const HOLD_FRAMES: int = 3      # the chooser is laid out in the first, drawn whole in the second
const FADE: float = 0.3

var _frames: int = 0
var _fading: Control = null     # the splash; under it the strips' black, which stays black
var _laid_for: Vector2 = Vector2.ZERO     # the window's size everything is placed for
var _wide: bool = false

func _ready() -> void:
	layer = 1000
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000
	_lay()

# Everything placed for the window as it is now (it may still be made larger while the app opens).
func _lay() -> void:
	var win: Vector2 = Vector2(get_window().size)
	var canvas: Vector2 = get_viewport().get_visible_rect().size
	var seen: Vector2 = _canvas_on_window(win, canvas)
	if win.x < 1.0 or win.y < 1.0 or seen.x < 1.0 or seen.y < 1.0:
		return
	var margin: Vector2 = ((win - seen) * 0.5).round()
	_widen(win, seen, margin)
	if win == _laid_for:
		return
	_laid_for = win
	var alpha: float = _fading.modulate.a if _fading != null else 1.0
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	var unit: float = canvas.x / seen.x                                         # canvas units in a window pixel
	if margin.x >= 1.0:
		_add_strip(Rect2(-margin.x, 0.0, margin.x, win.y), unit)
		_add_strip(Rect2(seen.x, 0.0, win.x - seen.x - margin.x, win.y), unit)
	if margin.y >= 1.0:
		_add_strip(Rect2(-margin.x, -margin.y, win.x, margin.y), unit)
		_add_strip(Rect2(-margin.x, seen.y, win.x, win.y - seen.y - margin.y), unit)
	_fading = Control.new()
	_fading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fading.modulate.a = alpha
	add_child(_fading)
	var ground: ColorRect = ColorRect.new()
	ground.color = ProjectSettings.get_setting_with_override("application/boot_splash/bg_color")
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ground.position = -margin * unit
	ground.size = win * unit
	_fading.add_child(ground)
	var tex: Texture2D = load(String(ProjectSettings.get_setting_with_override("application/boot_splash/image")))
	if tex == null:
		return
	# the engine fits the whole picture into the window, its middle on the window's
	var pic: Vector2 = tex.get_size()
	pic *= minf(win.x / pic.x, win.y / pic.y)
	var view: TextureRect = TextureRect.new()
	view.texture = tex
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.position = ((win - pic) * 0.5 - margin) * unit
	view.size = pic * unit
	_fading.add_child(view)

func _add_strip(r: Rect2, unit: float) -> void:
	var black: ColorRect = ColorRect.new()
	black.color = Color.BLACK
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	black.position = r.position * unit
	black.size = r.size * unit
	add_child(black)

# The canvas's size in the window's pixels, just as Window works it out (stretch mode canvas_items, aspect keep).
func _canvas_on_window(win: Vector2, canvas: Vector2) -> Vector2:
	if canvas.x < 1.0 or canvas.y < 1.0 or win.y < 1.0:
		return Vector2.ZERO
	if win.x / win.y > canvas.x / canvas.y:
		return Vector2(canvas.x * win.y / canvas.y, win.y).floor()
	return Vector2(win.x, canvas.y * win.x / canvas.x).floor()

func _widen(win: Vector2, seen: Vector2, margin: Vector2) -> void:
	if margin.x < 1.0 and margin.y < 1.0 and not _wide:
		return
	_wide = margin.x >= 1.0 or margin.y >= 1.0
	if _wide:
		_show_root(win, Rect2(Vector2.ZERO, win), margin, seen)
	else:
		_show_root(seen, Rect2(margin, seen), Vector2.ZERO, seen)

# The root viewport: how large it is, where on the window it goes, and where in it the canvas lies (`seen` pixels, from `at`).
func _show_root(px: Vector2, to: Rect2, at: Vector2, seen: Vector2) -> void:
	var vp: RID = get_viewport().get_viewport_rid()
	var canvas: Vector2 = get_viewport().get_visible_rect().size
	RenderingServer.viewport_set_size(vp, int(px.x), int(px.y))
	RenderingServer.viewport_attach_to_screen(vp, to, DisplayServer.MAIN_WINDOW_ID)
	RenderingServer.viewport_set_global_canvas_transform(vp, Transform2D(0.0, seen / canvas, 0.0, at))

func _process(_delta: float) -> void:
	_frames += 1
	# while the app opens the system may tell the window its size once more, and the engine then puts its own place for the
	# picture back, without a signal: said again every frame (the picture was squeezed into the middle as it faded)
	_lay()
	if _frames == HOLD_FRAMES:
		create_tween().tween_method(_fade_to, 1.0, 0.0, FADE).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _fade_to(a: float) -> void:
	_fading.modulate.a = a
	if a <= 0.0:
		queue_free()

# the viewport as the window keeps it
func _exit_tree() -> void:
	if not _wide:
		return
	var win: Vector2 = Vector2(get_window().size)
	var seen: Vector2 = _canvas_on_window(win, get_viewport().get_visible_rect().size)
	_show_root(seen, Rect2(((win - seen) * 0.5).round(), seen), Vector2.ZERO, seen)
