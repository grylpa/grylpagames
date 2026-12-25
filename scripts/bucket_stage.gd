extends Control
class_name BucketStage

# THE NEAR END OF THE POOL TABLE in bucketmadness, and its three pockets: a pocket at each corner -- the two rule
# targets -- and one in the middle of the rail with a STRING NET under it, the "dumpster", for what neither rule wants.
# The rail and the holes are real 3-D, rendered once (scripts/table_end_art.gd, 2026-12-24); this control shows the
# picture under the felt's edge, chute_view.gd shows the part of it that lies ON the felt (`end_picture`), and `_front`
# shows the holes' near side again OVER a ball, so a ball sent to a pocket goes down behind its rim (BallArt.sink_into).
# The balls are reparented to `_lane` when they are sent (z 12, between `_over` and `_front`).
#
# It was the shelf three buckets stood on, then a rail joining three pockets drawn as a row of containers under the
# table -- which still read as buckets -- then ellipses on a flat band, which read as holes in the FRONT of a board.
#
# The level feeds `table` (the felt's rect in this control's space), `table_inset` (how far in its far end starts) and
# `opens` (each pocket's rim light, 0..1) every frame; it reads the pockets' places back with pocket_center().

const TableEndArt: GDScript = preload("res://scripts/table_end_art.gd")
const WOOD: Color = Color(0.420, 0.200, 0.085)
const WOOD_DARK: Color = Color(0.200, 0.085, 0.035)
const WOOD_LIT: Color = Color(0.700, 0.410, 0.200)
const NET: Color = Color(0.900, 0.860, 0.760)
const GLOW: Color = Color(1.0, 0.85, 0.45)
const SPARK: Color = Color(1.0, 0.95, 0.85)

var table: Rect2 = Rect2():
	set(v):
		if v != table:
			table = v
			_refit()

var table_inset: float = 0.0:
	set(v):
		if v != table_inset:
			table_inset = v
			_refit()

var opens: Array = [0.0, 0.0, 0.0]:
	set(v):
		if v != opens:
			opens = v
			_front.queue_redraw()

var _puffs: Array = []          # {"at": Vector2, "age": float}
var _t: float = 0.0

var _art: RefCounted = TableEndArt.new()
var _tex: Texture2D = null
var _lane: Control = null       # where the balls sent to a pocket roll: nothing shows above the table's far rail
var _over: Control = null       # the light on a rim and the sparkle, over the felt
var _front: Control = null      # the holes' near side, over a ball going in

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over = _layer(11, _draw_over)
	_front = _layer(13, _draw_front)
	_lane = Control.new()
	_lane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lane.clip_contents = true
	_lane.z_index = 12
	add_child(_lane)

func _layer(z: int, fn: Callable) -> Control:
	var c: Control = Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.z_index = z
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.draw.connect(fn)
	add_child(c)
	return c

func _refit() -> void:
	_art.fit(table.size.x, table.size.x - table_inset * 2.0, table.size.y, pocket_radius())
	queue_redraw()
	_front.queue_redraw()
	_lane.position = Vector2(0.0, table.position.y + ChuteView.far_rail(table.size.y))
	_lane.size = Vector2(maxf(size.x, table.end.x), table.size.y * 2.0)

func ball_lane() -> Control:
	return _lane

func _process(delta: float) -> void:
	_t += delta
	_tick_net(minf(delta, 0.05))
	for i in range(_puffs.size() - 1, -1, -1):
		_puffs[i]["age"] = float(_puffs[i]["age"]) + delta
		if float(_puffs[i]["age"]) > 0.55:
			_puffs.remove_at(i)
	if table.size.x >= 20.0:
		# rendered once a size; the last picture stays up while a new one is made
		var got: Texture2D = _art.texture(self, maxf(1.0, get_viewport().get_final_transform().get_scale().x))
		if got != null and got != _tex:
			_tex = got
			_front.queue_redraw()
	queue_redraw()                  # the net sways
	_over.queue_redraw()

# The picture of the table's end and its rect in this control's space; [] until it is rendered.
func end_picture() -> Array:
	return [_tex, _end_rect()] if _tex != null else []

func _end_rect() -> Rect2:
	var f: Rect2 = _art.frame()
	return Rect2((_origin() + f.position).round(), f.size.round())

# the middle of the felt's near edge
func _origin() -> Vector2:
	return Vector2(table.get_center().x, table.end.y)

# How far under the felt the table's end reaches.
func end_height() -> float:
	return _art.bottom_y()

