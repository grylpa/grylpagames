extends Control
class_name BallArt

# A BUCKETMADNESS ITEM AS TWO BILLIARD BALLS (2026-11-02): glossy ivory balls side by side, each
# carrying one of the pair's two items on a dark round label in its exact color -- the pair stays two
# equal, separate things. They roll down the pool table (scripts/chute_view.gd) into a pocket
# (scripts/bucket_view.gd).
#
# Cheap on a phone, like the parcels (scripts/parcel_art.gd): the ivory sphere is a picture; the labels, the roll and the gloss
# are 2-D on top. A label is a cap
# printed on the sphere: turned theta away from the viewer it projects to an ellipse centred
# R*cos(a)*sin(theta) off the middle with semi-axes R*sin(a) and R*sin(a)*cos(theta) (sin(a) = LABEL).
#
# While the balls are in play they only ROCK (the labels sway a little along the roll), never turn
# right over: the player is reading them the whole time they fall. They spin properly only as they
# drop into the pocket (spin()).
#
# Usage: BallArt.make(host, Vector2(w, h), left, right, seed), left / right being {"text": "7"} or
# {"shape": "★"} with "color" (and optionally "font").

const LABEL: float = 0.60              # the label's radius, as a share of the ball's
const GAP: float = 0.10                # the gap between the balls, as a share of a ball's diameter
const TYPE: Array[int] = [12, 18, 26, 38, 56, 80]      # the labels' type sizes
const TAG: Color = Color(0.110, 0.122, 0.157)
const TAG_EDGE: Color = Color(0.95, 0.92, 0.84)

# THE IVORY (2026-12-25, devtools/make_room.py ball): lit from the upper left like the room, the cloth's green thrown up into its underside,
# and, apart, over the label too, the table's three lamps mirrored in it. Both pictures are 2.1 radii wide.
const IVORY: Texture2D = preload("res://art/actors/ball_ivory.png")
const GLOSS: Texture2D = preload("res://art/actors/ball_gloss.png")

var _descs: Array = []
var _phase: Array = [0.0, 0.0]
var _t: float = 0.0
var _spin: float = -1.0                 # <0 rocking; else turned this far (radians) into the drop
# The two balls side by side (the game), or along the diagonal (the chooser tile, where it fits
# bigger balls in a square).
var diagonal: bool = false
# THE DROP INTO A POCKET (sink_into): each ball rolls to the hole's centre, shrinking to the hole's
# size as it goes (it is going down, away from us), then falls in -- smaller and darker -- the second
# a beat behind the first. The stage draws the hole under them, so they visibly go INTO it.
const SINK_TIME: float = 0.60
# ROLLING, from outside (Pockets' menu poster): when >= 0, the labels are turned by this angle -- the
# distance rolled over the radius -- instead of rocking, so the balls ROLL on the felt rather than glide.
# Unused in the game (-1).
var roll_angle: float = -1.0
# HOW FAR UP THE TABLE THE PAIR IS (2026-12-26, the user: "the balls should start smaller when far ... according to geometry"): its size there
# as a share of its size at the near end. The balls' feet keep their place. (The poster's camera scales the whole control instead.)
var near: float = 1.0
var _sink: float = -1.0
var _sink_to: Vector2 = Vector2.ZERO
var _hole: float = 20.0
var _rim: float = 0.0

static func make(_host: Node, unit_size: Vector2, left: Dictionary, right: Dictionary, seed_i: int, diag: bool = false) -> BallArt:
	var b: BallArt = BallArt.new()
	b.size = unit_size
	b.diagonal = diag
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS       # far up the table a ball is a sixth of its picture
	b._descs = [left, right]
	var r: RandomNumberGenerator = RandomNumberGenerator.new()
	r.seed = seed_i
	b._phase = [r.randf() * TAU, r.randf() * TAU]
	return b

# The plain ball's picture, for a ball seen through the net (BucketStage), and when ball k of a
# sent pair has gone under the rim, in seconds from sink_into.
func sphere() -> Texture2D:
	return IVORY

static func gone_in(k: int) -> float:
	return (0.18 * float(k) + 0.82) * SINK_TIME

func _diameter() -> float:
	if diagonal:
		# centers at +/-(r + gap/2) along the diagonal: (r + gap/2) * 0.707 + r fits half the side
		var half: float = minf(size.x, size.y) * 0.5
		return 2.0 * half / (1.0 + 0.7071 * (1.0 + GAP)) * 0.97
	return minf(size.y * 0.94, size.x / (2.0 + GAP))

func _process(delta: float) -> void:
	_t += delta
	if _spin >= 0.0:
		_spin += delta * 14.0
	if _sink >= 0.0:
		_sink += delta / SINK_TIME
	queue_redraw()

# The drop into the pocket: the balls turn right over as they go.
func spin() -> void:
	_spin = 0.0

# Roll into the pocket whose centre is `to` (this control's coordinates) and drop in.
# `rim`: from there down to the hole's near edge on the screen, when that edge is drawn over the balls (BucketStage): the
# ball then stops with its FOOT over the hole and goes DOWN behind the edge. 0: it shrinks into the dark, as it did.
func sink_into(to: Vector2, hole_r: float, rim: float = 0.0) -> void:
	_sink_to = to
	_rim = rim
	_hole = hole_r
	_sink = 0.0
	spin()

