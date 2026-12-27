extends Area2D

signal card_pressed(p, card_id)

const CardArt = preload("res://movingcards/scripts/card_art.gd")

var end_pixel_pos: Vector2 = Vector2.ZERO
var id: int = 0

# THE CARD IS A GLAZED TILE, LIKE THE POSTER'S (2026-12-11; the author: "improve the cards' movement; make the cards look
# like the poster's cards"). It is drawn as a real 3-D tile seen a little from the front: a face and a back (baked
# pictures, card_art.gd) on the two sides of a body CARD_T thick, the body's edge showing below the top and lit by the
# way each part of it faces. Flipping TURNS the tile about its upright axis -- the face narrows, the edge swings into
# view on one side and the other face comes round -- lifting it a little off the table as it turns. Moving, it is MOVED BY
# A HAND (see move_card): reached for, pressed off center, slid along the table with a human reach's speed, twisting as
# it is dragged, a hair past its place and back, squared up as it is set down. It used to be a cream square with a gold inset line, flipped by squashing it to a
# line, and slid at one speed from the first frame to the last.
#
# The old sprites and labels in card.tscn are hidden; everything is drawn here. Only while it turns or moves is the tile
# redrawn; at rest its few shapes stand.

const S: float = CardArt.S
const CARD_T: float = 8.0              # the tile's thickness
const OBLIQUE: float = 0.55            # how much of the thickness the view shows below the top (seen a little from the front)
const LIGHT: Vector3 = Vector3(-0.42, -0.62, 0.66)    # from the upper left, above (y is down the screen)
const MARK_RIGHT: Color = Color(0.20, 0.72, 0.30)
const MARK_WRONG: Color = Color(0.86, 0.20, 0.18)
const BODY: Color = Color(0.92, 0.88, 0.80)           # the fired clay of the edge, as on the poster

var bow: float = 0.0
var start_pixel_pos: Vector2 = Vector2.ZERO
var _travel: float = 0.0    # 0..1 of the trip's time
var _span: float = 0.0
var _mark: int = 0          # 0 none, 1 right, -1 wrong
var _back_idx: int = 0

# the pose the tile is drawn in
var _turn: float = 0.0      # 0 face up .. PI back up
var _lift: float = 0.0      # units off the table
var _lean: float = 0.0      # radians, in the table's plane

static var _shadow_tex: Texture2D = null
static var _outline: PackedVector2Array = PackedVector2Array()
static var _normals: PackedVector2Array = PackedVector2Array()

func _ready() -> void:
	for n: String in ["CardBack", "CardFront", "CardLabel", "CardBorder"]:
		var c: CanvasItem = get_node_or_null(n) as CanvasItem
		if c != null:
			c.hide()
	if _outline.is_empty():
		var r: Rect2 = Rect2(-S * 0.5, -S * 0.5, S, S)
		_outline = CardArt.rounded(r, CardArt.RADIUS, 7)
		_normals.resize(_outline.size())
		var m: int = _outline.size()
		for i in m:
			var e: Vector2 = _outline[(i + 1) % m] - _outline[i]
			_normals[i] = Vector2(e.y, -e.x).normalized()   # outward (the outline runs clockwise on screen)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_process(false)

func set_id(_id: int) -> void:
	id = _id
	_back_idx = int(MovingCardsG.back_order[id % MovingCardsG.back_order.size()])
	queue_redraw()

func _on_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if event.is_action_pressed("lclick"):
		card_pressed.emit(position, id)

# --- turning over ---------------------------------------------------------------------------------------------------
# A quarter of a second, turned about the upright axis on an ease, lifted at the middle of the turn.
const FLIP_S: float = 0.26
const FLIP_LIFT: float = 9.0
var _face_up: bool = true
var _flip_from: float = 0.0
var _flip_to: float = 0.0
var _flip_t: float = -1.0           # < 0: not turning

func _flip_to_side(up: bool) -> void:
	if up == _face_up:
		return
	_face_up = up
	MovingCardsG.game.play_sound("flip")      # (one player: cards turning together sound as one flick)
	_flip_from = _turn
	# always turn the same way round (face up at 0, back up at PI), from wherever a turn left it
	_flip_to = 0.0 if up else PI
	_flip_t = 0.0
	set_process(true)