func pocket_radius() -> float:
	return clampf(table.size.x * 0.056, 18.0, 38.0)

# Where a ball touches down in pocket idx, this control's space: 0 left corner, 1 the net (middle), 2 right corner.
func pocket_center(idx: int) -> Vector2:
	return _origin() + _art.project(_art.hole(idx))

# From there down to the hole's near rim: a ball that has gone in is under it.
func pocket_depth() -> float:
	return _art.project(_art.hole(1) + Vector3(0.0, 0.0, _art.hole_r)).y - _art.project(_art.hole(1)).y

# Half of a circle lying on the table round pocket idx, `out` times the hole's radius: its near (lower) side or its far
# one, from its rightmost point to its leftmost ON THE SCREEN (a corner's circle leans a little, so those are not the
# points at its sides).
func _half(idx: int, out: float, near: bool) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var n: int = 48
	var right: int = 0
	var left: int = 0
	for k in n:
		pts.append(_origin() + _art.project(_art.around(idx, TAU * float(k) / float(n), out, TableEndArt.TOP + 0.03)))
		if pts[k].x > pts[right].x:
			right = k
		if pts[k].x < pts[left].x:
			left = k
	var way: int = 1 if near else n - 1
	var half: PackedVector2Array = PackedVector2Array([pts[right]])
	var at: int = right
	while at != left:
		at = (at + way) % n
		half.append(pts[at])
	return half

# A marker control over pocket idx -- for the tutorial's spotlight (bucketmadness tutorial_*_bucket).
var _spots: Array = []

func pocket_spot(idx: int) -> Control:
	while _spots.size() < 3:
		var c: Control = Control.new()
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
		_spots.append(c)
	var r: float = pocket_radius()
	var at: Vector2 = pocket_center(idx)
	var ext: Vector2 = Vector2(r * 1.6, r * (3.4 if idx == 1 else 1.4))
	var sp: Control = _spots[idx]
	sp.position = at - Vector2(ext.x, r * 1.0)
	sp.size = Vector2(ext.x * 2.0, ext.y + r)
	return sp

# A ball dropped into pocket idx.
func thump(idx: int) -> void:
	if table.size.x <= 0.0:
		return
	_puffs.append({"at": pocket_center(idx), "age": 0.0})
	queue_redraw()

func _draw() -> void:
	if table.size.x < 20.0:
		return
	var r: float = pocket_radius()
	var foot: float = table.end.y + end_height()
	# the table's two near legs, turned wood, going down to the floor (behind the rule plaques)
	for lx: float in [table.position.x + r * 0.9, table.end.x - r * 0.9]:
		_leg(Vector2(lx, foot - 4.0), table.size.y * 0.30)
	# the net under the middle pocket: it hangs behind the front board, and shows below it
	_draw_net(Vector2(_origin().x, foot - r * 0.7), r * 0.92)
	# the board's shade on what is under the table
	for g in 4:
		draw_rect(Rect2(table.position.x, foot - 2.0, table.size.x, 4.0 + 4.0 * float(g)), Color(0, 0, 0, 0.13))
	var er: Rect2 = _end_rect()
	if _tex != null:
		draw_texture_rect(_tex, er, false)
	else:
		draw_rect(Rect2(er.position.x, table.end.y, er.size.x, end_height()), WOOD_DARK.lerp(WOOD, 0.5))

func _draw_over() -> void:
	if table.size.x < 20.0:
		return
	for idx in 3:
		_glow(_over, idx, false)
	# a little sparkle where a ball has just gone in
	var r: float = pocket_radius()
	for p: Dictionary in _puffs:
		var t: float = clampf(float(p["age"]) / 0.55, 0.0, 1.0)
		var at: Vector2 = p["at"]
		for k2 in 6:
			var ang: float = float(k2) / 6.0 * TAU + t * 1.2
			var pos: Vector2 = at + Vector2(cos(ang), sin(ang) * TableEndArt.FLAT) * (r * 0.6 + t * r * 0.9) - Vector2(0.0, r * 0.7 * sin(t * PI))
			_over.draw_circle(pos, 2.6 * (1.0 - t) + 0.8, Color(SPARK.r, SPARK.g, SPARK.b, (1.0 - t) * 0.8))