func _draw() -> void:
	var r0: float = _diameter() * 0.5
	var r: float = r0 * near
	var d: float = r * 2.0
	var mid: Vector2 = size * 0.5 + Vector2(0.0, r0 - r)
	var dir: Vector2 = Vector2(0.7071, 0.7071) if diagonal else Vector2(1.0, 0.0)
	for k in 2:
		var c: Vector2 = mid + dir * (-1.0 if k == 0 else 1.0) * (r + d * GAP * 0.5)
		if _sink < 0.0:
			_draw_ball(c, r, k, 0.0)
			continue
		var tk: float = clampf((_sink - 0.18 * float(k)) / 0.82, 0.0, 1.0)
		if tk >= 1.0:
			continue
		var roll: float = clampf(tk / 0.72, 0.0, 1.0)
		# it arrives ROLLING: full speed at the start, easing only as it reaches the hole (a smoothstep started it from
		# rest, which read as a pause before the pocket -- the user, 2026-11-18)
		var e: float = 1.0 - (1.0 - roll) * (1.0 - roll)
		var rr: float = lerpf(r, minf(r0, _hole * 0.96), e)             # (from far up the table it grows on its way)
		var fall: float = clampf((tk - 0.72) / 0.28, 0.0, 1.0)
		if _rim <= 0.0:
			_draw_ball(c.lerp(_sink_to, e), rr * (1.0 - 0.7 * fall), k, fall)
			continue
		var over: Vector2 = _sink_to - Vector2(0.0, rr * 0.80)                      # its foot on the hole's middle
		var r_in: float = rr * (1.0 - 0.42 * fall)                                  # further from the eye, and gone small
		var under: Vector2 = _sink_to + Vector2(0.0, _rim + rr * 0.58)               # wholly behind the near edge
		# (it darkens as it goes DOWN: by the time alone, it had turned grey while it still stood over the hole)
		_draw_ball(c.lerp(over, e).lerp(under, fall * fall), r_in, k, fall * fall * 0.35)

# Down in a hole it loses the lamp's light (only where the hole's edge hides it: `_rim`).
func _dim(fall: float) -> Color:
	var v: float = 1.0 - 0.72 * fall if _rim > 0.0 else 1.0
	return Color(v, v, v)

func _draw_ball(c: Vector2, r: float, k: int, fall: float) -> void:
	# its shadow on the felt, a little toward the viewer (the lamp is overhead and behind) -- gone once
	# it is dropping into the hole
	for g in (3 if fall <= 0.0 else 0):
		draw_set_transform(c + Vector2(r * 0.12, r * 0.92), 0.0, Vector2(1.0, 0.30))
		draw_circle(Vector2.ZERO, r * (0.92 - 0.12 * float(g)), Color(0, 0, 0, 0.16))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var whole: Rect2 = Rect2(c - Vector2(r, r) * 1.05, Vector2(r, r) * 2.1)
	draw_texture_rect(IVORY, whole, false, _dim(fall))
	# the label, turned: rocking along the roll (downward) in play, all the way over in the drop
	var theta: float = 0.22 * sin(_t * 3.2 + float(_phase[k]))
	if roll_angle >= 0.0 and _spin < 0.0:
		theta = fmod(roll_angle + float(_phase[k]), TAU)
	if _spin >= 0.0:
		theta = _spin + float(_phase[k]) * 0.1
	var ct: float = cos(theta)
	if ct > 0.02:
		var lr: float = r * LABEL
		var cos_a: float = sqrt(1.0 - LABEL * LABEL)
		var phi: float = PI * 0.5
		var off: Vector2 = Vector2.from_angle(phi) * r * cos_a * sin(theta)
		var xf: Transform2D = Transform2D(phi, c + off) * Transform2D(0.0, Vector2(ct, 1.0), 0.0, Vector2.ZERO) * Transform2D(-phi, Vector2.ZERO)
		draw_set_transform_matrix(xf)
		var dim: float = 1.0 - (1.0 - 0.25 * (1.0 - ct)) * _dim(fall).r          # turned away, it falls into the ball's shading
		draw_circle(Vector2.ZERO, lr, TAG.darkened(dim))
		draw_arc(Vector2.ZERO, lr, 0.0, TAU, 48, TAG_EDGE.darkened(dim), maxf(1.5, r * 0.05), true)
		var desc: Dictionary = _descs[k]
		var col: Color = (desc.get("color", Sleek.PALETTE["WHITE"]) as Color).darkened(dim)
		if desc.has("shape"):
			var side: float = lr * 1.25
			Sleek.draw_shape(self, str(desc["shape"]), Rect2(-side * 0.5, -side * 0.5, side, side), col)
		else:
			var f: Font = desc.get("font", MainGlobals.get_system_sans_font())
			var txt: String = str(desc["text"])
			# typeset at one of a few sizes and scaled to the ball's: a font keeps a sheet of letters for every size it is ever asked for
			var want: float = lr * 1.15
			var fs: int = TYPE[0]
			for step: int in TYPE:
				if float(fs) < want * scale.x:
					fs = step
			var k_t: float = minf(want / float(fs), lr * 1.6 / maxf(1.0, f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x))
			draw_set_transform_matrix(xf * Transform2D(0.0, Vector2(k_t, k_t), 0.0, Vector2.ZERO))
			var sz: Vector2 = f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var base: Vector2 = Vector2(-sz.x * 0.5, (f.get_ascent(fs) - f.get_descent(fs)) * 0.5)
			draw_string_outline(f, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, int(r * 0.08 / k_t)), Color(0.04, 0.05, 0.08, 0.9))
			draw_string(f, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# the gloss over everything, label included: it is a shiny ball
	draw_texture_rect(GLOSS, whole, false, _dim(fall))
	# falling into the hole: into its dark
	if fall > 0.0:
		draw_circle(c, r * 1.02, Color(0.0, 0.0, 0.0, 0.85 * fall))
