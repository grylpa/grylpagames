extends Area2D

# ONE PERSON IN THE SQUARE, three-quarter view (2026-11-15, the third try -- see plaza.gdshader).
# Seen steeply from above and a little in front:
#   UMBRELLA   someone under an umbrella: the courier at the fountain, and the people at the eight
#              spots to choose from. The CANOPY is seen almost from above -- a round umbrella of
#              eight panels, foreshortened a little -- so its PRINT (`texture_idx`, one of PRINTS) and
#              colors read whole, as in the top view; below its front edge the person: an open coat with a
#              belt, one arm hanging, trousers, shoes. (Until 2026-12-26 a dark smudge 20 units tall: "is there
#              a person there???" -- the author.) The coat is random and means nothing: always a MUTED color, so it
#              is never taken for an umbrella's.
#   LOOKOUT    the one glimpsed at a spot in the lightning: a yellow raincoat under a SEE-THROUGH
#              umbrella -- the same size and drawing as every umbrella, the only clear one. (Tried and
#              dropped the same day: a yellow figure from straight above read as an eye; a whole
#              person, raised torch and all, was too big and too dull beside the umbrellas.)
#   PASSERBY   clutter on the later levels: a person under a plain black umbrella.
# The origin is at the FEET. The level scales the whole. All of it is ONE draw (scripts/shape_heap.gd).
# THE UMBRELLA STANDS OUT FROM WHATEVER IS BEHIND IT: a soft dark halo round it (on lamplit cobbles), a dark edge on a
# light or middling canopy, a LIGHT edge on a dark one (on the night's dark stones), and it shades the coat below it.

signal need_to_remove_agent(agent)
signal agent_pressed(agent)

enum Kind { UMBRELLA, LOOKOUT, PASSERBY }

# The seven canopy prints (the top view's, which read best): nothing on it, alternate panels, a dot
# in each panel, a band round the rim, a disc at the top, one half, the ribs picked out.
const PRINTS: Array = ["plain", "stripes", "dots", "rim", "cap", "half", "ribs"]
const R: float = 46.0                     # canopy radius
const SQUASH: float = 0.80                # the canopy seen not quite from straight above
const CANOPY_C: Vector2 = Vector2(0.0, -80.0)
const HEAP: GDScript = preload("res://scripts/shape_heap.gd")
const LOOKOUT_COAT: Color = Color(0.98, 0.80, 0.12)
const COATS: Array = [Color(0.66, 0.57, 0.44), Color(0.45, 0.53, 0.64), Color(0.64, 0.62, 0.57),
	Color(0.47, 0.54, 0.45), Color(0.60, 0.44, 0.39), Color(0.46, 0.47, 0.57), Color(0.56, 0.47, 0.54)]

var board_pos: Vector2i = Vector2i.ZERO
var time_created_ms: float = 0.0
var color: Array = [Color(1, 1, 1, 1), Color(1, 1, 1, 1)]
var time_to_hide_ms: float = 2000.0
var is_correct: bool = false
var is_correct_shape: bool = false
var is_correct_direction: bool = false
var is_model: bool = false
var id: int = 0
var timed_out: bool = false
var texture_idx: int = 0                  # the PRINT (the name is kept from the sprite days)
var kind: int = Kind.UMBRELLA
var spin: float = 0.0                     # the canopy's turn (the level matches the courier's)
var mark: int = 0                         # 0 none, 1 right, 2 wrong, 3 "it was here"
var light: Color = Color(1, 1, 1)         # the light on the figure (strong cold flash, warm lamps)
var coat: Color = COATS[0]
var arm: float = 1.0                      # the side the free arm hangs on (the other hand holds the umbrella)
var game: GenericGameUtil = null

static var next_agent_texture_idx: int = 0

