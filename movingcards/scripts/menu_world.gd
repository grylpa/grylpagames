extends "res://scripts/menu_poster3d.gd"

# MOVING CARDS' OPENING POSTER (main.gd menu_backdrop(); see scripts/menu_poster3d.gd): A COURTYARD ON A BRIGHT MORNING, the
# game's own place (a papered room with a lamp until 2026-12-28): an arcade and a blue door, bougainvillea, an orange tree, a cat,
# and a round tiled pool with the cards circling over its water. The courtyard is one ray-marched picture for phones and computers
# (devtools/scenes/movingcards.glsl, make_behind.py). LIVE over it: the cards on their ring -- real thin tiles (a face, a back and
# the edge all round their rounded outline), each facing out, so one coming round to the front turns its FACE to us and going round
# the back shows its BACK -- with their images and shadows in the water, rings where a drop falls, glints, and petals coming
# down. They are placed by the same 3-D camera as the picture (`screen_of`). The faces are glazed memory tiles (menu_card.gd). Not a
# card table (the author: playing cards "looks like a gambling game"). Made up, never the board.

const TILE: Script = preload("res://movingcards/scripts/menu_card.gd")
const BATCH: Script = preload("res://scripts/soft_batch.gd")
const N: int = 7
const SPEED: float = 0.30            # radians a second round the ring
const CARD_W: float = 112.0          # world units
const CARD_T: float = 9.0            # its thickness
const RING_R: float = 190.0
const RING_Y: float = 110.0          # above the tabletop
const POOL_R: float = 228.0          # the water's own radius
const FLOOR_Y: float = -190.0
const PETALS: int = 16

var _cards_layer: Control = null
var _face_tex: Array = []            # per card: [face texture, back texture]
var _baked: bool = false
# the camera, taken apart once for each layout: a point's place on the screen is (_ux . p, _uy . p) / (_uw . p) and a few plain sums (hundreds of
# screen_of() a frame held the poster at 40 frames a second on a phone)
var _rx: Vector3 = Vector3.ZERO
var _ry: Vector3 = Vector3.ZERO
var _rz: Vector3 = Vector3.ZERO
var _ro: Vector3 = Vector3.ZERO
var _rmid: Vector2 = Vector2.ZERO
var _seen_for: String = ""
var _glint_at: PackedVector2Array = PackedVector2Array()
var _rounds: PackedVector2Array = PackedVector2Array()          # a circle in 40 steps
var _edge: PackedVector2Array = PackedVector2Array()            # a card's rounded outline, x right, y down
var _uv_front: PackedVector2Array = PackedVector2Array()
var _uv_back: PackedVector2Array = PackedVector2Array()
var _fan: PackedInt32Array = PackedInt32Array()
var _petal_idx: PackedInt32Array = PackedInt32Array()
var _petal: PackedVector2Array = PackedVector2Array()

func _setup() -> void:
	super._setup()
	if bake_mode:
		return
	_cards_layer = Control.new()
	_cards_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cards_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cards_layer.draw.connect(func() -> void: _draw_cards(_cards_layer))
	add_child(_cards_layer)
	if _top != null:
		move_child(_top, get_child_count() - 1)
	_bake_faces()
	for k in 41:
		_rounds.append(Vector2.from_angle(TAU * float(k) / 40.0))
	_edge = PackedVector2Array(_outline(CARD_W * 0.5))
	for q: Vector2 in _edge:
		_uv_front.append(Vector2(0.5 + q.x / CARD_W, 0.5 + q.y / CARD_W))
		_uv_back.append(Vector2(0.5 - q.x / CARD_W, 0.5 + q.y / CARD_W))          # seen from behind, left and right are swapped
	for k in range(1, _edge.size() - 1):
		_fan.append_array([0, k, k + 1])
	for k in 8:
		var b: float = TAU * float(k) / 8.0
		_petal.append(Vector2(cos(b) * (1.0 + 0.35 * cos(b)), sin(b) * 0.72))
	for i in PETALS:
		for k in range(1, 7):
			_petal_idx.append_array([i * 8, i * 8 + k, i * 8 + k + 1])


