extends RefCounted
class_name PtbitsArt

# THE LOOK OF NUDGE: INSIDE THE POSTER'S CABINET (2026-12-11; the author: "make the game as pretty as its poster").
# The menu poster shows the game played inside an old arcade cabinet -- a varnished wooden case, brass fittings, a deep
# violet playfield printed with gold stars inside a cream pinstripe, a brass funnel dropping glass marbles, glazed cups on
# wooden shelves, chamfered steel bumpers with red rubber rings round chrome posts and an amber lamp, colored paddles with
# brass rims. The arena was a cool machined chamber (perforated steel, neon strips, plastic tubs, gray wedges); it is now
# that cabinet's own playfield, the same parts in the same places.
#
# THE RULES THAT HOLD HERE:
# - WHAT IS DRAWN IS WHAT A BALL HITS. `tool_parts().disc_radius` is the collision radius; a basket is laid out from the
#   same interior polygon and half wall thickness as its collision boxes (`basket_parts`); a bumper is its collision
#   triangle. Only a basket's rim and its shelf overhang it, by `COLLAR`, outward (a rim does; a magnet's pole does not).
# - THE STILL PARTS ARE DRAWN ONCE (level.gd `_still_field` / `_still_fixtures` / `_still_fronts`, DrawnOnce layers): the
#   arena used to redraw every shape every frame, ~1,400 perforations included. Only lights, chevrons, dust, trails,
#   halos and flashes are live.
# - Every live polygon is a convex quad or a triangle (`draw_polygon` triangulates every frame, and a concave outline
#   triangulated differently frame to frame crawled). The still layers are drawn once, so they are free of that rule.
# - ONE LIGHT: the funnel at the top center, where the balls come from -- every part is lit from up there.
# - `bg_at` is the field's color behind a ball (the print over it is a few percent: the contrast still holds).

# --- palette ------------------------------------------------------------------------------------

const BG_TOP: Color = Color(0.200, 0.135, 0.310)
const BG_BOT: Color = Color(0.070, 0.045, 0.125)
const GOLD: Color = Color(0.95, 0.76, 0.38)
const CREAM: Color = Color(0.98, 0.92, 0.78)
const BRASS_LIT: Color = Color(1.00, 0.88, 0.56)
const BRASS: Color = Color(0.80, 0.60, 0.28)
const BRASS_DARK: Color = Color(0.40, 0.27, 0.10)
const STEEL_LIT: Color = Color(0.80, 0.82, 0.86)
const STEEL_MID: Color = Color(0.50, 0.52, 0.58)
const STEEL_DARK: Color = Color(0.22, 0.23, 0.28)
const RUBBER: Color = Color(0.78, 0.12, 0.12)
const AMBER: Color = Color(1.0, 0.68, 0.22)
const WOOD_LIT: Color = Color(0.52, 0.29, 0.14)
const WOOD_DARK: Color = Color(0.22, 0.11, 0.05)
const VIGNETTE: Color = Color(0.02, 0.01, 0.04)
const COLLAR: float = 7.0   # how far a basket's rim (and its shelf) overhangs its wall
const SHELF_H: float = 9.0  # the shelf is the bottom of the basket's bottom wall
const HAZARD: Color = Color(0.898, 0.361, 0.302)
const LAMP_LIGHT: Color = Color(1.0, 0.90, 0.72)

# --- small helpers ------------------------------------------------------------------------------

# `_tr`, not `tr`: a parameter called `tr` shadows Object.tr().
static func quad(_tl: Vector2, _tr: Vector2, _br: Vector2, _bl: Vector2) -> PackedVector2Array:
	return PackedVector2Array([_tl, _tr, _br, _bl])

static func vgrad(ci: CanvasItem, pts: PackedVector2Array, top_col: Color, bot_col: Color) -> void:
	ci.draw_polygon(pts, PackedColorArray([top_col, top_col, bot_col, bot_col]))

static func hgrad(ci: CanvasItem, pts: PackedVector2Array, left_col: Color, right_col: Color) -> void:
	ci.draw_polygon(pts, PackedColorArray([left_col, right_col, right_col, left_col]))

static func bg_at(y_frac: float) -> Color:
	return BG_TOP.lerp(BG_BOT, clampf(y_frac, 0.0, 1.0))

# A round surface across its width (a cylinder lit from the upper left): dark at both sides, a broad lit band at 30%,
# a narrow glint in it. `u` 0..1 across.
static func round_shade(u: float) -> float:
	var lam: float = sin(PI * clampf(u, 0.0, 1.0))
	var band: float = exp(-pow((u - 0.30) / 0.16, 2.0))
	return 0.45 + 0.40 * lam + 0.35 * band

# A trapezoid (top edge a..b, bottom edge d..c) filled in `n` upright strips, each shaded by `col_at(u)`.
static func strips(ci: CanvasItem, a: Vector2, b: Vector2, c: Vector2, d: Vector2, n: int, col_at: Callable) -> void:
	for i in n:
		var u0: float = float(i) / float(n)
		var u1: float = float(i + 1) / float(n)
		var c0: Color = col_at.call(u0)
		var c1: Color = col_at.call(u1)
		ci.draw_polygon(quad(a.lerp(b, u0), a.lerp(b, u1), d.lerp(c, u1), d.lerp(c, u0)),
			PackedColorArray([c0, c1, c1, c0]))

static func _star(ci: CanvasItem, at: Vector2, r: float, col: Color, turn: float) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for k in 10:
		var a: float = turn - PI * 0.5 + PI * float(k) / 5.0
		pts.append(at + Vector2(cos(a), sin(a)) * (r if k % 2 == 0 else r * 0.42))
	ci.draw_colored_polygon(pts, col)

static func _rivet(ci: CanvasItem, at: Vector2, r: float) -> void:
	ci.draw_circle(at + Vector2(0.6, 1.0), r, Color(0, 0, 0, 0.45))
	ci.draw_circle(at, r, BRASS_DARK)
	ci.draw_circle(at - Vector2(r * 0.12, r * 0.12), r * 0.82, BRASS)
	ci.draw_circle(at - Vector2(r * 0.35, r * 0.38), r * 0.34, BRASS_LIT)

# --- the field (still) --------------------------------------------------------------------------

