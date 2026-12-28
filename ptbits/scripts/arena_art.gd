extends RefCounted
class_name PtbitsArt

# THE LOOK OF NUDGE: THE POSTER'S OWN STAGE (2026-12-28; the author: "i think we also need to improve the game not just the poster"). The board, the buckets, the paddles and
# the balls were drawn shape by shape; they are ray-marched pictures of one little theater now, the menu poster's (devtools/scenes/ptbits_board.glsl, make_nudge_board.py):
# a violet back wall with a gold star chart laid in it, red curtains, a brass funnel under a walnut cornice, and the stage's front, behind which a missed ball drops.
#
# THE RULES THAT HOLD HERE:
# - WHAT IS SEEN IS WHAT A BALL HITS: the pictures are made from level.gd's own numbers (the walls, the bumpers, a bucket's walls, a paddle's disc). Only a bucket's rim
#   and its shelf reach a little past its wall, outward.
# - A BUCKET IS TWO PICTURES, all of it and its near half: a ball of its color goes down between them. The bucket is nothing to any other ball: that one passes in front.
# - ONE LIGHT, from above on the left, on everything; so a ball's picture never turns with the ball (level.gd `_update_art`).
# - What is drawn live is only light, shade, dust, trails and stars.

const PALE: float = 0.5                  # the pieces' pictures hold two pixels for one unit
const PAIL_AT: Vector2 = Vector2(90.0, 19.0)              # the middle of a bucket's mouth in its picture, in units
const PADDLE_AT: Vector2 = Vector2(65.0, 67.0)            # the middle of a paddle's disc
const PADDLE_R: float = 54.0                              # and that disc's size there
const BALL_R: float = 27.0

const GOLD: Color = Color(1.0, 0.80, 0.40)
const AMBER: Color = Color(1.0, 0.68, 0.22)
const HAZARD: Color = Color(0.898, 0.361, 0.302)
const LAMP_LIGHT: Color = Color(1.0, 0.90, 0.72)

static func board(phone: bool) -> Texture2D:
	return load("res://ptbits/art/board_%s.webp" % ("m" if phone else "d"))

static func over(phone: bool) -> Texture2D:
	return load("res://ptbits/art/over_%s.webp" % ("m" if phone else "d"))

static func piece(what: String, color_id: int) -> Texture2D:
	return load("res://ptbits/art/%s_%d.webp" % [what, color_id])

# a sprite of a piece, its own middle (`at`, in units of its picture) on the node's place
static func sprite(tex: Texture2D, at: Vector2, big: float = 1.0) -> Sprite2D:
	var s: Sprite2D = Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.scale = Vector2(PALE, PALE) * big
	s.offset = -at / PALE
	return s


# --- light and shade on the board (live, under the pieces) --------------------------------------------------------------------------------

# the shade a thing throws on the wall behind it, down and to the right
static func shade(ci: CanvasItem, at: Vector2, half: Vector2, how: float, glow: Texture2D) -> void:
	ci.draw_texture_rect(glow, Rect2(at + Vector2(16.0, 24.0) - half * 1.7, half * 3.4), false, Color(0.0, 0.0, 0.04, how))

# LANE GUIDES: under each bucket a column of chevrons pointing UP at it -- the way a ball has to be pushed -- lit one after the other, in its color touched with gold
static func lane_guides(ci: CanvasItem, area: Rect2, baskets: Array, colors: Array, t: float) -> void:
	var foot: float = area.end.y - 90.0
	for i in baskets.size():
		var p: Variant = baskets[i]
		if not (p is PackedVector2Array) or (p as PackedVector2Array).size() < 4:
			continue
		var poly: PackedVector2Array = p
		var cx: float = (poly[0].x + poly[1].x) * 0.5
		# as far as the next bucket down
		var till: float = foot
		for other: Variant in baskets:
			if other is PackedVector2Array and (other as PackedVector2Array).size() >= 4 and absf((other as PackedVector2Array)[0].x - poly[0].x) < 4.0 and (other as PackedVector2Array)[0].y > poly[0].y:
				till = minf(till, (other as PackedVector2Array)[0].y - 34.0)
		var y: float = poly[2].y + 52.0
		for k in 5:
			if y > till:
				break
			var lit: float = pow(0.5 + 0.5 * sin(t * 2.2 + float(k) * 0.9), 2.0)
			var col: Color = GOLD.lerp(colors[i % colors.size()] as Color, 0.55)
			col.a = (0.20 + 0.34 * lit) * (1.0 - 0.13 * float(k))
			ci.draw_polyline(PackedVector2Array([Vector2(cx - 26.0, y + 13.0), Vector2(cx, y), Vector2(cx + 26.0, y + 13.0)]), col, 5.0, true)
			y += 40.0

# a bucket's own light on the wall behind it, brighter as a ball comes home
static func bucket_light(ci: CanvasItem, p: PackedVector2Array, col: Color, pulse: float, flash: float, glow: Texture2D) -> void:
	if p.size() < 4 or glow == null:
		return
	var at: Vector2 = (p[0] + p[1]) * 0.5 + Vector2(0.0, -8.0)
	var r: Vector2 = Vector2(150.0, 105.0) * (1.0 + 0.25 * flash)
	ci.draw_texture_rect(glow, Rect2(at - r, r * 2.0), false, Color(col, 0.22 + 0.06 * pulse + 0.45 * flash))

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
		# (it comes and goes at the ends of its way, never in one frame)
		var a: float = (0.10 + 0.14 * (0.5 + 0.5 * sin(t * 0.7 + seed_f * 3.0))) * smoothstep(0.0, 60.0, y - top) * smoothstep(0.0, 90.0, area.end.y - y)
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


