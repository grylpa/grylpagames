extends "res://scripts/scene_poster.gd"

# DETOUR'S OPENING POSTER (main.gd menu_backdrop()): AN OLD COURTYARD AS THE SUN GOES DOWN (2026-12-26; a corridor drawn in code before): shaggy
# monsters come out of a dark arch in a ruined wall, and from the left, all wanting the same thing: the great stone beast's head on the right, its
# horns and throat alight, three glass arrows running into its mouth. At the crossing an oak BEAM swings across just before each one gets there: it
# is puzzled, scratches its head, has an idea, hops and trots off the other way (to the left, or down the steps before us). The game in one picture: never stop them, turn them aside.
# THE WORLD IS A RAY-MARCHED PICTURE with its lamps apart (devtools/scenes/parkem.glsl; scripts/scene_poster.gd); the monsters and the beam are real
# 3-D (scripts/scene_body.gd `Biped`), every foot standing still on the slabs until it is lifted. One clock (`t`): one monster arrives every EVERY
# seconds, from the arch and from the left in turn, and the beam turns with them. Made up, never the board.

const EVERY: float = 5.6                 # seconds from one arriving at the beam to the next
const SPEED: float = 1.35
const BIG: float = 1.5
const SLOW: float = 0.60                 # it slows down over this way, and starts again over it
const WAIT: float = 1.55                 # how long it stands before the beam
const HOP: Vector2 = Vector2(1.42, 1.76)            # its small hop, from and to, once it knows where to go
const PIVOT: Vector2 = Vector2(-0.35, -0.55)
const SWING: Vector2 = Vector2(-1.45, -0.70)        # the beam turns between these moments (0: the monster stands still)
const LANE: float = -0.60                # the lane from the arch
const AWAY: float = -1.25                # those turned away go out along here (z), and those from the left come in along
const IN: float = 0.15
const ROUND: float = 1.2                 # how wide they turn
const DOWN: Vector2 = Vector2(1.35, 3.75)            # those turned toward us go down some steps between these (z), 2.4 deep
const COATS: Array = [Color(0.24, 0.44, 0.84), Color(0.90, 0.47, 0.18), Color(0.52, 0.33, 0.78), Color(0.42, 0.64, 0.24), Color(0.88, 0.40, 0.44)]

var _ways: Array = []                    # from the arch; from the left
var _halts: Array = []                   # how far along each it stands
var _monsters: Array = []                # [body, which way, its place in the row, the color it wears]
var _beam: RefCounted = null


func _scene() -> void:
	folder = "parkem"
	eye = Vector3(0.0, 4.2, 7.6)
	pitch = 0.380
	focal = 880.0
	near_by = 3.0
	colors = [Color(1.0, 0.58, 0.22), Color(0.10, 0.95, 0.72), Color(0.10, 0.95, 0.72), Color(0.10, 0.95, 0.72), Color(0.10, 0.95, 0.72)]
	haze = Color(0.60, 0.38, 0.36)
	haze_from = 14.0
	haze_far = 30.0
	sun = Vector3(-0.565, 0.480, 0.671)
	sun_light = Vector3(1.25, 0.80, 0.46)
	sky_light = Vector3(0.185, 0.190, 0.310)
	plan = Rect2(-8.0, -11.0, 13.0, 17.0)
	fill = Vector3(0.16, 0.14, 0.15)
	horizon = 268.0
	foot = 790.0


func _more_setup() -> void:
	var a: PackedVector2Array = PackedVector2Array([Vector2(LANE, -11.8)])
	var b: PackedVector2Array = PackedVector2Array([Vector2(-6.6, IN)])
	for k in 25:
		var q: float = PI * 0.5 * float(k) / 24.0
		a.append(Vector2(LANE - ROUND + cos(q) * ROUND, AWAY - ROUND + sin(q) * ROUND))
		b.append(Vector2(LANE - ROUND + sin(q) * ROUND, IN + ROUND - cos(q) * ROUND))
	a.append(Vector2(-6.6, AWAY))
	b.append(Vector2(LANE, 4.4))
	_ways = [way(a), way(b)]
	_halts = [_ways[0][1][1] - 0.15, _ways[1][1][1] - 0.15]
	_beam = new_body("beam")
	for k in 4:
		_monsters.append([new_body("monster", COATS[k]), k % 2, k / 2, k])


func _pose_on(s: float, which: int) -> Array:
	var p: Array = along(_ways[which], s)
	if which == 1:
		p[0].y = -2.4 * smoothstep(0.0, 1.0, (p[0].z - DOWN.x) / (DOWN.y - DOWN.x))
	return p


# 0 .. 1 .. 0: up from a to b, down from c to d
static func _hill(x: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, x) * (1.0 - smoothstep(c, d, x))


