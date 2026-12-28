extends "res://scripts/scene_poster.gd"

# THE OPENING POSTER (main.gd menu_backdrop()): NUDGE'S OWN WORLD ON A LITTLE STAGE (2026-12-28; an old arcade cabinet before). A brass funnel lets one ball
# fall after another; the paddle of its color slides along its slot, rises and knocks it up and over into its own bucket -- red and blue on the upper
# shelves, green and yellow under them, in through the gap. Never a pause: the next ball leaves as the last one lands.
# THE STAGE IS A RAY-MARCHED PICTURE with its lamps apart (devtools/scenes/ptbits.glsl; scripts/scene_poster.gd): each bucket has its own, bright as a ball drops
# in. THE BUCKETS STAND ON SPRINGS (2026-12-28, as in the game): each dips as its ball falls in and swings out again. Paddles, buckets and balls are pictures of their own (`make_scene.py ptbits parts`), moved by real sums: a ball falls under GRAVITY, and the knock is what turns the
# speed it has into the one that carries it to its bucket, given along the line from the paddle to the ball.
# MADE UP, NEVER THE BOARD: the menu also opens mid-game.

const BALL: Shader = preload("res://ptbits/scripts/menu_ball.gdshader")
const PADDLE_PIC: Rect2 = Rect2(576.0, 576.0, 87.33, 341.33)        # (make_scene.py prints them)
const PADDLE_MADE: Vector3 = Vector3(0.0, 3.6, 1.02)
const BALL_PIC: Rect2 = Rect2(584.0, 514.67, 73.33, 74.67)
const BALL_MADE: Vector3 = Vector3(0.0, 4.4, 0.5)
const GRAVITY: float = 9.0
const R: float = 0.42                    # a ball
const DISC: float = 0.525                # a paddle, its rim and all
const TOP: Vector3 = Vector3(0.0, 7.05, 0.0)             # where a ball is let go, up in the funnel
const MOUTH: Vector3 = Vector3(0.0, 6.50, 0.0)           # the funnel's lip
const EVERY: float = 2.05                # a ball every so often
const ORDER: Array = [2, 0, 1, 3]        # their colors in turn: red 0, green 1, blue 2, yellow 3
const LIFT: float = 0.28                 # a bucket's foot over its shelf: its springs' length
const PAILS: Array = [Vector3(-2.35, 4.78, 0.0), Vector3(-2.0, 2.08, 0.0), Vector3(2.35, 4.78, 0.0), Vector3(2.0, 2.08, 0.0)]
const PAIL_PICS: Array = [Rect2(346.67, 400.0, 160.0, 123.33), Rect2(381.33, 621.33, 155.33, 128.67), Rect2(733.33, 400.0, 160.0, 123.33), Rect2(704.0, 621.33, 154.0, 128.67)]
const WALL: float = -1.9
const RIM_UP: float = 1.25
const RESTS: Array = [Vector3(-2.32, 1.0, 1.28), Vector3(-1.25, 1.0, 0.80), Vector3(1.25, 1.0, 0.80), Vector3(2.32, 1.0, 1.28)]
const KNOCKED_AT: Array = [3.95, 2.72, 3.95, 2.72]        # how high the ball is as it is knocked
const OVER: Array = [6.72, 3.98, 6.72, 3.98]              # how high it flies then
const WIND: float = 0.20                 # the paddle's strike, from its lowest
const GONE: float = 0.16                 # and on, after the knock
const MOVE: float = 0.80                 # from its rest to the strike, and back

var _balls: Array = []                   # [node, material], two: a ball may leave before the last is home
var _mats: Array = []
var _tex: Array = []
var _paddles: Array[Texture2D] = []
var _pails: Array[Texture2D] = []
var _spring: Texture2D = null
var _front: Control = null               # paddles in the near slot
var _shade: Control = null
var _buckets: Control = null
var _hot: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])        # how lately a ball fell in each bucket


