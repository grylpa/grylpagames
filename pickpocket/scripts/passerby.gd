extends Node2D

# ONE PASSER-BY on Pickpocket's street, drawn in code at its FEET (position = where it stands).
# Seen from the side, walking left or right.
#
# DRAWN AS A PERSON, NOT A TOY: adult proportions (the head about an eighth of the height), limbs
# as tapered shapes that bend at the knee and the elbow, clothes and skin SHADED -- lit from above
# and from the side the street light comes from (`light_dir`, set by the level from the nearest
# lamp), dimmer between lamps, with a warm rim on the lit edge. The first version was circles and
# straight lines in flat colors, which read as a children's book.
#
# Every person must be told apart from the others at a glance, out of the corner of the eye and
# then again once the street freezes, so the look is built from several independent traits: the
# coat's color and cut, a hat or a hairstyle, a bag, the skin, the height. The level keeps coat
# colors unique among the people on the street at once.
#
# A person never carries a visible wallet. One drawn on everyone would let a player find the
# victim afterwards by scanning for the one without it, without having seen anything happen.

const COATS: Array = [
	Color(0.66, 0.17, 0.16),   # red
	Color(0.17, 0.26, 0.50),   # navy blue
	Color(0.78, 0.59, 0.19),   # mustard
	Color(0.21, 0.45, 0.28),   # green
	Color(0.44, 0.26, 0.52),   # plum
	Color(0.68, 0.53, 0.36),   # camel
	Color(0.16, 0.52, 0.56),   # teal
	Color(0.48, 0.49, 0.51),   # gray
	Color(0.82, 0.42, 0.17),   # rust orange
	Color(0.80, 0.49, 0.59),   # dusty pink
	Color(0.88, 0.85, 0.78),   # stone
	Color(0.30, 0.21, 0.16),   # brown
]
const PANTS: Array = [Color(0.13, 0.14, 0.18), Color(0.19, 0.25, 0.40), Color(0.32, 0.27, 0.22),
	Color(0.27, 0.28, 0.30), Color(0.10, 0.10, 0.11), Color(0.42, 0.38, 0.32)]
const SKINS: Array = [Color(0.93, 0.77, 0.64), Color(0.85, 0.65, 0.50), Color(0.69, 0.49, 0.34),
	Color(0.52, 0.36, 0.24), Color(0.36, 0.24, 0.17)]
const HAIRS: Array = [Color(0.09, 0.07, 0.06), Color(0.30, 0.19, 0.11), Color(0.70, 0.54, 0.30),
	Color(0.55, 0.25, 0.12), Color(0.70, 0.70, 0.70)]
const HAT_COLORS: Array = [Color(0.12, 0.12, 0.14), Color(0.45, 0.12, 0.13), Color(0.20, 0.30, 0.22),
	Color(0.70, 0.66, 0.58), Color(0.26, 0.34, 0.55)]
const BAG_COLORS: Array = [Color(0.38, 0.22, 0.12), Color(0.12, 0.12, 0.13), Color(0.55, 0.12, 0.17),
	Color(0.72, 0.58, 0.36)]

enum Hat { NONE, CAP, BEANIE, FEDORA, BOWLER }
enum Hair { SHORT, LONG, BUN, BALD, CURLY }
enum Bag { NONE, SHOULDER, BACKPACK }
enum Mark { NONE, HOVER, VICTIM, THIEF, PICKED_RIGHT, PICKED_WRONG }


# --- look ---
var h: float = 110.0          # height in px, feet to crown
var coat_idx: int = 0
var long_coat: bool = false
var pants: Color = PANTS[0]
var skin: Color = SKINS[0]
var hair_col: Color = HAIRS[0]
var hair: int = Hair.SHORT
var hat: int = Hat.NONE
var hat_col: Color = HAT_COLORS[0]
var bag: int = Bag.NONE
var bag_col: Color = BAG_COLORS[0]
var scarf: bool = false
var scarf_col: Color = Color.WHITE
var build: float = 1.0        # 0.9 slight .. 1.12 broad
var woman: bool = false       # a finer build and face (3-D bodies)
var face: int = 0             # which sculpted face
var beard: bool = false
# THE BODY IS SEEN FROM THE SIDE (2026-11-12): the head, legs and arms always were, but the coat was
# drawn at a front view's breadth -- 0.22 of the height across, where a chest seen side-on is about
# 0.15 -- so everyone looked barrel-chested. Every torso measure across the figure is scaled by this.
const DEPTH: float = 0.68