# Everything under the play: the cabinet's varnished top rail above the field, the lacquered violet board printed with
# gold stars, guide arcs and a cream pinstripe, the funnel's light falling on it, the shade at its edges and the
# painted red band where a missed ball is lost.
static func field(ci: CanvasItem, area: Rect2, x0: float, x1: float, loss_y: float, glow: Texture2D) -> void:
	var l: float = area.position.x
	var r: float = area.end.x
	var t: float = area.position.y
	var b: float = area.end.y
	_top_rail(ci, Rect2(l, 0.0, r - l, t))
	vgrad(ci, quad(Vector2(l, t), Vector2(r, t), Vector2(r, b), Vector2(l, b)), BG_TOP, BG_BOT)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2611
	# the lacquer: a fine mottle, lighter and darker flecks
	for k in 1800:
		var p: Vector2 = Vector2(rng.randf_range(l, r), rng.randf_range(t, b))
		var light: bool = k % 2 == 0
		ci.draw_circle(p, rng.randf_range(0.5, 1.4), Color(1, 0.9, 1, 0.022) if light else Color(0, 0, 0.02, 0.05))
	# the light from the funnel, widening as it falls
	var cx: float = (x0 + x1) * 0.5
	var spread: float = 170.0
	ci.draw_polygon(quad(Vector2(x0 + 10.0, t), Vector2(x1 - 10.0, t), Vector2(x1 + spread, b), Vector2(x0 - spread, b)),
		PackedColorArray([Color(LAMP_LIGHT, 0.075), Color(LAMP_LIGHT, 0.075), Color(LAMP_LIGHT, 0.0), Color(LAMP_LIGHT, 0.0)]))
	if glow != null:
		var gw: float = (x1 - x0) + 260.0
		ci.draw_texture_rect(glow, Rect2(Vector2(cx - gw * 0.5, t - gw * 0.40), Vector2(gw, gw * 0.85)), false,
			Color(LAMP_LIGHT, 0.20))
	# guide arcs fanning down from the funnel, in cream
	for k in 4:
		var rad: float = 180.0 + float(k) * 150.0
		ci.draw_arc(Vector2(cx, t - 40.0), rad, PI * 0.18, PI * 0.82, 64, Color(CREAM, 0.045 - 0.006 * float(k)), 2.0, true)
	# the cream pinstripe inside the board's edge, with its corners turned in
	var inset: float = 14.0
	var pr: Rect2 = Rect2(l + inset, t + inset, (r - l) - inset * 2.0, (loss_y - 8.0) - (t + inset))
	for w: Array in [[0.0, 0.20, 1.6], [5.0, 0.10, 1.0]]:
		var rr: Rect2 = pr.grow(-float(w[0]))
		var col: Color = Color(CREAM, float(w[1]))
		var c0: float = 16.0
		ci.draw_line(Vector2(rr.position.x + c0, rr.position.y), Vector2(rr.end.x - c0, rr.position.y), col, float(w[2]), true)
		ci.draw_line(Vector2(rr.position.x + c0, rr.end.y), Vector2(rr.end.x - c0, rr.end.y), col, float(w[2]), true)
		ci.draw_line(Vector2(rr.position.x, rr.position.y + c0), Vector2(rr.position.x, rr.end.y - c0), col, float(w[2]), true)
		ci.draw_line(Vector2(rr.end.x, rr.position.y + c0), Vector2(rr.end.x, rr.end.y - c0), col, float(w[2]), true)
		for cc: Array in [[rr.position, 0.0], [Vector2(rr.end.x, rr.position.y), PI * 0.5], [rr.end, PI], [Vector2(rr.position.x, rr.end.y), PI * 1.5]]:
			# a corner turned IN: a quarter circle centered on the corner
			ci.draw_arc(cc[0], c0, float(cc[1]), float(cc[1]) + PI * 0.5, 10, col, float(w[2]), true)
	# printed gold stars, scattered, larger and smaller, a few with a twinkle cross
	for k in 46:
		var p: Vector2 = Vector2(rng.randf_range(pr.position.x + 10.0, pr.end.x - 10.0), rng.randf_range(pr.position.y + 10.0, pr.end.y - 10.0))
		var sz: float = rng.randf_range(2.6, 6.5)
		var a: float = rng.randf_range(0.07, 0.15)
		_star(ci, p, sz, Color(GOLD, a), rng.randf_range(-0.3, 0.3))
		if k % 7 == 0:
			ci.draw_line(p - Vector2(sz * 2.2, 0), p + Vector2(sz * 2.2, 0), Color(GOLD, a * 0.8), 1.0, true)
			ci.draw_line(p - Vector2(0, sz * 2.2), p + Vector2(0, sz * 2.2), Color(GOLD, a * 0.8), 1.0, true)
	# the shade at the board's edges
	var w2: float = 110.0
	var dark: Color = Color(VIGNETTE, 0.40)
	var clear: Color = Color(VIGNETTE, 0.0)
	hgrad(ci, quad(Vector2(l, t), Vector2(l + w2, t), Vector2(l + w2, b), Vector2(l, b)), dark, clear)
	hgrad(ci, quad(Vector2(r - w2, t), Vector2(r, t), Vector2(r, b), Vector2(r - w2, b)), clear, dark)
	vgrad(ci, quad(Vector2(l, b - w2 * 1.6), Vector2(r, b - w2 * 1.6), Vector2(r, b), Vector2(l, b)), clear, dark)
	vgrad(ci, quad(Vector2(l, t), Vector2(r, t), Vector2(r, t + 26.0), Vector2(l, t + 26.0)), Color(0, 0, 0, 0.45), clear)
	# where a ball is lost: a painted red band with a dashed edge
	if loss_y < b:
		vgrad(ci, quad(Vector2(l, loss_y), Vector2(r, loss_y), Vector2(r, b), Vector2(l, b)), Color(HAZARD, 0.0), Color(HAZARD, 0.14))
		var x: float = l + 6.0
		while x < r - 10.0:
			ci.draw_line(Vector2(x, loss_y), Vector2(x + 14.0, loss_y), Color(HAZARD, 0.36), 2.0)
			x += 26.0

# The cabinet's top rail, behind the counters: varnished wood with its grain, a brass strip along its foot.
static func _top_rail(ci: CanvasItem, rect: Rect2) -> void:
	if rect.size.y <= 1.0:
		return
	vgrad(ci, quad(rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)),
		WOOD_DARK.lerp(WOOD_LIT, 0.55), WOOD_DARK)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 77
	for k in 26:
		var y0: float = rect.position.y + rng.randf() * rect.size.y
		var pts: PackedVector2Array = PackedVector2Array()
		var ph: float = rng.randf() * TAU
		var amp: float = rng.randf_range(0.6, 2.4)
		var x: float = rect.position.x
		while x <= rect.end.x + 8.0:
			pts.append(Vector2(x, y0 + sin(x * 0.012 + ph) * amp + sin(x * 0.047 + ph * 2.0) * amp * 0.4))
			x += 12.0
		var dark_line: bool = k % 3 != 0
		ci.draw_polyline(pts, Color(0.10, 0.04, 0.01, 0.20) if dark_line else Color(1.0, 0.75, 0.5, 0.06), rng.randf_range(0.8, 1.8), true)
	# the varnish's sheen across it
	vgrad(ci, quad(rect.position, Vector2(rect.end.x, rect.position.y), Vector2(rect.end.x, rect.position.y + rect.size.y * 0.35),
		Vector2(rect.position.x, rect.position.y + rect.size.y * 0.35)), Color(1, 0.9, 0.8, 0.10), Color(1, 0.9, 0.8, 0.0))
	# the brass strip, and its rivets
	var sy: float = rect.end.y - 6.0
	vgrad(ci, quad(Vector2(rect.position.x, sy), Vector2(rect.end.x, sy), rect.end, Vector2(rect.position.x, rect.end.y)), BRASS_LIT, BRASS_DARK)
	ci.draw_line(Vector2(rect.position.x, sy), Vector2(rect.end.x, sy), Color(1, 1, 0.9, 0.6), 1.0)