# Everything nearer than a hole's near edge, over a ball that is going down into it.
func _draw_front() -> void:
	if _tex == null or table.size.x < 20.0:
		return
	var er: Rect2 = _end_rect()
	for idx in 3:
		var pts: PackedVector2Array = _half(idx, 1.0, true)          # right to left, round the near side
		var x_r: float = pts[0].x
		var x_l: float = pts[pts.size() - 1].x
		pts.append(Vector2(x_l, er.end.y))
		pts.append(Vector2(x_r, er.end.y))
		var uvs: PackedVector2Array = PackedVector2Array()
		for q: Vector2 in pts:
			uvs.append((q - er.position) / er.size)
		_front.draw_colored_polygon(pts, Color.WHITE, uvs, _tex)
		_glow(_front, idx, true)

# The light on the rim of a pocket a ball is heading for: its far side under the balls, its near side over them, with the
# hole's near edge.
func _glow(on: Control, idx: int, near: bool) -> void:
	var amount: float = float(opens[idx]) if opens.size() > idx else 0.0
	if amount <= 0.0:
		return
	for g in 3:
		on.draw_polyline(_half(idx, 1.10 + 0.07 * float(g), near), Color(GLOW.r, GLOW.g, GLOW.b, 0.5 * amount / float(g + 1)), 3.0, true)

# --- THE NET -----------------------------------------------------------------------------------------------------------
# A sleeve of knotted cord under the middle pocket. It LIVES (2026-12-24, the user: "too static when the balls are thrown
# there"): a ball drops in fast, the cords take hold of it and bulge round it, its weight pulls the net down and sets it
# swinging, it squeezes through behind the NEITHER plaque, and the net springs back up and swings itself still. All of
# it is springs, so two balls close together pile on.
const NET_ROWS: int = 9
const NET_COLS: int = 8
const NET_BALL: float = 0.56        # a ball in it, in the same
const NET_LONG: float = 2.3        # its length, in its own radii

var _net_balls: Array = []         # {"wait": s until it is in, "y": radii down from the net's top, "v": its speed, "side"}
var _net_tex: Texture2D = null
var _pull: float = 0.0             # stretched by, in radii
var _pull_v: float = 0.0
var _swing: float = 0.0            # its foot to the side, in radii
var _swing_v: float = 0.0
var _net_n: int = 0

# The balls sent to the middle pocket: each shows in the net once it has gone under the rim.
func net_catch(balls: BallArt) -> void:
	_net_tex = balls.sphere()
	for k in 2:
		_net_n += 1
		_net_balls.append({"wait": BallArt.gone_in(k) - 0.05, "y": -0.3, "v": 5.0, "side": -1.0 if (_net_n + k) % 4 < 2 else 1.0, "hit": false})

func _tick_net(dt: float) -> void:
	var load_on: float = 0.0
	for i in range(_net_balls.size() - 1, -1, -1):
		var b: Dictionary = _net_balls[i]
		b["wait"] = float(b["wait"]) - dt
		if float(b["wait"]) > 0.0:
			continue
		var y: float = b["y"]
		var v: float = b["v"]
		if y > 0.5 and not bool(b["hit"]):
			# caught: the net is jerked down and to one side
			b["hit"] = true
			_pull_v += 6.0
			_swing_v += 4.2 * float(b["side"])
		# free above, gripped where the net narrows, let go at its foot
		var grip: float = smoothstep(0.35, 1.0, y) * (1.0 - smoothstep(NET_LONG - 0.15, NET_LONG + 0.25, y))
		v += (26.0 - 15.0 * v * grip) * dt
		y += v * dt
		load_on += grip
		b["y"] = y
		b["v"] = v
		if y > NET_LONG + 1.6:           # behind the plaque
			_net_balls.remove_at(i)
	# one ball rests on the other, never in it (the later one is further on in the list)
	for i2 in range(1, _net_balls.size()):
		var under: float = float(_net_balls[i2 - 1]["y"]) - NET_BALL * 1.9
		if float(_net_balls[i2]["wait"]) <= 0.0 and float(_net_balls[i2]["y"]) > under:
			_net_balls[i2]["y"] = under
			_net_balls[i2]["v"] = minf(float(_net_balls[i2]["v"]), float(_net_balls[i2 - 1]["v"]))
	_pull_v += (-150.0 * (_pull - 0.20 * load_on) - 6.0 * _pull_v) * dt
	_pull += _pull_v * dt
	_swing_v += (-62.0 * _swing - 2.0 * _swing_v) * dt
	_swing += _swing_v * dt