func _ready() -> void:
	game = DidiG.game
	time_created_ms = game.game_time
	var spr: Node = get_node_or_null("%SpriteLR")
	if spr != null:
		spr.visible = false               # the old flat sprite; everything is drawn now
	spin = randf() * TAU
	coat = COATS[randi() % COATS.size()]
	arm = 1.0 if fmod(spin, 0.4) < 0.2 else -1.0
	# the tap area: the umbrella and the person under it
	var cs: CollisionShape2D = get_node_or_null("AgentShape") as CollisionShape2D
	if cs != null:
		var rect: RectangleShape2D = RectangleShape2D.new()
		rect.size = Vector2(2.0 * R, 100.0)
		cs.shape = rect
		cs.position = Vector2(0.0, CANOPY_C.y + 8.0)
	queue_redraw()

func set_rand_texture(index_to_avoid: int = -1) -> int:
	while true:
		texture_idx = next_agent_texture_idx
		next_agent_texture_idx = (next_agent_texture_idx + 1) % PRINTS.size()
		if texture_idx != index_to_avoid:
			queue_redraw()
			return texture_idx
	return 0

func set_texture(idx: int) -> void:
	texture_idx = idx % PRINTS.size()
	queue_redraw()

func set_colors(_color: Array) -> void:
	color = _color.duplicate(true)
	queue_redraw()

func set_kind(k: int) -> void:
	kind = k
	queue_redraw()

func set_mark(m: int) -> void:
	mark = m
	queue_redraw()

func set_light(c: Color) -> void:
	if not c.is_equal_approx(light):
		light = c
		queue_redraw()

func set_pos(p: Vector2, _dir: int) -> void:
	position = p

# the whole of it on the SCREEN, umbrella to shoes: what the tutorial frames
func screen_frame() -> Rect2:
	return get_global_transform_with_canvas() * Rect2(-R - 4.0, CANOPY_C.y - R * SQUASH - 6.0, 2.0 * R + 8.0, R * SQUASH - CANOPY_C.y + 14.0)

func _on_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if event.is_action_pressed("lclick"):
		agent_pressed.emit(self)

func _process(_delta: float) -> void:
	var tm: float = game.game_time
	if tm - time_created_ms >= time_to_hide_ms and not timed_out:
		visible = false
		timed_out = true
		need_to_remove_agent.emit(self)

func _l(c: Color) -> Color:
	return Color(minf(1.0, c.r * light.r), minf(1.0, c.g * light.g), minf(1.0, c.b * light.b), c.a)

func _draw() -> void:
	var h: RefCounted = HEAP.new()
	_blob(h, Vector2(6.0, 1.0), 34.0, 11.0, 0.55)                            # on the wet stones
	if kind != Kind.LOOKOUT and not _is_dark():                               # (nothing dark behind a clear or a dark canopy)
		_halo(h)
	if mark != 0:
		var mc: Color = Color(0.35, 1.0, 0.45)
		if mark == 2:
			mc = Color(1.0, 0.40, 0.32)
		elif mark == 3:
			mc = Color(1.0, 0.85, 0.30)
		# round the UMBRELLA's middle, which is what the eye centers it on (round the whole person's, the umbrella sat too
		# high in it: the author, 2026-12-26); the person stands out of it in front
		h.draw_arc(CANOPY_C, 60.0, 0.0, TAU, 65, mc, 7.0, true)
	match kind:
		Kind.UMBRELLA:
			_draw_person(h, coat)
			_add_canopy(h, color[0], str(PRINTS[texture_idx]), false)
		Kind.LOOKOUT:
			# under a SEE-THROUGH umbrella: the yellow raincoat shows through the clear canopy. The
			# same size and drawing as every other umbrella (a bigger, plainer figure "did not
			# match the umbrellas' feel"), and the only clear one in the square.
			_draw_person(h, LOOKOUT_COAT)
			_draw_shoulders(h)
			_add_canopy(h, Color(0.85, 0.92, 1.0), "plain", true)
		Kind.PASSERBY:
			# clutter: a plain BLACK umbrella, the same size and drawing
			_draw_person(h, coat)
			_add_canopy(h, Color(0.14, 0.14, 0.16), "plain", false)
	h.send(self)

