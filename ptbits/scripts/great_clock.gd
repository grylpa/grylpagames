extends Node2D

# THE GREAT CLOCK in Nudge's back wall (2026-12-28; the author: "the game screen is still quite boring"): behind a round window two gears turn together, five little planets go round
# a brass sun, and bulbs light up one after another round the ring. It idles; A BALL COMING HOME SETS IT RACING, its bulbs all lit in the ball's own color, and it winds down
# again. The wall, the window and its ring are in the board's picture; these are pieces of their own (devtools/make_nudge_board.py `works`), kept dark, for what matters plays
# over them.

const PLANETS: Array = [[72.0, 9.5, 0.6], [105.0, 15.0, 2.4], [138.0, 24.0, 4.9], [171.0, 41.0, 1.4], [204.0, 66.0, 3.6]]        # how far out, seconds a round, where it begins
const GEAR: Vector2 = Vector2(76.0, 74.0)
const GEAR_TEETH: float = 32.0
const PINIONS: Array = [Vector2(-96.0, 92.0), Vector2(100.0, -99.0)]
const PINION_TEETH: float = 18.0
const RING: float = 289.0                # where its bulbs sit
const DIM: Color = Color(0.40, 0.35, 0.46)

var middle: Vector2 = Vector2.ZERO
var glow: Texture2D = null

var _at: float = 0.0                     # the clock's own time
var _rush: float = 0.0
var _hue: Color = Color(1.0, 0.86, 0.55)
var _parts: Dictionary = {}
var _lights: Node2D = null


func _ready() -> void:
	for n: String in ["gear", "pinion", "sun", "planet_0", "planet_1", "planet_2", "planet_3", "planet_4"]:
		_parts[n] = load("res://ptbits/art/%s.webp" % n)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_lights = Node2D.new()
	var m: CanvasItemMaterial = CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_lights.material = m
	_lights.draw.connect(_draw_lights)
	add_child(_lights)


# a ball has come home
func race(hue: Color) -> void:
	_rush = 1.0
	_hue = hue.lerp(Color(1.0, 0.92, 0.70), 0.35)


func run(delta: float) -> void:
	_rush = maxf(0.0, _rush - delta / 2.4)
	_at += delta * (1.0 + 13.0 * _rush * _rush * (3.0 - 2.0 * _rush))
	queue_redraw()
	_lights.queue_redraw()


func _piece(n: String, at_p: Vector2, turn: float, tint: Color) -> void:
	var tex: Texture2D = _parts[n]
	draw_set_transform(at_p, turn, Vector2(0.5, 0.5))
	draw_texture(tex, -tex.get_size() * 0.5, tint)


func _draw() -> void:
	var a: float = _at * 0.11
	var warm: Color = DIM.lerp(Color(0.78, 0.68, 0.62), _rush)
	# their shade on the sky behind them, then they
	for shade: bool in [true, false]:
		var off: Vector2 = Vector2(9.0, 13.0) if shade else Vector2.ZERO
		var ink: Color = Color(0.0, 0.0, 0.03, 0.45) if shade else warm
		_piece("gear", middle + GEAR + off, a, ink)
		for p: Vector2 in PINIONS:
			# its teeth fall between the gear's, on the line from one to the other
			var line: float = (p - GEAR).angle()
			_piece("pinion", middle + p + off, -a * GEAR_TEETH / PINION_TEETH + line * (1.0 + GEAR_TEETH / PINION_TEETH) + PI + PI / PINION_TEETH, ink)
	draw_set_transform(Vector2.ZERO)
	for f: Array in PLANETS:
		draw_arc(middle, f[0], 0.0, TAU, 64, Color(0.86, 0.62, 0.28, 0.30 + 0.30 * _rush), 1.3, true)
	if glow != null:
		draw_texture_rect(glow, Rect2(middle - Vector2(120, 120), Vector2(240, 240)), false, Color(1.0, 0.62, 0.22, 0.26 + 0.30 * _rush))
	_piece("sun", middle, -_at * 0.05, Color(0.70, 0.62, 0.58).lerp(Color(1.0, 0.95, 0.88), _rush))
	for k in PLANETS.size():
		var f: Array = PLANETS[k]
		var w: float = float(f[2]) + _at * TAU / float(f[1])
		var p: Vector2 = middle + Vector2.from_angle(w) * float(f[0])
		_piece("planet_%d" % k, p + Vector2(5.0, 7.0), 0.0, Color(0.0, 0.0, 0.03, 0.40))
		_piece("planet_%d" % k, p, 0.0, Color(0.74, 0.70, 0.76).lerp(Color.WHITE, _rush))
	draw_set_transform(Vector2.ZERO)


func _draw_lights() -> void:
	if glow == null:
		return
	for k in 24:
		var q: float = fposmod(float(k) / 8.0 - _at * 0.16, 1.0)
		var on: float = maxf(0.16 + 0.60 * smoothstep(0.0, 0.25, q) * (1.0 - smoothstep(0.45, 1.0, q)), _rush)
		var p: Vector2 = middle + Vector2.from_angle(TAU * (float(k) + 0.5) / 24.0) * RING
		var hue: Color = Color(1.0, 0.74, 0.36).lerp(_hue, minf(1.0, _rush * 1.6))
		for r: float in [19.0 + 9.0 * _rush, 6.5]:
			_lights.draw_texture_rect(glow, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(hue, on * (0.55 if r > 10.0 else 0.95)))
