extends "res://scripts/scene_poster.gd"

# THE OPENING POSTER (main.gd menu_backdrop()): THE WEIGH-HOUSE AT NIGHT, ITS BIG BRASS BALANCE NEVER AT REST (2026-12-28; the same scene drawn flat before).
# One colorful cast weight with a single letter on each pan (the author: like the chooser tile): the beam tips to the heavier one, and as it settles
# the two weights MORPH into another pair, heavier on the other side, and it swings over -- no pause anywhere in the loop.
# THE ROOM IS A RAY-MARCHED PICTURE with its lamps apart (devtools/scenes/tipscales.glsl; scripts/scene_poster.gd): the gas globes and the candle burn, and the
# moon's shaft dims as a cloud goes over. EVERYTHING THAT MOVES IS A RAY-MARCHED PICTURE OF ITS OWN (`make_scene.py tipscales parts`): the beam with its
# needle turns about its knife-edge, and what hangs from its ends -- bowl, chains, weight -- hangs upright and is carried along.
# MADE UP, NEVER THE BOARD: the menu also opens mid-game, so nothing here comes from the puzzle in play.

# THE PAIRS the pans hold in turn: the left weight, the right one. The heavier is the larger, and it alternates: an even pair is heavier on the RIGHT (the
# beam's angle positive), an odd one on the left.
const PAIRS: Array = [["a", "b"], ["c", "d"], ["e", "a"], ["b", "c"]]
const CYCLE: float = 4.0                 # one pair's time: the morph, the swing over, the settling -- then the next pair
const MORPH: float = 0.9                 # the weights change over the cycle's first MORPH seconds, as the beam starts over
const LIGHT_SCALE: float = 0.76          # the lighter weight, against the heavier
const REST: float = 0.13                 # how far it tips
const PIVOT: Vector3 = Vector3(0.0, 5.55, 0.0)
const ARM: float = 2.22
const HANG: float = 3.62
const BRASS: Color = Color(0.86, 0.66, 0.36)          # (made with nothing over them, the bowls came out pale)
# where each part lies in the picture (make_scene.py prints it)
const PARTS: Dictionary = {
	"beam": Rect2(402.67, 256.00, 435.33, 120.00),
	"weight_b": Rect2(554.67, 525.33, 138.00, 166.00),
	"head": Rect2(602.67, 330.67, 34.00, 93.33),
	"bowl_l": Rect2(309.33, 666.67, 218.00, 52.67),
	"back_l": Rect2(405.33, 354.67, 40.67, 322.00),
	"front_l": Rect2(312.00, 381.33, 195.33, 315.33),
	"bowl_r": Rect2(712.00, 666.67, 219.33, 52.67),
	"back_r": Rect2(794.67, 354.67, 40.00, 322.00),
	"front_r": Rect2(733.33, 381.33, 194.00, 315.33),
	"weight_a": Rect2(554.67, 525.33, 138.00, 166.00),
	"weight_c": Rect2(554.67, 525.33, 138.00, 166.00),
	"weight_d": Rect2(554.67, 525.33, 138.00, 166.00),
	"weight_e": Rect2(554.67, 525.33, 138.00, 166.00),
}

var _tex: Dictionary = {}
var _parts: Control = null
var _shade: Control = null
var _sky: Control = null


func _scene() -> void:
	folder = "tipscales"
	pic = Vector2(1240.0, 1240.0)
	eye = Vector3(0.0, 3.45, 10.6)
	pitch = 0.075
	focal = 960.0
	near_by = 5.0
	colors = [Color(1.0, 0.70, 0.36), Color(1.0, 0.58, 0.22), Color(0.42, 0.60, 1.0)]
	horizon = 222.0
	foot = 905.0


func _more_setup() -> void:
	for n: String in PARTS:
		_tex[n] = load("res://tipscales/art/part_%s.webp" % n)
	_sky = veiled(_draw_sky)
	_shade = _layer(_draw_shade, false)
	_parts = _layer(_draw_parts, false)


func _live(_delta: float) -> void:
	lamp(0, 1.0 + 0.020 * sin(t * 3.1) + 0.014 * sin(t * 7.7 + 1.0))
	lamp(1, 1.0 + 0.10 * sin(t * 6.1) * sin(t * 2.3) + 0.07 * sin(t * 13.0 + 0.7))
	lamp(2, 1.0 - 0.45 * _over_moon())
	_sky.queue_redraw()
	_shade.queue_redraw()
	_parts.queue_redraw()


# --- the balance ------------------------------------------------------------------------------------------------------------------------