func _live(_delta: float) -> void:
	var lap: float = EVERY * 2.0
	for m: Array in _monsters:
		var w: Array = _ways[m[1]]
		var halt: float = _halts[m[1]]
		var arrive: float = (halt + SLOW) / SPEED                     # (how long it walks until it stands)
		# two of each kind, half of their round apart: `since` it stood still before the beam
		var age: float = t + 9.4 - EVERY * float(m[1]) - lap * float(m[2]) + arrive
		var u: float = fposmod(age, lap * 2.0)
		var since: float = u - arrive
		var coat: int = posmod(floori(age / (lap * 2.0)) * 4 + int(m[1]) + 2 * int(m[2]), COATS.size())
		if coat != int(m[3]):
			m[3] = coat
			(m[0] as RefCounted).dye(COATS[coat])
		var s: float = with_stop(u, SPEED, halt, SLOW, WAIT)
		var going: float = clampf((with_stop(u + 0.05, SPEED, halt, SLOW, WAIT) - with_stop(maxf(u - 0.05, 0.0), SPEED, halt, SLOW, WAIT)) / 0.1 / SPEED, 0.0, 1.0)
		var there: float = 1.0 if s < float((w[1] as PackedFloat32Array)[-1]) else 0.0
		if m[1] == 0:
			there *= smoothstep(0.7, 1.7, s)                          # (out of the dark behind the arch)
		(m[0] as RefCounted).walk(_pose_on.bind(int(m[1])), s, BIG, there, _mood(since, int(m[1]), going, halt, float(m[2]) + 0.5 * float(m[1])))
	# the beam: across the way from the arch, then across the way from the left
	var c: float = fposmod(t + 9.4, lap)
	var to_left: float = _swung(c - EVERY)
	var to_arch: float = _swung(c - lap)
	_beam.place(Vector3(PIVOT.x, 0.02, PIVOT.y), PI * 0.25 * (1.0 - 2.0 * to_left + 2.0 * to_arch), 1.0, 1.0)
	lamp(0, 0.95 + 0.09 * sin(t * 9.1) * sin(t * 3.7) + 0.05 * sin(t * 17.0))
	lamp(1, 0.92 + 0.14 * sin(t * 1.9))
	for k in 3:
		var q: float = fposmod(t * 0.85 - 0.20 * float(k), 1.0)
		lamp(2 + k, 0.22 + 1.05 * _hill(q, 0.0, 0.16, 0.24, 0.70))


# how far the beam has turned, 0 .. 1, a little past and back (it is heavy)
static func _swung(since: float) -> float:
	var x: float = clampf((since - SWING.x) / (SWING.y - SWING.x), 0.0, 1.0)
	var y: float = x * x * (3.0 - 2.0 * x)
	var after: float = maxf(since - SWING.y, 0.0)
	return y + (0.05 * exp(-after * 6.0) * sin(after * 15.0) if x >= 1.0 else 0.0)


# What goes on in its head, by the seconds `since` it stood still: it sees where it wants to go; the beam comes across and its eyes follow it; it is
# PUZZLED -- its head to one side, then to the other, one brow up, a hand up to scratch -- and then it has it: a look the other way, a small hop, and off it
# trots, pleased. (It threw up its arms, scowled and shook its head until later the same day: "not amazing".)
func _mood(since: float, from_left: int, going: float, halt: float, seed_: float) -> Dictionary:
	var want: float = _hill(since, -4.2, -3.2, -1.3, -0.9)
	var watch: float = _hill(since, -1.35, -1.05, -0.10, 0.25)             # the beam swings by
	var puzzled: float = _hill(since, -0.45, -0.05, 1.20, 1.50)
	var scratch: float = _hill(since, 0.10, 0.48, 1.12, 1.46)
	var other: float = smoothstep(0.42, 0.78, since)                       # its head goes over to the other side
	var got_it: float = _hill(since, 1.22, 1.46, 2.3, 2.9)
	var glad: float = smoothstep(1.3, 1.8, since)
	var hop: float = clampf((since - HOP.x) / (HOP.y - HOP.x), 0.0, 1.0)
	var goal: float = 1.0 if from_left == 0 else 0.0                       # (from the arch the goal is on its left; from the left, straight ahead)
	var blink: float = _hill(fposmod(t + seed_ * 1.7, 3.1), 0.0, 0.06, 0.08, 0.17) * (1.0 - watch) * (1.0 - got_it)
	blink = maxf(blink, maxf(_hill(since, 0.02, 0.08, 0.10, 0.18), _hill(since, 0.22, 0.27, 0.28, 0.35)))         # (twice: did I see that?)
	var settle: float = maxf(since + 0.55, 0.0)
	var land: float = maxf(since - HOP.y, 0.0)
	return {"going": going, "halt": halt,
		"look": (0.42 * goal - 0.30 * (1.0 - goal)) * want - 0.42 * (1.0 - goal) * puzzled + 0.10 * puzzled * (1.0 - 2.0 * other) - 0.42 * got_it,
		"gaze": Vector2(0.40 * goal * want + lerpf(0.34, -0.22, smoothstep(-1.3, -0.4, since)) * watch + 0.20 * puzzled * (1.0 - 2.0 * other) - 0.32 * got_it,
			0.10 * want - 0.12 * watch + 0.20 * puzzled * other),
		"lids": lerpf(0.42 + 0.12 * want + 0.42 * watch + 0.10 * puzzled + 0.30 * got_it + 0.28 * glad, -1.0, blink),
		"brows": Vector2(0.44, 0.44) * (1.0 - 0.25 * glad) + Vector2(0.20, 0.20) * maxf(puzzled, watch),
		"quizzical": 0.75 * puzzled * (1.0 - blink) * (2.0 * other - 1.0),
		"tilt": 0.21 * puzzled * (2.0 * other - 1.0) + 0.03 * sin(t * 1.3 + seed_ * 5.0) * (1.0 - going),
		"scratch": Vector2(scratch, sin((since - 0.42) * 17.0) * smoothstep(0.40, 0.52, since)),
		"arms": 0.16 * watch + 0.42 * sin(PI * hop) + 0.10 * want * (0.5 + 0.5 * sin(t * 7.0)),
		"glad": glad,
		"smile": maxf(0.30 + 0.35 * want - 0.45 * maxf(watch, puzzled), 1.0 * glad),
		"hop": 0.19 * 4.0 * hop * (1.0 - hop) + 0.030 * glad * going * absf(sin(t * 6.4 + seed_)),
		"squash": (-0.10 * exp(-settle * 3.2) * cos(settle * 10.0) if since > -0.55 else 0.0) * smoothstep(-0.55, -0.40, since)
			+ 0.12 * _hill(since, HOP.x - 0.20, HOP.x - 0.05, HOP.x, HOP.x + 0.10) - 0.07 * sin(PI * hop) + 0.12 * exp(-land * 7.0) * sin(minf(land * 16.0, PI * 3.0))
			+ 0.010 * sin(t * 2.3 + seed_ * 9.0) * (1.0 - going)}