func _scene() -> void:
	folder = "ptbits"
	pic = Vector2(1240.0, 1240.0)
	eye = Vector3(0.0, 4.6, 10.6)
	pitch = 0.10
	focal = 850.0
	near_by = 5.0
	colors = [Color(1.0, 0.80, 0.54), Color(1.0, 0.70, 0.38), Color(1.0, 0.20, 0.18), Color(0.25, 1.0, 0.40), Color(0.25, 0.50, 1.0), Color(1.0, 0.80, 0.25)]
	horizon = 190.0
	foot = 895.0


func _more_setup() -> void:
	for k in 4:
		_paddles.append(load("res://ptbits/art/part_paddle_%d.webp" % k))
		_tex.append(load("res://ptbits/art/part_ball_%d.webp" % k))
	for k in 4:
		_pails.append(load("res://ptbits/art/part_pail_%d.webp" % k))
	_spring = load("res://ptbits/art/spring.webp")
	_shade = _layer(_draw_shade, false)
	_buckets = _layer(_draw_buckets, false)
	_buckets.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for k in 2:
		var c: Control = _layer(_draw_ball.bind(k), false)
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = BALL
		c.material = m
		_balls.append(c)
		_mats.append(m)
	_front = _layer(_draw_paddles, false)


# --- a ball's way: number n of them ----------------------------------------------------------------------------------------------------

func _color_of(n: int) -> int:
	return ORDER[posmod(n, 4)]

# seconds from its letting go to the knock
func _fall(c: int) -> float:
	return sqrt(2.0 * (TOP.y - float(KNOCKED_AT[c])) / GRAVITY)

# its speed just after the knock, and how long it flies until it is at its bucket's rim: [speed across, speed up, seconds]
func _flight(c: int) -> Vector3:
	var up: float = sqrt(2.0 * GRAVITY * (float(OVER[c]) - float(KNOCKED_AT[c])))
	var rim: float = PAILS[c].y + RIM_UP
	var secs: float = up / GRAVITY + sqrt(2.0 * (float(OVER[c]) - rim) / GRAVITY)
	return Vector3(PAILS[c].x / secs, up, secs)

# the line of the knock, from the paddle to the ball
func _knock(c: int) -> Vector2:
	var f: Vector3 = _flight(c)
	return Vector2(f.x, f.y + GRAVITY * _fall(c)).normalized()

# where ball n is, u seconds after it was let go
func _ball_at(c: int, u: float) -> Vector3:
	var tk: float = _fall(c)
	if u < tk:
		return Vector3(0.0, TOP.y - 0.5 * GRAVITY * u * u, 0.62 * smoothstep(0.0, tk, u))
	var f: Vector3 = _flight(c)
	var v: float = u - tk
	return Vector3(f.x * minf(v, f.z), float(KNOCKED_AT[c]) + f.y * v - 0.5 * GRAVITY * v * v, 0.62 * (1.0 - smoothstep(0.0, f.z * 0.85, v)))

# how far bucket c is down on its springs: struck by its ball, it swings and comes to rest (never lower than its springs can go)
func _dip(c: int) -> float:
	var n: int = ORDER.find(c)
	var since: float = fposmod(t - (float(n) * EVERY + _home(c)) - 0.10, EVERY * 4.0)
	return 0.185 * exp(-since * 3.1) * sin(since * 13.0) if t > float(n) * EVERY + _home(c) + 0.10 else 0.0

func _pail(c: int) -> Vector3:
	return PAILS[c] - Vector3(0.0, _dip(c), 0.0)

func _home(c: int) -> float:
	return _fall(c) + _flight(c).z


