extends "res://scripts/scene_poster.gd"

# HEADLIGHTS' OPENING POSTER (main.gd menu_backdrop()): A MOUNTAIN ROAD AT NIGHT (2026-12-25): it comes down through a pine forest under a cold moon in
# three hairpin bends, a cabin by it with its windows lit, and the only light that counts is the delivery trucks' own. THE ROAD RUNS ACROSS THE PICTURE:
# coming straight down toward us, as it did first, the truck was most of its time behind the menu's buttons. Two trucks, half a round apart, three parcels each.
# Their headlamps are worked out LIVE on the road, the trunks and the needles they fall on, trees throwing their shadows (scene_poster.gdshader
# `headlamps`): baked at nine places and faded from one to the next, patches of road lit up "unrelated to anything" (the author).
# THE WORLD IS A RAY-MARCHED PICTURE (devtools/scenes/delemfp.glsl; scripts/scene_poster.gd); trucks and carts are real 3-D (scripts/scene_body.gd). Made
# up, never the board.

const TINTS: Array = [Color(0.95, 0.20, 0.14), Color(0.22, 0.46, 1.0), Color(1.0, 0.72, 0.10)]
const SPEED: float = 1.75
const BIG: float = 1.22
const GAP: float = 1.02 * BIG
const LANE: float = 0.29

var _road: Array = []
var _trucks: Array = []
var _carts: Array = []
var _cycle: float = 1.0


func _scene() -> void:
	folder = "delemfp"
	eye = Vector3(0.0, 7.5, 8.0)
	pitch = 0.6200
	near_by = 3.0
	colors = [Color(1.0, 0.60, 0.24)]
	haze = Color(0.16, 0.21, 0.31)
	haze_from = 13.0
	haze_far = 30.0
	sun = Vector3(0.58, 0.52, -0.62)
	sun_light = Vector3(0.26, 0.34, 0.52)
	sky_light = Vector3(0.070, 0.095, 0.180)
	plan = Rect2(-11.0, -15.0, 22.0, 21.0)
	fill = Vector3(0.26, 0.29, 0.36)
	sun_least = 0.35
	horizon = 60.0
	foot = 865.0


# the scene bends the ground before it lays the road (its `bent`); this finds the spot that is bent to q
static func _unbent(q: Vector2) -> Vector2:
	var p: Vector2 = q
	for _k in 12:
		p = q - Vector2(0.30 * sin(p.y * 0.55 + 1.0), 0.40 * sin(p.x * 0.42 + 0.5))
	return p


func _more_setup() -> void:
	# the middle of the road, as in the scene (`road`), then the lane to the right of it
	var mid: PackedVector2Array = PackedVector2Array()
	for k in 74:
		mid.append(Vector2(lerpf(18.0, -3.4, float(k) / 74.0), -12.0))
	for k in 30:
		mid.append(Vector2(-3.4, -9.6) + Vector2(0.0, -2.4).rotated(-PI * float(k) / 30.0))
	for k in 24:
		mid.append(Vector2(lerpf(-3.4, 2.9, float(k) / 24.0), -7.2))
	for k in 30:
		mid.append(Vector2(2.9, -4.7) + Vector2(0.0, -2.5).rotated(PI * float(k) / 30.0))
	for k in 16:
		mid.append(Vector2(lerpf(2.9, -1.6, float(k) / 16.0), -2.2))
	for k in 30:
		mid.append(Vector2(-1.6, 0.2) + Vector2(0.0, -2.4).rotated(-PI * float(k) / 30.0))
	for k in 50:
		mid.append(Vector2(lerpf(-1.6, 13.0, float(k) / 49.0), 2.6))
	for k in mid.size():
		mid[k] = _unbent(mid[k])
	var pts: PackedVector2Array = PackedVector2Array()
	for k in range(1, mid.size() - 1):
		var d: Vector2 = (mid[k + 1] - mid[k - 1]).normalized()
		pts.append(mid[k] + Vector2(-d.y, d.x) * LANE)
	_road = way(pts)
	_cycle = _road[1][-1] + GAP * 3.0 + 1.0
	for n in 2:
		_trucks.append(new_body("truck", [Color(0.90, 0.30, 0.22), Color(0.24, 0.62, 0.86)][n]))
		_carts.append([])
		for k in 3:
			_carts[n].append(new_body("cart", TINTS[(k + n) % 3]))


func _live(_delta: float) -> void:
	var end: float = _road[1][-1]
	for n in 2:
		var u: float = fmod(t * SPEED + 23.0 + 0.5 * _cycle * float(n), _cycle)
		_trucks[n].drive(_road, u, BIG, 1.0 if u > 1.0 and u < end - 0.8 else 0.0)
		beam(_trucks[n], 15.0, 9.5)
		for k in 3:
			var s: float = u - GAP * float(k + 1)
			_carts[n][k].drive(_road, s, BIG, 1.0 if s > 1.0 and s < end - 0.8 else 0.0)
	lamp(0, 0.92 + 0.08 * sin(t * 6.1) * sin(t * 2.3))
	(_pic.material as ShaderMaterial).set_shader_parameter("mist", 0.55)


func _draw_over(d: Control) -> void:
	# the headlamps themselves, blinding as they face us
	for n in 2:
		var b: RefCounted = _trucks[n]
		if b.seen < 0.5:
			continue
		var fwd: Vector3 = Vector3(cos(b.yaw), 0.0, -sin(b.yaw))
		var side: Vector3 = Vector3(-fwd.z, 0.0, fwd.x)
		var to_us: float = smoothstep(0.05, 0.75, fwd.dot(((eye - b.p) * Vector3(1.0, 0.0, 1.0)).normalized()))
		if to_us < 0.01 or hidden_at(b.p + fwd * 0.5 + Vector3(0.0, 0.33, 0.0)):
			continue
		for e in [-1.0, 1.0]:
			var p: Vector3 = b.p + (fwd * 0.45 + side * 0.15 * float(e) + Vector3(0.0, 0.272, 0.0)) * BIG
			soft_at(d, at(p), unit_at(p) * 0.60, Color(1.0, 0.90, 0.68, 0.50 * to_us))
			soft_at(d, at(p), unit_at(p) * 0.15, Color(1.0, 0.98, 0.92, 0.90 * to_us))


func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Headlights", "Deliver packets in order while zoomed in", Color(1.0, 0.92, 0.70), Color(0.04, 0.06, 0.12),
		Color(1.0, 0.9, 0.6, 0.18))


# the board's painted ground compiles its shader with the poster, on the first opening
const ROAD_GROUND: GDScript = preload("res://scripts/road_ground.gd")

func warm_extra() -> Node:
	return ROAD_GROUND.warmer([ROAD_GROUND.COUNTRY])
