extends RefCounted

# THE STRING NET UNDER A POCKET, in the game (scripts/bucket_stage.gd, the middle pocket) and on Pockets' poster (its
# menu_world.gd): one file, so a ball drops into both the same way.
#   tick(dt) every frame, catch_pair(balls) when a pair is sent into the pocket (BallArt.sink_into), draw(ci, c, r) with the
#   net's top center and its radius on the screen.

# A sleeve of knotted cord under the middle pocket. It LIVES (2026-12-24, the author: "too static when the balls are thrown
# there"): a ball drops in fast, the cords take hold of it and bulge round it, its weight pulls the net down and sets it
# swinging, it squeezes through behind the NEITHER plaque, and the net springs back up and swings itself still. All of
# it is springs, so two balls close together pile on.
const NET_ROWS: int = 9
const NET_COLS: int = 8
const NET_BALL: float = 0.56        # a ball in it, in the same
const TOP: float = -0.3            # where a ball comes in: above the net's top, behind the rim
const NET: Color = Color(0.900, 0.860, 0.760)

var long_r: float = 2.3            # its length, in its own radii
var cord: float = 1.3              # how thick its cord is drawn
var gone: float = 1.6              # a ball is out of sight this far under its foot, in radii (behind the game's plaque, in the poster's pail)

var sway: float = 1.0              # how hard a ball swings it
var hemp: Color = NET
var ball_tint: Color = Color(0.80, 0.76, 0.70)
var into_shade: bool = false       # a ball that has left it goes down into shade (the poster's pail)

var _t: float = 0.0
var _net_balls: Array = []         # {"wait": s until it is in, "y": radii down from the net's top, "v": its speed, "side"}
var _net_tex: Texture2D = null
var _pull: float = 0.0             # stretched by, in radii
var _pull_v: float = 0.0
var _swing: float = 0.0            # its foot to the side, in radii
var _swing_v: float = 0.0
var _net_n: int = 0

# The balls sent to the middle pocket: each shows in the net once it has gone under the rim.
func catch_pair(balls: BallArt) -> void:
	_net_tex = balls.sphere()
	for k in 2:
		_net_n += 1
		_net_balls.append({"wait": BallArt.gone_in(k) - 0.05, "in": false, "y": TOP, "v": 5.0, "side": -1.0 if (_net_n + k) % 4 < 2 else 1.0, "hit": false})

# Still moving: a ball in it, or on its way, or swinging itself still.
func busy() -> bool:
	return not _net_balls.is_empty() or absf(_swing) + absf(_pull) > 0.004 or absf(_swing_v) + absf(_pull_v) > 0.02

func tick(dt: float) -> void:
	_t += dt
	var load_on: float = 0.0
	for i in range(_net_balls.size() - 1, -1, -1):
		var b: Dictionary = _net_balls[i]
		b["wait"] = float(b["wait"]) - dt
		# it comes in only when the one before it has made room: let in early it was pushed up by that one, out over the table for a frame
		# (2026-12-26, the author: "some strange effect at the moment the balls enter the basket")
		if float(b["wait"]) <= 0.0 and not bool(b["in"]) and (i == 0 or bool(_net_balls[i - 1]["in"]) and float(_net_balls[i - 1]["y"]) > TOP + NET_BALL * 1.9):
			b["in"] = true
		if not bool(b["in"]):
			continue
		var y: float = b["y"]
		var v: float = b["v"]
		if y > 0.5 and not bool(b["hit"]):
			# caught: the net is jerked down and to one side
			b["hit"] = true
			_pull_v += 6.0
			_swing_v += 4.2 * sway * float(b["side"])
		# free above, gripped where the net narrows, let go at its foot
		var grip: float = smoothstep(0.35, 1.0, y) * (1.0 - smoothstep(long_r - 0.15, long_r + 0.25, y))
		v += (26.0 - 15.0 * v * grip) * dt
		y += v * dt
		load_on += grip
		b["y"] = y
		b["v"] = v
		if y * (long_r + _pull) / long_r > long_r + gone:           # out of sight, where it is drawn
			_net_balls.remove_at(i)
	# one ball rests on the other, never in it (the later one is further on in the list)
	for i2 in range(1, _net_balls.size()):
		var under: float = float(_net_balls[i2 - 1]["y"]) - NET_BALL * 1.9
		if bool(_net_balls[i2]["in"]) and float(_net_balls[i2]["y"]) > under:
			_net_balls[i2]["y"] = under
			_net_balls[i2]["v"] = minf(float(_net_balls[i2]["v"]), float(_net_balls[i2 - 1]["v"]))
	_pull_v += (-150.0 * (_pull - 0.20 * load_on) - 6.0 * _pull_v) * dt
	_pull += _pull_v * dt
	_swing_v += (-62.0 * _swing - 2.0 * _swing_v) * dt
	_swing += _swing_v * dt

