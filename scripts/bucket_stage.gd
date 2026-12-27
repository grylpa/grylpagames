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
const POCKET_NET: GDScript = preload("res://scripts/pocket_net.gd")
const WOOD: Color = Color(0.420, 0.200, 0.085)
const WOOD_DARK: Color = Color(0.200, 0.085, 0.035)
const WOOD_LIT: Color = Color(0.700, 0.410, 0.200)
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
# A STRING NET UNDER EVERY POCKET (2026-12-26, the author: "why dont the other two pockets have baskets?" -- the corners' plaques hung where
# their nets would). Each is drawn on a layer of its own behind this control's drawing; a corner's stands still, and costs nothing, until a
# ball comes.
var _nets: Array[RefCounted] = [POCKET_NET.new(), POCKET_NET.new(), POCKET_NET.new()]
var _net_on: Array[Control] = []
var _tex: Texture2D = null
var _lane: Control = null       # where the balls sent to a pocket roll: nothing shows above the table's far rail
var _over: Control = null       # the light on a rim and the sparkle, over the felt
var _front: Control = null      # the holes' near side, over a ball going in

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for idx in 3:
		var c: Control = _layer(0, _draw_net.bind(idx))
		c.show_behind_parent = true
		_net_on.append(c)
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
	for c: Control in _net_on:
		c.queue_redraw()
	_lane.position = Vector2(0.0, table.position.y + ChuteView.far_rail(table.size.y))
	_lane.size = Vector2(maxf(size.x, table.end.x), table.size.y * 2.0)

# The middle of the plaques under the nets, this control's space: a ball that has left its net is gone once it is behind it. (It came out under
# the plaque and vanished in the air, 2026-12-26.)
func net_ends_behind(y: float) -> void:
	var r: float = pocket_radius()
	for net: RefCounted in _nets:
		net.gone = maxf(0.4, (y - (table.end.y + end_height() - r * 0.7)) / (r * 0.92) - net.long_r)

func ball_lane() -> Control:
	return _lane

func _process(delta: float) -> void:
	_t += delta
	for idx in 3:
		if idx == 1 or _nets[idx].busy():
			_nets[idx].tick(minf(delta, 0.05))
			_net_on[idx].queue_redraw()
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
			queue_redraw()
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
	# (a phone's balls are bigger: they shrank by a third as they reached the holes, coming NEARER -- 2026-12-26)
	return clampf(table.size.x * (0.067 if MainGlobals.is_mobile() else 0.058), 18.0, 46.0)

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
	var ext: Vector2 = Vector2(r * 1.6, r * 2.3)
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
	var foot: float = table.end.y + end_height()
	# the board's shade on what is under the table
	for g in 4:
		draw_rect(Rect2(table.position.x, foot - 2.0, table.size.x, 4.0 + 4.0 * float(g)), Color(0, 0, 0, 0.13))
	var er: Rect2 = _end_rect()
	if _tex != null:
		draw_texture_rect(_tex, er, false)
	else:
		draw_rect(Rect2(er.position.x, table.end.y, er.size.x, end_height()), WOOD_DARK.lerp(WOOD, 0.5))

# The net under pocket idx: it hangs behind the front board, and shows below it.
func _draw_net(idx: int) -> void:
	if table.size.x < 20.0:
		return
	var r: float = pocket_radius()
	_nets[idx].draw(_net_on[idx], Vector2(pocket_center(idx).x, table.end.y + end_height() - r * 0.7), r * 0.92)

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

# The balls sent to a pocket show in its net once they have gone under the rim.
func net_catch(balls: BallArt, idx: int) -> void:
	_nets[idx].catch_pair(balls)

func _ell_pts(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for k in 32:
		var a: float = TAU * float(k) / 32.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts

func _ellipse(c: Vector2, rx: float, ry: float, col: Color) -> void:
	draw_colored_polygon(_ell_pts(c, rx, ry), col)