# where paddle c is
func _paddle_at(c: int) -> Vector3:
	var rest: Vector3 = RESTS[c]
	var n: int = ORDER.find(c)
	# the seconds to (or since) its nearest knock
	var u: float = fposmod(t - (float(n) * EVERY + _fall(c)) + EVERY * 2.0, EVERY * 4.0) - EVERY * 2.0
	var line: Vector2 = _knock(c)
	var hit: Vector2 = Vector2(0.0, KNOCKED_AT[c]) - line * (R + DISC)
	var low: Vector2 = hit - line * 0.62
	var past: Vector2 = hit + line * 0.24
	var p: Vector2 = Vector2(rest.x, rest.y)
	if u > -WIND - MOVE and u <= -WIND:
		var q: float = smoothstep(0.0, 1.0, (u + WIND + MOVE) / MOVE)
		# along its slot first, then up
		p = Vector2(lerpf(rest.x, low.x, smoothstep(0.0, 0.85, q)), lerpf(rest.y, low.y, q * q * (1.6 - 0.6 * q)))
	elif u > -WIND and u <= 0.0:
		var q: float = (u + WIND) / WIND
		p = low.lerp(hit, q * q)
	elif u > 0.0 and u <= GONE:
		var q: float = u / GONE
		p = hit.lerp(past, 1.0 - (1.0 - q) * (1.0 - q))
	elif u > GONE and u < GONE + MOVE:
		var q: float = smoothstep(0.0, 1.0, (u - GONE) / MOVE)
		# (down first, then aside: a bucket's shelf is over its rest)
		p = Vector2(lerpf(past.x, rest.x, smoothstep(0.42, 1.0, q)), lerpf(past.y, rest.y, 1.0 - pow(1.0 - q, 2.4)))
	return Vector3(p.x, p.y, rest.z)


func _live(_delta: float) -> void:
	var n: int = floori(t / EVERY)
	for c in 4:
		_hot[c] = 0.0
	for k in 3:
		var c: int = _color_of(n - k)
		var since: float = t - float(n - k) * EVERY - _home(c)
		if since > -0.1:
			_hot[c] = maxf(_hot[c], smoothstep(-0.1, 0.06, since) * exp(-maxf(since, 0.0) * 2.4))
	lamp(0, 1.0 + 0.02 * sin(t * 1.7))
	lamp(1, 1.0 + 0.05 * sin(t * 4.3) + 0.04 * sin(t * 9.1 + 1.0))
	for c in 4:
		lamp(2 + c, 0.55 + 0.05 * sin(t * 2.0 + float(c)) + 2.1 * _hot[c])
	for k in 2:
		_dress(k)
		_balls[k].queue_redraw()
	_shade.queue_redraw()
	_buckets.queue_redraw()
	_front.queue_redraw()


# the ball that node k carries: [its color, seconds since it was let go]
func _carried(k: int) -> Array:
	var n: int = floori(t / EVERY)
	if posmod(n, 2) != k:
		n -= 1
	return [_color_of(n), t - float(n) * EVERY]


# what hides it now: the funnel's lip, or its bucket's
func _dress(k: int) -> void:
	var c: int = _carried(k)[0]
	var u: float = _carried(k)[1]
	var m: ShaderMaterial = _mats[k]
	var f: Vector3 = _flight(c)
	var mid: Vector3 = MOUTH
	var wide: float = 0.64
	var side: float = 0.0
	if u < _fall(c) * 0.8:
		side = -1.0
	elif u > _fall(c) + f.z * 0.6:
		mid = _pail(c) + Vector3(0.0, RIM_UP + 0.045, 0.0)
		wide = 0.90
		side = 1.0
	var a: Vector2 = at(mid)
	var b: Vector2 = at(mid + Vector3(0.0, 0.0, wide))
	m.set_shader_parameter("side", side)
	m.set_shader_parameter("lip", Vector4(a.x, a.y, wide * unit_at(mid + Vector3(0.0, 0.0, wide * 0.4)), b.y - a.y))


