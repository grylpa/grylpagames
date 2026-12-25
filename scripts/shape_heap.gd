extends RefCounted

# MANY SMALL SHAPES, ONE DRAW (2026-12-24): every draw_polygon, draw_line and draw_circle is a draw call of its own, on a phone's
# CPU, every frame, even in a node that never redraws -- Storm's walls, their shade and its windows were 2,600 a frame. A _draw
# that gathers its shapes here and sends them once costs one. Load by path; make a new one in each _draw.

var pts: PackedVector2Array = PackedVector2Array()
var cols: PackedColorArray = PackedColorArray()
var uvs: PackedVector2Array = PackedVector2Array()
var idx: PackedInt32Array = PackedInt32Array()

const NO_UV: PackedVector2Array = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]


# a convex shape of four corners, a color each (and where each lies in the picture, for a shader)
func quad(p: PackedVector2Array, c: PackedColorArray, uv: PackedVector2Array = NO_UV) -> void:
	var n: int = pts.size()
	pts.append_array(p)
	cols.append_array(c)
	uvs.append_array(uv)
	idx.append_array([n, n + 1, n + 2, n, n + 2, n + 3])


func flat(p: PackedVector2Array, c: Color) -> void:
	quad(p, PackedColorArray([c, c, c, c]))


func line(a: Vector2, b: Vector2, c: Color, wide: float) -> void:
	var o: Vector2 = (b - a).normalized().orthogonal() * wide * 0.5
	flat(PackedVector2Array([a + o, b + o, b - o, a - o]), c)


# --- the CanvasItem's own names, so a drawing function handed `ci` can fill a heap instead (scripts/road_corners.gd) ---

func draw_colored_polygon(p: PackedVector2Array, c: Color) -> void:
	var each: PackedColorArray = PackedColorArray()
	each.resize(p.size())
	each.fill(c)
	draw_polygon(p, each)


func draw_polygon(p: PackedVector2Array, c: PackedColorArray) -> void:
	if p.size() == 4:
		quad(p, c)
		return
	var n: int = pts.size()
	for k: int in Geometry2D.triangulate_polygon(p):
		idx.append(n + k)
	pts.append_array(p)
	cols.append_array(c)
	var none: PackedVector2Array = PackedVector2Array()
	none.resize(p.size())
	uvs.append_array(none)


func draw_line(a: Vector2, b: Vector2, c: Color, wide: float = 1.0, smooth: bool = false) -> void:
	if smooth:
		draw_polyline(PackedVector2Array([a, b]), c, wide, true)
	else:
		line(a, b, c, wide)


func draw_rect(r: Rect2, c: Color, filled: bool = true, wide: float = 1.0, _smooth: bool = false) -> void:
	if not filled:
		var h: float = wide * 0.5
		draw_rect(Rect2(r.position - Vector2(h, h), Vector2(r.size.x + wide, wide)), c)
		draw_rect(Rect2(Vector2(r.position.x - h, r.end.y - h), Vector2(r.size.x + wide, wide)), c)
		draw_rect(Rect2(Vector2(r.position.x - h, r.position.y + h), Vector2(wide, r.size.y - wide)), c)
		draw_rect(Rect2(Vector2(r.end.x - h, r.position.y + h), Vector2(wide, r.size.y - wide)), c)
		return
	flat(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), c)


# joined at its corners; `smooth`: its edges fade out over a unit
func draw_polyline(p: PackedVector2Array, c: Color, wide: float = 1.0, smooth: bool = false) -> void:
	var out: PackedVector2Array = PackedVector2Array()
	for k in p.size():
		var d: Vector2 = Vector2.ZERO
		if k > 0:
			d += (p[k] - p[k - 1]).normalized()
		if k < p.size() - 1:
			d += (p[k + 1] - p[k]).normalized()
		out.append(d.normalized().orthogonal())
	var clear: Color = Color(c, 0.0)
	var h: float = maxf(0.0, wide * 0.5 - (0.5 if smooth else 0.0))
	for k in p.size() - 1:
		var a: Vector2 = p[k]
		var b: Vector2 = p[k + 1]
		var u: Vector2 = out[k]
		var v: Vector2 = out[k + 1]
		if h > 0.0:
			flat(PackedVector2Array([a + u * h, b + v * h, b - v * h, a - u * h]), c)
		if smooth:
			for s: float in [1.0, -1.0]:
				quad(PackedVector2Array([a + u * h * s, b + v * h * s, b + v * (h + 1.0) * s, a + u * (h + 1.0) * s]), PackedColorArray([c, c, clear, clear]))


func draw_circle(at: Vector2, r: float, c: Color, filled: bool = true, wide: float = 1.0, smooth: bool = false) -> void:
	if not filled:
		draw_arc(at, r, 0.0, TAU, clampi(int(r * 1.5) + 10, 12, 64), c, wide, smooth)
		return
	var n: int = pts.size()
	var steps: int = clampi(int(r * 1.5) + 7, 8, 56)
	var clear: Color = Color(c, 0.0)
	var soft: float = 0.5 if smooth else 0.0
	pts.append(at)
	cols.append(c)
	uvs.append(Vector2.ZERO)
	var rings: int = 2 if smooth else 1
	for k in steps:
		var d: Vector2 = Vector2.from_angle(TAU * float(k) / float(steps))
		pts.append(at + d * maxf(0.0, r - soft))
		cols.append(c)
		uvs.append(Vector2.ZERO)
		if smooth:
			pts.append(at + d * (r + soft))
			cols.append(clear)
			uvs.append(Vector2.ZERO)
		var a: int = n + 1 + k * rings
		var b: int = n + 1 + (k + 1) % steps * rings
		idx.append_array([n, a, b])
		if smooth:
			idx.append_array([a, a + 1, b, b, a + 1, b + 1])


func draw_arc(at: Vector2, r: float, a0: float, a1: float, n: int, c: Color, wide: float = 1.0, smooth: bool = false) -> void:
	var p: PackedVector2Array = PackedVector2Array()
	for k in n:
		p.append(at + Vector2.from_angle(lerpf(a0, a1, float(k) / float(maxi(1, n - 1)))) * r)
	draw_polyline(p, c, wide, smooth)


func send(ci: CanvasItem) -> void:
	if not idx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, pts, cols, uvs)