# --- motion (the level moves it; these are only what the drawing needs) ---
var dir: int = 1              # +1 faces right, -1 faces left
var phase: float = 0.0        # walk cycle, advanced by distance
var walking: bool = true
var reach: float = 0.0        # 0..1: the front arm reaching forward (the lift)
var reach_at: Vector2 = Vector2.INF   # where the reaching hand goes (local); INF = straight ahead
var jolt: float = 0.0         # 0..1: a startled start (the easy levels' cue)
var mark: int = Mark.NONE
var tag: String = ""
var tag_raise: float = 0.0    # lifts the tag a line, so two neighbors' tags do not overlap
var light_dir: float = 0.0    # -1 lit from the left .. +1 from the right
var light_amt: float = 0.5    # 0 in the dark between lamps .. 1 right under one
var idle: float = 0.0         # a slow clock for someone standing: breath and a shift of weight

# SOMEONE STANDING IS NEVER STILL (tick_idle): they breathe, shift their weight from foot to foot,
# lean, glance away and back, and every few seconds change what their hands are doing -- a hand to
# the chin, a hand on the hip, arms hanging. Each of these eases in and out. `excite` (0..1, set
# by the level for the onlookers during the shuffle) leans them in toward the table.
var excite: float = 0.0
var _w_chin: float = 0.0
var _w_hip: float = 0.0
var _w_far_hip: float = 0.0
var _lean: float = 0.0
var _glance: float = 0.0      # 0 looking the way they face .. 1 head turned the other way
var _want: Dictionary = {"chin": 0.0, "hip": 0.0, "far_hip": 0.0, "lean": 0.0, "glance": 0.0}
var _next_change: float = 0.0
var _clock: float = 0.0

func tick_idle(dt: float, rng: RandomNumberGenerator) -> void:
	_clock += dt
	idle += dt * 1.6
	if _clock >= _next_change:
		_next_change = _clock + rng.randf_range(1.8, 4.5)
		var r: float = rng.randf()
		_want["chin"] = 1.0 if r < 0.22 else 0.0
		_want["hip"] = 1.0 if r >= 0.22 and r < 0.42 else 0.0
		_want["far_hip"] = 1.0 if rng.randf() < 0.25 else 0.0
		_want["lean"] = rng.randf_range(-0.025, 0.035)
	var k: float = 1.0 - exp(-3.5 * dt)
	var ex: float = clampf(excite, 0.0, 1.0)
	_w_chin = lerpf(_w_chin, float(_want["chin"]) * (1.0 - ex), k)
	_w_hip = lerpf(_w_hip, float(_want["hip"]) * (1.0 - ex * 0.5), k)
	_w_far_hip = lerpf(_w_far_hip, float(_want["far_hip"]), k)
	_lean = lerpf(_lean, float(_want["lean"]) + ex * 0.07, k)
	queue_redraw()

# NOTHING ON A PERSON CHANGES IN ONE FRAME (2026-11-12). Three things did: the head's glance back
# flipped it from one profile to the other, a pickpocket doubling back was mirrored on the spot, and
# setting off or stopping snapped the legs between stride and stance and the arms out of a pose (a
# hand on the hip jumped to a walking swing). Now:
#   _glance  0..1 eases over TURN_S: the head narrows toward a front view, then widens the other way
#   _face    -1..1 eases toward `dir` the same way, for the whole figure (a turn on the spot)
#   _gait    0 standing .. 1 walking, eased over GAIT_S: stride, stance, swing, poses and lean blend
# All three move in tick_motion, which the level calls for everyone every frame the street is live.
const TURN_S: float = 0.24
const GAIT_S: float = 0.30
# A GLANCE BACK IS A MOMENT: now and then anyone, standing or walking, looks back over their shoulder
# for half a second to a second, then ahead again. It was a standing fidget held until the next change
# of pose, so one caught as they set off kept the head turned for the whole walk (someone walking
# right to left, looking right). Not while an onlooker is watching the cups.
var _glance_left: float = 0.0     # seconds left of the glance under way
var _glance_wait: float = -1.0    # seconds to the next one
var _face: float = 0.0            # 0 = not set yet (takes `dir` at the first tick)
var _gait: float = -1.0           # < 0 = not set yet (takes `walking` at the first tick)

