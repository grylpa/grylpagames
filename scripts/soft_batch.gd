extends RefCounted

# MANY SMOOTH BARS AND DISCS IN TWO DRAWS (2026-12-28; measured on a mid-range phone at its own full resolution): every antialiased draw_line,
# draw_circle and draw_polyline is a draw of its own with a buffer of its own, and a hundred of them held Pickpocket's poster at 40 frames a second.
# Here every bar has the same eight points and every disc the same ring of them, so the lists of corners are made once and kept, and a disc is one
# native transform of a ready circle. All the bars lie under all the discs: for shapes of one color, or that do not overlap. Load by path; a new one in each _draw.
# (scripts/shape_heap.gd is for shapes of any kind, in their own order.)

const AROUND: int = 20                  # points round a disc
const IN: float = 0.5                   # a soft edge reaches this far in,
const OUT: float = 0.75                 # and this far out

var _bars: PackedVector2Array = PackedVector2Array()
var _bar_cols: PackedColorArray = PackedColorArray()
var _dots: PackedVector2Array = PackedVector2Array()
var _dot_cols: PackedColorArray = PackedColorArray()
static var _ring: PackedVector2Array = PackedVector2Array()
static var _bar_idx: PackedInt32Array = PackedInt32Array()
static var _dot_idx: PackedInt32Array = PackedInt32Array()


# from a to b, `ha` and `hb` half its thickness at either end
func bar(a: Vector2, b: Vector2, ha: float, hb: float, c: Color) -> void:
	var n: Vector2 = (b - a).normalized().orthogonal()
	var a0: Vector2 = n * (ha + OUT)
	var a1: Vector2 = n * maxf(ha - IN, 0.0)
	var b0: Vector2 = n * (hb + OUT)
	var b1: Vector2 = n * maxf(hb - IN, 0.0)
	_bars.append_array(PackedVector2Array([a + a0, a + a1, a - a1, a - a0, b + b0, b + b1, b - b1, b - b0]))
	var e: Color = Color(c, 0.0)
	_bar_cols.append_array(PackedColorArray([e, c, c, e, e, c, c, e]))


func dot(at: Vector2, r: float, c: Color) -> void:
	if _ring.is_empty():
		for k in AROUND:
			_ring.append(Vector2.from_angle(TAU * float(k) / float(AROUND)))
	var r1: float = maxf(r - IN, 0.0)
	var r0: float = r + OUT
	_dots.append_array(Transform2D(Vector2(r1, 0.0), Vector2(0.0, r1), at) * _ring)
	_dots.append_array(Transform2D(Vector2(r0, 0.0), Vector2(0.0, r0), at) * _ring)
	var each: PackedColorArray = PackedColorArray()
	each.resize(AROUND)
	each.fill(c)
	_dot_cols.append_array(each)
	each.fill(Color(c, 0.0))
	_dot_cols.append_array(each)


func send(ci: CanvasItem) -> void:
	var n: int = _bars.size() >> 3
	if n > 0:
		while _bar_idx.size() < n * 18:
			var o: int = _bar_idx.size() / 18 * 8
			for k in 3:
				_bar_idx.append_array([o + k, o + k + 1, o + k + 5, o + k, o + k + 5, o + k + 4])
		RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), _bar_idx.slice(0, n * 18), _bars, _bar_cols)
	n = _dots.size() / (AROUND * 2)
	if n > 0:
		var per: int = (AROUND - 2) * 3 + AROUND * 6
		while _dot_idx.size() < n * per:
			var o: int = _dot_idx.size() / per * AROUND * 2
			for k in range(1, AROUND - 1):
				_dot_idx.append_array([o, o + k, o + k + 1])
			for k in AROUND:
				var j: int = (k + 1) % AROUND
				_dot_idx.append_array([o + k, o + AROUND + k, o + AROUND + j, o + k, o + AROUND + j, o + j])
		RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), _dot_idx.slice(0, n * per), _dots, _dot_cols)
	_bars.clear()
	_bar_cols.clear()
	_dots.clear()
	_dot_cols.clear()