func draw(ci: CanvasItem, c: Vector2, r: float) -> void:
	var long: float = r * (long_r + _pull)
	var ball_r: float = r * NET_BALL
	var idle: float = sin(_t * 1.3) * 0.05
	var inside: Array = []                 # the balls in it: x, y, how far gone into the shade (0..1)
	for b: Dictionary in _net_balls:
		if bool(b["in"]):
			var by: float = float(b["y"]) * r * (long_r + _pull) / long_r
			inside.append(Vector3(c.x + _lean(by / long, idle) * r, c.y + by, smoothstep(long_r, long_r + gone, float(b["y"])) if into_shade else 0.0))
	var pts: Array = []
	for j in NET_ROWS + 1:
		var fy: float = float(j) / float(NET_ROWS)
		var y: float = c.y + fy * long
		# drawn thinner as it is pulled longer, and wide round a ball
		var half: float = r * lerpf(0.95, 0.35, fy * fy) * (1.0 - 0.35 * clampf(_pull, -0.3, 0.8) * fy)
		for at: Vector3 in inside:
			var off: float = (y - at.y) / ball_r
			half = maxf(half, ball_r * 1.32 * exp(-off * off * 0.60))
		var row: Array = []
		for i in NET_COLS + 1:
			var fx: float = sin((float(i) / float(NET_COLS) - 0.5) * PI)          # round: the cords crowd at its sides
			row.append(Vector2(c.x + fx * half + _lean(fy, idle) * r, y + (1.0 - fx * fx) * half * 0.16))
		pts.append(row)
	# the far side of the net, dim, the balls in it, then the near side over them
	var outline: PackedVector2Array = PackedVector2Array()
	for j2 in NET_ROWS + 1:
		outline.append(pts[j2][NET_COLS])
	for j3 in range(NET_ROWS, -1, -1):
		outline.append(pts[j3][0])
	ci.draw_colored_polygon(outline, Color(0, 0, 0, 0.45))
	for at2: Vector3 in inside:
		if _net_tex != null:
			var full: float = ball_r * 2.1
			ci.draw_texture_rect(_net_tex, Rect2(Vector2(at2.x, at2.y) - Vector2(full, full) * 0.5, Vector2(full, full)), false, ball_tint.lerp(ball_tint * Color(0.52, 0.46, 0.38), at2.z))
	var cords: PackedVector2Array = PackedVector2Array()
	for j4 in NET_ROWS:
		for i2 in NET_COLS:
			cords.append(pts[j4][i2])
			cords.append(pts[j4 + 1][i2 + 1])
			cords.append(pts[j4][i2 + 1])
			cords.append(pts[j4 + 1][i2])
	# (all of it in two draws, its shade and itself: line by line it was 288)
	var shade: PackedVector2Array = Transform2D(0.0, Vector2(0.6, 1.0)) * cords
	ci.draw_multiline(shade, Color(0, 0, 0, 0.35), cord, true)
	ci.draw_multiline(cords, Color(hemp.r, hemp.g, hemp.b, 0.85), cord, true)
	for side: int in [0, NET_COLS]:
		var edge: PackedVector2Array = PackedVector2Array()
		for j5 in NET_ROWS + 1:
			edge.append(pts[j5][side])
		ci.draw_polyline(edge, Color(hemp.r, hemp.g, hemp.b, 0.9), cord * 1.23, true)

# How far to the side the net hangs at a share of the way down, in its radii: it is held at the top.
func _lean(fy: float, idle: float) -> float:
	var f: float = clampf(fy, 0.0, 1.3)
	return (_swing + idle) * f * f