func tick_motion(dt: float, rng: RandomNumberGenerator, may_glance: bool) -> void:
	if _glance_wait < 0.0:
		_glance_wait = rng.randf_range(2.0, 9.0)
	if not may_glance:
		_glance_left = 0.0
	elif _glance_left > 0.0:
		_glance_left -= dt
	else:
		_glance_wait -= dt
		if _glance_wait <= 0.0:
			_glance_wait = rng.randf_range(5.0, 12.0) if walking else rng.randf_range(3.0, 8.0)
			if excite < 0.3:
				_glance_left = rng.randf_range(0.5, 1.1)
	_glance = move_toward(_glance, 1.0 if _glance_left > 0.0 else 0.0, dt / TURN_S)
	if _face == 0.0:
		_face = float(dir)
	_face = move_toward(_face, float(dir), dt * 2.0 / TURN_S)
	if _gait < 0.0:
		_gait = 1.0 if walking else 0.0
	_gait = move_toward(_gait, 1.0 if walking else 0.0, dt / GAIT_S)
	queue_redraw()

# 0 standing .. 1 walking, smoothed
func _g() -> float:
	if _gait < 0.0:
		return 1.0 if walking else 0.0
	return _gait * _gait * (3.0 - 2.0 * _gait)

# --- the level's bookkeeping, kept on the node ---
var lane: int = 0
var speed: float = 60.0       # px per second while walking
var stand_until: float = -1.0 # game ms; >= 0 while standing
var stand_at_x: float = -1.0  # walk to here, then stand (a window shopper); < 0 = never
var stand_ms: float = 0.0
var role: int = 0             # 0 none, 1 victim, 2 thief (this round)
var plan: Dictionary = {}     # the thief's script

static var _shadow_tex: GradientTexture2D = null
# Every shape drawn this frame (local, before the lean): the person's exact body, for taps.
var _hits: Array = []
var _hit_rot: float = 0.0

func randomize_look(rng: RandomNumberGenerator, _coat_idx: int) -> void:
	coat_idx = _coat_idx
	long_coat = rng.randf() < 0.45
	pants = PANTS[rng.randi() % PANTS.size()]
	skin = SKINS[rng.randi() % SKINS.size()]
	hair_col = HAIRS[rng.randi() % HAIRS.size()]
	hair = rng.randi() % 5
	hat = Hat.NONE if rng.randf() < 0.45 else 1 + rng.randi() % 4
	hat_col = HAT_COLORS[rng.randi() % HAT_COLORS.size()]
	if hat == Hat.NONE and hair == Hair.BALD and rng.randf() < 0.5:
		hair = Hair.SHORT
	var b: float = rng.randf()
	bag = Bag.NONE if b < 0.5 else (Bag.SHOULDER if b < 0.78 else Bag.BACKPACK)
	bag_col = BAG_COLORS[rng.randi() % BAG_COLORS.size()]
	scarf = rng.randf() < 0.3
	scarf_col = Color.from_hsv(rng.randf(), 0.45, 0.75)
	build = rng.randf_range(0.92, 1.12)
	woman = hair == Hair.LONG or hair == Hair.BUN or (hair == Hair.CURLY and rng.randf() < 0.5)
	if woman:
		face = 1 if rng.randf() < 0.65 else 3
	else:
		face = [0, 0, 2, 3][rng.randi() % 4]
	beard = not woman and rng.randf() < 0.30

# --- what the 3-D body asks of the pose (passerby_body.gd) ---
func turned() -> float:                 # -1 facing left .. 1 right, through the viewer, eased
	var v: float = float(dir) if _face == 0.0 else _face
	return sin(v * PI * 0.5)

