extends Node2D

# TAXI'S CABS AND CUSTOMERS, RAY-MARCHED (2026-12-25; the author: "everything is fair game for an upgrade, the taxis (though keep the
# colorings for different states!) ... the customers"): the cab as a solid thing at 32 headings, a customer as one of four people
# hailing in a coat of their color, and, while riding, their badge on the cab's roof. The pictures are devtools/make_taxi_things.py's.
#
# THE STATES ARE THE OLD ONES: yellow for a cab; round it white when selected, green when it has a customer, red when it is blocked; red
# creeping over it from the back as its tank empties; green all over while it fills, dark when it has run dry. agent.gd still drives the
# old sprites (its Head and the marks under it), whose pixels are hidden: this reads them every frame.

const UNSEEN: GDScript = preload("res://scripts/unseen.gd")
const SKIN: Shader = preload("res://taxi/scripts/board_art.gdshader")
const CAB: Texture2D = preload("res://taxi/art/board_cab.webp")
const PEOPLE: Texture2D = preload("res://taxi/art/board_people.webp")
const BADGE: Texture2D = preload("res://taxi/art/board_badge.webp")
const CAB_VIEW: float = 58.0            # a frame's side in the board's units, as rendered
const PEOPLE_VIEW: float = 43.0 * 1.55
const BADGE_VIEW: float = 32.0 * 1.22
const YELLOW: Color = Color(1.0, 0.74, 0.10)
const GROW_S: float = 0.18

var agent: Node2D = null
var head: AnimatedSprite2D = null
var _mat: ShaderMaterial = null
var _who: int = 0
var _phase: float = 0.0
var _born: float = 0.0                 # a customer comes in a moment, not in one frame
var _riding: float = 0.0               # 0 standing .. 1 a badge on a cab
var _marks: Array = []                 # [the old mark's sprite, its color]
var _gas: Sprite2D = null
var _light: Color = Color(1, 1, 1, 0)  # the state's light as it stands now (it comes and goes, never at once)
var _light2: Color = Color(1, 1, 1, 0)


func setup(a: Node2D) -> void:
	agent = a
	head = a.get_node("Head") as AnimatedSprite2D
	head.set_meta("own_art", true)          # MonsterArt leaves it alone
	_who = randi() % 4
	_phase = randf()
	z_as_relative = true
	z_index = head.z_index
	_gas = head.get_node("GasSprite") as Sprite2D
	for m: Array in [["Selected", Color(1, 1, 1, 0.95)], ["Blocked", Color(1.0, 0.10, 0.06, 1.0)], ["Assigned", Color(0.10, 0.92, 0.16, 1.0)], ["PassengerAssigned", Color(0.10, 0.92, 0.16, 1.0)]]:
		_marks.append([head.get_node(m[0]), m[1]])
	for ci: CanvasItem in [_gas, _marks[0][0], _marks[1][0], _marks[2][0], _marks[3][0]]:
		ci.self_modulate.a = 0.0
		UNSEEN.mute(ci)
	UNSEEN.mute(head)
	_mat = ShaderMaterial.new()
	_mat.shader = SKIN
	material = _mat
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if agent.is_taxi:
		_born = 1.0
	modulate.a = _born


func _process(delta: float) -> void:
	if agent == null or not is_visible_in_tree():
		return
	head.self_modulate.a = 0.0
	_born = minf(1.0, _born + delta / GROW_S)
	modulate.a = _born
	var on: Array = []
	for m: Array in _marks:
		if (m[0] as CanvasItem).visible:
			on.append(m[1])
	var k: float = minf(1.0, delta * 12.0)
	_light = _toward(_light, on[0] if on.size() > 0 else Color(_light.r, _light.g, _light.b, 0.0), k)
	_light2 = _toward(_light2, on[1] if on.size() > 1 else Color(_light2.r, _light2.g, _light2.b, 0.0), k)
	_riding = move_toward(_riding, 1.0 if not agent.is_taxi and agent.get_parent().get("is_taxi") == true else 0.0, delta / GROW_S)
	queue_redraw()


func _toward(from: Color, to: Color, k: float) -> Color:
	if from.a < 0.02:
		from = Color(to.r, to.g, to.b, 0.0)
	return from.lerp(to, k)


func _put(pic: Texture2D, columns: int, lines: int, frame: int, at: Vector2, side: float, col: Color) -> void:
	_mat.set_shader_parameter("frame", Vector4(float(frame % columns) / columns, float(frame / columns) / lines, 1.0 / columns, 1.0 / lines))
	draw_texture_rect(pic, Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side), false, col)


func _draw() -> void:
	if agent == null:
		return
	position = head.position
	_mat.set_shader_parameter("around", _light)
	_mat.set_shader_parameter("around2", _light2)
	if agent.is_taxi:
		# the heading's nearest picture, and the few degrees left over turned (so a turn runs smoothly through them)
		var a: float = fposmod(head.rotation, TAU)
		var n: int = roundi(a / TAU * 32.0) % 32
		var rest: float = wrapf(a - float(n) / 32.0 * TAU, -PI, PI)
		draw_set_transform(Vector2.ZERO, rest, Vector2.ONE)
		_mat.set_shader_parameter("way", Vector2.from_angle(float(n) / 32.0 * TAU))
		_mat.set_shader_parameter("empty", clampf(_gas.region_rect.size.x / float(_gas.texture.get_width()), 0.0, 1.0) if _gas.visible else 0.0)
		_mat.set_shader_parameter("dead", 1.0 if agent.out_of_gas else 0.0)
		var tint: Color = YELLOW * head.modulate
		tint.a = 1.0
		_put(CAB, 8, 4, n, Vector2.ZERO, CAB_VIEW, tint)
		return
	var hue: Color = Color(head.self_modulate.r, head.self_modulate.g, head.self_modulate.b, 1.0)
	if _riding > 0.5:
		# the badge stays upright however the cab stands; on the cab's roof, which is drawn a little up the board
		var lift: Vector2 = Vector2(0.0, -4.0) / maxf(agent.scale.y, 0.1)
		draw_set_transform(lift, -global_rotation, Vector2.ONE * lerpf(0.6, 1.0, _riding * 2.0 - 1.0))
		_put(BADGE, 1, 1, 0, Vector2.ZERO, BADGE_VIEW, hue)
	else:
		# waving, with a rest now and then
		var t: float = fposmod(Time.get_ticks_msec() * 0.001 + _phase * 4.0, 4.2)
		var f: int = int(fposmod(t * 12.0, 8.0)) if t < 2.0 else 0
		draw_set_transform(Vector2.ZERO, -global_rotation, Vector2.ONE * lerpf(1.0, 0.6, _riding * 2.0))
		_put(PEOPLE, 8, 4, _who * 8 + f, Vector2.ZERO, PEOPLE_VIEW, hue)