# an umbrella darker than the stones it may stand on: a light edge, no dark halo
func _is_dark() -> bool:
	return kind == Kind.UMBRELLA and (color[0] as Color).get_luminance() < 0.24

# from the canopy drawn round to where it stands, foreshortened
func _canopy_xf() -> Transform2D:
	return Transform2D(Vector2(1.0, 0.0), Vector2(0.0, SQUASH), CANOPY_C)

func _draw_person(h: RefCounted, c: Color) -> void:
	_draw_legs(h)
	_draw_coat(h, c)
	_draw_arm(h, c)
	_draw_shade(h)

# the lookout's shoulders and hood, seen through the clear canopy
func _draw_shoulders(h: RefCounted) -> void:
	h.draw_colored_polygon(_ellipse(CANOPY_C + Vector2(0.0, 8.0 * SQUASH), R * 0.62, R * 0.40 * SQUASH), _l(LOOKOUT_COAT))
	h.draw_colored_polygon(_ellipse(CANOPY_C - Vector2(0.0, 2.0 * SQUASH), R * 0.30, R * 0.30 * SQUASH), _l(LOOKOUT_COAT.darkened(0.08)))

# the canopy put in place in a heap that holds more
func _add_canopy(h: RefCounted, base: Color, p_name: String, clear: bool) -> void:
	var first: int = h.pts.size()
	_draw_canopy(h, base, p_name, clear)
	var xf: Transform2D = _canopy_xf()
	var pts: PackedVector2Array = h.pts
	for k in range(first, pts.size()):
		pts[k] = xf * pts[k]
	h.pts = pts

# a soft dark patch, darkest in the middle
func _blob(h: RefCounted, c: Vector2, rx: float, ry: float, a: float) -> void:
	for i in 20:
		var d0: Vector2 = Vector2.from_angle(TAU * float(i) / 20.0) * Vector2(rx, ry)
		var d1: Vector2 = Vector2.from_angle(TAU * float(i + 1) / 20.0) * Vector2(rx, ry)
		var mid: Color = Color(0.0, 0.0, 0.0, a * 0.8)
		var out: Color = Color(0.0, 0.0, 0.0, 0.0)
		h.quad(PackedVector2Array([c, c + d0 * 0.6, c + d1 * 0.6, c]), PackedColorArray([Color(0.0, 0.0, 0.0, a), mid, mid, Color(0.0, 0.0, 0.0, a)]))
		h.quad(PackedVector2Array([c + d0 * 0.6, c + d0, c + d1, c + d1 * 0.6]), PackedColorArray([mid, out, out, mid]))

# the dark halo round the canopy, gone 16 units out
func _halo(h: RefCounted) -> void:
	var dark: Color = Color(0.0, 0.0, 0.02, 0.62)
	var out: Color = Color(0.0, 0.0, 0.02, 0.0)
	for i in 28:
		var d0: Vector2 = Vector2.from_angle(TAU * float(i) / 28.0) * Vector2(1.0, SQUASH)
		var d1: Vector2 = Vector2.from_angle(TAU * float(i + 1) / 28.0) * Vector2(1.0, SQUASH)
		h.quad(PackedVector2Array([CANOPY_C + d0 * R * 0.80, CANOPY_C + d0 * (R + 16.0), CANOPY_C + d1 * (R + 16.0), CANOPY_C + d1 * R * 0.80]),
			PackedColorArray([dark, out, out, dark]))

# The person below the canopy, lit from the upper left, in the canopy's shade at the top. The legs: trousers and shoes.
func _draw_legs(h: RefCounted) -> void:
	var cloth: Color = Color(0.27, 0.29, 0.37)
	for side: float in [-1.0, 1.0]:
		var x: float = side * 7.5
		var toe: float = side * 1.5
		h.draw_colored_polygon(_ellipse(Vector2(x + toe, -1.5), 7.5, 4.6), _l(Color(0.10, 0.08, 0.08)))
		h.draw_colored_polygon(_ellipse(Vector2(x + toe - 0.8, -2.8), 5.6, 2.7), _l(Color(0.40, 0.30, 0.24)))
		h.quad(PackedVector2Array([Vector2(x - 6.0, -26.0), Vector2(x + 6.0, -26.0), Vector2(x + 4.6, -4.0), Vector2(x - 4.6, -4.0)]),
			PackedColorArray([_l(cloth.darkened(0.25)), _l(cloth.darkened(0.45)), _l(cloth.darkened(0.25)), _l(cloth.lightened(0.18))]))

