extends "res://scripts/scene_poster.gd"

# LIGHTHOUSE'S OPENING POSTER (main.gd menu_backdrop()): A LIGHTHOUSE ON ITS ROCK BY MOONLIGHT (2026-12-25; drawn shape by shape before): a
# red and white tower, the keeper's cottage with its windows lit, steps down to a landing with a lantern, foam round the rocks, the moon's
# path on the sea. Two beams turn over it IN TRUE 3-D (menu_beams.gdshader): long and level side-on, short and wide as they swing toward
# us, hidden where the tower stands before them, their light sweeping the water. A small sailing boat crosses behind the island, its
# lantern lit. THE WORLD IS A RAY-MARCHED PICTURE (devtools/scenes/lighthouse.glsl; scripts/scene_poster.gd). Made up, never the board.

const TURN: float = 0.62                                   # radians a second
const LAMP: Vector3 = Vector3(0.55, 5.61, -0.6)
const MOON: Vector2 = Vector2(-0.215, 0.172)

var _sweep: Control = null
var _boats: Array = []


func _scene() -> void:
	folder = "lighthouse"
	eye = Vector3(0.0, 2.7, 14.0)
	pitch = 0.020
	focal = 1200.0
	near_by = 7.0
	colors = [Color(1.0, 0.66, 0.30), Color(1.0, 0.86, 0.55), Color(0.62, 0.76, 1.0)]
	haze = Color(0.24, 0.31, 0.43)
	haze_from = 16.0
	haze_far = 60.0
	sun = Vector3(-0.62, 0.52, 0.3)
	sun_light = Vector3(0.24, 0.31, 0.47)
	sky_light = Vector3(0.04, 0.058, 0.115)
	plan = Rect2(-9.0, -20.0, 18.0, 28.0)
	fill = Vector3(0.12, 0.15, 0.22)
	sun_least = 0.35
	horizon = 235.0
	foot = 905.0


func _more_setup() -> void:
	for k in 3:
		_boats.append(new_body("boat"))
	_sweep = veiled(func(d: Control) -> void: d.draw_rect(Rect2(Vector2.ZERO, Vector2(MainGlobals.full_screen_size)), Color.WHITE), preload("res://lighthouse/scripts/menu_beams.gdshader"))
	var m: ShaderMaterial = _sweep.material
	m.set_shader_parameter("pic", pic)
	m.set_shader_parameter("eye", eye)
	m.set_shader_parameter("pitch", pitch)
	m.set_shader_parameter("focal", focal)
	m.set_shader_parameter("near_by", near_by)
	m.set_shader_parameter("lamp", LAMP)
	m.set_shader_parameter("moon", MOON)


func _laid_out() -> void:
	_sweep.queue_redraw()


func _live(_delta: float) -> void:
	var m: ShaderMaterial = _sweep.material
	m.set_shader_parameter("turn", t * TURN)
	m.set_shader_parameter("t", t)
	# boats crossing behind the island one way and the other, one far out: there is always one in sight
	for k in 3:
		var wide: float = [8.0, 26.0, 11.0][k]
		var z: float = [-7.0, -44.0, -15.0][k]
		var u: float = fmod(t * float([0.034, 0.013, 0.034][k]) + float([0.30, 0.62, 0.80][k]), 1.0)
		var x: float = lerpf(-wide, wide, u) * (1.0 if k == 0 else -1.0)
		var b: RefCounted = _boats[k]
		b.place(Vector3(x, 0.0, z), 0.10 if k == 0 else PI - 0.2, float([2.1, 3.4, 2.3][k]), 1.0)
		# riding the swell: rolling, pitching, rising
		b.node.transform = b.node.transform * Transform3D(Basis(Vector3.RIGHT, 0.09 + 0.045 * sin(t * 0.9 + float(k) * 2.0)) * Basis(Vector3.BACK, 0.040 * sin(t * 1.15 + float(k))), Vector3(0.0, 0.010 * sin(t * 0.9 + float(k) * 3.0) - 0.004, 0.0))
	lamp(0, 0.95 + 0.05 * sin(t * 4.7) * sin(t * 1.9))
	lamp(1, 0.75 + 0.55 * _facing())
	lamp(2, 0.80)


# how squarely a beam looks at us now
func _facing() -> float:
	var to: Vector3 = (eye - LAMP) * Vector3(1.0, 0.0, 1.0)
	return pow(absf(to.normalized().dot(Vector3(cos(t * TURN), 0.0, sin(t * TURN)))), 60.0)


func _draw_over(d: Control) -> void:
	# the lamp itself, and the glare as a beam sweeps across us
	var p: Vector2 = at(LAMP)
	var f: float = _facing()
	soft_at(d, p, (46.0 + 30.0 * f) * _s, Color(1.0, 0.92, 0.70, 0.75))
	soft_at(d, p, (120.0 + 330.0 * f) * _s, Color(1.0, 0.86, 0.56, 0.30 + 0.38 * f))


func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Lighthouse", "Sail through the night by the lighthouse's beam", Color(1.0, 0.93, 0.70), Color(0.03, 0.05, 0.12),
		Color(1.0, 0.85, 0.5, 0.25))