# --- the fixtures (still) -----------------------------------------------------------------------

# The steel side rails with their brass rivets, the brass funnel, the bumpers and the backs of the baskets (body, cup
# and shelf): drawn once, over the field's live lights and under the balls.
static func fixtures(ci: CanvasItem, area: Rect2, x0: float, x1: float, bumpers: Array, baskets: Array, colors: Array, hw: float) -> void:
	_rails(ci, area)
	funnel(ci, area, x0, x1)
	for tri: Variant in bumpers:
		if tri is PackedVector2Array:
			bumper(ci, tri)
	for i in baskets.size():
		if baskets[i] is PackedVector2Array and (baskets[i] as PackedVector2Array).size() >= 4:
			basket_back(ci, baskets[i], colors[i % colors.size()], hw)

static func _rails(ci: CanvasItem, area: Rect2) -> void:
	var t: float = area.position.y
	var b: float = area.end.y
	for side in 2:
		var on_left: bool = side == 0
		var x: float = area.position.x if on_left else area.end.x
		var inward: float = 1.0 if on_left else -1.0
		# its shade on the board, then the rail: brushed steel, lit on its inner face
		hgrad(ci, quad(Vector2(x, t), Vector2(x + inward * 18.0, t), Vector2(x + inward * 18.0, b), Vector2(x, b)),
			Color(0, 0, 0, 0.42), Color(0, 0, 0, 0.0))
		var w: float = 5.0
		hgrad(ci, quad(Vector2(x, t), Vector2(x + inward * w, t), Vector2(x + inward * w, b), Vector2(x, b)), STEEL_DARK, STEEL_LIT)
		ci.draw_line(Vector2(x + inward * (w - 0.5), t), Vector2(x + inward * (w - 0.5), b), Color(1, 1, 1, 0.35), 1.0)
		var y: float = t + 40.0
		while y < b - 20.0:
			_rivet(ci, Vector2(x + inward * 2.6, y), 2.6)
			y += 64.0

# The brass funnel the marbles drop from: a hopper in the top rail narrowing to a spout exactly as wide as the band the
# balls fall in, a rolled lip at its mouth, a collar at the spout, rivets round it.
static func funnel(ci: CanvasItem, area: Rect2, x0: float, x1: float) -> void:
	var t: float = area.position.y
	var cx: float = (x0 + x1) * 0.5
	var half: float = (x1 - x0) * 0.5
	var mouth_half: float = half + 22.0
	var top: float = t - 20.0
	var spout_y: float = t + 9.0
	# its shadow on the board under the spout
	ci.draw_polygon(quad(Vector2(cx - half, spout_y), Vector2(cx + half, spout_y), Vector2(cx + half + 8.0, spout_y + 10.0),
		Vector2(cx - half + 4.0, spout_y + 10.0)), PackedColorArray([Color(0, 0, 0, 0.35), Color(0, 0, 0, 0.35), Color(0, 0, 0, 0), Color(0, 0, 0, 0)]))
	strips(ci, Vector2(cx - mouth_half, top), Vector2(cx + mouth_half, top), Vector2(cx + half, spout_y), Vector2(cx - half, spout_y), 18,
		func(u: float) -> Color: return BRASS_DARK.lerp(BRASS_LIT, clampf(round_shade(u) - 0.25, 0.0, 1.0)))
	# its panels: seams running down the cone and converging on the spout, each with a lit edge beside it
	for k in range(1, 8):
		var u: float = float(k) / 8.0
		var p0: Vector2 = Vector2(lerpf(cx - mouth_half, cx + mouth_half, u), top + 2.0)
		var p1: Vector2 = Vector2(lerpf(cx - half, cx + half, u), spout_y - 7.0)
		ci.draw_line(p0, p1, Color(0.25, 0.15, 0.04, 0.55), 1.2, true)
		ci.draw_line(p0 + Vector2(1.3, 0), p1 + Vector2(1.0, 0), Color(1.0, 0.92, 0.7, 0.22), 0.8, true)
	# the dark inside of the spout's opening, seen just at its rim
	ci.draw_line(Vector2(cx - half + 3.0, spout_y - 1.0), Vector2(cx + half - 3.0, spout_y - 1.0), Color(0.05, 0.03, 0.02, 0.85), 3.0)
	# the collar round the spout
	strips(ci, Vector2(cx - half - 5.0, spout_y - 7.0), Vector2(cx + half + 5.0, spout_y - 7.0), Vector2(cx + half + 5.0, spout_y + 2.0),
		Vector2(cx - half - 5.0, spout_y + 2.0), 14, func(u: float) -> Color: return BRASS_DARK.lerp(BRASS_LIT, clampf(round_shade(u) - 0.2, 0.0, 1.0)))
	# the hopper's far inner wall, seen over its rim: brass in shadow, darker down toward the throat
	vgrad(ci, quad(Vector2(cx - mouth_half + 4.0, top - 14.0), Vector2(cx + mouth_half - 4.0, top - 14.0),
		Vector2(cx + mouth_half - 8.0, top - 3.0), Vector2(cx - mouth_half + 8.0, top - 3.0)), BRASS.darkened(0.35), Color(0.10, 0.06, 0.02))
	# the rolled lip at the mouth
	strips(ci, Vector2(cx - mouth_half - 6.0, top - 6.0), Vector2(cx + mouth_half + 6.0, top - 6.0), Vector2(cx + mouth_half + 6.0, top + 3.0),
		Vector2(cx - mouth_half - 6.0, top + 3.0), 18, func(u: float) -> Color: return BRASS_DARK.lerp(BRASS_LIT, clampf(round_shade(u) - 0.15, 0.0, 1.0)))
	ci.draw_line(Vector2(cx - mouth_half - 4.0, top - 5.0), Vector2(cx + mouth_half + 4.0, top - 5.0), Color(1, 1, 0.9, 0.55), 1.0, true)
	for k in 5:
		var u: float = (float(k) + 0.5) / 5.0
		_rivet(ci, Vector2(lerpf(cx - mouth_half + 10.0, cx + mouth_half - 10.0, u), top + 9.0), 2.2)