# the coat: from under the canopy to its hem, a little flared, open down the front
func _draw_coat(h: RefCounted, c: Color) -> void:
	var lit: Color = c.lightened(0.16)
	var dim: Color = c.darkened(0.34)
	var top: float = CANOPY_C.y + 16.0
	var hem: float = -19.0
	var belt: float = -36.0
	var edge: Color = _l(c.darkened(0.62))
	h.flat(PackedVector2Array([Vector2(-6.0, belt), Vector2(7.0, belt), Vector2(7.0, hem + 1.0), Vector2(-6.0, hem + 1.0)]), _l(c.darkened(0.7)))   # its inside, in the slit
	var outline: PackedVector2Array = PackedVector2Array([Vector2(-19.0, top), Vector2(-16.5, belt), Vector2(-21.0, hem), Vector2(-1.5, hem + 2.5), Vector2(0.5, hem - 3.0),
		Vector2(2.5, hem + 2.5), Vector2(21.0, hem), Vector2(16.5, belt), Vector2(19.0, top)])
	h.quad(PackedVector2Array([outline[0], Vector2(0.0, top), Vector2(0.0, belt), outline[1]]), PackedColorArray([_l(lit), _l(c), _l(c), _l(lit)]))
	h.quad(PackedVector2Array([Vector2(0.0, top), outline[8], outline[7], Vector2(0.0, belt)]), PackedColorArray([_l(c), _l(dim), _l(dim), _l(c)]))
	h.quad(PackedVector2Array([outline[1], Vector2(0.5, belt), outline[3], outline[2]]), PackedColorArray([_l(lit), _l(c), _l(c), _l(lit)]))
	h.quad(PackedVector2Array([Vector2(0.5, belt), outline[7], outline[6], outline[5]]), PackedColorArray([_l(c), _l(dim), _l(dim), _l(c.darkened(0.1))]))
	h.draw_line(Vector2(0.5, top), Vector2(0.5, hem - 3.0), edge, 1.8, true)                          # the front's edge
	h.flat(PackedVector2Array([Vector2(-17.0, belt - 2.4), Vector2(17.0, belt - 2.4), Vector2(17.0, belt + 2.4), Vector2(-17.0, belt + 2.4)]), _l(c.darkened(0.46)))
	h.flat(PackedVector2Array([Vector2(-3.2, belt - 2.6), Vector2(4.2, belt - 2.6), Vector2(4.2, belt + 2.6), Vector2(-3.2, belt + 2.6)]), _l(Color(0.86, 0.74, 0.46)))   # its buckle
	outline.append(outline[0])
	h.draw_polyline(outline, edge, 1.8, true)

# the free arm, hanging, and its hand
func _draw_arm(h: RefCounted, c: Color) -> void:
	var edge: Color = _l(c.darkened(0.62))
	var sh: Vector2 = Vector2(arm * 19.0, CANOPY_C.y + 16.0)
	var wrist: Vector2 = Vector2(arm * 24.0, -31.0)
	var tone: Color = c.lightened(0.16) if arm < 0.0 else c.darkened(0.12)
	h.draw_colored_polygon(_ellipse(wrist + Vector2(arm * 0.6, 4.6), 3.9, 4.8), _l(Color(0.88, 0.67, 0.53)))
	h.draw_line(sh, wrist, edge, 12.0, true)
	h.draw_line(sh, wrist, _l(tone), 9.0, true)
	h.draw_line(wrist + Vector2(-4.6, 0.0), wrist + Vector2(4.6, 0.0), _l(c.darkened(0.42)), 2.4, true)   # the cuff