func _draw_net(c: Vector2, r: float) -> void:
	var long: float = r * (NET_LONG + _pull)
	var ball_r: float = r * NET_BALL
	var idle: float = sin(_t * 1.3) * 0.05
	var inside: Array = []                 # [center, radius] of the balls in it
	for b: Dictionary in _net_balls:
		if float(b["wait"]) <= 0.0:
			var by: float = float(b["y"]) * r * (NET_LONG + _pull) / NET_LONG
			inside.append(Vector2(c.x + _lean(by / long, idle) * r, c.y + by))
	var pts: Array = []
	for j in NET_ROWS + 1:
		var fy: float = float(j) / float(NET_ROWS)
		var y: float = c.y + fy * long
		# drawn thinner as it is pulled longer, and wide round a ball
		var half: float = r * lerpf(0.95, 0.35, fy * fy) * (1.0 - 0.35 * clampf(_pull, -0.3, 0.8) * fy)
		for at: Vector2 in inside:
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
	draw_colored_polygon(outline, Color(0, 0, 0, 0.45))
	for at2: Vector2 in inside:
		if _net_tex != null:
			var full: float = ball_r * 2.1
			draw_texture_rect(_net_tex, Rect2(at2 - Vector2(full, full) * 0.5, Vector2(full, full)), false, Color(0.80, 0.76, 0.70))
	var cords: PackedVector2Array = PackedVector2Array()
	for j4 in NET_ROWS:
		for i2 in NET_COLS:
			cords.append(pts[j4][i2])
			cords.append(pts[j4 + 1][i2 + 1])
			cords.append(pts[j4][i2 + 1])
			cords.append(pts[j4 + 1][i2])
	for k in range(0, cords.size(), 2):
		draw_line(cords[k] + Vector2(0.6, 1.0), cords[k + 1] + Vector2(0.6, 1.0), Color(0, 0, 0, 0.35), 1.3, true)
	for k2 in range(0, cords.size(), 2):
		draw_line(cords[k2], cords[k2 + 1], Color(NET.r, NET.g, NET.b, 0.85), 1.3, true)
	for side: int in [0, NET_COLS]:
		var edge: PackedVector2Array = PackedVector2Array()
		for j5 in NET_ROWS + 1:
			edge.append(pts[j5][side])
		draw_polyline(edge, Color(NET.r, NET.g, NET.b, 0.9), 1.6, true)

# How far to the side the net hangs at a share of the way down, in its radii: it is held at the top.
func _lean(fy: float, idle: float) -> float:
	var f: float = clampf(fy, 0.0, 1.3)
	return (_swing + idle) * f * f

# A turned table leg from `top` down `ln`: a block under the rail, a long bulbous turning, a foot.
func _leg(top: Vector2, ln: float) -> void:
	var prof: Array = [[0.00, 44.0], [0.16, 44.0], [0.18, 31.0], [0.30, 37.0], [0.52, 48.0], [0.70, 34.0], [0.86, 27.0], [0.92, 36.0], [1.0, 36.0]]
	var left: PackedVector2Array = PackedVector2Array()
	var right: PackedVector2Array = PackedVector2Array()
	for pr in prof:
		var y: float = top.y + float(pr[0]) * ln
		var hw: float = float(pr[1]) * 0.5
		left.append(Vector2(top.x - hw, y))
		right.append(Vector2(top.x + hw, y))
	var outline: PackedVector2Array = left.duplicate()
	var rr: PackedVector2Array = right.duplicate()
	rr.reverse()
	outline.append_array(rr)
	# its shadow on the carpet first, then the leg in mid-tone wood -- a lit side, a shaded side and a
	# dark outline -- so it stands out from the dark carpet behind it
	_ellipse(Vector2(top.x + 6.0, top.y + ln + 2.0), 30.0, 7.0, Color(0, 0, 0, 0.45))
	var cols: PackedColorArray = PackedColorArray()
	for k in outline.size():
		cols.append(WOOD_LIT if k < left.size() else WOOD_DARK)
	draw_polygon(outline, cols)
	var rim: PackedVector2Array = outline.duplicate()
	rim.append(outline[0])
	draw_polyline(rim, Color(0.08, 0.03, 0.01), 2.0, true)
	var lit: PackedVector2Array = PackedVector2Array()
	for p2 in left:
		lit.append(p2.lerp(Vector2(top.x, p2.y), 0.40))
	draw_polyline(lit, Color(1.0, 0.82, 0.58, 0.55), 2.5, true)

func _ell_pts(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for k in 32:
		var a: float = TAU * float(k) / 32.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts

func _ellipse(c: Vector2, rx: float, ry: float, col: Color) -> void:
	draw_colored_polygon(_ell_pts(c, rx, ry), col)
