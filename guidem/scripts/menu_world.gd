extends "res://scripts/scene_poster.gd"

# VALET'S OPENING POSTER (main.gd menu_backdrop()): A GRAND HOTEL AT NIGHT (2026-12-25; a house wall and a parking lot of plain solids
# before): floodlit, its windows lit, a red canopy over the door, and before it a drive running round a lit fountain. Guests' cars, each
# in its color, turn in from the road, go round, stop at the door for the valet, and leave; three stand in their bays. The fountain plays.
# THE WORLD IS A RAY-MARCHED PICTURE with its lamps apart (devtools/scenes/guidem.glsl; scripts/scene_poster.gd), the cars real
# 3-D bodies (scripts/scene_body.gd) that turn on their own axles, lit by the lamps they pass. Made up, never the board.

const TINTS: Array = [Color(0.92, 0.16, 0.12), Color(0.20, 0.50, 1.0), Color(1.0, 0.72, 0.10), Color(0.16, 0.78, 0.42), Color(0.72, 0.32, 0.95)]
const SPEED: float = 1.8
const EVERY: float = 5.6
const HUB: Vector2 = Vector2(0.0, -2.35)
const WAIT: float = 2.0

var _way: Array = []
var _s0: float = 0.0
var _cars: Array = []
var _parked: Array = []


func _scene() -> void:
	folder = "guidem"
	eye = Vector3(0.0, 6.2, 9.4)
	pitch = 0.5385
	near_by = 3.0
	colors = [Color(1.0, 0.78, 0.48), Color(0.20, 0.62, 1.0), Color(1.0, 0.68, 0.32), Color(1.0, 0.74, 0.42), Color(1.0, 0.70, 0.38)]
	haze = Color(0.30, 0.24, 0.40)
	haze_from = 20.0
	haze_far = 40.0
	sun = Vector3(-0.46, 0.72, 0.52)
	sun_light = Vector3(0.19, 0.23, 0.38)
	sky_light = Vector3(0.075, 0.085, 0.175)
	plan = Rect2(-9.0, -9.0, 18.0, 16.0)
	fill = Vector3(0.22, 0.21, 0.25)
	sun_least = 0.35
	horizon = 153.0
	foot = 760.0


func _more_setup() -> void:
	var pts: Array = [Vector2(11.0, 3.68), Vector2(1.9, 3.68), Vector2(0.38, 3.55), Vector2(0.36, 1.6), Vector2(0.75, 0.75)]
	for k in 15:                                           # round the fountain, the way traffic goes round
		var a: float = PI * 0.5 - 0.42 - float(k) / 14.0 * (TAU - 0.84)
		pts.append(HUB + Vector2(cos(a), sin(a)) * 3.10)
	pts.append_array([Vector2(-0.75, 0.75), Vector2(-0.36, 1.6), Vector2(-0.38, 3.55), Vector2(-1.9, 3.68), Vector2(-11.0, 3.68)])
	_way = eased(rounded(pts, 3), 26)
	_s0 = length_to(_way, HUB + Vector2(0.0, -3.05))
	for k in 5:
		_cars.append(new_body("car", TINTS[k]))
	for k in 3:
		_parked.append(new_body("car", [TINTS[0], TINTS[1], TINTS[2]][k]))


func _live(_delta: float) -> void:
	for k in 5:
		var u: float = fmod(t + 11.5 + EVERY * float(k), EVERY * 5.0)
		var s: float = with_stop(u, SPEED, _s0, 1.6, WAIT)
		var push: float = (with_stop(u + 0.1, SPEED, _s0, 1.6, WAIT) + with_stop(maxf(u - 0.1, 0.0), SPEED, _s0, 1.6, WAIT) - 2.0 * s) / 0.01 if u > 0.1 else 0.0
		_cars[k].drive(_way, s, 1.0, 1.0, push)
		beam(_cars[k], 3.2, 5.0)
	for k in 3:
		_parked[k].place(Vector3(5.95, 0.0, -4.05 + 1.55 * float(k)), PI, 1.0, 1.0, 0.0)
	lamp(1, 0.95 + 0.12 * sin(t * 0.9) + 0.05 * sin(t * 3.1))
	lamp(2, 0.95)
	lamp(4, 0.90 + 0.05 * sin(t * 0.5))


func _draw_under(d: Control) -> void:
	# THE FOUNTAIN'S WATER: drops thrown up from the top bowl and falling in arcs to the basin, twelve streams of them
	var hub: Vector3 = Vector3(HUB.x, 0.0, HUB.y)
	for j in 12:
		var a: float = TAU * float(j) / 12.0
		var out: Vector3 = Vector3(cos(a), 0.0, sin(a))
		var was: Vector2 = Vector2.ZERO
		for k in 9:
			var q: float = float(k) / 8.0
			var c: Vector2 = at(hub + out * (0.08 + 0.80 * q) + Vector3(0.0, 1.42 + 1.05 * q - 2.12 * q * q, 0.0))
			if k > 0:
				var flow: float = 0.55 + 0.45 * sin((q * 9.0 - t * 7.0) + float(j) * 1.7)
				d.draw_line(was, c, Color(0.55, 0.85, 1.0, (0.10 + 0.34 * flow) * (1.0 - 0.45 * q)), unit_at(hub) * (0.018 + 0.016 * q), true)
			was = c
		var fall: Vector3 = hub + out * 0.88 + Vector3(0.0, 0.33, 0.0)
		pool_at(d, fall, 0.12 + 0.05 * sin(t * 6.0 + float(j) * 2.0), Color(0.75, 0.95, 1.0, 0.45))
	soft_at(d, at(hub + Vector3(0.0, 1.55, 0.0)), unit_at(hub) * (0.42 + 0.03 * sin(t * 5.0)), Color(0.6, 0.9, 1.0, 0.45))


func _draw_over(d: Control) -> void:
	# the name over the canopy, in lit gold letters
	var p: Vector3 = Vector3(0.0, 1.80, -6.35)
	soft_at(d, at(p), unit_at(p) * 1.3, Color(1.0, 0.70, 0.30, 0.20))
	sign_at(d, p, "VALET", 0.30, 0.0, Color(1.0, 0.90, 0.62), 10, Color(0.30, 0.08, 0.04))


func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Valet", "Help your players reach their targets", Color(1.0, 0.88, 0.60), Color(0.12, 0.06, 0.04),
		Color(1.0, 0.75, 0.45, 0.22))


# the board's painted ground compiles its shader with the poster, on the first opening
const ROAD_GROUND: GDScript = preload("res://scripts/road_ground.gd")

func warm_extra() -> Node:
	return ROAD_GROUND.warmer([ROAD_GROUND.HOTEL])
