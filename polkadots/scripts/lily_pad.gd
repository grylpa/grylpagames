extends Node2D
# A LILY PAD WITH A CHOICE ON IT (2026-12-28; an enameled saucer before, the author: "the selections can be things that belong to the scene - big leaves"): a ray-marched leaf
# (devtools/make_answer_buttons.py, art/answers/lily_<a|b|c>) that rides the pond's swell, dips under a finger and sends a ring over the water. Load by path.

const LEAVES: Array = [preload("res://art/answers/lily_a.webp"), preload("res://art/answers/lily_b.webp"), preload("res://art/answers/lily_c.webp")]
const RING_S: float = 1.5
const GOOD: Color = Color(0.36, 0.95, 0.46)
const BAD: Color = Color(1.0, 0.36, 0.28)

var across: float = 100.0
var _leaf: Sprite2D = null
var _home: Vector2 = Vector2.ZERO
var _late: float = 0.0
var _t: float = 0.0
var _ring: float = RING_S               # seconds since the last touch
var _dip: float = 0.0
var _tw: Tween = null
var _lit: float = 0.0                   # how strongly its verdict shows
var _tone: Color = Color.WHITE
var _seal: Node2D = null                # a check or a cross on its edge
var _seal_tw: Tween = null


func _init() -> void:
	_leaf = Sprite2D.new()
	_leaf.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_leaf)


# `middle`: where it floats; `wide`: its button's side; `which`: the leaf, and its own time in the swell
func lay(middle: Vector2, wide: float, which: int) -> void:
	_home = middle
	across = wide
	_late = float(which) * 1.7
	_leaf.texture = LEAVES[which % LEAVES.size()]
	_leaf.scale = Vector2.ONE * wide * 1.06 / float(_leaf.texture.get_width())
	queue_redraw()
	_process(0.0)


func press(down: bool) -> void:
	if _tw != null:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(self, "_dip", 1.0 if down else 0.0, 0.07 if down else 0.30).set_trans(Tween.TRANS_SINE)
	if down:
		_ring = 0.0


# what became of it: 1 right, -1 wrong, 0 nothing (a new round). A ring of light in the water round the leaf, and a check or a cross on its edge.
func verdict(what: int) -> void:
	if _seal_tw != null:
		_seal_tw.kill()
	if what == 0 and _lit <= 0.0:
		return
	if _seal == null:
		_seal = Node2D.new()
		_seal.z_index = 1
		_seal.draw.connect(_draw_seal)
		add_child(_seal)
	if what != 0:
		_tone = GOOD if what > 0 else BAD
		_seal.position = Vector2(0.36, -0.36) * across
		_seal.queue_redraw()
	_seal_tw = create_tween()
	_seal_tw.tween_method(func(a: float) -> void:
		_lit = a
		_seal.modulate.a = a
		_seal.scale = Vector2.ONE * (0.6 + 0.4 * a)
		queue_redraw(), _lit, 1.0 if what != 0 else 0.0, 0.16 if what != 0 else 0.22)


func _draw_seal() -> void:
	var r: float = across * 0.155
	_seal.draw_circle(Vector2(1.0, 3.0), r + 2.5, Color(0, 0, 0, 0.35), true, -1.0, true)
	_seal.draw_circle(Vector2.ZERO, r + 2.0, Color(1.0, 0.97, 0.88), true, -1.0, true)
	_seal.draw_circle(Vector2.ZERO, r - 1.0, _tone.darkened(0.30), true, -1.0, true)
	_seal.draw_circle(-Vector2(0.14, 0.18) * r, r * 0.72, _tone.darkened(0.12), true, -1.0, true)
	var w: float = r * 0.24
	var lines: Array = [[Vector2(-0.42, 0.03), Vector2(-0.11, 0.34)], [Vector2(-0.11, 0.34), Vector2(0.46, -0.33)]] if _tone == GOOD \
			else [[Vector2(-0.33, -0.33), Vector2(0.33, 0.33)], [Vector2(0.33, -0.33), Vector2(-0.33, 0.33)]]
	for ln: Array in lines:
		var a: Vector2 = (ln[0] as Vector2) * r
		var b: Vector2 = (ln[1] as Vector2) * r
		_seal.draw_line(a, b, Color.WHITE, w, true)
		_seal.draw_circle(a, w * 0.5, Color.WHITE, true, -1.0, true)
		_seal.draw_circle(b, w * 0.5, Color.WHITE, true, -1.0, true)


func _process(delta: float) -> void:
	if not is_visible_in_tree() and delta > 0.0:
		return
	_t += delta
	position = _home + Vector2(1.6 * sin(_t * 0.53 + _late), 2.2 * sin(_t * 0.87 + _late * 1.3) + 5.0 * _dip)
	rotation = 0.014 * sin(_t * 0.61 + _late * 2.0)
	scale = Vector2.ONE * (1.0 - 0.05 * _dip)
	if _ring < RING_S:
		_ring += delta
		queue_redraw()


func _draw() -> void:
	# its shade on the water, and the thread of moonlight where the water meets the leaf
	var w: float = across * 0.5
	draw_set_transform(Vector2(0.0, across * 0.075), 0.0, Vector2(1.0, 0.80))
	for k in 6:
		draw_circle(Vector2.ZERO, w * (1.16 - 0.035 * float(k)), Color(0.0, 0.012, 0.030, 0.13), true, -1.0, true)
	draw_arc(Vector2.ZERO, w * 1.04, 0.15 * PI, 0.85 * PI, 40, Color(0.62, 0.78, 1.0, 0.20), 2.0, true)
	if _lit > 0.0:
		for k in 9:
			draw_arc(Vector2.ZERO, w * (1.03 + 0.030 * float(k)), 0.0, TAU, 72, Color(_tone, 0.62 * _lit * pow(1.0 - float(k) / 9.0, 1.6)), w * 0.045, true)
	if _ring < RING_S:
		var u: float = _ring / RING_S
		for k in 3:
			var v: float = u * 1.25 - float(k) * 0.14
			if v > 0.0 and v < 1.0:
				draw_arc(Vector2.ZERO, w * (1.0 + 0.75 * v), 0.0, TAU, 64, Color(0.72, 0.86, 1.0, 0.50 * (1.0 - v) * (1.0 - v)), 3.0 - 1.5 * v, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