func bob() -> float:
	return _bob()

func swing() -> float:
	return sin(phase) * _g()

func stoop() -> float:
	return 0.05 * _g() + 0.10 * reach + 0.05 * clampf(excite, 0.0, 1.0)

func nod() -> float:
	return 0.10 * clampf(excite, 0.0, 1.0) + sin(idle * 0.7) * 0.015

func glancing() -> float:
	return _glance * _glance * (3.0 - 2.0 * _glance)

func lean_angle() -> float:
	return _lean * (1.0 - _g()) * float(dir)

func leg_points(front: bool) -> Array:
	return _leg_points(front)

func arm_points(front: bool) -> Array:
	return _arm_points(front)

# 0 the arm hangs or swings .. 1 its hand is at work: reaching, at the chin, on the hip
func arm_busy(front: bool) -> float:
	var st: float = 1.0 - _g()
	return clampf(maxf(reach, maxf(_w_chin, _w_hip) * st), 0.0, 1.0) if front else clampf(_w_far_hip * st, 0.0, 1.0)

func at_chin(front: bool) -> float:
	return _w_chin * (1.0 - _g()) * (1.0 - reach) if front else 0.0

# The foot: heel first, flat, then up on its toes (radians, + = toes down)
func foot_pitch(front: bool) -> float:
	return -float(_foot(_step_at(front))[1]) * _g()

# The body's shapes, for taps
func _note_hits() -> void:
	_hits.clear()
	_hit_rot = lean_angle()
	var y0: float = _bob()
	var hw: float = (0.12 if long_coat else 0.10) * h * build * 0.80
	_hits.append(PackedVector2Array([Vector2(-hw, -0.80 * h + y0), Vector2(0.0, -0.85 * h + y0), Vector2(hw, -0.80 * h + y0),
		Vector2(hw, (-0.30 if long_coat else -0.45) * h), Vector2(-hw, (-0.30 if long_coat else -0.45) * h)]))
	for front: bool in [false, true]:
		var l: Array = _leg_points(front)
		_hits.append(_limb_pts(l[0], l[1], 0.050 * h, 0.038 * h))
		_hits.append(_limb_pts(l[1], (l[2] as Vector2) + Vector2(float(dir) * 0.02 * h, 0.01 * h), 0.038 * h, 0.034 * h))
		var a: Array = _arm_points(front)
		_hits.append(_limb_pts(a[0], a[1], 0.034 * h, 0.030 * h))
		_hits.append(_limb_pts(a[1], a[2], 0.030 * h, 0.030 * h))
	_hits.append(_ellipse_pts(Vector2(0.010 * h * float(dir), -0.925 * h + y0), 0.070 * h, 0.085 * h))
	_hits = _hits.filter(func(q: PackedVector2Array) -> bool: return not q.is_empty())

func coat() -> Color:
	return COATS[coat_idx]

# Where a hand would take a wallet from: the back pocket, at the rear hip.
func pocket_point() -> Vector2:
	return position + Vector2(-float(dir) * 0.085 * DEPTH * h * build, -0.50 * h)

# The thief's reaching hand, in street coordinates.
func hand_point() -> Vector2:
	return position + (_arm_points(true)[2] as Vector2)

# Where the near hand's fingers close on something it holds (the wallet), in street coordinates:
# a little past the palm, along the forearm.
func grip_point() -> Vector2:
	var p: Array = _arm_points(true)
	var hdir: Vector2 = ((p[2] as Vector2) - (p[1] as Vector2)).normalized()
	return position + (p[2] as Vector2) + hdir * 0.030 * h

# The thief's own coat pocket, at the front hip, in street coordinates: where a lifted wallet goes.
func stash_point() -> Vector2:
	return position + Vector2(float(dir) * 0.075 * DEPTH * h * build, -0.52 * h + _bob())