func _draw_ball(d: Control, k: int) -> void:
	var c: int = _carried(k)[0]
	var u: float = _carried(k)[1]
	if u > _home(c) + 0.34:
		return
	var p: Vector3 = _ball_at(c, u)
	var big: float = unit_at(p) / unit_at(BALL_MADE)
	d.draw_texture_rect(_tex[c], Rect2(at(p) + (_o + BALL_PIC.position * _s - at(BALL_MADE)) * big, BALL_PIC.size * _s * big), false)


# --- the buckets, each on its two springs ----------------------------------------------------------------------------------------------

func _draw_buckets(d: Control) -> void:
	for c in 4:
		var foot_: Vector3 = PAILS[c] - Vector3(0.0, LIFT, 0.0)
		var p: Vector3 = _pail(c)
		# the shade it stands in
		pool_at(d, foot_ + Vector3(0.05, 0.01, 0.10), 0.95, Color(0.0, 0.0, 0.0, 0.62))
		for side: float in [-0.42, 0.42]:
			var a: Vector2 = at(foot_ + Vector3(side, 0.02, 0.20))
			var b: Vector2 = at(p + Vector3(side, 0.03, 0.20))
			var w: float = 0.40 * unit_at(foot_ + Vector3(side, 0.0, 0.20))
			d.draw_texture_rect(_spring, Rect2(a.x - w * 0.5, b.y, w, a.y - b.y + 0.05 * w), false)
		var hot: float = _hot[c]
		d.draw_texture_rect(_pails[c], Rect2(_o + PAIL_PICS[c].position * _s + at(p) - at(PAILS[c]), PAIL_PICS[c].size * _s), false, Color(0.92, 0.84, 0.84) * (1.0 + 0.35 * hot))


# --- the paddles: what is under the slot is not drawn -----------------------------------------------------------------------------------

func _draw_paddles(d: Control) -> void:
	for c: int in [1, 2, 0, 3]:
		var p: Vector3 = _paddle_at(c)
		var big: float = unit_at(p) / unit_at(PADDLE_MADE)
		var top_left: Vector2 = at(p) + (_o + PADDLE_PIC.position * _s - at(PADDLE_MADE)) * big
		var full_h: float = PADDLE_PIC.size.y * _s * big
		var slot: float = at(Vector3(p.x, 0.60, p.z)).y
		var part: float = clampf((slot - top_left.y) / full_h, 0.0, 1.0)
		# its shade on the board
		d.draw_texture_rect(_soft, Rect2(Vector2(at(p).x - 34.0 * _s, slot - 5.0 * _s), Vector2(68.0, 12.0) * _s), false, Color(0.0, 0.0, 0.0, 0.55))
		var tx: Texture2D = _paddles[c]
		d.draw_texture_rect_region(tx, Rect2(top_left, Vector2(PADDLE_PIC.size.x * _s * big, full_h * part)), Rect2(Vector2.ZERO, Vector2(float(tx.get_width()), float(tx.get_height()) * part)))


# --- shade and light -------------------------------------------------------------------------------------------------------------------

