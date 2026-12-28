extends RefCounted
class_name WhackBoardBackdrop

# Whack's board, seen FROM ABOVE — because that is how the game is seen. The targets are circles
# lying on a surface with a countdown ring around each; there is no horizon and no depth in this
# game, so a backdrop with a horizon in it is a different picture from the one being played.
#
# It is a fairground whack-a-mole box looked down into at night: a barber's roll of red and cream
# around the four sides with bulbs along it, mown grass inside, and what a fair drops -- daisies aside,
# popcorn, confetti, two torn tickets -- along the edges. Since 2026-12-28 a ray-marched picture, one for
# a phone and one for a computer (devtools/make_whack_board.py; a shader's painted turf before it), and
# the bulbs' light RUNS round it.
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
#  - **Nothing filled and circular on the grass.** A filled circle on this board is a target and the
#    player is being timed against it.
#  - **The middle is the quietest part**: the mown bands and nothing else.
#  - **Nothing moves fast.** The light on the bulbs goes round slowly and softly, on the rail alone. A
#    flash would pull the eye at exactly the moment the game is measuring where it went. (After a hit
#    the bulbs do run: nothing is being asked then.)

# (the rail's width and the bulbs' step in the two pictures: make_whack_board.py)
const RAIL_M: float = 35.0
const RAIL_D: float = 20.0
const STEP_M: float = 56.0
const STEP_D: float = 40.0
const TOP_M: float = 94.0            # the box begins under the counters and the level's name, which stand on the stall's front board
const TOP_D: float = 90.0
const WARM: Color = Color(1.0, 0.72, 0.36)

static var _bulbs: PackedVector2Array = PackedVector2Array()
static var _bulbs_for: Vector2 = Vector2.ZERO
static var _cheer: float = -9.0              # when the last hit was, on the backdrop's own clock
static var _now: float = 0.0


static func attach(parent: Control) -> Control:
	var bg: Control = parent.get_node_or_null("BoardBackdrop") as Control
	if bg != null:
		return bg
	var board: TextureRect = TextureRect.new()
	board.name = "Board"
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.set_anchors_preset(Control.PRESET_FULL_RECT)
	board.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	board.stretch_mode = TextureRect.STRETCH_SCALE
	board.texture = load("res://whack/art/board_%s.webp" % ("m" if MainGlobals.is_mobile() else "d"))
	parent.add_child(board)
	parent.move_child(board, 0)
	bg = Control.new()
	bg.name = "BoardBackdrop"
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var light: CanvasItemMaterial = CanvasItemMaterial.new()
	light.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	bg.material = light
	parent.add_child(bg)
	parent.move_child(bg, 1)
	return bg


# a hit: the bulbs run round once
static func cheer() -> void:
	_cheer = _now


# the bulbs in order round the box, by the picture's own rule (scenes/whack_board.glsl)
static func _place(sz: Vector2) -> void:
	_bulbs_for = sz
	_bulbs.clear()
	var phone: bool = MainGlobals.is_mobile()
	var rail: float = RAIL_M if phone else RAIL_D
	var step: float = STEP_M if phone else STEP_D
	var far_in: float = 16.0 * rail / 35.0
	var top: float = TOP_M if phone else TOP_D
	var high: float = sz.y - top
	var across: int = maxi(floori((sz.x - rail * 2.4) / step + 0.5), 1)
	var down: int = maxi(floori((high - rail * 2.4) / step + 0.5), 1)
	for i in across:
		_bulbs.append(Vector2(rail * 1.2 + (float(i) + 0.5) * (sz.x - rail * 2.4) / float(across), top + far_in))
	for i in down:
		_bulbs.append(Vector2(sz.x - far_in, top + rail * 1.2 + (float(i) + 0.5) * (high - rail * 2.4) / float(down)))
	for i in across:
		_bulbs.append(Vector2(sz.x - rail * 1.2 - (float(i) + 0.5) * (sz.x - rail * 2.4) / float(across), sz.y - far_in))
	for i in down:
		_bulbs.append(Vector2(far_in, sz.y - rail * 1.2 - (float(i) + 0.5) * (high - rail * 2.4) / float(down)))


static func draw(bg: Control, t: float) -> void:
	_now = t
	if bg.size.x < 4.0 or bg.size.y < 4.0:
		return
	if bg.size != _bulbs_for:
		_place(bg.size)
	var glow: Texture2D = MainGlobals.menu_glow_texture()
	if glow == null:
		return
	var one: float = 1.0 if MainGlobals.is_mobile() else 0.66
	var joy: float = clampf(1.0 - (t - _cheer) / 1.1, 0.0, 1.0)
	var n: int = _bulbs.size()
	for i in n:
		var u: float = float(i) / float(n)
		var slow: float = pow(0.5 + 0.5 * sin(TAU * (u * 5.0 - t * 0.16)), 3.0)
		var fast: float = pow(0.5 + 0.5 * sin(TAU * (u * 6.0 - t * 1.3)), 3.0)
		var how: float = 0.16 + 0.34 * slow + 0.75 * fast * joy
		var r: float = 44.0 * one
		bg.draw_texture_rect(glow, Rect2(_bulbs[i] - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(WARM, how))