# --- over the pieces (live) ---------------------------------------------------------------------------------------------------------------

# A struck bumper's light: its lamp blazing, the rubber flushed. `tri` is its triangle [top on the wall, the apex, bottom on the wall]; its posts stand where the picture's do.
static func bumper_glow(ci: CanvasItem, tri: PackedVector2Array, glow: float, glow_tex: Texture2D) -> void:
	if tri.size() < 3 or glow <= 0.001:
		return
	var cen: Vector2 = (tri[0] + tri[1] + tri[2]) / 3.0
	var posts: Array[Vector2] = [tri[0].lerp(cen, 0.30), tri[1].lerp(cen, 0.42), tri[2].lerp(cen, 0.30)]
	var lamp: Vector2 = (posts[0] + posts[1] + posts[2]) / 3.0
	if glow_tex != null:
		var s: float = 150.0
		ci.draw_texture_rect(glow_tex, Rect2(lamp - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(AMBER, glow * 0.60))
	for i in 2:
		ci.draw_line(posts[i], posts[i + 1], Color(1.0, 0.45, 0.35, glow * 0.6), 5.0, true)
	ci.draw_circle(lamp, 6.4, Color(1.0, 0.85, 0.45, glow), true, -1.0, true)
	ci.draw_circle(lamp, 3.0, Color(1, 1, 0.95, glow), true, -1.0, true)

# A ball home: gold stars thrown up out of its bucket, as on the poster. `since` in seconds.
const STARS_FOR: float = 1.0
static func stars(ci: CanvasItem, p: PackedVector2Array, since: float, glow_tex: Texture2D) -> void:
	if p.size() < 4 or since < 0.0 or since > STARS_FOR:
		return
	var from: Vector2 = (p[0] + p[1]) * 0.5
	for i in 12:
		var h1: float = fposmod(sin(float(i) * 12.9898) * 43758.5, 1.0)
		var h2: float = fposmod(sin(float(i) * 78.233 + 1.0) * 43758.5, 1.0)
		var a: float = lerpf(-0.95, 0.95, h1) - PI * 0.5
		var v: float = 210.0 + 130.0 * h2
		var at: Vector2 = from + Vector2(cos(a) * 0.9, sin(a)) * v * since + Vector2(0.0, 230.0 * since * since)
		var fade: float = smoothstep(0.0, 0.06, since) * (1.0 - smoothstep(0.35, 0.95, since))
		var r: float = 6.0 + 6.0 * h1
		if glow_tex != null:
			ci.draw_texture_rect(glow_tex, Rect2(at - Vector2(r, r) * 3.0, Vector2(r, r) * 6.0), false, Color(GOLD, 0.40 * fade))
		var pts: PackedVector2Array = PackedVector2Array()
		for k in 8:
			pts.append(at + Vector2.from_angle(since * 2.4 + float(i) + PI * 0.25 * float(k)) * (r if k % 2 == 0 else r * 0.36))
		ci.draw_colored_polygon(pts, Color(1.0, 0.88, 0.50, fade))


# --- a paddle's hints (live, under its picture; the disc at the origin, the ring it is held by `grab_off` below) ----------------------------

static func hints(ci: CanvasItem, loop_r: float, grab_off: float, hint: float, pulse: float) -> void:
	var loop_c: Vector2 = Vector2(0.0, grab_off)
	if hint > 0.001:
		var hr: float = loop_r + 9.0 + 4.0 * pulse
		ci.draw_arc(loop_c, hr, 0.0, TAU, 32, Color(1.0, 0.95, 0.80, hint * (0.30 + 0.30 * pulse)), 3.0, true)
		ci.draw_arc(loop_c, hr + 7.0, 0.0, TAU, 32, Color(1.0, 0.95, 0.80, hint * (0.12 + 0.16 * pulse)), 2.0, true)

# A BALL HAS MET ITS DISC: the glaze flares where it was struck, a ring of light runs out from there, sparks fly off the way the ball goes. `since` in seconds.
const HIT_FOR: float = 0.5
static func hit(ci: CanvasItem, disc_r: float, way: Vector2, since: float, col: Color, glow_tex: Texture2D) -> void:
	if since >= HIT_FOR or glow_tex == null:
		return
	var u: float = since / HIT_FOR
	var fade: float = (1.0 - u) * (1.0 - u)
	var at: Vector2 = way * disc_r
	var pale: Color = col.lerp(Color(1.0, 0.96, 0.84), 0.70)
	ci.draw_circle(Vector2.ZERO, disc_r * 0.92, Color(pale, 0.42 * fade), true, -1.0, true)
	var r: float = disc_r * (0.9 + 0.8 * u)
	ci.draw_texture_rect(glow_tex, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(pale, 0.85 * fade))
	ci.draw_arc(at, disc_r * (0.30 + 1.15 * sqrt(u)), way.angle() - 1.5, way.angle() + 1.5, 24, Color(pale, 0.75 * fade), 5.0 * (1.0 - u) + 1.0, true)
	for k in 7:
		var h1: float = fposmod(sin(float(k) * 12.9898) * 43758.5, 1.0)
		var a: float = way.angle() + lerpf(-1.15, 1.15, (float(k) + h1) / 7.0)
		var from: float = disc_r * (0.25 + (0.9 + 0.9 * h1) * sqrt(u))
		ci.draw_line(at + Vector2.from_angle(a) * from, at + Vector2.from_angle(a) * (from + 13.0 * (1.0 - u)), Color(pale, 0.9 * fade), 2.6, true)