# the canopy's shade on all this
func _draw_shade(h: RefCounted) -> void:
	var edge_y: float = CANOPY_C.y + R * SQUASH
	var shade: Color = Color(0.0, 0.0, 0.03, 0.60)
	var none: Color = Color(0.0, 0.0, 0.03, 0.0)
	h.quad(PackedVector2Array([Vector2(-19.0, edge_y - 9.0), Vector2(19.0, edge_y - 9.0), Vector2(18.0, edge_y + 9.0), Vector2(-18.0, edge_y + 9.0)]), PackedColorArray([shade, shade, none, none]))

# The canopy, almost from above: eight panels lit from the top left, a scalloped edge between the rib
# tips, the ribs and the tip -- drawn round about zero; `_canopy_xf` foreshortens it (SQUASH) and puts it in place.
func _draw_canopy(h: RefCounted, base: Color, p_name: String, clear: bool) -> void:
	var two: bool = not color[0].is_equal_approx(color[1])
	# dark on a light canopy, light on a dark one: the print must stand out when small
	var print_col: Color = color[1] if two else (base.darkened(0.62) if base.get_luminance() > 0.45 else base.lerp(Color(1, 1, 1), 0.85))
	var rim: PackedVector2Array = PackedVector2Array()
	for i in 8:
		var a: float = spin + TAU * float(i) / 8.0
		rim.append(Vector2(cos(a), sin(a)) * R)
	for i in 8:
		var a0: Vector2 = rim[i]
		var a1: Vector2 = rim[(i + 1) % 8]
		var mid: Vector2 = (a0 + a1) * 0.5 * 0.90
		var facing: float = (a0 + a1).normalized().dot(Vector2(-0.6, -0.8))
		var c: Color = base
		if (p_name == "stripes" and i % 2 == 0) or (p_name == "half" and i < 4):
			c = print_col
		c = c.lightened(0.08 * maxf(0.0, facing)).darkened(0.16 * maxf(0.0, -facing))
		if clear:
			c.a = 0.28 + 0.10 * maxf(0.0, facing)          # see-through, a sheen on the lit side
		h.flat(PackedVector2Array([Vector2.ZERO, a0, mid, a1]), _l(c))
	match p_name:
		"dots":
			for i in 8:
				var a: float = spin + TAU * (float(i) + 0.5) / 8.0
				h.draw_circle(Vector2(cos(a), sin(a)) * R * 0.56, R * 0.12, _l(print_col))
		"rim":
			var band: PackedVector2Array = _canopy_outline(rim)
			band.append(band[0])
			h.draw_polyline(band, _l(print_col), R * 0.22, true)
		"cap":
			h.draw_circle(Vector2.ZERO, R * 0.40, _l(print_col))
		"ribs":
			for i in 8:
				h.draw_line(Vector2.ZERO, rim[i] * 0.97, _l(print_col), R * 0.13, true)
	# a dark canopy is edged in light (dark on the night's stones it had no edge at all); a passer-by's black one stays dark:
	# clutter must not call the eye
	var edge: Color = _l(base.darkened(0.45))
	if clear:
		edge = _l(Color(0.92, 0.96, 1.0, 0.85))
	elif _is_dark():
		edge = _l(base.lerp(Color(0.80, 0.86, 0.95), 0.62))
	for i in 8:
		h.draw_line(Vector2.ZERO, rim[i], Color(edge.r, edge.g, edge.b, 0.55), 2.0, true)
	var outline: PackedVector2Array = _canopy_outline(rim)
	outline.append(outline[0])
	h.draw_polyline(outline, edge, 3.0, true)
	h.draw_circle(Vector2.ZERO, 5.0, _l(Color(0.85, 0.85, 0.80)))

func _canopy_outline(rim: PackedVector2Array) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i in 8:
		var a0: Vector2 = rim[i]
		var a1: Vector2 = rim[(i + 1) % 8]
		pts.append(a0)
		pts.append((a0 + a1) * 0.5 * 0.90)
	return pts

func _ellipse(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i in 20:
		var a: float = TAU * float(i) / 20.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts
