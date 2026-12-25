extends Node2D
# A DISH OF THE ENAMEL SET (enamel.gdshader): the tray the dots are painted on, and a saucer for each letter. Drawn once whenever its size or color
# changes; a Node2D, so it can be pressed down and let up smoothly. Load by path.

const ENAMEL: Shader = preload("res://polkadots/scripts/enamel.gdshader")
const MARGIN: float = 40.0

var size: Vector2 = Vector2.ZERO
var _once: DrawnOnce = null
var _mat: ShaderMaterial = null
var _tw: Tween = null


func _init() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = ENAMEL
	_mat.set_shader_parameter("margin_", MARGIN)
	_once = DrawnOnce.make(func(d: Control) -> void: d.draw_rect(d.get_meta("area"), Color.WHITE))
	_once.inner_material = _mat
	_once.fine = false
	add_child(_once)


# `middle`: where its middle stands; `corner`: its corners' radius (half its side for a round one)
func lay(middle: Vector2, dish: Vector2, corner: float, rim: float, wall: float, hue: Color, seed_: float) -> void:
	position = middle
	size = dish
	for p: Array in [["size", dish], ["round_", corner], ["rim", rim], ["wall", wall], ["hue", Vector3(hue.r, hue.g, hue.b)], ["seed", seed_]]:
		_mat.set_shader_parameter(p[0], p[1])
	var r: Rect2 = Rect2(-dish * 0.5, dish).grow(MARGIN)
	_once.size = r.size
	_once.area = r
	_once.queue_redraw()


func press(down: bool) -> void:
	if _tw != null:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(self, "scale", Vector2.ONE * (0.95 if down else 1.0), 0.07 if down else 0.16).set_trans(Tween.TRANS_SINE)