func hide_card() -> void:
	_flip_to_side(false)

func reveal_card() -> void:
	_flip_to_side(true)

func is_turning() -> bool:
	return _flip_t >= 0.0

func _process(delta: float) -> void:
	if _flip_t < 0.0:
		set_process(false)
		return
	_flip_t = minf(1.0, _flip_t + delta / FLIP_S)
	var e: float = _flip_t * _flip_t * (3.0 - 2.0 * _flip_t)
	_turn = lerpf(_flip_from, _flip_to, e)
	_lift = maxf(_lift_of_trip(), FLIP_LIFT * sin(PI * _flip_t))
	if _flip_t >= 1.0:
		_flip_t = -1.0
		_turn = _flip_to
		_lift = _lift_of_trip()
	queue_redraw()

# --- moving ---------------------------------------------------------------------------------------------------------

func begin_move(from: Vector2, to: Vector2, side_bow: float) -> void:
	start_pixel_pos = from
	end_pixel_pos = to
	bow = side_bow
	_travel = 0.0
	_span = from.distance_to(to)
	_twist_v = 0.0
	_twist_raw = 0.0
	_lean = 0.0
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	# a person's trips are never alike: a little faster or slower, a short reach to the card first
	_dur = (_span / maxf(1.0, MovingCardsG.card_move_speed)) * rng.randf_range(0.90, 1.10)
	var pace: float = clampf(200.0 / maxf(1.0, MovingCardsG.card_move_speed), 0.5, 1.4)
	_reach = rng.randf_range(0.07, 0.17) * pace
	# where the fingertip presses: off the center, at a random side of it
	_grab = Vector2.from_angle(rng.randf() * TAU) * S * rng.randf_range(0.20, 0.34)
	_overshoot = minf(3.0 / maxf(1.0, _span), 0.03)

# MOVED BY A HAND (2026-12-11; the author: "something that felt like a person is moving the cards"). Each card is reached for
# (a short pause, `_reach`), pressed by a fingertip at a point off its center (`_grab`) and SLID along the table -- barely
# lifted -- with the bell-shaped speed of a human reach (the minimum-jerk curve: no steady stretch, no corner in the
# speed), running a hair past its place and drawn back onto it. Dragged off center, the card TWISTS as it goes, its
# center trailing behind the finger (`_twist`), and is squared up as it is set down. Each trip is a little faster or
# slower than the last. The time a trip takes is still its length at `card_move_speed`, give or take a tenth.
const MOVE_LIFT: float = 2.5
const TWIST_MAX: float = 0.28
const SETTLE: float = 0.86          # the share of the trip spent getting there (with the overshoot); the rest draws back
var _dur: float = 1.0
var _reach: float = 0.0
var _grab: Vector2 = Vector2.ZERO
var _overshoot: float = 0.0
var _twist_v: float = 0.0
var _twist_raw: float = 0.0

func move_card(delta: float) -> bool:
	if _span < 1.0:
		# never given a path (a stationary level): fall back to a straight approach
		var u: Vector2 = end_pixel_pos - position
		var d: float = u.length()
		if d < 1.0 or MovingCardsG.card_move_speed * delta >= d:
			position = end_pixel_pos
			return false
		position += (u / d) * MovingCardsG.card_move_speed * delta
		return true
	if is_turning():
		return true
	if _reach > 0.0:
		_reach -= delta
		return true
	var prev: Vector2 = position
	_travel = minf(1.0, _travel + delta / maxf(0.05, _dur))
	var s: float = _human(_travel)
	# sin() is zero at both ends, so the arc starts and finishes exactly on the endpoints the level laid out
	var along: Vector2 = start_pixel_pos.lerp(end_pixel_pos, s)
	var side: Vector2 = (end_pixel_pos - start_pixel_pos).normalized().orthogonal()
	position = along + side * bow * sin(PI * clampf(s, 0.0, 1.0))
	_lift = _lift_of_trip()
	_twist(position - prev, delta)
	queue_redraw()
	if _travel >= 1.0:
		position = end_pixel_pos
		_lean = 0.0
		_lift = 0.0
		_travel = 0.0
		_span = 0.0
		queue_redraw()
		return false
	return true

