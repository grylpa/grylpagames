extends Control
class_name ChuteView

# WHAT LIES ON THE POOL TABLE the balls roll down in Pockets (2026-11-02), seen from the player's end: the bottles and the chalk on
# its rails, the far rail over the balls that roll out from under it, and the part of the pockets' end that reaches over the cloth
# (scripts/table_end_art.gd). The table itself -- cloth, cushions, rails -- is in the room's picture (scripts/factory_backdrop.gd, 2026-12-25).

const RAIL_W: float = 15.0

# Set by the level: how far in from each side the chute's mouth starts.
var top_inset: float = 40.0:
	set(v):
		top_inset = v
		queue_redraw()
		if _mouth != null:
			_mouth.queue_redraw()

# THE MOUTH IS DRAWN OVER THE ITEMS. The lip and the shadow under it are on their own child, raised
# above the falling item (z_index), so an item slides out from UNDER the top edge into the light. They
# were part of the chute's own drawing, under everything, and an item sliding down covered them.
var _mouth: Control = null
const MOUTH_Z: int = 20

# The table's near end (BucketStage.end_picture): [texture, its rect in this control's space].
var end_picture: Array = []:
	set(v):
		if v != end_picture:
			end_picture = v
			queue_redraw()

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mouth = Control.new()
	_mouth.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mouth.z_index = MOUTH_Z
	_mouth.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mouth.draw.connect(_draw_mouth)
	add_child(_mouth)

func _ready() -> void:
	resized.connect(queue_redraw)
	resized.connect(_mouth.queue_redraw)

# How far down the felt's rect the far rail reaches: nothing rolling on the cloth shows above it.
static func far_rail(h: float) -> float:
	return maxf(h * 0.04, 10.0)

# Left and right wall x at a given depth 0..1, following the trapezoid.
func _edges(t: float) -> Vector2:
	return Vector2(lerpf(top_inset, 0.0, t), lerpf(size.x - top_inset, size.x, t))

func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w < 10.0 or h < 10.0:
		return
	# beer bottles left standing on the side rails (scripts/bottle_art.gd, real 3-D): two far up the
	# table, small, at different depths, and two nearer the front, bigger, also staggered
	_bottles_pending = false
	for spec: Array in [[0.10, -1.0, 0, 0.145], [0.21, 1.0, 1, 0.16], [0.60, 1.0, 2, 0.21], [0.74, -1.0, 3, 0.27]]:
		var t: float = float(spec[0])
		var e: Vector2 = _edges(t)
		var on_left: bool = float(spec[1]) < 0.0
		var rail_x: float = (e.x + lerpf(RAIL_W * 0.7, RAIL_W, t) * 0.45) if on_left else (e.y - lerpf(RAIL_W * 0.7, RAIL_W, t) * 0.45)
		_bottle_3d(Vector2(rail_x, t * h), int(spec[2]), h * float(spec[3]))
	# blue chalk cubes left on the side rails, smaller up the table
	for cspec: Array in [[0.33, -1.0, 11.0], [0.50, 1.0, 13.5]]:
		var tc: float = float(cspec[0])
		var ec: Vector2 = _edges(tc)
		var cleft: bool = float(cspec[1]) < 0.0
		var rw: float = lerpf(RAIL_W * 0.7, RAIL_W, tc)
		var cx: float = (ec.x + rw * 0.5) if cleft else (ec.y - rw * 0.5)
		_chalk(Vector2(cx, tc * h), float(cspec[2]))
	# the near rail's cushion and the pockets' far rims lie on the cloth: the part of their picture that is over the felt
	# (bucket_stage.gd shows the rest, under it)
	if end_picture.size() == 2:
		draw_texture_rect(end_picture[0], end_picture[1], false)

# A cube of blue chalk on a rail, seen a little from above: its lit top with the worn hollow where the
# cue tip is twisted into it, and its shaded front.
func _chalk(c: Vector2, cs: float) -> void:
	draw_rect(Rect2(c + Vector2(-cs * 0.5 + 2.0, -cs * 0.30 + 3.0), Vector2(cs, cs * 0.75)), Color(0, 0, 0, 0.35))
	draw_rect(Rect2(c + Vector2(-cs * 0.5, -cs * 0.30), Vector2(cs, cs * 0.45)), Color(0.35, 0.58, 0.88))
	draw_rect(Rect2(c + Vector2(-cs * 0.5, cs * 0.15), Vector2(cs, cs * 0.30)), Color(0.18, 0.36, 0.66))
	_ellipse(c + Vector2(0.0, -cs * 0.08), cs * 0.24, cs * 0.12, Color(0.14, 0.30, 0.58))

var _bottles_pending: bool = true

func _process(_delta: float) -> void:
	if _bottles_pending:
		queue_redraw()
	else:
		set_process(false)

# A rendered bottle of `kind` standing on a rail at `base`, `bh` tall, with its shadow on the wood.
func _bottle_3d(base: Vector2, kind: int, bh: float) -> void:
	var tex: Texture2D = BottleArt.texture(self, kind, 256)
	if tex == null:
		_bottles_pending = true
		set_process(true)
		return
	var bw: float = bh * BottleArt.ASPECT
	_ellipse(base + Vector2(bh * 0.05, 1.0), bh * 0.16, bh * 0.05, Color(0, 0, 0, 0.45))
	# the render's frame has a little room under the base: put the base on the rail
	draw_texture_rect(tex, Rect2(base.x - bw * 0.5, base.y - bh * 0.93, bw, bh), false)

func _ellipse(c: Vector2, rx: float, ry: float, col: Color) -> void:
	if rx <= 0.5 or ry <= 0.5 or col.a <= 0.001:
		return
	var pts: PackedVector2Array = PackedVector2Array()
	for k in 28:
		var a: float = TAU * float(k) / 28.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)

# The far rail across the top, over the balls: polished wood with its cushion and a shadow on the felt
# below it, so a ball rolls out from under it -- drawn on _mouth.
func _draw_mouth() -> void:
	var h: float = size.y
	if size.x < 10.0 or h < 10.0:
		return
	var t0: Vector2 = _edges(0.0)
	var rail_h: float = far_rail(h)
	_mouth.draw_polygon(PackedVector2Array([Vector2(t0.x, rail_h), Vector2(t0.y, rail_h),
		Vector2(_edges(0.10).y, h * 0.10), Vector2(_edges(0.10).x, h * 0.10)]),
		PackedColorArray([Color(0, 0, 0, 0.35), Color(0, 0, 0, 0.35), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0)]))
	# the rail itself, once more, out of the room's picture (factory_backdrop.gd)
	var all: Rect2 = FactoryBackdrop.place(Rect2(Vector2.ZERO, size))
	var tex: Texture2D = FactoryBackdrop.room()
	var px: Vector2 = tex.get_size() / all.size
	var strip: Rect2 = Rect2(t0.x, 0.0, t0.y - t0.x, rail_h)
	_mouth.draw_texture_rect_region(tex, strip, Rect2((strip.position - all.position) * px, strip.size * px))