func _take_camera() -> void:
	var key: String = "%s %s" % [_vpc.position, _vpc.size]
	if key == _seen_for or _cam3.get_viewport() == null:
		return
	_seen_for = key
	var inv: Transform3D = _cam3.global_transform.affine_inverse()
	var f: float = _vpc.size.x * 0.5 / tan(deg_to_rad(_cam3.fov) * 0.5)          # (KEEP_WIDTH)
	_rmid = _vpc.position + _vpc.size * 0.5
	_rx = Vector3(inv.basis.x.x, inv.basis.y.x, inv.basis.z.x) * 0.01 * f
	_ry = Vector3(inv.basis.x.y, inv.basis.y.y, inv.basis.z.y) * -0.01 * f
	_rz = Vector3(inv.basis.x.z, inv.basis.y.z, inv.basis.z.z) * -0.01
	_ro = Vector3(inv.origin.x * f, -inv.origin.y * f, -inv.origin.z)
	_glint_at.clear()
	for i in 26:
		var a3: float = TAU * _hash(float(i) + 0.5)
		var r3: float = 215.0 * sqrt(_hash(float(i) * 2.3 + 4.0))
		_glint_at.append(_spot(Vector3(cos(a3) * r3, 0.0, sin(a3) * r3)))


# screen_of, from the plain fields
func _spot(p: Vector3) -> Vector2:
	return _rmid + Vector2(_rx.dot(p) + _ro.x, _ry.dot(p) + _ro.y) / (_rz.dot(p) + _ro.z)

# every card's face and back rendered once, all in ONE frame (never a hold-up), to lay on the 3-D cards
func _bake_faces() -> void:
	var px: int = 192
	var vps: Array = []
	for k in N:
		for face in [true, false]:
			var vp: SubViewport = SubViewport.new()
			vp.size = Vector2i(px, px)
			vp.transparent_bg = true
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			var tile: Node2D = TILE.new()
			tile.set("number", k + 1)
			tile.set("flat", true)
			tile.set("face_up", face)
			tile.position = Vector2(px, px) * 0.5
			tile.scale = Vector2.ONE * (float(px) / float(TILE.S))
			vp.add_child(tile)
			add_child(vp)
			vps.append(vp)
	await RenderingServer.frame_post_draw
	_face_tex.clear()
	for k in N:
		var pair: Array = []
		for j in 2:
			var vp2: SubViewport = vps[k * 2 + j]
			var img: Image = vp2.get_texture().get_image()
			vp2.queue_free()
			if img != null:
				img.generate_mipmaps()
			pair.append(ImageTexture.create_from_image(img) if img != null else null)
		_face_tex.append(pair)
	_baked = true

# --- the camera and the room: real 3-D, baked -------------------------------------------------------------------

func _baked_path() -> String:
	return "res://movingcards/art/menu_court.webp"

func _eye() -> Vector3:
	return Vector3(0.0, 330.0, 1250.0)

func _aim() -> Vector3:
	return Vector3(0.0, 90.0, -120.0)

func _fov() -> float:
	return 33.0

func _frame_frac() -> float:
	return 0.52 if mobile else 0.62

func _depth(p: Vector3) -> float:
	return (p - _eye()).dot((_aim() - _eye()).normalized())

func _tick(delta: float) -> void:
	super._tick(delta)
	if bake_mode or _cards_layer == null:
		return
	_cards_layer.queue_redraw()

