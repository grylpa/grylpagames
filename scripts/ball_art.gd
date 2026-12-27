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
# THEY NEVER GO INTO EACH OTHER (2026-12-27, the author: left alone, "they seem like they enter each other"): the second sets off BEAT of the time later and,
# where it would come closer than touching, waits against the first until that one has sunk far enough to be rolled over (`_behind`).
const SINK_TIME: float = 0.78
const BEAT: float = 0.37
# ROLLING, from outside (Pockets' menu poster): when >= 0, the labels are turned by this angle -- the
# distance rolled over the radius -- instead of rocking, so the balls ROLL on the felt rather than glide.
# Unused in the game (-1).
var roll_angle: float = -1.0
# HOW FAR UP THE TABLE THE PAIR IS (2026-12-26, the author: "the balls should start smaller when far ... according to geometry"): its size there
# as a share of its size at the near end. The balls' feet keep their place. (The poster's camera scales the whole control instead.)
var near: float = 1.0
# REAL ROLLING (2026-12-26, the author: "if we drew the contents of the balls on two sides of it, we could roll the balls properly"): the label
# printed on two opposite sides of the ball, and the ball turned by just the distance it covers on the table (scripts/ball_roll.gdshader).
# THE GAME'S PAIR ROLLS ONLY ONCE IT IS SENT (the author, after seeing it roll all the way: "impossible to really see what's on the ball"): while it
# is being read its labels rock (`_rock`); the menu's poster, where nothing is read, rolls it all along (roll_to).
# ROLLS false: no rolling anywhere. `lens` > 0 (from the game) says this pair rolls: the table's depth for a step down the
# screen, both at its near end; the eye looks down on a ball by atan(near / lens).
const ROLLS: bool = true
const ROLL_SHADER: Shader = preload("res://scripts/ball_roll.gdshader")
const CAP: float = 0.63                 # the label with its cream ring
const SHUTTER: float = 0.5              # of a frame
var lens: float = 0.0
var _turn: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]      # each ball's own axes on the table
var _told: bool = false                 # somebody else turns it (roll_to)
var _spun: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]        # how it turned in the last frame
var _was: Array[Vector2] = [Vector2.INF, Vector2.INF]
var _faces: Array[Sprite2D] = []
var _print: SubViewport = null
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
	return (BEAT * float(k) + 1.0 - BEAT) * SINK_TIME

func _diameter() -> float:
	if diagonal:
		# centers at +/-(r + gap/2) along the diagonal: (r + gap/2) * 0.707 + r fits half the side
		var half: float = minf(size.x, size.y) * 0.5
		return 2.0 * half / (1.0 + 0.7071 * (1.0 + GAP)) * 0.97
	return minf(size.y * 0.94, size.x / (2.0 + GAP))

func radius() -> float:
	return _diameter() * 0.5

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

# Rolled `angle` radians toward us since it set off (from the game, which knows the table); `facing`: the angle at which a label looks at us.
func roll_to(angle: float, facing: float) -> void:
	_told = true
	for k in 2:
		var now: Basis = Basis(Vector3.RIGHT, angle - facing + 0.22 * sin(float(_phase[k])))
		_spun[k] = (now * _turn[k].inverse()).get_rotation_quaternion().get_axis() * (now * _turn[k].inverse()).get_rotation_quaternion().get_angle() \
			if not now.is_equal_approx(_turn[k]) else Vector3.ZERO
		_turn[k] = now

# Ball k's label looks at us, swaying a little along the roll.
func _rock(k: int) -> void:
	_turn[k] = Basis(Vector3.RIGHT, 0.22 * sin(_t * 3.2 + float(_phase[k])) - atan(near / lens))

func rolls() -> bool:
	return ROLLS and lens > 0.0

# On its way into a pocket: turned by the way its middle has gone since the last frame, `s` its size there as a share of the near end's.
func _roll_on(k: int, c: Vector2, s: float, falling: bool) -> void:
	if not falling:
		var step: Vector2 = c - _was[k] if _was[k].is_finite() else Vector2.ZERO
		var r0: float = maxf(_diameter() * 0.5, 1.0)
		# across and toward us on the cloth, in the ball's own radii; it turns about the line lying across its way
		var way: Vector2 = Vector2(step.x / s, step.y * lens / (s * s)) / r0
		_spun[k] = Vector3(way.y, 0.0, -way.x)
		_was[k] = c
	var a: float = _spun[k].length()
	if a > 0.0001:
		_turn[k] = Basis(_spun[k] / a, a) * _turn[k]

func _face(c: Vector2, r: float, k: int, fall: float) -> void:
	if _faces.is_empty():
		_make_faces()
	var f: Sprite2D = _faces[k]
	f.visible = true
	f.position = c
	f.scale = Vector2.ONE * r * 2.1 / float(IVORY.get_width())
	var eye: Basis = Basis(Vector3.RIGHT, atan(near / lens))
	var m: ShaderMaterial = f.material as ShaderMaterial
	m.set_shader_parameter("turn", eye * _turn[k])
	m.set_shader_parameter("spin", (eye * _spun[k]).limit_length(0.9) * SHUTTER)
	m.set_shader_parameter("light", _dim(fall).r * (1.0 - 0.85 * fall))