# A bumper: `tri` is [top on the wall, the apex inward, bottom on the wall] -- its collision triangle. A chamfered steel
# wedge, its upper face lit and its lower in shade, brushed along its length; a RED RUBBER RING stretched round three
# chrome posts just inside its two faces (a pinball slingshot); an amber lamp set in its middle.
static func bumper_posts(tri: PackedVector2Array) -> Array:
	var cen: Vector2 = (tri[0] + tri[1] + tri[2]) / 3.0
	return [tri[0].lerp(cen, 0.30), tri[1].lerp(cen, 0.42), tri[2].lerp(cen, 0.30)]

static func bumper(ci: CanvasItem, tri: PackedVector2Array) -> void:
	if tri.size() < 3:
		return
	ci.draw_colored_polygon(PackedVector2Array([tri[0] + Vector2(0.0, 5.0), tri[1] + Vector2(3.0, 7.0), tri[2] + Vector2(0.0, 7.0)]),
		Color(0.0, 0.0, 0.0, 0.34))
	var mid: Vector2 = (tri[0] + tri[2]) * 0.5
	ci.draw_polygon(PackedVector2Array([tri[0], tri[1], mid]), PackedColorArray([STEEL_LIT, STEEL_MID, STEEL_MID.lerp(STEEL_LIT, 0.4)]))
	ci.draw_polygon(PackedVector2Array([mid, tri[1], tri[2]]), PackedColorArray([STEEL_MID.darkened(0.2), STEEL_DARK, STEEL_DARK.darkened(0.3)]))
	# brushed: fine lines along the wedge
	for k in 9:
		var f: float = (float(k) + 0.5) / 9.0
		ci.draw_line(tri[0].lerp(tri[2], f), tri[1].lerp(mid, 0.15), Color(1, 1, 1, 0.045 if f < 0.5 else 0.025), 1.0, true)
	# the chamfer: a lit edge along the top face, a dark one along the bottom
	ci.draw_line(tri[0], tri[1], Color(0.95, 0.96, 1.0, 0.85), 2.0, true)
	ci.draw_line(tri[1], tri[2], Color(0.05, 0.05, 0.08, 0.8), 2.0, true)
	# the rubber ring round the posts: a band with its own shade and shine
	var posts: Array = bumper_posts(tri)
	# (along the two sloped faces, where a ball strikes: round the top post to the apex post to the bottom post)
	for i in 2:
		var a: Vector2 = posts[i]
		var b2: Vector2 = posts[i + 1]
		ci.draw_line(a + Vector2(0.8, 1.4), b2 + Vector2(0.8, 1.4), Color(0.1, 0.0, 0.0, 0.55), 5.0, true)
		ci.draw_line(a, b2, RUBBER, 4.2, true)
		ci.draw_line(a - Vector2(0.4, 0.9), b2 - Vector2(0.4, 0.9), Color(1.0, 0.6, 0.55, 0.40), 1.2, true)
	for p: Vector2 in posts:
		ci.draw_circle(p + Vector2(0.8, 1.2), 4.6, Color(0, 0, 0, 0.45))
		ci.draw_circle(p, 4.4, STEEL_MID)
		ci.draw_circle(p - Vector2(0.6, 0.6), 3.4, STEEL_LIT)
		ci.draw_circle(p - Vector2(1.3, 1.4), 1.2, Color(1, 1, 1, 0.9))
	# the amber lamp in its middle, dark until struck (its light is live: bumper_glow)
	var lamp: Vector2 = (posts[0] + posts[1] + posts[2]) / 3.0
	ci.draw_circle(lamp, 6.0, BRASS_DARK)
	ci.draw_circle(lamp, 4.8, AMBER.darkened(0.45))
	ci.draw_circle(lamp - Vector2(1.4, 1.6), 1.6, Color(1, 0.95, 0.8, 0.6))