func _ell_proj(d: CanvasItem, c: Vector3, r: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for k in 40:
		pts.append(_spot(c + Vector3(_rounds[k].x * r, 0.0, _rounds[k].y * r)))
	d.draw_colored_polygon(pts, col)

# --- the cards: thin boxes riding the ring, their faces and backs mapped from the baked tiles ---------------

func _hash(i: float) -> float:
	return fposmod(sin(i * 12.9898) * 43758.5453, 1.0)


# a ring on the water, as seen from here; only the part inside the pool
func _ring(d: Control, c: Vector3, r: float, col: Color, wide: float) -> void:
	var run: PackedVector2Array = PackedVector2Array()
	for k in 41:
		var p: Vector3 = c + Vector3(_rounds[k].x * r, 0.0, _rounds[k].y * r)
		if Vector2(p.x, p.z).length() < POOL_R - 4.0:
			run.append(_spot(p))
		else:
			if run.size() > 1:
				d.draw_polyline(run, col, wide, true)
			run.clear()
	if run.size() > 1:
		d.draw_polyline(run, col, wide, true)


func _draw_water(d: Control, spots: Array) -> void:
	var bars: RefCounted = BATCH.new()
	for k in N:
		var c: Vector3 = spots[k]
		# its shadow, away from the sun; and its image, standing on its head in the water, broken up by the ripples
		_ell_proj(d, Vector3(c.x + 26.0, 0.0, c.z - 24.0), 40.0, Color(0.0, 0.05, 0.12, 0.16))
		var a: float = t * SPEED + TAU * float(k) / float(N)
		var wide: float = CARD_W * 0.5 * maxf(absf(cos(a)), 0.10)
		var foot: Vector2 = _spot(Vector3(c.x, 0.0, c.z))
		# (inside the water's near edge alone)
		var rim: float = _spot(Vector3(c.x, 0.0, sqrt(maxf(POOL_R * POOL_R - c.x * c.x, 0.0)))).y - 6.0
		var tint: Color = Color(0.93, 0.90, 0.82) if cos(a) > 0.0 else (TILE.HUES[k % TILE.HUES.size()] as Color)
		for i in 7:
			var down: float = 34.0 + 17.0 * float(i)
			var at_: Vector2 = _spot(Vector3(c.x, -c.y + CARD_W * 0.5 - down + 34.0, c.z))
			var y: float = foot.y + (at_.y - foot.y) * 0.62
			if y > rim:
				break
			var sway: float = 4.0 * sin(t * 2.1 + float(i) * 1.3 + float(k))
			var half: float = wide * (0.62 + 0.10 * sin(t * 1.7 + float(i) * 2.0))
			bars.bar(Vector2(at_.x - half + sway, y), Vector2(at_.x + half + sway, y), 2.5, 2.5, Color(tint.r, tint.g, tint.b, 0.26 - 0.026 * float(i)))
	bars.send(d)
	# drops: a ring opening, now here, now there
	for i in 4:
		var u: float = t / 3.6 + float(i) * 0.25
		var one: float = floorf(u)
		var v: float = u - one
		var way_: float = TAU * _hash(one * 7.0 + float(i) * 3.1)
		var far: float = 170.0 * sqrt(_hash(one * 3.0 + float(i) * 9.7))
		var c2: Vector3 = Vector3(cos(way_) * far, 0.0, sin(way_) * far)
		for j in 2:
			var w: float = v - 0.16 * float(j)
			if w > 0.0:
				_ring(d, c2, 8.0 + 95.0 * w, Color(0.92, 1.0, 1.0, 0.42 * (1.0 - v) * minf(w * 8.0, 1.0)), 1.6)
	# the sun on the ripples
	for i in 26:
		var how: float = pow(0.5 + 0.5 * sin(t * (0.9 + _hash(float(i) * 5.1)) + float(i) * 2.4), 6.0)
		if how > 0.03:
			var p3: Vector2 = _glint_at[i]
			var l3: float = 5.0 + 6.0 * how
			bars.bar(p3 - Vector2(l3, 0.0), p3 + Vector2(l3, 0.0), 0.9, 0.9, Color(1.0, 1.0, 0.94, 0.75 * how))
	bars.send(d)


# petals of the bougainvillea, turning as they come down across the court
func _draw_petals(d: Control) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	var cols: PackedColorArray = PackedColorArray()
	for i in PETALS:
		var f: float = float(i)
		var life: float = 11.0 + 5.0 * _hash(f * 3.3)
		var u: float = t / life + _hash(f * 7.7)
		var v: float = u - floorf(u)
		var s1: float = _hash(floorf(u) * 5.0 + f * 1.9)
		var p: Vector3 = Vector3(-430.0 + 560.0 * v * (0.4 + s1) + 26.0 * sin(t * 1.1 + f), 560.0 - 740.0 * v, -480.0 + 760.0 * _hash(f * 2.9 + 1.0))
		var c: Vector2 = _spot(p)
		var big: float = 7.0 * 1250.0 / maxf(_depth(p), 1.0)
		var turn: float = t * (0.8 + s1) + f
		var flip: float = 0.35 + 0.65 * absf(sin(t * 1.9 + f * 2.0))
		var a: float = smoothstep(0.0, 0.08, v) * (1.0 - smoothstep(0.90, 1.0, v))
		pts.append_array(Transform2D(turn, c) * (Transform2D(Vector2(big, 0.0), Vector2(0.0, big * flip), Vector2.ZERO) * _petal))
		var col: Color = Color(0.93, 0.22, 0.52, a) if i % 3 != 0 else Color(0.98, 0.46, 0.68, a)
		cols.append_array(PackedColorArray([col, col, col, col, col, col, col, col]))
	RenderingServer.canvas_item_add_triangle_array(d.get_canvas_item(), _petal_idx, pts, cols)


func _draw_cards(d: Control) -> void:
	if _cam3 == null:
		return
	_take_camera()
	if _glint_at.is_empty():
		return
	var spots: Array = []
	for k in N:
		var a: float = t * SPEED + TAU * float(k) / float(N)
		spots.append(Vector3(sin(a) * RING_R, RING_Y + 10.0 * sin(t * 1.1 + float(k)), cos(a) * RING_R))
	_draw_water(d, spots)
	if _baked:
		var items: Array = []
		for k in N:
			items.append([_depth(spots[k]), k])
		items.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))      # far first
		for it: Array in items:
			_card_box(d, int(it[1]), t * SPEED + TAU * float(it[1]) / float(N), spots[int(it[1])])
	_draw_petals(d)