# The two labels are drawn ONCE, side by side, into one small picture.
func _make_faces() -> void:
	var px: int = clampi(int(ceilf(_diameter() * CAP * maxf(1.0, get_viewport().get_final_transform().get_scale().x) * 1.2)), 48, 256)
	_print = SubViewport.new()
	_print.size = Vector2i(px * 2, px)
	_print.disable_3d = true
	_print.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_print)
	var sheet: Node2D = Node2D.new()
	sheet.draw.connect(func() -> void:
		sheet.draw_rect(Rect2(0, 0, px * 2, px), TAG_EDGE)
		for j in 2:
			_draw_label(sheet, Transform2D(0.0, Vector2(px * (float(j) + 0.5), px * 0.5)), float(px) * 0.5 / CAP, j, 0.0, 1.0))
	_print.add_child(sheet)
	for k in 2:
		var f: Sprite2D = Sprite2D.new()
		f.texture = IVORY
		f.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = ROLL_SHADER
		m.set_shader_parameter("label", _print.get_texture())
		m.set_shader_parameter("part", Vector2(float(k) * 0.5, 0.5))
		m.set_shader_parameter("gloss", GLOSS)
		m.set_shader_parameter("cap", CAP)
		f.material = m
		add_child(f)
		_faces.append(f)

func _draw() -> void:
	for f: Sprite2D in _faces:
		f.visible = false
	var r0: float = _diameter() * 0.5
	var r: float = r0 * near
	var d: float = r * 2.0
	var mid: Vector2 = size * 0.5 + Vector2(0.0, r0 - r)
	var dir: Vector2 = Vector2(0.7071, 0.7071) if diagonal else Vector2(1.0, 0.0)
	# THE BALL NEARER THE POCKET GOES FIRST (sent to the right, the left one ran through the other), and is in front until it drops
	var first: int = 1 if _sink >= 0.0 and _sink_to.x > mid.x + d else 0
	var dropped: bool = _sink / (1.0 - BEAT) > 0.90            # (well down in the hole: only then may the farther one be drawn over it)
	for j in 2:
		var k: int = (first if dropped else 1 - first) if j == 0 else (1 - first if dropped else first)
		if _faces.size() == 2 and _faces[k].get_index() != get_child_count() - 1 and j == 1:
			move_child(_faces[k], -1)
		var c: Vector2 = mid + dir * (-1.0 if k == 0 else 1.0) * (r + d * GAP * 0.5)
		if _sink < 0.0:
			_was[k] = c
			if rolls() and not _told:
				_rock(k)
			_draw_ball(c, r, k, 0.0)
			_spun[k] = Vector3.ZERO                    # (held or paused, it stands still: roll_to says each frame how it turned)
			continue
		var tk: float = _share_of(0.0 if k == first else BEAT)
		if tk >= 1.0:
			continue
		var e: float = _along(tk)
		var fall: float = clampf((tk - 0.72) / 0.28, 0.0, 1.0)
		if k != first:
			var lead: Vector2 = mid + dir * (-1.0 if first == 0 else 1.0) * (r + d * GAP * 0.5)
			var held: Vector2 = _behind(c, lead, e, r, r0)
			e = held.x
			c.x += held.y
		var rr: float = _size_at(e, r, r0)             # (from far up the table it grows on its way)
		if rolls() and _rim > 0.0:
			_roll_on(k, c.lerp(_sink_to - Vector2(0.0, rr * 0.80), e), lerpf(near, 1.0, e), fall > 0.0)
		if _rim <= 0.0:
			_draw_ball(c.lerp(_sink_to, e), rr * (1.0 - 0.7 * fall), k, fall)
			continue
		var over: Vector2 = _sink_to - Vector2(0.0, rr * 0.80)                      # its foot on the hole's middle
		var r_in: float = rr * (1.0 - 0.42 * fall)                                  # further from the eye, and gone small
		var under: Vector2 = _sink_to + Vector2(0.0, _rim + rr * 0.58)               # wholly behind the near edge
		# (it darkens as it goes DOWN: by the time alone, it had turned grey while it still stood over the hole)
		_draw_ball(c.lerp(over, e).lerp(under, fall * fall), r_in, k, fall * fall * 0.35)

# How far a ball that set off at `late` (a share of the whole) is through its own way.
func _share_of(late: float) -> float:
	return clampf((_sink - late) / (1.0 - BEAT), 0.0, 1.0)

# it arrives ROLLING: full speed at the start, easing only as it reaches the hole (a smoothstep started it from
# rest, which read as a pause before the pocket -- the author, 2026-11-18)
func _along(tk: float) -> float:
	var roll: float = clampf(tk / 0.72, 0.0, 1.0)
	return 1.0 - (1.0 - roll) * (1.0 - roll)

func _size_at(e: float, r: float, r0: float) -> float:
	return lerpf(r, minf(r0, _hole * 0.96), e)

