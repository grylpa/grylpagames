extends "res://scripts/scene_poster.gd"

# DISPATCH'S OPENING POSTER (main.gd menu_backdrop()): A VALLEY TOWN AT DUSK (2026-12-25; a brick warehouse front by day before, plain
# beside Mind Palace's palace: "surely you can do similar improvements for other posters ... dispatch comes to mind", the author). A road winds
# up the valley to the pass, lamps along it, windows lit; by it three depots, 1, 2 and 3, each in its color. The game's delivery truck
# drives up it, three carts behind, a parcel in a depot's color on each: at depot 1 the last cart peels off, up the driveway and in, and
# the depot's lamps come up bright; then 2, then 3; the truck goes on over the pass into the sunset and the next one comes.
# THE WORLD IS A RAY-MARCHED PICTURE with its lamps apart (devtools/scenes/deliverem.glsl; scripts/scene_poster.gd); the trucks and
# carts are real 3-D bodies (scripts/scene_body.gd), gone behind trees and houses as they pass. TWO TRAINS, half a round apart: with one, the road lay empty
# from the pass until it came up from below again ("there's a pause after the car goes to the top", the author). Made up, never the board.

const TINTS: Array = [Color(0.95, 0.20, 0.14), Color(0.22, 0.46, 1.0), Color(1.0, 0.72, 0.10)]      # depots 1, 2, 3 (near to far)
const DEPOTS: Array = [Vector3(-2.75, 0.30, -1.3), Vector3(2.85, -0.30, -7.0), Vector3(-2.75, 0.30, -12.7)]     # x, turn, z, as in the scene
const FROM_Z: float = 8.6
const SPEED: float = 1.8
const GAP: float = 1.02
const LANE: float = 0.26

var _road: Array = []
var _ways: Array = []                 # a depot's whole way: the road to its driveway, then in at its door
var _turn_at: PackedFloat32Array = PackedFloat32Array()     # how far along each leaves the road
var _trucks: Array = []
var _carts: Array = []                # of each train; k = 0 the last cart, for depot 1
var _cycle: float = 1.0
var _u: Array = [0.0, 0.0]


func _scene() -> void:
	folder = "deliverem"
	eye = Vector3(0.0, 6.0, 9.0)
	pitch = 0.5585
	focal = 600.0
	near_by = 4.0
	colors = [Color(1.0, 0.68, 0.16), Color(0.25, 0.50, 1.0), Color(1.0, 0.30, 0.20), Color(1.0, 0.74, 0.42), Color(1.0, 0.62, 0.26)]
	haze = Color(0.80, 0.55, 0.38)
	haze_from = 11.0
	haze_far = 17.0
	sun = Vector3(-0.64, 0.33, -0.694)
	sun_light = Vector3(1.1, 0.46, 0.22)
	sky_light = Vector3(0.145, 0.185, 0.4)
	plan = Rect2(-7.0, -26.0, 14.0, 35.0)
	fill = Vector3(0.42, 0.35, 0.36)
	sun_least = 0.6
	horizon = 215.0
	foot = 690.0


static func _road_x(z: float) -> float:
	return 2.6 * sin(0.55 * z + 2.01) * smoothstep(-24.0, -15.0, z) * (1.0 - 0.45 * smoothstep(1.0, 8.0, z))