# THE CARD AS A ROUNDED TILE IN 3-D (a square box behind the rounded face showed its corners, "like it's
# printed on a square glass box", the author): the face and the back are the tile's rounded outline, the edge
# runs all round that outline, each piece of it lit by the way it faces
func _outline(hw: float) -> Array:
	var pts: Array = []
	var rad: float = hw * float(TILE.RADIUS) / (float(TILE.S) * 0.5)
	var corners: Array = [Vector2(hw - rad, -(hw - rad)), Vector2(hw - rad, hw - rad), Vector2(-(hw - rad), hw - rad), Vector2(-(hw - rad), -(hw - rad))]
	for ci in 4:
		for k in 5:
			var ang: float = -PI * 0.5 + PI * 0.5 * float(ci) + PI * 0.5 * float(k) / 4.0
			pts.append(Vector2(corners[ci]) + Vector2(cos(ang), sin(ang)) * rad)
	return pts          # x right, y DOWN, in the card's plane

func _card_box(d: Control, k: int, a: float, c: Vector3) -> void:
	# the card faces out from the ring (its normal along the radius), tilted back a touch, rocking gently
	var side: Vector3 = Vector3(cos(a), 0.0, -sin(a))
	var tilt: float = 0.12 + 0.05 * sin(t * 1.3 + float(k))
	var n: Vector3 = (Vector3(sin(a), 0.0, cos(a)) * cos(tilt) + Vector3.UP * sin(tilt)).normalized()
	var up: Vector3 = n.cross(side).normalized()
	var ht: float = CARD_T * 0.5
	var from: Vector3 = _eye() - c
	# which face we see, tested from the eye to THAT face (not to the card's center: at the sides of the ring the
	# two differ, and the card flipped a frame early or late -- a jump)
	var show_front: bool = n.dot(from) - ht > 0.0
	# both outlines on the screen: a card's plane is flat, so each corner is its center's place and two steps along the plane, all three sums before the division
	var m: int = _edge.size()
	var faces: Array = [PackedVector2Array(), PackedVector2Array()]
	var s3: Vector3 = Vector3(_rx.dot(side), _ry.dot(side), _rz.dot(side))
	var u3: Vector3 = Vector3(_rx.dot(up), _ry.dot(up), _rz.dot(up))
	for j in 2:
		var o: Vector3 = c + n * (ht if j == 0 else -ht)
		var o3: Vector3 = Vector3(_rx.dot(o), _ry.dot(o), _rz.dot(o)) + _ro
		var pts: PackedVector2Array = PackedVector2Array()
		for q: Vector2 in _edge:
			var h: Vector3 = o3 + s3 * q.x - u3 * q.y
			pts.append(Vector2(h.x, h.y) / h.z + _rmid)
		faces[j] = pts
	# the edge all round: a strip between face and back for each step of the outline, drawn where it faces us; one draw
	var front: PackedVector2Array = faces[0]
	var back: PackedVector2Array = faces[1]
	var sun_: Vector3 = Vector3(-0.4, 0.8, 0.4).normalized()
	var from2: Vector2 = Vector2(side.dot(from), -up.dot(from))
	var sun2: Vector2 = Vector2(side.dot(sun_), -up.dot(sun_))
	var strip: PackedVector2Array = PackedVector2Array()
	var shade: PackedColorArray = PackedColorArray()
	var idx: PackedInt32Array = PackedInt32Array()
	for i in m:
		var i2: int = (i + 1) % m
		var out: Vector2 = (_edge[i] + _edge[i2]) * 0.5
		var far: float = out.length()
		out /= far
		if out.dot(from2) <= far:
			continue
		var lit: float = clampf(0.55 + 0.45 * out.dot(sun2), 0.35, 1.0)
		var col: Color = Color(0.92 * lit, 0.88 * lit, 0.80 * lit)
		var k0: int = strip.size()
		strip.append_array(PackedVector2Array([front[i], front[i2], back[i2], back[i]]))
		shade.append_array(PackedColorArray([col, col, col, col]))
		idx.append_array([k0, k0 + 1, k0 + 2, k0, k0 + 2, k0 + 3])
	if not idx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(d.get_canvas_item(), idx, strip, shade)
	# the face toward the camera, the baked tile laid on its rounded outline in perspective
	var tex: Texture2D = _face_tex[k][0 if show_front else 1]
	if tex == null:
		return
	var lit_k: float = clampf(0.72 + 0.28 * absf(n.dot(from.normalized())), 0.0, 1.0)
	var cols: PackedColorArray = PackedColorArray()
	cols.resize(m)
	cols.fill(Color(lit_k, lit_k, lit_k))
	RenderingServer.canvas_item_add_triangle_array(d.get_canvas_item(), _fan, faces[0 if show_front else 1], cols, _uv_front if show_front else _uv_back,
		PackedInt32Array(), PackedFloat32Array(), tex.get_rid())


func _paint_top(full: Vector2, _bottom: float) -> void:
	# (the pitch lies over a bright sky: it is deeper up there, all the way across, and fades out below the words)
	var y: float = 185.0 if mobile else 128.0
	var deep: Color = Color(0.02, 0.10, 0.26, 0.40)
	var none: Color = Color(deep.r, deep.g, deep.b, 0.0)
	cv.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(full.x, 0.0), Vector2(full.x, y), Vector2(0.0, y)]), PackedColorArray([deep, deep, deep, deep]))
	cv.draw_polygon(PackedVector2Array([Vector2(0.0, y), Vector2(full.x, y), Vector2(full.x, y * 1.9), Vector2(0.0, y * 1.9)]), PackedColorArray([deep, deep, none, none]))
	title("Moving Cards", "Remember moving cards", Color(1.0, 0.97, 0.88), Color(0.03, 0.12, 0.26), Color(0.05, 0.20, 0.40, 0.35))