# The struck bumper's light: its lamp blazing, the rubber flushed, a halo. Live, over the fixtures.
static func bumper_glow(ci: CanvasItem, tri: PackedVector2Array, glow: float, glow_tex: Texture2D) -> void:
	if tri.size() < 3 or glow <= 0.001:
		return
	var posts: Array = bumper_posts(tri)
	var lamp: Vector2 = (Vector2(posts[0]) + Vector2(posts[1]) + Vector2(posts[2])) / 3.0
	if glow_tex != null:
		var s: float = 110.0
		ci.draw_texture_rect(glow_tex, Rect2(lamp - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(AMBER, glow * 0.45))
	for i in 2:
		ci.draw_line(posts[i], posts[i + 1], Color(1.0, 0.45, 0.35, glow * 0.6), 4.2, true)
	ci.draw_circle(lamp, 4.8, Color(1.0, 0.85, 0.45, glow))
	ci.draw_circle(lamp, 2.4, Color(1, 1, 0.95, glow))

# --- baskets ------------------------------------------------------------------------------------

# The parts of one basket. `p` is [TL, TR, BR, BL] of the INTERIOR and `hw` half the wall thickness, exactly as the
# collision boxes are laid out.
static func basket_parts(p: PackedVector2Array, hw: float) -> Dictionary:
	var tl: Vector2 = p[0]
	var tr2: Vector2 = p[1]
	var br: Vector2 = p[2]
	var bl: Vector2 = p[3]
	var bot: float = br.y + 2.0 * hw
	return {
		"outer": quad(Vector2(tl.x - hw, tl.y), Vector2(tr2.x + hw, tr2.y), Vector2(br.x + hw, bot), Vector2(bl.x - hw, bot)),
		# the glazed cup stands on the shelf, which is the bottom SHELF_H of the bottom wall
		"cup": quad(Vector2(tl.x - hw, tl.y), Vector2(tr2.x + hw, tr2.y), Vector2(br.x + hw, bot - SHELF_H), Vector2(bl.x - hw, bot - SHELF_H)),
		"shelf": Rect2(bl.x - hw - COLLAR, bot - SHELF_H, (br.x + hw + COLLAR) - (bl.x - hw - COLLAR), SHELF_H),
		"cavity": quad(Vector2(tl.x + hw, tl.y), Vector2(tr2.x - hw, tr2.y), Vector2(br.x - hw, br.y), Vector2(bl.x + hw, bl.y)),
		# a rolled rim, overhanging the wall OUTWARD (flat caps square on the walls read as a horseshoe magnet)
		"lip_left": quad(Vector2(tl.x - hw - COLLAR, tl.y), Vector2(tl.x + hw, tl.y), Vector2(tl.x + hw, tl.y + 13.0), Vector2(tl.x - hw, tl.y + 13.0)),
		"lip_right": quad(Vector2(tr2.x - hw, tr2.y), Vector2(tr2.x + hw + COLLAR, tr2.y), Vector2(tr2.x + hw, tr2.y + 13.0), Vector2(tr2.x - hw, tr2.y + 13.0)),
		"mouth_left": Vector2(tl.x + hw, tl.y),
		"mouth_right": Vector2(tr2.x - hw, tr2.y),
	}

# The glaze across a cup: the color shaded round (dark at both sides, a lit band, a white streak of shine).
static func _glaze_at(col: Color, u: float) -> Color:
	var k: float = round_shade(u)
	var c: Color = col.darkened(0.55).lerp(col.lightened(0.18), clampf(k - 0.35, 0.0, 1.0))
	var streak: float = exp(-pow((u - 0.24) / 0.045, 2.0)) * 0.55 + exp(-pow((u - 0.80) / 0.03, 2.0)) * 0.12
	return c.lerp(Color(1, 1, 1), streak)

# How round a cup's mouth is seen: half its height on the screen (a little from above).
const MOUTH: float = 8.0

static func _mouth_arc(parts: Dictionary, grow: float, near: bool) -> PackedVector2Array:
	var cup: PackedVector2Array = parts["cup"]
	var c: Vector2 = (cup[0] + cup[1]) * 0.5
	var rx: float = (cup[1].x - cup[0].x) * 0.5 + grow
	var pts: PackedVector2Array = PackedVector2Array()
	for k in 33:
		var a: float = PI * float(k) / 32.0
		pts.append(c + Vector2(-cos(a) * rx, sin(a) * (MOUTH + grow * 0.45) * (1.0 if near else -1.0)))
	return pts

# How round its FOOT is seen, half its height: rounder than the mouth, being further below the eye for its width.
const FOOT: float = 8.5

# A point of the foot's edge, u 0..1 across: its near side or its far one. Its middle stands on the shelf's top.
static func _foot_at(cup: PackedVector2Array, u: float, near: bool) -> Vector2:
	var h: float = sqrt(maxf(0.0, 1.0 - pow(u * 2.0 - 1.0, 2.0))) * FOOT
	return cup[3].lerp(cup[2], u) + Vector2(0.0, -FOOT * 0.55 + (h if near else -h))

# The round wall of a cup from its mouth's line down to the near side of its foot, in upright strips.
static func _wall(ci: CanvasItem, cup: PackedVector2Array, color_at: Callable) -> void:
	var n: int = 40
	for k in n:
		# closer together at the sides, where the foot's edge turns up quickly
		var u0: float = 0.5 - 0.5 * cos(PI * float(k) / float(n))
		var u1: float = 0.5 - 0.5 * cos(PI * float(k + 1) / float(n))
		var c0: Color = color_at.call(u0)
		var c1: Color = color_at.call(u1)
		ci.draw_polygon(PackedVector2Array([cup[0].lerp(cup[1], u0), cup[0].lerp(cup[1], u1), _foot_at(cup, u1, true), _foot_at(cup, u0, true)]),
			PackedColorArray([c0, c1, c1, c0]))

# The whole foot, `f` of its size.
static func _foot_oval(cup: PackedVector2Array, f: float) -> PackedVector2Array:
	var c: Vector2 = (cup[2] + cup[3]) * 0.5 - Vector2(0.0, FOOT * 0.55)
	var pts: PackedVector2Array = PackedVector2Array()
	for k in 40:
		var a: float = TAU * float(k) / 40.0
		pts.append(c + Vector2(cos(a) * (cup[2].x - cup[3].x) * 0.5, sin(a) * FOOT) * f)
	return pts

# A basket is a CUP OF COLORED GLASS, round, seen a little from above (2026-12-24; it was a U of color with its front cut
# away, which read as a flat frame). In TWO passes with the balls in between (a ball rests IN it): the back -- its shadow,
# the far wall seen through the mouth, the thick glass of its two sides, the wooden shelf it stands on -- under the balls;
# the front -- the near wall's thin glass, its gold bands and the near half of its rolled rim -- over them (basket_front).
static func basket_back(ci: CanvasItem, p: PackedVector2Array, col: Color, hw: float) -> void:
	if p.size() < 4:
		return
	var parts: Dictionary = basket_parts(p, hw)
	var cup: PackedVector2Array = parts["cup"]
	var shelf: Rect2 = parts["shelf"]
	# its shadow on the board, down and to the right, the shelf's included
	ci.draw_colored_polygon(quad(cup[0] + Vector2(6.0, 10.0), cup[1] + Vector2(6.0, 10.0), Vector2(shelf.end.x + 6.0, shelf.end.y + 9.0),
		Vector2(shelf.position.x + 6.0, shelf.end.y + 9.0)), Color(0.0, 0.0, 0.0, 0.34))
	_shelf(ci, shelf)
	# where it stands: its dark foot's shade on the shelf
	var on_shelf: PackedVector2Array = PackedVector2Array()
	for q0: Vector2 in _foot_oval(cup, 1.04):
		on_shelf.append(q0 + Vector2(2.0, 1.2))
	ci.draw_colored_polygon(on_shelf, Color(0, 0, 0, 0.35))
	# the far wall: up to the far half of the mouth, round, in the glass's own shade
	var far: PackedVector2Array = _mouth_arc(parts, 0.0, false)
	var cols: PackedColorArray = PackedColorArray()
	for q: Vector2 in far:
		var u: float = (q.x - cup[0].x) / maxf(1.0, cup[1].x - cup[0].x)
		cols.append(col.darkened(0.74).lerp(col.darkened(0.45), sin(PI * u)))
	far.append(cup[1])
	cols.append(col.darkened(0.74))
	far.append(cup[0])
	cols.append(col.darkened(0.74))
	ci.draw_polygon(far.slice(0, 33), cols.slice(0, 33))
	_wall(ci, cup, func(u2: float) -> Color: return col.darkened(0.74).lerp(col.darkened(0.45), pow(sin(PI * u2), 0.8)))
	# its foot is thick solid glass, deep in color with a glow low in it; on that its round floor, exactly where a ball
	# comes to rest (p's bottom)
	ci.draw_colored_polygon(_foot_oval(cup, 0.97), col.darkened(0.42))
	ci.draw_colored_polygon(_foot_oval(cup, 0.70), Color(col.lightened(0.15), 0.22))
	var lift: Vector2 = Vector2(0.0, p[2].y - (cup[2].y - FOOT * 0.55))
	for g in 6:
		var floor_oval: PackedVector2Array = PackedVector2Array()
		for q1: Vector2 in _foot_oval(cup, 0.96 - float(maxi(0, g - 1)) * 0.15):
			floor_oval.append(q1 + (lift if g <= 1 else lift + Vector2(0.0, 0.6)))
		ci.draw_colored_polygon(floor_oval, col.darkened(0.50) if g == 0 else Color(col.lightened(0.12), 0.11))
	var rim_line: PackedVector2Array = PackedVector2Array()
	for q2: Vector2 in _foot_oval(cup, 0.96):
		rim_line.append(q2 + lift)
	rim_line.append(rim_line[0])
	ci.draw_polyline(rim_line, Color(col.lightened(0.20), 0.42), 1.1, true)
	# under the near rim it is darker
	vgrad(ci, quad(cup[0], cup[1], cup[1].lerp(cup[2], 0.35), cup[0].lerp(cup[3], 0.35)), Color(0, 0, 0, 0.30), Color(0, 0, 0, 0))
	# the far half of the rolled rim
	_rim(ci, parts, col, false)

# Half of the rim: a round bead of glass, lit along its top.
static func _rim(ci: CanvasItem, parts: Dictionary, col: Color, near: bool) -> void:
	var w: float = 7.0 if near else 4.5
	var line: PackedVector2Array = _mouth_arc(parts, COLLAR * 0.5, near)
	var under: PackedVector2Array = PackedVector2Array()
	var top: PackedVector2Array = PackedVector2Array()
	for q: Vector2 in line:
		under.append(q + Vector2(0.0, 2.2))
		top.append(q - Vector2(0.0, w * 0.24))
	if near:
		ci.draw_polyline(under, Color(0, 0, 0, 0.35), w + 1.5, true)
	ci.draw_polyline(line, col.darkened(0.12) if near else col.darkened(0.42), w, true)
	ci.draw_polyline(top, col.lightened(0.38) if near else col.darkened(0.12), w * 0.32, true)
	if near:
		ci.draw_polyline(top.slice(5, 12), Color(1, 1, 1, 0.85), 2.0, true)

static func _shelf(ci: CanvasItem, s: Rect2) -> void:
	# its top, seen a little from above like the cup, narrower at the back; then its front edge
	var deep: float = FOOT * 1.7
	vgrad(ci, quad(s.position + Vector2(5.0, -deep), Vector2(s.end.x - 5.0, s.position.y - deep), Vector2(s.end.x, s.position.y + 1.0), Vector2(s.position.x, s.position.y + 1.0)),
		WOOD_LIT.darkened(0.30), WOOD_LIT.lightened(0.10))
	vgrad(ci, quad(s.position, Vector2(s.end.x, s.position.y), s.end, Vector2(s.position.x, s.end.y)), WOOD_LIT.darkened(0.18), WOOD_DARK)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = int(s.position.x * 7.0 + s.position.y)
	for k in 4:
		var y: float = s.position.y + 1.5 + rng.randf() * (s.size.y - 3.0)
		ci.draw_line(Vector2(s.position.x + 2.0, y), Vector2(s.end.x - 2.0, y + rng.randf_range(-0.8, 0.8)), Color(0.12, 0.05, 0.02, 0.28), 1.0, true)
	# its rounded front lip catching the light, and the ends of the plank
	ci.draw_line(Vector2(s.position.x + 1.0, s.position.y + 1.0), Vector2(s.end.x - 1.0, s.position.y + 1.0), Color(1.0, 0.82, 0.6, 0.55), 1.4, true)
	ci.draw_line(Vector2(s.position.x, s.position.y), Vector2(s.position.x, s.end.y), Color(1.0, 0.8, 0.6, 0.30), 1.0)
	ci.draw_line(Vector2(s.end.x, s.position.y), s.end, Color(0, 0, 0, 0.5), 1.0)

static func basket_front(ci: CanvasItem, p: PackedVector2Array, col: Color, hw: float) -> void:
	if p.size() < 4:
		return
	var parts: Dictionary = basket_parts(p, hw)
	var cup: PackedVector2Array = parts["cup"]
	# the near wall: thin tinted glass, thicker to the eye toward its sides, with a long streak of the lamp in it
	var glass: Callable = func(u: float) -> Color:
		var edge: float = pow(absf(u * 2.0 - 1.0), 5.0)
		return Color(col.lightened(0.10), 0.14 + 0.62 * edge)
	_wall(ci, cup, glass)
	# the thick glass of its foot, round the near side
	var foot: PackedVector2Array = PackedVector2Array()
	var foot_lit: PackedVector2Array = PackedVector2Array()
	for k3 in 41:
		var fu: float = 0.5 - 0.5 * cos(PI * float(k3) / 40.0)
		foot.append(_foot_at(cup, fu, true) - Vector2(0.0, 1.4))
		foot_lit.append(_foot_at(cup, fu, true) - Vector2(0.0, 3.2))
	ci.draw_polyline(foot, Color(col.darkened(0.25), 0.95), 3.4, true)
	ci.draw_polyline(foot_lit, Color(col.lightened(0.45), 0.70), 1.1, true)
	for s: Array in [[0.17, 0.235, 0.42], [0.255, 0.27, 0.30], [0.80, 0.825, 0.20]]:
		var a0: Vector2 = cup[0].lerp(cup[1], float(s[0]))
		var a1: Vector2 = cup[0].lerp(cup[1], float(s[1]))
		var b0: Vector2 = cup[3].lerp(cup[2], float(s[0]))
		var b1: Vector2 = cup[3].lerp(cup[2], float(s[1]))
		vgrad(ci, quad(a0.lerp(b0, 0.20), a1.lerp(b1, 0.20), a1.lerp(b1, 0.90), a0.lerp(b0, 0.90)), Color(1, 1, 1, float(s[2])), Color(1, 1, 1, 0.03))
	# two thin gold bands round it, bowed as a round thing's are
	for frac: float in [0.36, 0.68]:
		var l: Vector2 = cup[0].lerp(cup[3], frac)
		var r: Vector2 = cup[1].lerp(cup[2], frac)
		var band: PackedVector2Array = PackedVector2Array()
		var cols: PackedColorArray = PackedColorArray()
		for k in 25:
			var a: float = PI * float(k) / 24.0
			band.append(Vector2((l.x + r.x) * 0.5 - cos(a) * (r.x - l.x) * 0.5, l.y + sin(a) * MOUTH * 0.8))
			cols.append(BRASS_DARK.lerp(BRASS_LIT, clampf(round_shade(float(k) / 24.0) - 0.2, 0.0, 1.0)))
		var low: PackedVector2Array = PackedVector2Array()
		for q: Vector2 in band:
			low.append(q + Vector2(0.0, 1.4))
		ci.draw_polyline(low, Color(0, 0, 0, 0.28), 2.0, true)
		ci.draw_polyline_colors(band, cols, 2.0, true)
	# the outline of the body, a rim of light down its lit side
	ci.draw_line(cup[0], _foot_at(cup, 0.0, true), Color(col.lightened(0.5), 0.75), 1.5, true)
	ci.draw_line(cup[1], _foot_at(cup, 1.0, true), Color(0.0, 0.0, 0.0, 0.40), 1.5, true)
	_rim(ci, parts, col, true)

# A basket's halo (its color, breathing) under it, and the score flash over it: live.
static func basket_halo(ci: CanvasItem, p: PackedVector2Array, col: Color, hw: float, flash: float, pulse: float, glow_tex: Texture2D) -> void:
	if p.size() < 4 or glow_tex == null:
		return
	var outer: PackedVector2Array = basket_parts(p, hw)["outer"]
	var gw: float = (outer[1].x - outer[0].x) + 120.0
	var gh: float = (outer[2].y - outer[0].y) + 120.0
	ci.draw_texture_rect(glow_tex, Rect2(Vector2((outer[0].x + outer[1].x) * 0.5 - gw * 0.5, outer[0].y - 60.0), Vector2(gw, gh)), false,
		Color(col, 0.10 + 0.05 * pulse + 0.30 * flash))

static func basket_flash(ci: CanvasItem, p: PackedVector2Array, hw: float, flash: float) -> void:
	if p.size() < 4 or flash <= 0.001:
		return
	var parts: Dictionary = basket_parts(p, hw)
	_wall(ci, parts["cup"], func(_u: float) -> Color: return Color(1.0, 1.0, 1.0, flash * 0.42))
	var mid: Vector2 = (Vector2(parts["mouth_left"]) + Vector2(parts["mouth_right"])) * 0.5
	var ring: float = (1.0 - flash) * 62.0 + 20.0
	ci.draw_arc(mid, ring, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, flash * 0.65), 3.0, true)