func _more_setup() -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	var z: float = FROM_Z
	while z > -30.0:
		var s: float = (_road_x(z - 0.05) - _road_x(z + 0.05)) / 0.1
		var side: Vector2 = Vector2(1.0, s).normalized()          # to the right of the way up
		pts.append(Vector2(_road_x(z), z) + side * LANE)
		z -= 0.15
	_road = way(pts)
	for d: Vector3 in DEPOTS:
		var w: PackedVector2Array = PackedVector2Array()
		# (it leaves where the road swings past the depot's door, already pointing its way, and stops inside short of the back wall)
		var joins: float = d.z + 5.3
		for p: Vector2 in pts:
			if p.y > joins:
				w.append(p)
		_turn_at.append((way(w)[1] as PackedFloat32Array)[-1])
		var a: Vector2 = w[-1]
		var on: Vector2 = (a - w[-3]).normalized()
		var out: Vector2 = Vector2(0.0, 1.0).rotated(-d.y)          # out of its door
		var c: Vector2 = Vector2(d.x, d.z) + out * 1.0
		for k in range(1, 41):
			w.append(a.bezier_interpolate(a + on * 1.5, c + out * 1.7, c, float(k) / 40.0))
		w.append(Vector2(d.x, d.z) + out * 0.55)
		w.append(Vector2(d.x, d.z) + out * 0.11)
		_ways.append(way(w))
	var last: float = _road[1][-1]
	_cycle = (last + 1.0) / SPEED
	for n in 2:
		_trucks.append(new_body("truck", Color(0.16, 0.62, 0.52)))
		_carts.append([])
		for k in 3:
			_carts[n].append(new_body("cart", TINTS[k]))


func _live(_delta: float) -> void:
	var end: float = _road[1][-1]
	var lit: Array = [0.0, 0.0, 0.0]
	for n in 2:
		var u: float = fmod(t * SPEED + 4.4 + 0.5 * _cycle * SPEED * float(n), _cycle * SPEED)
		_u[n] = u
		_trucks[n].drive(_road, u, 1.0, 1.0 - smoothstep(end - 5.0, end - 1.0, u))
		beam(_trucks[n], 4.5, 6.0)
		for k in 3:
			var s: float = u - GAP * float(3 - k)
			var w: Array = _ways[k]
			var full: float = w[1][-1]
			var into: float = s - full + 3.2
			# (rolling to a stop, not stopped dead; it stands in its lit bay a good while before it is taken in)
			var left: float = full - s
			_carts[n][k].drive(w, s if left > 0.8 else full - 0.8 * exp((left - 0.8) / 0.8), 0.98, 1.0 - smoothstep(full + 5.0, full + 7.0, s))
			# the depot's lamps: half up while it waits, bright as its cart comes in, settling as the truck goes over the pass
			lit[k] = maxf(lit[k], 0.75 * smoothstep(0.6, 3.4, into) * (1.0 - smoothstep(end - 4.0, end + 0.5, u)) + 0.35 * smoothstep(1.6, 3.2, into) * (1.0 - smoothstep(3.2, 6.0, into)))
	for k in 3:
		lamp(2 - k, 0.62 + lit[k])
	lamp(3, 0.95 + 0.05 * sin(t * 0.7))
	lamp(4, 0.92 + 0.08 * sin(t * 0.43 + 1.0))


func _draw_over(d: Control) -> void:
	# the numbers on the signs, and a sheen round each as its parcel comes home
	for k in 3:
		var e: Vector3 = DEPOTS[k]
		var fwd: Vector2 = Vector2(0.0, 1.0).rotated(-e.y)
		var p: Vector3 = Vector3(e.x + fwd.x * 1.02, 1.30, e.z + fwd.y * 1.02)
		var c: Vector2 = at(p)
		var u: float = unit_at(p)
		var flash: float = 0.0
		for n in 2:
			var into: float = _u[n] - GAP * float(3 - k) - (_ways[k][1] as PackedFloat32Array)[-1] + 3.0
			flash = maxf(flash, smoothstep(2.4, 3.4, into) * (1.0 - smoothstep(3.4, 5.6, into)))
		if flash > 0.01:
			soft_at(d, c, u * (0.7 + 0.9 * flash), Color(TINTS[k] as Color, 0.55 * flash))
		sign_at(d, p, str(k + 1), 0.44, e.y, (TINTS[k] as Color).darkened(0.62))


func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Dispatch", "Remember the delivery order", Color(1.0, 0.88, 0.60), Color(0.16, 0.08, 0.10),
		Color(1.0, 0.7, 0.4, 0.22))


# the board's painted ground compiles its shader with the poster, on the first opening
const ROAD_GROUND: GDScript = preload("res://scripts/road_ground.gd")

func warm_extra() -> Node:
	return ROAD_GROUND.warmer([ROAD_GROUND.TOWN])
