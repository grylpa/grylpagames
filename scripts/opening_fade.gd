extends CanvasLayer
# THE BOOT SPLASH MELTS INTO THE CHOOSER. The engine takes its splash away in one frame, and the frame after it showed the
# chooser before its containers were laid out: every name in one heap, for 1/25 s. This is the same picture in the same
# place, over everything from the first frame, gone in FADE seconds once the chooser stands. It never takes a tap.

const HOLD_FRAMES: int = 3      # the chooser is laid out in the first, drawn whole in the second
const FADE: float = 0.3

var _frames: int = 0
var _all: Control = Control.new()

func _ready() -> void:
	layer = 1000
	process_mode = Node.PROCESS_MODE_ALWAYS
	var canvas: Vector2 = get_viewport().get_visible_rect().size
	_all.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_all.size = canvas
	add_child(_all)
	var ground: ColorRect = ColorRect.new()
	ground.color = ProjectSettings.get_setting("application/boot_splash/bg_color")
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ground.size = canvas
	_all.add_child(ground)
	var tex: Texture2D = load(String(ProjectSettings.get_setting("application/boot_splash/image")))
	if tex == null:
		return
	# the engine fits the picture into the whole window; the canvas may be only the middle of it (black bars on a tall phone)
	var win: Vector2 = Vector2(get_window().size)
	var pic: Vector2 = tex.get_size()
	var fit: float = minf(win.x / pic.x, win.y / pic.y) / minf(win.x / canvas.x, win.y / canvas.y)
	var view: TextureRect = TextureRect.new()
	view.texture = tex
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.size = pic * fit
	view.position = (canvas - view.size) * 0.5
	_all.add_child(view)

func _process(_delta: float) -> void:
	_frames += 1
	if _frames < HOLD_FRAMES:
		return
	set_process(false)
	var tw: Tween = create_tween()
	tw.tween_property(_all, "modulate:a", 0.0, FADE).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(queue_free)