# The card turns in the table's plane so its center trails the fingertip: the turn grows with how far it is dragged and
# with how far the line from finger to center is from pointing straight back. Over the last part of the trip the hand
# squares it up (eased to 0, never snapped).
func _twist(step: Vector2, delta: float) -> void:
	var dist: float = step.length()
	if dist > 0.01:
		var to_center: Vector2 = (-_grab).rotated(_twist_raw).normalized()
		var back: Vector2 = -step / dist
		var want: float = to_center.cross(back) * dist / S * 1.6
		_twist_v = lerpf(_twist_v, want / maxf(delta, 0.001), clampf(delta * 18.0, 0.0, 1.0))
		_twist_raw = clampf(_twist_raw + _twist_v * delta, -TWIST_MAX, TWIST_MAX)
	# squared up over the last part: the shown turn is the twist times a factor easing to exactly 0
	var squaring: float = clampf((_travel - 0.60) / 0.40, 0.0, 1.0)
	_lean = _twist_raw * (1.0 - squaring * squaring * (3.0 - 2.0 * squaring))

func _lift_of_trip() -> float:
	if _span < 1.0 or _travel <= 0.0:
		return 0.0
	var up: float = clampf(_travel / 0.10, 0.0, 1.0)
	var down: float = clampf((1.0 - _travel) / 0.10, 0.0, 1.0)
	return MOVE_LIFT * (up * up * (3.0 - 2.0 * up)) * (down * down * (3.0 - 2.0 * down))

# the minimum-jerk curve of a human reach: 0 to 1, its speed a bell that starts and ends at rest
static func _min_jerk(t: float) -> float:
	var u: float = clampf(t, 0.0, 1.0)
	return u * u * u * (10.0 - 15.0 * u + 6.0 * u * u)

# the share of the way at time t: a reach a hair past the place, then drawn back onto it
func _human(t: float) -> float:
	if t < SETTLE:
		return _min_jerk(t / SETTLE) * (1.0 + _overshoot)
	return 1.0 + _overshoot - _overshoot * _min_jerk((t - SETTLE) / (1.0 - SETTLE))

func clicked(correct: bool) -> void:
	_mark = 1 if correct else -1
	queue_redraw()

# --- drawing --------------------------------------------------------------------------------------------------------
# A point of the tile (x, y in its plane, z through it: +z the face's side) to the screen: leaned in the table's plane,
# turned about the upright axis, lifted, and seen a little from the front (a part further down through the tile shows
# lower on the screen, by OBLIQUE of its depth).

func _pt(p: Vector2, z: float) -> Vector2:
	var q: Vector2 = p.rotated(_lean)
	var c: float = cos(_turn)
	var sn: float = sin(_turn)
	var x: float = q.x * c + z * sn
	var zz: float = -q.x * sn + z * c
	var grow: float = 1.0 + _lift * 0.006
	return Vector2(x, q.y - zz * OBLIQUE) * grow - Vector2(0.0, _lift * OBLIQUE)

func _shade(n: Vector3) -> float:
	return clampf(0.62 + 0.42 * n.normalized().dot(LIGHT.normalized()), 0.4, 1.08)