# --- the live layer on the board ------------------------------------------------------------------

# LANE GUIDES: under each basket a column of chevrons pointing UP at it -- the way a ball has to be pushed -- chasing
# upward slowly, in gold touched with the basket's color.
static func lane_guides(ci: CanvasItem, area: Rect2, baskets: Array, colors: Array, t: float) -> void:
	var b: float = area.position.y + area.size.y
	for i in baskets.size():
		var p: Variant = baskets[i]
		if not (p is PackedVector2Array) or (p as PackedVector2Array).size() < 4:
			continue
		var poly: PackedVector2Array = p
		var cx: float = (poly[0].x + poly[1].x) * 0.5
		var bottom: float = maxf(poly[2].y, poly[3].y)
		var half: float = (poly[1].x - poly[0].x) * 0.22
		var col: Color = GOLD.lerp(colors[i % colors.size()] as Color, 0.40)
		var y: float = bottom + 46.0
		var k: int = 0
		while y < b - 70.0 and k < 6:
			var chase: float = 0.5 + 0.5 * sin(t * 2.2 - float(k) * 0.9)
			var a: float = (0.17 - 0.022 * float(k)) * (0.65 + 0.35 * chase)
			ci.draw_polyline(PackedVector2Array([Vector2(cx - half, y + half * 0.55), Vector2(cx, y), Vector2(cx + half, y + half * 0.55)]),
				Color(col, a), 5.0, true)
			y += 44.0
			k += 1