# THE TOP CENTER OF THE HEAD, in street coordinates -- of the hat when there is one -- exactly as
# drawn: following the bob, the glance and the lean. The answer tag's pointer ends here, touching
# the crown (it used to stop at a fixed height, floating above some people and inside others).
func head_top() -> Vector2:
	var hd: float = float(dir) * (1.0 - 2.0 * glancing())
	var hc: Vector2 = Vector2(0.010 * h * hd, -0.925 * h + _bob())
	var crown: float = 0.066
	match hat:
		Hat.CAP:
			crown = 0.078
		Hat.BEANIE:
			crown = 0.090
		Hat.FEDORA:
			crown = 0.099
		Hat.BOWLER:
			crown = 0.096
	if hat == Hat.NONE and (hair == Hair.SHORT or hair == Hair.LONG or hair == Hair.BUN):
		crown = 0.073
	elif hat == Hat.NONE and hair == Hair.CURLY:
		crown = 0.075
	var top: Vector2 = hc + Vector2(0.0, -crown * h)
	var lean: float = _lean * (1.0 - _g())
	if absf(lean) > 0.0005:
		top = top.rotated(lean * float(dir))
	return position + top

# Is a point (street coordinates) on this person's body, exactly as drawn?
func hit(pt: Vector2) -> bool:
	var local: Vector2 = (pt - position).rotated(-_hit_rot)
	for poly in _hits:
		if Geometry2D.is_point_in_polygon(local, poly):
			return true
	return false

# A rough box round the whole figure (a fallback for a tap that lands just off every body).
func body_rect() -> Rect2:
	return Rect2(position + Vector2(-0.20 * h, -1.02 * h), Vector2(0.40 * h, 1.04 * h))

func advance(dist: float) -> void:
	if _gait >= 0.0 and _gait < 0.05:                       # setting off: from the moment one foot stands under them and the other comes past it
		phase = TAU * (0.25 + (0.27 if fposmod(phase, TAU) < PI else 0.77))
	phase += dist / (STRIDE * h) * TAU
	queue_redraw()

func set_mark(m: int, text: String = "") -> void:
	mark = m
	tag = text
	queue_redraw()

