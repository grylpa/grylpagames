extends "res://scripts/scene_poster.gd"

# TAXI'S OPENING POSTER (main.gd menu_backdrop()): A BIG CITY'S AVENUE AFTER RAIN, BY NIGHT (2026-12-25; drawn shape by shape before),
# windows and neon lit, every lamp in the wet street, and on the right YOUR STATION: a canopy with checkered trim and a lit TAXI sign, pumps,
# a booth, people waiting. Cabs come up the avenue, turn in, take someone aboard and are away into the city; others come down it.
# THE WORLD IS A RAY-MARCHED PICTURE with its lamps apart (devtools/scenes/taxi.glsl; scripts/scene_poster.gd), the cabs real 3-D
# bodies (scripts/scene_body.gd), their headlamps on the wet street. One clock (`t`): no jumps, no pops. Made up, never the board.

const SPEED: float = 2.1
const EVERY: float = 8.6                 # seconds between the station's cabs
const STOP: Vector2 = Vector2(2.52, -2.35)
const WAIT: float = 2.6
const DOWN: float = 2.5                  # those coming down the avenue
const DOWN_EVERY: float = 6.3

var _in: Array = []
var _down: Array = []
var _cabs: Array = []
var _s0: float = 0.0


func _scene() -> void:
	folder = "taxi"
	eye = Vector3(0.0, 6.4, 9.0)
	pitch = 0.5385
	near_by = 3.0
	colors = [Color(1.0, 0.72, 0.36), Color(0.62, 0.80, 1.0), Color(1.0, 0.25, 0.55), Color(1.0, 0.66, 0.32), Color(1.0, 0.80, 0.30), Color(0.15, 0.85, 1.0)]
	haze = Color(0.42, 0.28, 0.36)
	haze_from = 16.0
	haze_far = 40.0
	sun = Vector3(0.42, 0.8, 0.43)
	sun_light = Vector3(0.1, 0.125, 0.22)
	sky_light = Vector3(0.075, 0.078, 0.15)
	plan = Rect2(-6.0, -36.0, 13.0, 45.0)
	fill = Vector3(0.26, 0.22, 0.19)
	sun_least = 0.35
	horizon = 160.0
	foot = 700.0


func _more_setup() -> void:
	_in = rounded([Vector2(0.75, 9.0), Vector2(0.75, 2.0), Vector2(0.85, 0.3), Vector2(2.35, -0.3), Vector2(2.52, -1.6), Vector2(2.52, -3.0), Vector2(1.3, -3.7), Vector2(0.75, -5.4),
		Vector2(0.75, -9.0), Vector2(0.75, -46.0)])
	_down = way(PackedVector2Array([Vector2(-0.75, -46.0), Vector2(-0.75, 9.0)]))
	_s0 = length_to(_in, STOP)
	for k in 4 + 4:
		_cabs.append(new_body("cab"))


func _live(_delta: float) -> void:
	for k in 4:
		var u: float = fmod(t + 4.2 + EVERY * float(k), EVERY * 4.0)
		var s: float = with_stop(u, SPEED, _s0, 1.5, WAIT)
		var push: float = (with_stop(u + 0.1, SPEED, _s0, 1.5, WAIT) + with_stop(maxf(u - 0.1, 0.0), SPEED, _s0, 1.5, WAIT) - 2.0 * s) / 0.01 if u > 0.1 else 0.0
		_cabs[k].drive(_in, s, 1.0, 1.0 - smoothstep(24.0, 34.0, -_spot(_in[0], _in[1], s).y), push)
	for k in 4:
		var s: float = fmod(t + 2.0 + DOWN_EVERY * float(k), DOWN_EVERY * 4.0) * DOWN
		_cabs[4 + k].drive(_down, s, 1.0, smoothstep(4.0, 12.0, s) * (1.0 if s < 55.0 else 0.0))
	for k in _cabs.size():
		if _cabs[k].p.z > -20.0:
			beam(_cabs[k], 3.4, 5.5)
	lamp(0, 0.95)
	lamp(1, 1.0 + 0.03 * sin(t * 1.3))
	# the neon breathes, and one tube stutters now and then
	var st: float = fmod(t, 7.0)
	lamp(2, 0.95 + 0.10 * sin(t * 1.7) - (0.35 * absf(sin(st * 21.0)) * smoothstep(0.7, 0.3, absf(st - 5.2)) if absf(st - 5.2) < 0.7 else 0.0))
	lamp(5, 0.95 + 0.10 * sin(t * 1.3 + 2.0))
	lamp(4, 1.0 + 0.10 * sin(t * 2.1))


func _draw_over(d: Control) -> void:
	var p: Vector3 = Vector3(4.2, 1.98, -0.31)
	soft_at(d, at(p), unit_at(p) * 1.5, Color(1.0, 0.75, 0.25, 0.16 + 0.03 * sin(t * 2.1)))
	sign_at(d, p, "TAXI", 0.30, 0.0, Color(0.12, 0.07, 0.02))


func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Taxi", "Be a station manager and owner", Color(1.0, 0.86, 0.30), Color(0.10, 0.06, 0.0),
		Color(1.0, 0.75, 0.30, 0.25))
