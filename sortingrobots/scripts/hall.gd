extends Control

# THE BOARD OF SORTING ROBOTS (2026-12-25; the author: the gameplay was "quite dull compared to its poster"): the poster's hall seen from above
# at the parcels' own 50 degrees. Everything that stands still is ONE picture per layout (devtools/make_sorting_hall.py), its alpha saying
# what stands over the parcels -- those strips are drawn again above them. What moves is laid over it: the rollers' turn, the scanner's
# passing light (shaders on one quad each) and the two robots (robots.gd). It replaced flat belts, housings and gates drawn in code.
# This node goes UNDER the parcels; `over` (a sibling the level puts above them) is the rest.

# The picture's own numbers (LAYOUTS in make_sorting_hall.py: change both). u: the game's units to one of the hall's; belts: each one's middle
# from the screen's; half_w: half the width parcels ride in; top, gate, end: where the belt comes out, the scanner's middle, where it goes in;
# half: half the scanner's opening; sign: the display over each belt; avg: the board for the average time; shoulder: a robot's, on the screen
# and its height; k: how big its arm is; lean: how far its elbow stands out sideways; foot: whether it stands on the floor in sight (else on the tunnel's back)
const PHONE: Dictionary = {"pic": "res://sortingrobots/art/hall_m.webp", "h": 1200.0, "u": 100.0, "belts": 167.0, "half_w": 149.0, "top": 430.0,
	"gate": 720.0, "half": 120.6, "end": 1110.0, "sign": Rect2(-146.0, 316.0, 292.0, 100.0), "avg": Rect2(186.0, 57.0, 308.0, 44.0),
	"shoulder": Vector2(240.0, 246.0), "tall": 3.4, "k": 0.99, "lean": 1.0, "foot": false}
const DESK: Dictionary = {"pic": "res://sortingrobots/art/hall_d.webp", "h": 788.0, "u": 72.6, "belts": 124.5, "half_w": 106.5, "top": 253.0,
	"gate": 494.0, "half": 87.5, "end": 735.0, "sign": Rect2(-106.0, 157.0, 212.0, 80.0), "avg": Rect2(186.0, 57.0, 308.0, 44.0),
	"shoulder": Vector2(290.0, 274.0), "tall": 1.2, "k": 0.88, "lean": 0.05, "foot": true}
const GLINT_STEP: float = 0.55
const PITCH_PX: float = 0.17006           # one roller to the next on the screen, in hall units

var lay: Dictionary = DESK
var speed: float = 0.0                    # the parcels' pace, units a second (the level sets it)
var over: Control = null
var _pic: Texture2D = null
var _rolls: Array = []
var _turn: float = 0.0


func _init() -> void:
	lay = PHONE if MainGlobals.is_mobile() else DESK
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pic = load(lay["pic"])


func belt_x(b: int) -> float:
	return 340.0 + float(lay["belts"]) * (-1.0 if b == 0 else 1.0)


# where parcels ride on belt b
func belt_rect(b: int) -> Rect2:
	var w: float = lay["half_w"]
	return Rect2(belt_x(b) - w, lay["top"], w * 2.0, float(lay["end"]) - float(lay["top"]))


func sign_rect(b: int) -> Rect2:
	var r: Rect2 = lay["sign"]
	return Rect2(r.position + Vector2(belt_x(b), 0.0), r.size)


func gate_share() -> float:
	return (float(lay["gate"]) - float(lay["top"])) / (float(lay["end"]) - float(lay["top"]))


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var base: TextureRect = TextureRect.new()
	base.texture = _pic
	base.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	base.size = Vector2(680.0, lay["h"])
	base.material = _mat("res://sortingrobots/scripts/hall.gdshader")
	add_child(base)
	for b in 2:
		var r: Rect2 = belt_rect(b)
		var m: ShaderMaterial = _mat("res://sortingrobots/scripts/rollers.gdshader")
		m.set_shader_parameter("span", r.size)
		m.set_shader_parameter("top_y", r.position.y)
		m.set_shader_parameter("half_h", float(lay["h"]) * 0.5)
		m.set_shader_parameter("unit", lay["u"])
		m.set_shader_parameter("side", 40.0 * float(b))
		_rolls.append(m)
		_quad(self, r, m)
	over = Control.new()
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.size = base.size
	for b in 2:
		var g: Rect2 = belt_rect(b)
		_quad(over, Rect2(g.position.x, float(lay["gate"]) - float(lay["half"]), g.size.x, float(lay["half"]) * 2.0), _mat("res://sortingrobots/scripts/scan.gdshader"))
	var tops: Control = Control.new()
	tops.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tops.size = base.size
	tops.material = _mat("res://sortingrobots/scripts/hall_over.gdshader")
	tops.draw.connect(_draw_tops.bind(tops))
	over.add_child(tops)


func _mat(path: String) -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load(path)
	return m


func _quad(to: Control, r: Rect2, m: ShaderMaterial) -> void:
	var c: ColorRect = ColorRect.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.position = r.position
	c.size = r.size
	c.material = m
	to.add_child(c)


func _process(delta: float) -> void:
	_turn = fmod(_turn + speed * delta * GLINT_STEP / (PITCH_PX * float(lay["u"])), TAU)
	for m: ShaderMaterial in _rolls:
		m.set_shader_parameter("turn", _turn)


# What stands over the parcels, and the shade it lays on them: the tunnel's lip, the scanner's two beams, the housing at the belt's end.
func _draw_tops(c: Control) -> void:
	var u: float = lay["u"]
	var k: float = float(_pic.get_width()) / 680.0
	var dark: Color = Color(0.01, 0.015, 0.03, 0.62)
	var none: Color = Color(0.01, 0.015, 0.03, 0.0)
	var g0: float = float(lay["gate"]) - float(lay["half"]) - 9.0
	var g1: float = float(lay["gate"]) + float(lay["half"]) + 9.0
	for b in 2:
		var r: Rect2 = belt_rect(b)
		for s: Array in [[r.position.y, 0.75 * u, 1.0], [g0 + 0.12 * u, 0.20 * u, 0.55], [g1 + 0.12 * u, 0.20 * u, 0.55]]:
			var y: float = s[0]
			var y2: float = y + float(s[1])
			var top: Color = Color(dark, dark.a * float(s[2]))
			c.draw_polygon(PackedVector2Array([Vector2(r.position.x, y), Vector2(r.end.x, y), Vector2(r.end.x, y2), Vector2(r.position.x, y2)]), PackedColorArray([top, top, none, none]))
		for e: Array in [[r.position.y - 4.0, 0.16 * u], [g0 - 0.2 * u, 0.4 * u], [g1 - 0.2 * u, 0.4 * u], [r.end.y - 0.14 * u, 0.20 * u]]:
			var strip: Rect2 = Rect2(r.position.x - 2.0, e[0], r.size.x + 4.0, e[1])
			c.draw_texture_rect_region(_pic, strip, Rect2(strip.position * k, strip.size * k))