func _draw() -> void:
	if _outline.is_empty():
		return
	var m: int = _outline.size()
	var ht: float = CARD_T * 0.5
	var c: float = cos(_turn)
	var sn: float = sin(_turn)
	# the shadow on the table: the tile's footprint, further off and softer the higher it is
	if _shadow_tex == null:
		_shadow_tex = _make_shadow()
	var w: float = S * maxf(absf(c), 0.12) + CARD_T * absf(sn)
	var soft: float = 8.0 + _lift * 0.9
	var off: Vector2 = Vector2(3.0, 5.0) + Vector2(0.55, 0.9) * _lift
	draw_set_transform(off, _lean, Vector2.ONE)
	draw_texture_rect(_shadow_tex, Rect2(Vector2(-w * 0.5 - soft, -S * 0.5 - soft + ht * OBLIQUE), Vector2(w + soft * 2.0, S + soft * 2.0)),
		false, Color(1, 1, 1, clampf(1.0 - _lift * 0.025, 0.45, 1.0)))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# which side looks at us: the view runs toward (0, OBLIQUE, 1) in the tile's turned frame
	var view: Vector3 = Vector3(0.0, OBLIQUE, 1.0)
	var front_n: Vector3 = Vector3(sn, 0.0, c)
	var face_side: float = 1.0 if front_n.dot(view) >= 0.0 else -1.0
	# the edge: a strip for each step of the outline, where it faces us, lit by the way it faces
	for i in m:
		var j: int = (i + 1) % m
		var nn: Vector2 = _normals[i].rotated(_lean)
		var en: Vector3 = Vector3(nn.x * c, nn.y, -nn.x * sn)
		if en.dot(view) <= 0.0:
			continue
		var k: float = _shade(en)
		var poly: PackedVector2Array = PackedVector2Array([_pt(_outline[i], ht), _pt(_outline[j], ht), _pt(_outline[j], -ht), _pt(_outline[i], -ht)])
		if absf(_area(poly)) < 0.05:
			continue
		draw_colored_polygon(poly, Color(BODY.r * k, BODY.g * k * 0.98, BODY.b * k * 0.94))
	# the side toward us, its picture laid on the outline
	var z: float = ht * face_side
	var pts: PackedVector2Array = PackedVector2Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	for p in _outline:
		pts.append(_pt(p, z))
		# the back is seen from behind: its picture runs the other way across
		var ux: float = p.x if face_side > 0.0 else -p.x
		uvs.append(Vector2(ux / S + 0.5, p.y / S + 0.5))
	if absf(_area(pts)) < 1.0:
		return
	var tex: Texture2D = CardArt.face(id) if face_side > 0.0 else CardArt.back(_back_idx)
	# shaded only by how far it is turned from lying flat (flat, it is the picture exactly as baked)
	var k2: float = minf(1.0, _shade(front_n * face_side) / _shade(Vector3(0.0, 0.0, 1.0)))
	var tint: Color = Color(k2, k2, k2)
	var cols: PackedColorArray = PackedColorArray()
	cols.resize(pts.size())
	cols.fill(tint)
	draw_polygon(pts, cols, uvs, tex)
	# the rim, smoothed: the polygon itself is not anti-aliased
	var rim: PackedVector2Array = pts.duplicate()
	rim.append(pts[0])
	draw_polyline(rim, Color(0.35, 0.30, 0.24, 0.35), 1.0, true)
	# a tap's mark on the face: a thick ring in green or red and a wash of the same color
	if _mark != 0 and face_side > 0.0:
		var mcol: Color = MARK_RIGHT if _mark > 0 else MARK_WRONG
		draw_colored_polygon(pts, Color(mcol, 0.20))
		var inner: PackedVector2Array = PackedVector2Array()
		for p in _outline:
			inner.append(_pt(p * ((S * 0.5 - 3.0) / (S * 0.5)), z))
		inner.append(inner[0])
		draw_polyline(inner, mcol, 6.0, true)

static func _area(poly: PackedVector2Array) -> float:
	var a: float = 0.0
	var n: int = poly.size()
	for i in n:
		a += poly[i].cross(poly[(i + 1) % n])
	return a * 0.5

# ONE pre-blurred texture drawn filtered (hard-edged rects snapped from pixel to pixel as the card moved and flickered)
static func _make_shadow() -> Texture2D:
	var n: int = 64
	var img: Image = Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var px: float = (absf(float(x) + 0.5 - n * 0.5) - n * 0.5 + 14.0) / 14.0
			var py: float = (absf(float(y) + 0.5 - n * 0.5) - n * 0.5 + 14.0) / 14.0
			var d: float = Vector2(maxf(px, 0.0), maxf(py, 0.0)).length()
			var a: float = clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.12, 0.05, 0.02, 0.34 * a * a * (3.0 - 2.0 * a)))
	return ImageTexture.create_from_image(img)