static func basket_pool(ci: CanvasItem, p: PackedVector2Array, col: Color, pulse: float, glow: Texture2D) -> void:
	if glow == null or p.size() < 4:
		return
	var top_mid: Vector2 = (p[0] + p[1]) * 0.5
	var w: float = (p[1].x - p[0].x) * 2.6
	ci.draw_texture_rect(glow, Rect2(top_mid - Vector2(w * 0.5, w * 0.62), Vector2(w, w * 0.8)), false, Color(col, 0.20 + 0.08 * pulse))

# Dust in the funnel's light: fourteen warm specks drifting down and swaying, from the clock (no state).
static func motes(ci: CanvasItem, area: Rect2, t: float) -> void:
	var l: float = area.position.x
	var w: float = area.size.x
	var top: float = area.position.y
	var h: float = area.size.y
	for i in 14:
		var seed_f: float = float(i) * 1.6180339
		var speed: float = 9.0 + fmod(seed_f * 37.0, 13.0)
		var y: float = top + fposmod(fmod(seed_f * 211.0, h) + t * speed, h)
		var sway: float = sin(t * (0.4 + fmod(seed_f, 0.5)) + seed_f * 6.0) * 26.0
		var x: float = l + fmod(seed_f * 397.0, w) + sway
		var r: float = 1.2 + fmod(seed_f * 7.0, 1.8)
		var a: float = 0.06 + 0.10 * (0.5 + 0.5 * sin(t * 0.7 + seed_f * 3.0))
		ci.draw_circle(Vector2(x, y), r, Color(LAMP_LIGHT, a))

# A moving ball smears behind it (drawn under the balls).
static func ball_trail(ci: CanvasItem, at: Vector2, vel: Vector2, radius: float, col: Color) -> void:
	var speed: float = vel.length()
	if speed < 150.0:
		return
	var strength: float = clampf((speed - 150.0) / 270.0, 0.0, 1.0)
	var back: Vector2 = -vel.normalized()
	var side: Vector2 = back.rotated(PI * 0.5) * radius * 0.78
	var tip: Vector2 = at + back * (radius + 34.0 * strength)
	ci.draw_polygon(PackedVector2Array([at + side, at - side, tip]),
		PackedColorArray([Color(col, 0.30 * strength), Color(col, 0.30 * strength), Color(col, 0.0)]))

# --- tool ---------------------------------------------------------------------------------------

# Drawn in the tool's own space: the disc at the origin (where its collision circle is), the loop `grab_off` below.
static func tool_parts(disc_r: float, loop_r: float, grab_off: float) -> Dictionary:
	return {
		"disc_center": Vector2.ZERO,
		"disc_radius": disc_r,
		"loop_center": Vector2(0.0, grab_off),
		"loop_radius": loop_r,
		"hint_radius": loop_r + 9.0,
		"stem_top": Vector2(0.0, disc_r * 0.45),
		"stem_bottom": Vector2(0.0, grab_off - loop_r),
	}

const TOOL_YAW: float = 0.52     # the paddle's disc turned ~30 degrees about its rod, showing its thickness

