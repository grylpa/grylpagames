extends RefCounted
class_name WhackBoardBackdrop

# Whack's board, seen FROM ABOVE — because that is how the game is seen. The targets are circles
# lying on a surface with a countdown ring around each; there is no horizon and no depth in this
# game, so a backdrop with a horizon in it is a different picture from the one being played.
#
# It is a fairground whack-a-mole box looked down into: a striped fairground rail around the four
# sides, mown turf inside it, scattered earth where things have been coming up, and the stall lamp
# overhead as a pool of light on the grass.
#
# Two earlier attempts, both worth not repeating:
#
#  - **A shooting range** — concentric rings and crosshairs at 3% alpha. Technically on-topic, and
#    wallpaper: a dark screen with some faint lines on it. Faintness is not what keeps scenery out
#    of a game's way.
#  - **The same stall from the SIDE** — awning overhead, posts at the sides, earth along the bottom.
#    It read well as a picture and it was the wrong projection: a booth seen side-on behind targets
#    that are lying flat.
#
# What keeps it clear of the game is placement and shape, not faintness:
#
#  - **Nothing filled and circular.** A filled circle on this board is a target and the player is
#    being timed against it. The earth is drawn as irregular polygons, the lamp is a soft texture.
#  - **The middle is the quietest part.** The rail is at the edges, the earth patches hug them, and
#    the center carries the lamp pool and the mown bands and nothing else.
#  - **Nothing moves fast.** The lamp breathes over five seconds and the pollen drifts. A sweep or
#    a flash would pull the eye at exactly the moment the game is measuring where it went.

const BOARD: Shader = preload("res://whack/scripts/board.gdshader")
const LAMP: Color = Color(1.0, 0.87, 0.58)
const RAIL_W: float = 20.0       # the fairground rail around the box, on desktop
const RAIL_SEG: float = 44.0     # one painted segment of it
const MOWN_H: float = 56.0       # a mower's width

# Every number in this file is in the project's own units, not device pixels: the window stretches
# `canvas_items` (aspect `keep`) so nothing here needs to know what it is being drawn on.
#
# The canvas is 680 units WIDE on both platforms, but it is NOT the same shape: MainGlobals._ready()
# sets content_scale_size to 680x1200 on mobile against the project's 680x788. So a fixed number of
# units is the same share of the WIDTH everywhere and a smaller share of the HEIGHT on a phone —
# which is the same reason every font in this app carries a mobile variant (`36 if is_mobile() else
# 22`, a ratio of 1.6 against the 1200/788 = 1.52 the canvas grew by).
#
# `_k()` is that adjustment applied to scenery instead of type, plus a little for apparent size: a
# phone is a physically smaller piece of glass than a maximized desktop window, so matching the
# share of the screen is not the same as matching what the eye sees.
static func _k() -> float:
	return 1.75 if MainGlobals.is_mobile() else 1.0

# The turf and the bolster never change: drawn once (StillGround; thousands of blades and the rail's polygons were sent to the
# screen every frame). The control returned draws only what moves over them: the lamp's breath, the pollen.
static func attach(parent: Control) -> Control:
	var bg: Control = parent.get_node_or_null("BoardBackdrop") as Control
	if bg != null:
		return bg
	var board: ColorRect = ColorRect.new()
	board.name = "Board"
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.set_anchors_preset(Control.PRESET_FULL_RECT)
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = BOARD
	board.material = look
	parent.add_child(board)
	parent.move_child(board, 0)
	bg = Control.new()
	bg.name = "BoardBackdrop"
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(bg)
	parent.move_child(bg, 1)
	var still: StillGround = StillGround.attach(parent)
	var lay: Callable = func() -> void:
		if board.size.x < 4.0 or board.size.y < 4.0:
			return
		var k: float = _k()
		look.set_shader_parameter("size", board.size)
		look.set_shader_parameter("rail", RAIL_W * k)
		look.set_shader_parameter("seg", board.size.x / roundf(board.size.x / (RAIL_SEG * k)))
		look.set_shader_parameter("mown", MOWN_H * k)
		still.bake([board])
	board.resized.connect(lay)
	lay.call_deferred()
	return bg


static func draw(bg: Control, t: float) -> void:
	var w: float = bg.size.x
	var h: float = bg.size.y
	if w < 4.0 or h < 4.0:
		return
	var breath: float = 0.5 + 0.5 * sin(t * TAU / 5.0)
	var glow: Texture2D = MainGlobals.menu_glow_texture()
	if glow != null:
		var d: float = maxf(w, h) * 1.35
		bg.draw_texture_rect(glow, Rect2(w * 0.5 - d * 0.5, h * 0.5 - d * 0.5, d, d), false,
			Color(LAMP.r, LAMP.g, LAMP.b, 0.05 + 0.035 * breath))
	# Pollen over the grass. Few, small, slow.
	for i in 11:
		var seed_f: float = float(i) * 1.6180339
		var speed: float = 6.0 + fmod(seed_f * 29.0, 7.0)
		var y: float = h - fposmod(fmod(seed_f * 173.0, h) + t * speed, h)
		var x: float = fmod(seed_f * 401.0, w) + sin(t * 0.28 + seed_f * 5.0) * 22.0
		bg.draw_circle(Vector2(x, y), 1.5, Color(LAMP.r, LAMP.g, LAMP.b, 0.14 + 0.10 * breath))