func _on_way(c: Vector2, e: float, rr: float) -> Vector2:
	return c.lerp(_sink_to - Vector2(0.0, rr * 0.80) if _rim > 0.0 else _sink_to, e)

# The second ball, from `c`, behind the first, from `lead`: how far along its way it may be (x; `want` if nothing is in the way), and how far
# aside it is pushed where even standing still is too close (y).
func _behind(c: Vector2, lead: Vector2, want: float, r: float, r0: float) -> Vector2:
	var tk: float = _share_of(0.0)
	if tk >= 1.0:
		return Vector2(want, 0.0)
	var e1: float = _along(tk)
	var r1: float = _size_at(e1, r, r0)
	var p1: Vector2 = _on_way(lead, e1, r1)
	# sunk this deep, in radii: the other can come this much closer over it
	var fall: float = clampf((tk - 0.72) / 0.28, 0.0, 1.0)
	var deep: float = fall * fall * 3.6
	var need: float = sqrt(maxf(4.0 - deep * deep, 0.0)) * 1.01
	if _apart(p1, r1, c, want, r, r0).length() >= need:
		return Vector2(want, 0.0)
	var lo: float = 0.0
	var hi: float = want
	for i: int in 12:
		var half: float = (lo + hi) * 0.5
		if _apart(p1, r1, c, half, r, r0).length() >= need:
			lo = half
		else:
			hi = half
	var gap: Vector2 = _apart(p1, r1, c, lo, r, r0)
	if gap.length() >= need:
		return Vector2(lo, 0.0)
	var aside: float = sqrt(maxf(need * need - gap.y * gap.y, 0.0)) - absf(gap.x)
	return Vector2(lo, aside * (1.0 if gap.x >= 0.0 else -1.0) * r)

# From the first ball to the second, `e` along its way, ON THE TABLE, in radii (a step down the screen is a longer one on the cloth).
func _apart(p1: Vector2, r1: float, c: Vector2, e: float, r: float, r0: float) -> Vector2:
	var r2: float = _size_at(e, r, r0)
	var m: float = (r1 + r2) * 0.5
	var step: Vector2 = (_on_way(c, e, r2) - p1) / maxf(m, 0.001)
	return Vector2(step.x, step.y * (lens * r0 / m if lens > 0.0 else 1.0))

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
	if rolls():
		_face(c, r, k, fall)
		return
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
		var cos_a: float = sqrt(1.0 - LABEL * LABEL)
		var phi: float = PI * 0.5
		var off: Vector2 = Vector2.from_angle(phi) * r * cos_a * sin(theta)
		var xf: Transform2D = Transform2D(phi, c + off) * Transform2D(0.0, Vector2(ct, 1.0), 0.0, Vector2.ZERO) * Transform2D(-phi, Vector2.ZERO)
		var dim: float = 1.0 - (1.0 - 0.25 * (1.0 - ct)) * _dim(fall).r          # turned away, it falls into the ball's shading
		_draw_label(self, xf, r, k, dim, scale.x)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# the gloss over everything, label included: it is a shiny ball
	draw_texture_rect(GLOSS, whole, false, _dim(fall))
	# falling into the hole: into its dark
	if fall > 0.0:
		draw_circle(c, r * 1.02, Color(0.0, 0.0, 0.0, 0.85 * fall))

# Ball k's label, on a ball of radius r, laid by `xf` on `on`.
func _draw_label(on: CanvasItem, xf: Transform2D, r: float, k: int, dim: float, shown: float) -> void:
	var lr: float = r * LABEL
	on.draw_set_transform_matrix(xf)
	on.draw_circle(Vector2.ZERO, lr, TAG.darkened(dim))
	on.draw_arc(Vector2.ZERO, lr, 0.0, TAU, 48, TAG_EDGE.darkened(dim), maxf(1.5, r * 0.05), true)
	var desc: Dictionary = _descs[k]
	var col: Color = (desc.get("color", Sleek.PALETTE["WHITE"]) as Color).darkened(dim)
	if desc.has("shape"):
		var side: float = lr * 1.25
		Sleek.draw_shape(on, str(desc["shape"]), Rect2(-side * 0.5, -side * 0.5, side, side), col)
		return
	var f: Font = desc.get("font", MainGlobals.get_system_sans_font())
	var txt: String = str(desc["text"])
	# typeset at one of a few sizes and scaled to the ball's: a font keeps a sheet of letters for every size it is ever asked for
	var want: float = lr * 1.15
	var fs: int = TYPE[0]
	for step: int in TYPE:
		if float(fs) < want * shown:
			fs = step
	var k_t: float = minf(want / float(fs), lr * 1.6 / maxf(1.0, f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x))
	on.draw_set_transform_matrix(xf * Transform2D(0.0, Vector2(k_t, k_t), 0.0, Vector2.ZERO))
	var sz: Vector2 = f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var base: Vector2 = Vector2(-sz.x * 0.5, (f.get_ascent(fs) - f.get_descent(fs)) * 0.5)
	on.draw_string_outline(f, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, int(r * 0.08 / k_t)), Color(0.04, 0.05, 0.08, 0.9))
	on.draw_string(f, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