func _limb_pts(a: Vector2, b: Vector2, ra: float, rb: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var d: Vector2 = b - a
	if d.length() < 0.01:
		return pts
	var u: Vector2 = d.normalized()
	var n: Vector2 = u.orthogonal()
	var segs: int = 5
	for k in segs + 1:
		var ang: float = PI * float(k) / float(segs)
		pts.append(b + (n * cos(ang) + u * sin(ang)) * rb)
	for k in segs + 1:
		var ang2: float = PI * float(k) / float(segs)
		pts.append(a + (-n * cos(ang2) - u * sin(ang2)) * ra)
	return pts

func _ellipse_pts(c: Vector2, rx: float, ry: float, n: int = 18) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for k in n:
		var a: float = TAU * float(k) / float(n)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts

# --- the pose ----------------------------------------------------------------

func _bob() -> float:
	# highest over the standing foot, lowest as the weight goes from one foot to the other (as low as the leg reaching ahead needs it)
	var b: float = lerpf(sin(idle) * 0.004 * h, -(0.004 + 0.009 * cos(TAU * 2.0 * (_step_at(true) - 0.26))) * h, _g())
	return b - sin(jolt * PI) * 0.05 * h

# THE FEET CARRY THE WALK (2026-12-28; before, the legs swung like a pendulum, 0.39 of a height a step while the body went 0.62: everybody slid over the pavement, "gliding", the author).
# Each foot stands STILL on the ground for STANCE of the stride -- heel, sole, then up on its toes about the ball -- and swings forward between; the hips ride over it and the knee is solved.
# In heads (h / 7.6), facing +x, y down, 0 the ground.
const HEADS: float = 7.6
const STRIDE: float = 0.66                                # of a height: two steps
const STANCE: float = 0.60                                # the share of a stride a foot is on the ground
const ROLL_IN: float = 0.10                               # until its sole is down
const HEEL_OFF: float = 0.44                              # until its heel comes up
const STRIKE_UP: float = 0.28
const HEEL_UP: float = 0.72
const LIFT: float = 0.56
const ANKLE_AT: Vector2 = Vector2(0.21, -0.196)           # the ankle from the heel's ground point (the sculpted shoe's)
const BALL_AT: Vector2 = Vector2(0.80, 0.0)

# where in its own stride a foot is, 0 .. 1 (0: its heel comes down)
func _step_at(front: bool) -> float:
	return fposmod(phase / TAU - (0.25 if front else 0.75), 1.0)

static func _ease(u: float) -> float:
	var x: float = clampf(u, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)

static func _stands(u: float, ahead: float) -> Array:
	if u < ROLL_IN:
		return [Vector2(ahead, 0.0), STRIKE_UP * (1.0 - _ease(u / ROLL_IN))]
	if u < HEEL_OFF:
		return [Vector2(ahead, 0.0), 0.0]
	var up: float = -HEEL_UP * _ease((u - HEEL_OFF) / (STANCE - HEEL_OFF))
	return [Vector2(ahead, 0.0) + BALL_AT - BALL_AT.rotated(-up), up]

# [the ankle from the middle of the body, how far the toes are up (radians)]
static func _foot(u: float) -> Array:
	var long: float = STRIDE * HEADS
	var ahead: float = long * 0.21
	var under: Vector2 = Vector2(u * long, 0.0)
	if u < STANCE:
		var on: Array = _stands(u, ahead)
		return [(on[0] as Vector2) + ANKLE_AT.rotated(-float(on[1])) - under, float(on[1])]
	var k: float = (u - STANCE) / (1.0 - STANCE)
	var off: Array = _stands(STANCE, ahead)
	var from: Vector2 = (off[0] as Vector2) + ANKLE_AT.rotated(-float(off[1]))
	var to: Vector2 = Vector2(ahead + long, 0.0) + ANKLE_AT.rotated(-STRIKE_UP)
	var an: Vector2 = Vector2(lerpf(from.x, to.x, lerpf(k, _ease(k), 0.55)), lerpf(from.y, to.y, k))
	an.y -= LIFT * sin(PI * pow(k, 0.62)) * (1.0 - 0.55 * k)
	return [an - under, lerpf(float(off[1]), STRIKE_UP, _ease(k * 1.5))]

# Hip, knee, ankle of one leg.
func _leg_points(front: bool) -> Array:
	var one: float = h / HEADS
	var d: float = turned()                                # (turning round, the legs come round with the body)
	var hip: Vector2 = Vector2(0.0, -0.50 * h + _bob())
	var g: float = _g()
	var shift: float = sin(idle * 0.35) * 0.014
	var stand: Vector2 = Vector2((0.040 + shift if front else -0.028 + shift) * h, -0.028 * h)
	var ankle: Vector2 = stand.lerp((_foot(_step_at(front))[0] as Vector2) * one, g)
	ankle.y -= 0.10 * h * g * (1.0 - g)                    # (coming to a stand or leaving it, a foot is set down, not dragged)
	var l1: float = 0.25 * h
	var l2: float = 0.24 * h
	var to: Vector2 = ankle - hip
	var far: float = minf(to.length(), l1 + l2 - 0.002 * h)
	ankle = hip + to.normalized() * far
	var bend: float = acos(clampf((l1 * l1 + far * far - l2 * l2) / (2.0 * l1 * far), -1.0, 1.0))
	var knee: Vector2 = hip + to.normalized().rotated(-bend) * l1
	return [hip, Vector2(knee.x * d, knee.y), Vector2(ankle.x * d, ankle.y)]

# Shoulder, elbow, hand.
func _arm_points(front: bool) -> Array:
	var y0: float = _bob()
	var d: float = float(dir)
	var sh: Vector2 = Vector2(-0.005 * h * d, -0.79 * h + y0)
	var ph: float = phase + (PI if front else 0.0)
	var g: float = _g()
	var s: float = lerpf(0.03, sin(ph) * 0.30 + 0.02, g)
	var elbow: Vector2 = sh + Vector2(sin(s) * d, cos(s)) * 0.165 * h
	var fa: float = s + 0.22 + maxf(0.0, s) * 0.55
	var hand: Vector2 = elbow + Vector2(sin(fa) * d, cos(fa)) * 0.15 * h
	# the standing poses fade as they walk (and come back as they stop); the hip is at the side-on body's
	# edge (DEPTH), not the old front-view one
	var st: float = 1.0 - g
	if st > 0.0:
		var y1: float = y0
		if front:
			var chin_h: Vector2 = Vector2(0.055 * h * d, -0.865 * h + y1)
			var chin_e: Vector2 = Vector2(0.06 * h * d, -0.64 * h + y1)
			var hip_h: Vector2 = Vector2(0.058 * h * d * build, -0.53 * h + y1)
			var hip_e: Vector2 = Vector2(0.11 * h * d, -0.65 * h + y1)
			elbow = elbow.lerp(chin_e, _w_chin * st).lerp(hip_e, _w_hip * st)
			hand = hand.lerp(chin_h, _w_chin * st).lerp(hip_h, _w_hip * st)
		else:
			var fh_h: Vector2 = Vector2(-0.058 * h * d * build, -0.53 * h + y1)
			var fh_e: Vector2 = Vector2(-0.11 * h * d, -0.65 * h + y1)
			elbow = elbow.lerp(fh_e, _w_far_hip * st)
			hand = hand.lerp(fh_h, _w_far_hip * st)
	if front and reach > 0.0:
		var out_e: Vector2 = sh + Vector2(0.09 * h * d, 0.14 * h)
		var out_h: Vector2 = Vector2(0.26 * h * d, -0.52 * h + y0)
		if reach_at != Vector2.INF:
			out_h = reach_at
			out_e = (sh + out_h) * 0.5 + Vector2(-0.03 * h * d, 0.06 * h)
		elbow = elbow.lerp(out_e, reach)
		hand = hand.lerp(out_h, reach)
	return [sh, _elbow_for(sh, hand, elbow), hand]

const UPPER_ARM: float = 0.165   # in h
const FOREARM: float = 0.15

# THE ELBOW FROM THE SHOULDER AND THE HAND (2026-11-12): two-bone IK at the arm's true lengths, the
# elbow always on the side an elbow bends -- behind and below the line from shoulder to hand, for
# someone facing `dir`. Each pose used to place its elbow by hand: the hand on the hip put it in front
# of that line (an elbow bent backwards), and blending between poses could swing it across. `hint`
# (the pose's own elbow) is used only for a hand right at the shoulder, where any side will do.
func _elbow_for(sh: Vector2, hand: Vector2, hint: Vector2) -> Vector2:
	var a: float = UPPER_ARM * h
	var b: float = FOREARM * h
	var v: Vector2 = hand - sh
	var dist: float = v.length()
	if dist < 0.001 * h:
		return hint
	var u: Vector2 = v / dist
	if dist >= a + b:
		return sh + u * (dist * a / (a + b))          # out of reach: a straight arm
	dist = maxf(dist, absf(a - b) + 0.001 * h)
	var x: float = (a * a - b * b + dist * dist) / (2.0 * dist)
	var y: float = sqrt(maxf(0.0, a * a - x * x))
	# n: the side for which cross(v, elbow - sh) * dir > 0 (y grows downward)
	var n: Vector2 = Vector2(-u.y, u.x) * float(dir)
	return sh + u * x + n * y

# --- drawing -----------------------------------------------------------------

# This node draws only what lies ON THE GROUND: the marks and the shadows. The body is crowd_view.gd's.
func _draw() -> void:
	_draw_ground_marks()
	_note_hits()

func _draw_ground_marks() -> void:
	match mark:
		Mark.HOVER:
			_ring(Color(1, 1, 1, 0.55))
		Mark.VICTIM, Mark.PICKED_RIGHT:
			_ring(Color(0.40, 0.95, 0.50, 0.9))
		Mark.THIEF:
			_ring(Color(1.0, 0.75, 0.25, 0.9))
		Mark.PICKED_WRONG:
			_ring(Color(1.0, 0.35, 0.30, 0.9))
	# a soft contact shadow
	if _shadow_tex == null:
		_shadow_tex = GradientTexture2D.new()
		_shadow_tex.fill = GradientTexture2D.FILL_RADIAL
		_shadow_tex.fill_from = Vector2(0.5, 0.5)
		_shadow_tex.fill_to = Vector2(1.0, 0.5)
		var g: Gradient = Gradient.new()
		g.set_color(0, Color(0, 0, 0, 0.60))
		g.set_color(1, Color(0, 0, 0, 0.0))
		_shadow_tex.gradient = g
		_shadow_tex.width = 64
		_shadow_tex.height = 64
	draw_texture_rect(_shadow_tex, Rect2(-0.24 * h, -0.05 * h, 0.48 * h, 0.10 * h), false)
	# and the long shadow the nearest lamp throws, away from it, longer the more it lights them
	var shadow_reach: float = 0.55 * h * clampf(light_amt, 0.0, 1.0) * absf(light_dir)
	if shadow_reach > 0.02 * h:
		var x0: float = -0.20 * h - (shadow_reach if light_dir > 0.0 else 0.0)
		var x1: float = 0.20 * h + (shadow_reach if light_dir < 0.0 else 0.0)
		draw_texture_rect(_shadow_tex, Rect2(x0, -0.04 * h, x1 - x0, 0.08 * h), false, Color(1, 1, 1, 0.55))

func _ring(col: Color) -> void:
	var pts: PackedVector2Array = _ellipse_pts(Vector2(0, -0.005 * h), 0.27 * h, 0.065 * h, 28)
	draw_colored_polygon(pts, Color(col, 0.18))
	pts.append(pts[0])
	draw_polyline(pts, col, maxf(2.5, 0.022 * h), true)

# The answer's tag ("Robbed", "Pickpocket", "Your pick") is drawn by the LEVEL on a layer above
# everything (draw_tag_to), never in the person's own layer: there an onlooker or the hustler could
# cover the person and leave the tag pointing at no one. The pill is kept on screen; its pointer
# still ends on the person's head.
# Where this person's tag box is drawn (screen coordinates), for keeping tags apart.
func tag_box(screen_w: float) -> Rect2:
	var font: Font = MainGlobals.get_text_font()
	var fs: int = int(clampf(0.16 * h, 16.0, float(MainGlobals.ui_font_size(20))))
	var tw: float = font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pad: float = fs * 0.45
	var box_bottom: float = head_top().y - maxf(10.0, 0.10 * h) - tag_raise * fs * 1.5
	var y: float = box_bottom - fs * 1.2
	var bw: float = tw + pad * 2.0
	var bx: float = clampf(position.x - bw * 0.5, 6.0, screen_w - bw - 6.0)
	return Rect2(Vector2(bx, y - fs * 0.15), Vector2(bw, fs * 1.35))

func draw_tag_to(ci: CanvasItem, screen_w: float) -> void:
	if tag == "":
		return
	var font: Font = MainGlobals.get_text_font()
	var fs: int = int(clampf(0.16 * h, 16.0, float(MainGlobals.ui_font_size(20))))
	var tw: float = font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pad: float = fs * 0.45
	var head: Vector2 = head_top()
	# the box sits a short pointer's length above the crown
	var box_bottom: float = head.y - maxf(10.0, 0.10 * h) - tag_raise * fs * 1.5
	var y: float = box_bottom - fs * 1.2
	var col: Color = Color(0.40, 0.95, 0.50)
	match mark:
		Mark.THIEF:
			col = Color(1.0, 0.75, 0.25)
		Mark.PICKED_WRONG:
			col = Color(1.0, 0.40, 0.35)
	var bw: float = tw + pad * 2.0
	var bx: float = clampf(position.x - bw * 0.5, 6.0, screen_w - bw - 6.0)
	var box: Rect2 = Rect2(Vector2(bx, y - fs * 0.15), Vector2(bw, fs * 1.35))
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.10, 0.90)
	sb.set_corner_radius_all(int(fs * 0.45))
	sb.border_color = Color(col, 0.7)
	sb.set_border_width_all(2)
	ci.draw_line(Vector2(clampf(head.x, box.position.x + 8.0, box.end.x - 8.0), box.end.y), head, Color(col, 0.85), 2.0)
	ci.draw_style_box(sb, box)
	ci.draw_string(font, Vector2(bx + pad, y + fs * 0.92), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