static func _ellipse(c: Vector2, rx: float, ry: float, n: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for k in n:
		var a: float = TAU * float(k) / float(n)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts

static func _ellipse_arc(c: Vector2, rx: float, ry: float, a0: float, a1: float, n: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for k in n + 1:
		var a: float = lerpf(a0, a1, float(k) / float(n))
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts

# THE POSTER'S PADDLE (menu_world.gd, the tools): a thick glazed disc of its color with a lighter boss at its center and a
# brass rim, on a THIN brass rod down to an all-brass loop, the rod running on below it. Everything centered on the rod's
# line (x = 0): the rod's shine is a narrow line ON that axis. The disc is turned a little about the rod (`TOOL_YAW`), as the
# poster's are, its thickness showing on the right -- all of it inside the collision circle.
static func tool(ci: CanvasItem, col: Color, disc_r: float, loop_r: float, grab_off: float,
		held: bool, hint: float, pulse: float) -> void:
	var parts: Dictionary = tool_parts(disc_r, loop_r, grab_off)
	var loop_c: Vector2 = parts["loop_center"]
	var rod_w: float = maxf(4.0, disc_r * 0.16)
	var loop_w: float = maxf(4.5, disc_r * 0.17)
	var off: Vector2 = Vector2(3.0, 7.0)
	var rod_top: Vector2 = Vector2(0.0, disc_r * 0.6)
	var rod_end: Vector2 = Vector2(0.0, grab_off + loop_r + loop_r * 0.9)
	# shadows
	ci.draw_colored_polygon(_ellipse(off, disc_r * 0.98, disc_r * 1.02, 40), Color(0.0, 0.0, 0.0, 0.34))
	ci.draw_line(rod_top + off, rod_end + off, Color(0, 0, 0, 0.26), rod_w, true)
	ci.draw_arc(loop_c + off, loop_r, 0.0, TAU, 28, Color(0.0, 0.0, 0.0, 0.28), loop_w, true)
	if hint > 0.001:
		var hr: float = float(parts["hint_radius"]) + 4.0 * pulse
		ci.draw_arc(loop_c, hr, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, hint * (0.16 + 0.16 * pulse)), 3.0, true)
		ci.draw_arc(loop_c, hr + 7.0, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, hint * (0.07 + 0.09 * pulse)), 2.0, true)
	# the rod, through the loop and on below it: dark brass edges, its body, a shine on its axis
	ci.draw_line(rod_top, rod_end, BRASS_DARK, rod_w, true)
	ci.draw_line(rod_top, rod_end, BRASS, rod_w * 0.62, true)
	ci.draw_line(rod_top, rod_end, Color(BRASS_LIT, 0.9), rod_w * 0.20, true)
	ci.draw_circle(rod_end, rod_w * 0.5, BRASS_DARK)
	# the loop: a brass ring, lit along its top, shaded along its bottom
	ci.draw_arc(loop_c, loop_r, 0.0, TAU, 32, BRASS_DARK, loop_w, true)
	ci.draw_arc(loop_c, loop_r, 0.0, TAU, 32, BRASS, loop_w * 0.66, true)
	ci.draw_arc(loop_c, loop_r, PI * 1.08, PI * 1.92, 18, Color(BRASS_LIT, 0.95), loop_w * 0.26, true)
	ci.draw_arc(loop_c, loop_r, PI * 0.15, PI * 0.85, 16, Color(0.2, 0.12, 0.03, 0.5), loop_w * 0.24, true)
	# THE DISC, TURNED ABOUT THE ROD LIKE THE POSTER'S (its tools stand at 38 degrees, so they read as discs with an edge,
	# not one more marble): the face an ellipse a little narrower than the collision circle, the disc's THICKNESS a band
	# on the right, the back face's brass rim at its far edge. Drawn as ellipses (no transform: callers may have their own).
	var cy: float = cos(TOOL_YAW)
	var thick: float = disc_r * 0.46 * sin(TOOL_YAW)
	var fc: Vector2 = Vector2(-thick * 0.5, 0.0)
	var bc: Vector2 = fc + Vector2(thick, 0.0)
	var rx: float = disc_r * cy
	# the back face's rim, then the side band joining it to the face, shaded darker away from the light
	ci.draw_colored_polygon(_ellipse(bc, rx, disc_r, 48), BRASS_DARK)
	ci.draw_polyline(_ellipse_arc(bc, rx - 1.2, disc_r - 1.2, -PI * 0.5, PI * 0.5, 24), BRASS, 2.0, true)
	ci.draw_colored_polygon(PackedVector2Array([fc + Vector2(0.0, -disc_r), bc + Vector2(0.0, -disc_r),
		bc + Vector2(0.0, disc_r), fc + Vector2(0.0, disc_r)]), col.darkened(0.50))
	ci.draw_colored_polygon(_ellipse(bc - Vector2(1.6, 0.0), rx - 1.6, disc_r - 1.6, 48), col.darkened(0.50))
	ci.draw_polyline(_ellipse_arc(fc + Vector2(thick * 0.5, 0.0), rx, disc_r - 0.6, -PI * 0.42, -PI * 0.10, 12), Color(col.lightened(0.25), 0.55), 1.4, true)
	# the face: its brass rim, the glazed field, the boss, the shine
	ci.draw_colored_polygon(_ellipse(fc, rx, disc_r, 48), BRASS_DARK)
	ci.draw_polyline(_ellipse_arc(fc, rx - 1.8, disc_r - 1.8, 0.0, TAU, 48), BRASS, 3.0, true)
	ci.draw_polyline(_ellipse_arc(fc, rx - 1.6, disc_r - 1.6, PI * 1.0, PI * 1.85, 22), BRASS_LIT, 1.3, true)
	var face_rx: float = rx - 4.0
	var face_ry: float = disc_r - 4.0
	ci.draw_colored_polygon(_ellipse(fc, face_rx, face_ry, 44), col.darkened(0.18))
	for k in 6:
		var f: float = 0.86 - 0.12 * float(k)
		ci.draw_colored_polygon(_ellipse(fc + Vector2(-face_rx * 0.18, -face_ry * 0.22), face_rx * f, face_ry * f, 36), Color(col.lightened(0.10 + 0.05 * float(k)), 0.22))
	var boss_rx: float = face_rx * 0.38
	var boss_ry: float = face_ry * 0.38
	ci.draw_colored_polygon(_ellipse(fc + Vector2(1.2, 1.0), boss_rx, boss_ry, 28), Color(col.darkened(0.45), 0.6))
	ci.draw_colored_polygon(_ellipse(fc, boss_rx, boss_ry, 28), col.lightened(0.28))
	ci.draw_polyline(_ellipse_arc(fc, boss_rx * 0.75, boss_ry * 0.75, PI * 1.05, PI * 1.75, 12), Color(1, 1, 1, 0.55), 1.4, true)
	ci.draw_colored_polygon(_ellipse(fc + Vector2(-face_rx * 0.48, -face_ry * 0.50), face_rx * 0.12, face_ry * 0.12, 16), Color(1.0, 1.0, 1.0, 0.70))
	if held:
		ci.draw_arc(Vector2.ZERO, disc_r + 5.0, 0.0, TAU, 36, Color(1.0, 0.95, 0.8, 0.32), 2.5, true)
		ci.draw_arc(loop_c, loop_r + 6.0, 0.0, TAU, 28, Color(1.0, 0.95, 0.8, 0.24), 2.0, true)