# NEVER AT REST, NEVER A JUMP: each cycle starts the beam over towards its new side as a damped spring that sets off with no jerk (zero speed at its
# start) -- added to what the cycles before it are still doing, so the motion runs on from one pair to the next
func _beam_angle(at_t: float) -> float:
	var n: int = floori(at_t / CYCLE)
	var a: float = _side(n - 3) * REST
	for k in range(n - 2, n + 1):
		a += (_side(k) - _side(k - 1)) * REST * _spring(at_t - float(k) * CYCLE)
	return a


func _side(k: int) -> float:
	return 1.0 if posmod(k, 2) == 0 else -1.0


# a damped spring's step from 0 to 1, starting at rest
func _spring(x: float) -> float:
	if x <= 0.0:
		return 0.0
	var z: float = 0.95
	var w: float = 2.5
	# eased in over its first 0.6 s, so it sets off with no kick (the spring alone starts at full acceleration)
	return (1.0 - exp(-z * x) * (cos(w * x) + (z / w) * sin(w * x))) * smoothstep(0.0, 0.6, x)


# the end of the beam a pan hangs from (side -1 the left one's)
func _hook(side: float, a: float) -> Vector3:
	return PIVOT + Vector3(side * ARM * cos(a), -side * ARM * sin(a), 0.0)


# how far what hangs there has swung out: a little, as the beam's end goes in and out and up and down
func _sway(side: float) -> float:
	var push: float = (_beam_angle(t) - _beam_angle(t - 0.35)) / 0.35
	return 0.030 * push * side + 0.006 * sin(t * 1.9 + side)


# pair i's weight on pan k: the heavier at full size
func _weight_scale(i: int, k: int) -> float:
	return 1.0 if (k == 1) == (i % 2 == 0) else LIGHT_SCALE


func _part(d: Control, part: String, tint: Color = Color.WHITE) -> void:
	var r: Rect2 = PARTS[part]
	d.draw_texture_rect(_tex[part], Rect2(_o + r.position * _s, r.size * _s), false, tint)


func _draw_parts(d: Control) -> void:
	var a: float = _beam_angle(t)
	for k in 2:
		var side: float = -1.0 if k == 0 else 1.0
		var end: String = "_l" if k == 0 else "_r"
		var hook0: Vector2 = at(_hook(side, 0.0))
		var hook: Vector3 = _hook(side, a)
		var hang: Transform2D = Transform2D(_sway(side), at(hook)) * Transform2D(0.0, -hook0)
		# the bowl's round seen a little more from above as it goes down
		var rim: Vector2 = at(_hook(side, 0.0) - Vector3(0.0, HANG, 0.0))
		var open_: float = (eye.y - hook.y + HANG) / (eye.y - PIVOT.y + HANG)
		d.draw_set_transform_matrix(hang * Transform2D(0.0, Vector2(1.0, open_), 0.0, rim) * Transform2D(0.0, -rim))
		_part(d, "bowl" + end, BRASS)
		d.draw_set_transform_matrix(hang)
		_part(d, "back" + end)
		_draw_weight(d, k, hang, rim)
		d.draw_set_transform_matrix(hang)
		_part(d, "front" + end)
	var pivot: Vector2 = at(PIVOT)
	d.draw_set_transform_matrix(Transform2D(a, pivot) * Transform2D(0.0, -pivot))
	_part(d, "beam")
	d.draw_set_transform_matrix(Transform2D.IDENTITY)
	_part(d, "head")


# THE WEIGHTS CHANGE: the last pair's weight stays under the new one, which comes up over it -- both at the size between theirs, scaled about the foot --
# so the weight is whole at every moment and only its color, its letter and its size change
func _draw_weight(d: Control, k: int, hang: Transform2D, rim: Vector2) -> void:
	var n: int = floori(t / CYCLE)
	var f: float = smoothstep(0.0, MORPH, t - float(n) * CYCLE)
	var cur: int = posmod(n, PAIRS.size())
	var prev: int = posmod(n - 1, PAIRS.size())
	var big: float = lerpf(_weight_scale(prev, k), _weight_scale(cur, k), f)
	# (they were made standing in the picture's middle)
	var foot_: Vector2 = at(PIVOT - Vector3(0.0, HANG - 0.05, 0.0))
	d.draw_set_transform_matrix(hang * Transform2D(0.0, Vector2(big, big), 0.0, rim - Vector2(0.0, 1.0) * _s) * Transform2D(0.0, -foot_))
	# its shade in the bowl
	d.draw_texture_rect(_soft, Rect2(foot_ - Vector2(104.0, 30.0) * _s, Vector2(208.0, 48.0) * _s), false, Color(0.03, 0.015, 0.01, 0.85))
	if f < 0.999:
		_part(d, "weight_" + str(PAIRS[prev][k]))
	_part(d, "weight_" + str(PAIRS[cur][k]), Color(1.0, 1.0, 1.0, f))


# --- light and shade -----------------------------------------------------------------------------------------------------------------------

func _dark(d: Control, p: Vector3, wide: float, deep: float, how: float) -> void:
	var c: Vector2 = at(p)
	var u: float = unit_at(p)
	d.draw_texture_rect(_soft, Rect2(c - Vector2(wide, deep) * u, Vector2(wide, deep) * 2.0 * u), false, Color(0.02, 0.01, 0.02, how))


# the shade of the pans on the counter's back edge and the shelf, away from the lamp, nearer and darker as they come down; and what each weight throws in its bowl's place
func _draw_shade(d: Control) -> void:
	var a: float = _beam_angle(t)
	for side: float in [-1.0, 1.0]:
		var p: Vector3 = _hook(side, a) - Vector3(0.0, HANG, 0.0)
		var low: float = clampf((2.45 - p.y) / 1.0, 0.0, 1.0)
		var q: Vector3 = Vector3(p.x + 0.55 * p.y, 0.02, -0.62 * p.y)
		_dark(d, q, 2.3, 0.62, 0.42 + 0.30 * low)
		_dark(d, Vector3(p.x + 0.25, 0.02, 0.10), 1.7, 0.42, 0.22 + 0.26 * low)


# --- the night outside -------------------------------------------------------------------------------------------------------------------

# a cloud goes over the moon now and then: how much of it is covered
func _over_moon() -> float:
	var far_: float = absf(wrapf(t * 9.0 - 90.0, -230.0, 230.0))
	return 1.0 - smoothstep(20.0, 95.0, far_)


func _draw_sky(d: Control) -> void:
	# (the glass only: the veil keeps it off the window's bars and all that stands in the room)
	var moon: Vector2 = _o + Vector2(557.0, 437.0) * _s
	for k in 3:
		var x: float = wrapf(t * 9.0 - 90.0 + 150.0 * float(k), -230.0, 230.0)
		var y: float = [0.0, 62.0, -48.0][k]
		var there: float = 1.0 - smoothstep(170.0, 228.0, absf(x))
		for j in 7:
			var q: Vector2 = Vector2(x + 22.0 * (float(j) - 3.0), y + 9.0 * sin(float(j) * 2.4 + float(k))) * _s
			var r: Vector2 = Vector2(46.0 + 18.0 * h01(j + 10 * k), 15.0 + 7.0 * h01(j + 50 + 10 * k)) * _s
			d.draw_texture_rect(_soft, Rect2(moon + q - r, r * 2.0), false, Color(0.30, 0.34, 0.52, 0.55 * there))
	# windows of the town going dark and lit again
	for k in 9:
		var on: float = smoothstep(-0.15, 0.15, sin(t * (0.23 + 0.09 * h01(k + 70)) + float(k) * 1.7))
		soft_at(d, _o + Vector2(545.0 + 150.0 * h01(k + 20), 590.0 + 90.0 * h01(k + 40)) * _s, 5.0 * _s, Color(1.0, 0.76, 0.36, 0.55 * on))


func _draw_over(d: Control) -> void:
	# the candle's glow in the air
	var c: Vector3 = Vector3(-3.02, 1.10, 0.55)
	soft_at(d, at(c), unit_at(c) * (0.95 + 0.05 * sin(t * 9.0)), Color(1.0, 0.62, 0.24, 0.10 + 0.02 * sin(t * 13.0)))


# (for devtools/probe_motion.gd) what moves, as boxes, and what stands in its way: [what, where, half its size, what it may touch]
func solids() -> Array:
	var a: float = _beam_angle(t)
	var out: Array = [["column", Transform3D(Basis.IDENTITY, Vector3(0.0, 2.6, 0.0)), Vector3(0.30, 2.6, 0.30), "column"], ["foot", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, 0.0)), Vector3(1.32, 0.2, 0.86), "column"],
		["candle", Transform3D(Basis.IDENTITY, Vector3(-3.02, 0.6, 0.55)), Vector3(0.20, 0.6, 0.20), "candle"]]
	for k in 2:
		out.append(["pan %d" % k, Transform3D(Basis.IDENTITY, _hook(-1.0 if k == 0 else 1.0, a) - Vector3(0.0, HANG, 0.0)), Vector3(1.12, 0.26, 1.12), ""])
	return out


func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Tip the Scales", "Weigh the crates with nothing but balance scales", Color(1.0, 0.84, 0.46), Color(0.16, 0.09, 0.03), Color(1.0, 0.72, 0.30, 0.22))