func _draw_shade(d: Control) -> void:
	# what the funnel's light throws on the wall behind
	for k in 2:
		var c: int = _carried(k)[0]
		var u: float = _carried(k)[1]
		if u > _home(c):
			continue
		var p: Vector3 = _ball_at(c, u)
		var how: float = smoothstep(6.3, 5.4, p.y) if p.x == 0.0 else 1.0 - smoothstep(1.0, 1.7, absf(p.x))
		var q: Vector2 = at(Vector3(p.x * 1.25 + 0.25, p.y - 0.75, -1.9))
		var r: float = 0.72 * unit_at(Vector3(0.0, p.y, -1.9))
		d.draw_texture_rect(_soft, Rect2(q - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(0.0, 0.0, 0.02, 0.60 * clampf(how, 0.0, 1.0)))
	# the buckets' own, on the wall
	for c in 4:
		var p: Vector3 = _pail(c) + Vector3(signf(PAILS[c].x) * 0.25, 0.30, 0.0)
		var q: Vector2 = at(Vector3(p.x, p.y, WALL))
		var r: Vector2 = Vector2(1.35, 1.25) * unit_at(Vector3(p.x, p.y, WALL))
		d.draw_texture_rect(_soft, Rect2(q - r, r * 2.0), false, Color(0.0, 0.0, 0.02, 0.70))
	for c in 4:
		var p: Vector3 = _paddle_at(c)
		var q: Vector2 = at(Vector3(p.x * 1.2 + 0.4, p.y - 0.6, -1.9))
		var r: float = 0.8 * unit_at(Vector3(0.0, p.y, -1.9))
		d.draw_texture_rect(_soft, Rect2(q - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(0.0, 0.0, 0.02, 0.45 * smoothstep(1.6, 2.6, p.y)))


func _draw_over(d: Control) -> void:
	var n: int = floori(t / EVERY)
	for k in 3:
		var c: int = _color_of(n - k)
		var u: float = t - float(n - k) * EVERY
		# the knock: a small flash where they meet
		var since: float = u - _fall(c)
		if since > 0.0 and since < 0.25:
			var line: Vector2 = _knock(c)
			var m: Vector3 = Vector3(-line.x * R, float(KNOCKED_AT[c]) - line.y * R, 0.8)
			soft_at(d, at(m), unit_at(m) * (0.25 + 1.5 * since), Color(1.0, 0.92, 0.72, 0.8 * (1.0 - since / 0.25)))
		# and home: gold stars thrown up out of the bucket
		since = u - _home(c)
		if since > 0.05 and since < 1.0:
			for i in 12:
				var a: float = lerpf(-0.95, 0.95, h01(i + 20 * c)) + PI * 0.5
				var v: float = 2.6 + 1.8 * h01(i + 90 + 7 * c)
				var w: float = since - 0.05
				var p: Vector3 = _pail(c) + Vector3(cos(a) * v * w * 0.9, RIM_UP + 0.10 + sin(a) * v * w - 2.6 * w * w, 0.5)
				_star(d, at(p), unit_at(p) * (0.07 + 0.07 * h01(i + 50)), t * 2.0 + float(i), Color(1.0, 0.86, 0.45, 1.0 - smoothstep(0.35, 0.92, w)))


func _star(d: Control, p: Vector2, r: float, turn: float, col: Color) -> void:
	soft_at(d, p, r * 2.6, Color(col, col.a * 0.45))
	var pts: PackedVector2Array = PackedVector2Array()
	for i in 8:
		pts.append(p + Vector2.from_angle(turn + PI * 0.25 * float(i)) * (r if i % 2 == 0 else r * 0.36))
	d.draw_colored_polygon(pts, col)


# (for devtools/probe_motion.gd) what moves, as boxes, and what stands in its way: [what, where, half its size, what it may touch]
func solids() -> Array:
	var out: Array = []
	for c in 4:
		out.append(["shelf %d" % c, Transform3D(Basis.IDENTITY, PAILS[c] + Vector3(0.0, -LIFT - 0.08, 0.0)), Vector3(0.95, 0.06, 0.9), "still"])
	for c in 4:
		out.append(["paddle %d" % c, Transform3D(Basis.IDENTITY, _paddle_at(c)), Vector3(0.40, 0.40, 0.10), "ball"])
	for k in 2:
		if _carried(k)[1] < _home(_carried(k)[0]) - 0.05:
			out.append(["ball %d" % k, Transform3D(Basis.IDENTITY, _ball_at(_carried(k)[0], _carried(k)[1])), Vector3(0.28, 0.28, 0.28), "ball"])
	return out


func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Nudge", "Nudge every ball into its own basket", Color(1.0, 0.86, 0.62), Color(0.14, 0.06, 0.20), Color(1.0, 0.70, 0.40, 0.25))