func _draw_under(d: Control) -> void:
	# the torches' flames, tongues of light rising and thinning
	for k in 2:
		var foot_: Vector3 = Vector3(LANE + (-1.72 if k == 0 else 1.72), 1.84, -7.68)
		var u: float = unit_at(foot_)
		var p: Vector2 = at(foot_)
		soft_at(d, p - Vector2(0.0, 0.25) * u, 1.15 * u, Color(1.0, 0.46, 0.12, 0.34 + 0.05 * sin(t * 11.0 + float(k) * 2.0)))
		for i in 11:
			var q: float = fposmod(t * 1.55 + float(i) / 11.0 + 0.37 * float(k), 1.0)
			var sway: float = (0.09 * sin(t * 6.1 + float(i) * 2.4 + float(k)) + 0.05 * sin(t * 13.0 + float(i))) * q
			var wide: float = 0.21 * (1.0 - q) * (0.55 + 0.45 * smoothstep(0.0, 0.2, q)) + 0.03
			soft_at(d, p + Vector2(sway, -0.62 * q) * u, wide * 1.5 * u, Color(1.0, 0.80 - 0.55 * q, 0.40 - 0.36 * q, 0.95 * (1.0 - q) * smoothstep(0.0, 0.10, q)))
		for i in 3:
			var q: float = fposmod(t * 0.55 + float(i) * 0.33 + 0.21 * float(k), 1.0)
			soft_at(d, p + Vector2(0.20 * sin(t * 1.7 + float(i) * 4.0) * q, -0.4 - 1.1 * q) * u, 0.035 * u, Color(1.0, 0.6, 0.2, 0.9 * sin(q * PI)))


func _draw_over(d: Control) -> void:
	# fireflies over the grass and between the trees
	for k in 16:
		var left: bool = k % 2 == 0
		var p: Vector3 = Vector3((lerpf(-4.6, -2.4, h01(k + 10)) if left else lerpf(1.3, 4.0, h01(k + 10))) + 0.4 * sin(t * 0.31 + float(k)), 0.45 + 0.8 * h01(k + 20) + 0.16 * sin(t * 0.7 + float(k) * 2.0),
			lerpf(-7.2, -2.4, h01(k + 30)) + 0.3 * cos(t * 0.27 + float(k) * 1.7))
		var a: float = pow(maxf(sin(t * (0.9 + 0.5 * h01(k + 40)) + float(k) * 2.4), 0.0), 3.0)
		if a > 0.02 and not hidden_at(p):
			soft_at(d, at(p), unit_at(p) * 0.085, Color(0.95, 1.0, 0.50, 0.85 * a))


func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Detour", "Don't allow the monsters to reach their goals", Color(1.0, 0.82, 0.48), Color(0.10, 0.04, 0.02),
		Color(0.0, 0.0, 0.0, 0.35))


# the board's painted ground compiles its shader with the poster, on the first opening
const ROAD_GROUND: GDScript = preload("res://scripts/road_ground.gd")

func warm_extra() -> Node:
	return ROAD_GROUND.warmer([ROAD_GROUND.COURT, ROAD_GROUND.DUNGEON])
