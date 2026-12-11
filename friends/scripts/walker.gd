extends RefCounted

# A PERSON WALKING, SEEN SIDE-ON, AT SUNSET (Friends' poster, menu_world.gd; 2026-12-11). The user: "a park, a path, a
# person walking and people coming at him. he waves at some and they wave back, he ignores some ... be extra good with
# drawing people. you've been lazy with this in the past and it never works."
#
# BUILT AS A BODY, NOT POSED AS A DRAWING:
# - all lengths in HEAD units (crown to chin = 1); a figure is ~7.6 heads tall, the bones fixed: thigh, shin, upper arm,
#   forearm never change length (knees and elbows are SOLVED, two-bone IK, never placed);
# - the gait is driven by the FEET: each foot is planted on the ground for STANCE of the stride and does not slide --
#   it rolls heel to flat to toe about the point that touches -- and swings forward between plants; the hip rides
#   highest over the planted foot and lowest as the weight passes from one foot to the other; the arms swing against
#   the legs, the elbows bending more on the forward swing;
# - the shapes are a clothed body's: a torso with a back, a chest and hips, limbs that taper (calves, forearms), shoes
#   with a heel and a sole, a head in true profile (brow, nose, lips, chin, jaw) with an ear and an eye, hair over it;
#   a coat or a skirt swings with the knees under it;
# - the LIGHT is the low sun BEHIND them: every part is in its own shade, warmed by the evening sky, and outlined on the
#   sun's side with a rim of gold, the rim drawn round each part's whole group (a leg, the body) so no seam shows at a
#   knee or an elbow.
# Facing +x; a figure walking the other way is drawn mirrored by its transform. Feet on y = 0, up is -y.

const THIGH: float = 1.98
const SHIN: float = 1.84
const UPPER: float = 1.38
const FORE: float = 1.16
const TORSO: float = 2.52            # the hip joint to the base of the neck
const HIP_TOP: float = 4.12          # the hip at mid-stance: the planted leg STRAIGHT over the foot (thigh + shin + ankle;
                                     # lower, every walker went on bent knees with the feet out in front -- the user)
const BOB: float = 0.11              # half the hip's rise and fall: low enough at the heel strike for the leg to reach
const STANCE: float = 0.60           # the share of a stride a foot is on the ground
const ROLL_IN: float = 0.10          # heel strike to foot flat
const HEEL_OFF: float = 0.44         # foot flat to heel rising (earlier, the foot stood on its toe so long the step stalled)
const STRIKE_UP: float = 0.28        # the toe raised at heel strike (rad)
const HEEL_UP: float = 0.72          # the heel raised at toe-off (rad)
const LIFT: float = 0.62             # the swinging foot's rise (at 0.34 it skimmed the ground on a straight leg)
const ANK: Vector2 = Vector2(0.24, -0.30)     # the ankle joint from the heel's ground point (foot frame)
const BALL: Vector2 = Vector2(0.80, 0.0)
const ARM_SWING: float = 0.26

var look: Dictionary = {}
var dist: float = 0.0                # head units walked
var stride: float = 5.0              # head units a stride (two steps)
var wave_w: float = 0.0              # 0..1, how far into a wave
var t: float = 0.0                   # its own clock (the wave's rocking, hair)

func _init(lk: Dictionary) -> void:
	look = lk
	stride = float(look.get("stride", 4.7))

# --- the skeleton ---------------------------------------------------------------------------------------------------

static func _mj(u: float) -> float:
	var x: float = clampf(u, 0.0, 1.0)
	return x * x * x * (10.0 - 15.0 * x + 6.0 * x * x)

static func _sm(u: float) -> float:
	var x: float = clampf(u, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)

# a foot at phase ph of ITS OWN stride, in that stride's frame (the hip at x = ph * stride): [heel point, toe-up angle]
func _foot(ph: float) -> Array:
	# where the heel lands ahead of the hip: the step split evenly before and behind it (at 0.24 the back leg trailed far
	# behind and dragged off its toe)
	var a_heel: float = stride * 0.21
	if ph < STANCE:
		return _stance(ph, a_heel)
	var u: float = (ph - STANCE) / (1.0 - STANCE)
	var p0: Array = _stance(STANCE, a_heel)
	var ank0: Vector2 = (p0[0] as Vector2) + ANK.rotated(-float(p0[1]))
	var ank1: Vector2 = Vector2(a_heel + stride, 0.0) + ANK.rotated(-STRIKE_UP)
	# the foot leaves the ground ALREADY MOVING (it was rolling off its toe) and slows only to land: a min-jerk curve from
	# rest made every step stall after the heel strike, then rush -- "a strange pause"
	var ank: Vector2 = Vector2(lerpf(ank0.x, ank1.x, lerpf(u, _sm(u), 0.55)), lerpf(ank0.y, ank1.y, u))
	# highest early in the swing, the heel kicked up behind as the knee folds; low again well before the strike
	ank.y -= LIFT * sin(PI * pow(u, 0.62)) * (1.0 - 0.55 * u)
	# the toe comes up soon after it leaves the ground, and is held up for the strike
	var ang: float = lerpf(float(p0[1]), STRIKE_UP, _sm(u * 1.5))
	return [ank - ANK.rotated(-ang), ang]

func _stance(ph: float, a_heel: float) -> Array:
	var heel: Vector2 = Vector2(a_heel, 0.0)
	if ph < ROLL_IN:
		return [heel, STRIKE_UP * (1.0 - _sm(ph / ROLL_IN))]
	if ph < HEEL_OFF:
		return [heel, 0.0]
	var ang: float = -HEEL_UP * _sm((ph - HEEL_OFF) / (STANCE - HEEL_OFF))
	var ball: Vector2 = heel + BALL
	return [ball - BALL.rotated(-ang), ang]

# two bones from a to the target, the joint bending toward `fwd` (+1: toward +x when the limb hangs down)
static func _ik(a: Vector2, target: Vector2, l1: float, l2: float, fwd: float) -> Vector2:
	var d: Vector2 = target - a
	var dl: float = clampf(d.length(), absf(l1 - l2) + 0.001, l1 + l2 - 0.001)
	var ca: float = clampf((l1 * l1 + dl * dl - l2 * l2) / (2.0 * l1 * dl), -1.0, 1.0)
	var al: float = acos(ca)
	return a + d.normalized().rotated(-al * fwd) * l1

# the whole pose now: a Dictionary of points
func pose() -> Dictionary:
	var ph: float = fposmod(dist / stride, 1.0)
	var p: Dictionary = {}
	var stoop: float = float(look.get("stoop", 0.0))
	var hip_h: float = HIP_TOP * float(look.get("legs", 1.0)) - BOB + BOB * cos(TAU * 2.0 * (ph - 0.26))
	var hip: Vector2 = Vector2(0.0, -hip_h)
	p["hip"] = hip
	p["ph"] = ph
	# the feet and legs: near (heel strike at ph 0) and far (half a stride later)
	var lg: float = float(look.get("legs", 1.0))
	for side: String in ["n", "f"]:
		var fp: float = ph if side == "n" else fposmod(ph + 0.5, 1.0)
		var f: Array = _foot(fp)
		var heel: Vector2 = (f[0] as Vector2) - Vector2(fp * stride, 0.0)
		var ang: float = float(f[1])
		var ank: Vector2 = heel + ANK.rotated(-ang)
		var knee: Vector2 = _ik(hip, ank, THIGH * lg, SHIN * lg, 1.0)
		# never past straight: the ankle pulled in to where the leg reaches
		var reach: float = (THIGH + SHIN) * lg - 0.002
		if hip.distance_to(ank) > reach:
			ank = hip + (ank - hip).normalized() * reach
		p[side + "heel"] = heel
		p[side + "fang"] = ang
		p[side + "ank"] = ank
		p[side + "knee"] = knee
	# the torso, leaning a little into the walk (an old man more), rising and falling with the hip
	# upright: a young walker's trunk is all but vertical (0.07 rad, with the head set forward of the neck, read as an
	# old person's stoop -- the user); only a stoop (the old man) bends it
	var lean: float = 0.015 + stoop
	var up: Vector2 = Vector2(0.0, -1.0).rotated(lean)
	p["up"] = up
	p["lean"] = lean
	var neck: Vector2 = hip + up * TORSO
	p["neck"] = neck
	var shoulder: Vector2 = hip + up * (TORSO * 0.90) + up.rotated(-PI * 0.5) * 0.04
	p["shoulder"] = shoulder
	# the head: on the neck, held level (a stoop bends the neck forward, the face comes up again)
	var head_tilt: float = -lean * 0.6 + stoop * 0.4 + 0.05 * wave_w
	p["head_tilt"] = head_tilt
	p["head"] = neck + up * 0.26 + Vector2(0.03 + stoop * 0.9, -0.40).rotated(lean * 0.5)
	# the arms: each swings against its own side's leg; the near one may be raised in a wave
	for side2: String in ["n", "f"]:
		var sgn: float = 1.0 if side2 == "n" else -1.0
		var a: float = 0.04 - sgn * ARM_SWING * float(look.get("swing", 1.0)) * cos(TAU * ph)
		# a relaxed arm: the elbow a little bent, a little more on the forward swing (0.20 + 0.32: a marching forearm)
		var b: float = 0.14 + 0.16 * _sm(maxf(0.0, a) / ARM_SWING)
		if look.get("hands", "") == "pockets":
			a = 0.10
			b = 0.55
		var wrist_bend: float = 0.10
		if side2 == "n" and wave_w > 0.001:
			var w: float = _sm(wave_w)
			var rock: float = 0.26 * sin(TAU * 2.1 * t)
			a = lerpf(a, 1.72, w)
			b = lerpf(b, PI - 1.72 + 0.12 + rock, w)
			wrist_bend = lerpf(wrist_bend, -0.10, w)
		var dir_u: Vector2 = Vector2(sin(a), cos(a))
		var elbow: Vector2 = shoulder + dir_u * UPPER
		var dir_f: Vector2 = Vector2(sin(a + b), cos(a + b))
		var wrist: Vector2 = elbow + dir_f * FORE
		p[side2 + "elbow"] = elbow
		p[side2 + "wrist"] = wrist
		p[side2 + "hand_a"] = a + b + wrist_bend
	return p

# --- drawing --------------------------------------------------------------------------------------------------------

# a limb along a -> b: `prof` is [[t, front, back], ...] (front: the side toward +x when the limb hangs down), with
# round ends of the end widths
static func _limb(a: Vector2, b: Vector2, prof: Array) -> PackedVector2Array:
	var d: Vector2 = b - a
	var ln: float = maxf(d.length(), 0.0001)
	var u: Vector2 = d / ln
	var fr: Vector2 = u.rotated(-PI * 0.5)
	var pts: PackedVector2Array = PackedVector2Array()
	for e in prof:
		pts.append(a + d * float(e[0]) + fr * float(e[1]))
	# round end at b
	var last: Array = prof[prof.size() - 1]
	var rb: float = (float(last[1]) + float(last[2])) * 0.5
	var cb: Vector2 = a + d * float(last[0]) + fr * (float(last[1]) - float(last[2])) * 0.5
	for k in range(1, 8):
		var ang: float = fr.angle() + PI * float(k) / 8.0
		pts.append(cb + Vector2.from_angle(ang) * rb)
	for i in range(prof.size() - 1, -1, -1):
		var e2: Array = prof[i]
		pts.append(a + d * float(e2[0]) - fr * float(e2[2]))
	# round end at a
	var first: Array = prof[0]
	var ra: float = (float(first[1]) + float(first[2])) * 0.5
	var ca: Vector2 = a + d * float(first[0]) + fr * (float(first[1]) - float(first[2])) * 0.5
	for k in range(1, 8):
		var ang2: float = fr.angle() + PI + PI * float(k) / 8.0
		pts.append(ca + Vector2.from_angle(ang2) * ra)
	return pts

# a closed smooth outline through the points (Catmull-Rom)
static func smooth(pts: Array, per: int = 4) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var n: int = pts.size()
	for i in n:
		var p0: Vector2 = pts[(i - 1 + n) % n]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[(i + 1) % n]
		var p3: Vector2 = pts[(i + 2) % n]
		for k in per:
			var s: float = float(k) / float(per)
			var s2: float = s * s
			var s3: float = s2 * s
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * s + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * s2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * s3))
	return out

static func _xf(pts: PackedVector2Array, at: Vector2, ang: float, scl: float = 1.0) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	out.resize(pts.size())
	for i in pts.size():
		out[i] = at + (pts[i] * scl).rotated(ang)
	return out

# the head in profile, crown to chin = 1, centered on the skull, facing +x
const HEAD: Array = [Vector2(-0.02, -0.55), Vector2(0.22, -0.50), Vector2(0.35, -0.35), Vector2(0.41, -0.15),
	Vector2(0.385, -0.075), Vector2(0.41, -0.02), Vector2(0.505, 0.105), Vector2(0.43, 0.15), Vector2(0.445, 0.205),
	Vector2(0.415, 0.245), Vector2(0.44, 0.285), Vector2(0.395, 0.34), Vector2(0.41, 0.395), Vector2(0.30, 0.465),
	Vector2(0.10, 0.42), Vector2(-0.07, 0.28), Vector2(-0.24, 0.20), Vector2(-0.40, 0.04), Vector2(-0.43, -0.22),
	Vector2(-0.29, -0.46)]

# the shoe in its foot frame: heel's ground point at 0, toward the toe +x
const SHOE: Array = [Vector2(-0.07, -0.06), Vector2(0.02, 0.0), Vector2(0.80, 0.0), Vector2(1.03, -0.03),
	Vector2(1.03, -0.13), Vector2(0.86, -0.20), Vector2(0.58, -0.27), Vector2(0.40, -0.40), Vector2(0.10, -0.44),
	Vector2(-0.06, -0.30)]

# a group of shapes of one color, drawn under one rim: [color, [PackedVector2Array...]]
var _groups: Array = []

func _g(col: Color, polys: Array, edged: bool = false, joints: Array = []) -> void:
	_groups.append([col, polys, edged, joints])

func _torso_outline(p: Dictionary, kind: String) -> PackedVector2Array:
	var hip: Vector2 = p["hip"]
	var up: Vector2 = p["up"]
	var fr: Vector2 = up.rotated(PI * 0.5)    # toward +x when upright
	var fem: bool = bool(look.get("female", false))
	var bulk: float = float(look.get("bulk", 1.0))
	# [s along the torso, front, back]
	var prof: Array
	if fem:
		prof = [[-0.10, 0.34, -0.54], [0.02, 0.42, -0.62], [0.20, 0.42, -0.52], [0.40, 0.36, -0.40], [0.58, 0.46, -0.42],
			[0.68, 0.60, -0.44], [0.78, 0.52, -0.46], [0.90, 0.38, -0.42], [1.0, 0.18, -0.24]]
	else:
		prof = [[-0.10, 0.38, -0.50], [0.02, 0.45, -0.56], [0.20, 0.47, -0.50], [0.40, 0.47, -0.46], [0.60, 0.56, -0.50],
			[0.74, 0.58, -0.54], [0.86, 0.50, -0.53], [0.95, 0.36, -0.42], [1.0, 0.20, -0.25]]
	if kind == "coat":
		for e in prof:
			e[1] = float(e[1]) + 0.07
			e[2] = float(e[2]) - 0.07
	var pts: Array = []
	for e in prof:
		pts.append(hip + up * TORSO * float(e[0]) + fr * float(e[1]) * bulk)
	for i in range(prof.size() - 1, -1, -1):
		var e2: Array = prof[i]
		pts.append(hip + up * TORSO * float(e2[0]) + fr * float(e2[2]) * bulk)
	return smooth(pts, 3)

# the coat's or skirt's hang from the waist: its hem follows the knees under it
func _skirt_outline(p: Dictionary, length: float, flare: float, from_s: float) -> PackedVector2Array:
	var hip: Vector2 = p["hip"]
	var up: Vector2 = p["up"]
	var fr: Vector2 = up.rotated(PI * 0.5)
	var nk: Vector2 = p["nknee"]
	var fk: Vector2 = p["fknee"]
	var hem_n: Vector2 = hip.lerp(nk, length)
	var hem_f: Vector2 = hip.lerp(fk, length)
	var margin: float = 0.22 if str(look.get("top", "")) == "coat" and str(look.get("bottom", "")) != "skirt" else 0.32
	var front: float = maxf(hem_n.x, hem_f.x) + margin + flare
	var back: float = minf(hem_n.x, hem_f.x) - margin - flare
	var hem_y: float = (hem_n.y + hem_f.y) * 0.5
	# a hem dips a little where it is pushed out by a knee
	var w_top: Vector2 = hip + up * TORSO * from_s
	var pts: Array = [w_top + fr * 0.40, hip + fr * 0.44, Vector2(front, hem_y - 0.08), Vector2((front + back) * 0.5, hem_y + 0.04),
		Vector2(back, hem_y - 0.04), hip - fr * 0.56, w_top - fr * 0.38]
	return smooth(pts, 4)

func _hand(at: Vector2, ang: float, open: bool) -> PackedVector2Array:
	# palm and fingers as one mitten, a thumb along its front; along +y (down) when ang is 0
	var pts: Array
	if open:
		pts = [Vector2(-0.10, 0.0), Vector2(0.11, 0.02), Vector2(0.18, 0.22), Vector2(0.16, 0.36), Vector2(0.10, 0.58),
			Vector2(0.03, 0.66), Vector2(-0.06, 0.62), Vector2(-0.12, 0.40), Vector2(-0.14, 0.18)]
	else:
		pts = [Vector2(-0.10, 0.0), Vector2(0.11, 0.02), Vector2(0.17, 0.20), Vector2(0.20, 0.34), Vector2(0.12, 0.50),
			Vector2(0.0, 0.52), Vector2(-0.10, 0.44), Vector2(-0.14, 0.24)]
	var out: PackedVector2Array = PackedVector2Array()
	for q in smooth(pts, 3):
		out.append(at + (q as Vector2).rotated(-ang))
	return out

func _shoe(heel: Vector2, ang: float) -> PackedVector2Array:
	return _xf(smooth(SHOE, 3), heel, -ang, 1.0)

func _arm(p: Dictionary, side: String, sleeve: Color, skin: Color) -> void:
	var sh: Vector2 = p["shoulder"]
	var el: Vector2 = p[side + "elbow"]
	var wr: Vector2 = p[side + "wrist"]
	var thick: float = 1.15 if look.get("top", "") == "coat" else 1.0
	var polys: Array = [_limb(sh, el, [[0.0, 0.27 * thick, 0.27 * thick], [0.45, 0.23 * thick, 0.23 * thick], [1.0, 0.19 * thick, 0.19 * thick]]),
		_limb(el, wr, [[0.0, 0.19 * thick, 0.19 * thick], [0.5, 0.175 * thick, 0.17 * thick], [0.92, 0.15 * thick, 0.145 * thick]])]
	_g(sleeve, polys, side == "n", [sh, el])
	var open: bool = side == "n" and wave_w > 0.3
	_g(skin, [_hand(wr, float(p[side + "hand_a"]), open)])

func _leg(p: Dictionary, side: String, pants: Color, skin: Color, shoe: Color, bare: bool) -> void:
	var hip: Vector2 = p["hip"]
	var kn: Vector2 = p[side + "knee"]
	var an: Vector2 = p[side + "ank"]
	if bare:
		_g(skin, [_limb(hip, kn, [[0.0, 0.30, 0.34], [0.5, 0.25, 0.28], [1.0, 0.17, 0.18]]),
			_limb(kn, an, [[0.0, 0.16, 0.17], [0.28, 0.14, 0.24], [0.55, 0.12, 0.17], [0.85, 0.09, 0.10], [1.0, 0.085, 0.09]])])
	else:
		var wide: float = float(look.get("pants_w", 1.0))
		_g(pants, [_limb(hip, kn, [[0.0, 0.34 * wide, 0.36 * wide], [0.5, 0.27 * wide, 0.29 * wide], [1.0, 0.21 * wide, 0.22 * wide]]),
			_limb(kn, an.lerp(kn, -0.02), [[0.0, 0.21 * wide, 0.22 * wide], [0.5, 0.195 * wide, 0.205 * wide], [1.0, 0.185 * wide, 0.19 * wide]])])
	_g(shoe, [_shoe(p[side + "heel"], float(p[side + "fang"]))])

func _head(p: Dictionary, skin: Color, hair: Color) -> void:
	var hc: Vector2 = p["head"]
	var tilt: float = float(p["head_tilt"])
	var neck: Vector2 = p["neck"]
	var up: Vector2 = p["up"]
	# the neck, from inside the collar up under the jaw
	var nf: Vector2 = hc + Vector2(0.14, 0.38).rotated(tilt)
	var nb: Vector2 = hc + Vector2(-0.22, 0.20).rotated(tilt)
	var neck_poly: PackedVector2Array = PackedVector2Array([nb, nf, neck + up.rotated(PI * 0.5) * 0.17 + up * 0.04,
		neck - up.rotated(PI * 0.5) * 0.20 - up * 0.02])
	var style: String = str(look.get("hair", "short"))
	var hat: String = str(look.get("hat", ""))
	# hair BEHIND the head and neck (long hair, a ponytail) first
	var back_hair: Array = []
	var sway: float = 0.10 * sin(TAU * fposmod(dist / stride, 1.0) * 2.0 + 0.6)
	if style == "long":
		back_hair.append(_xf(smooth([Vector2(-0.30, -0.42), Vector2(-0.10, -0.30), Vector2(-0.04, 0.30), Vector2(-0.10, 0.80),
			Vector2(-0.26 + sway * 0.6, 1.02), Vector2(-0.50 + sway, 0.90), Vector2(-0.56, 0.40), Vector2(-0.52, -0.10)], 4), hc, tilt))
	elif style == "ponytail":
		back_hair.append(_xf(smooth([Vector2(-0.36, -0.28), Vector2(-0.24, -0.18), Vector2(-0.40, 0.20), Vector2(-0.46 + sway, 0.62),
			Vector2(-0.56 + sway * 1.4, 0.80), Vector2(-0.62 + sway, 0.50), Vector2(-0.58, 0.04), Vector2(-0.48, -0.26)], 4), hc, tilt))
	if not back_hair.is_empty():
		_g(hair, back_hair)
	_g(skin, [neck_poly, _xf(smooth(HEAD, 3), hc, tilt)])
	# the hair over the skull: a cap from the hairline over the crown to the nape, its shape by style
	var cap: Array
	match style:
		"short":
			cap = [Vector2(0.30, -0.40), Vector2(0.16, -0.56), Vector2(-0.10, -0.62), Vector2(-0.34, -0.50), Vector2(-0.46, -0.20),
				Vector2(-0.42, 0.06), Vector2(-0.28, 0.08), Vector2(-0.24, -0.12), Vector2(-0.06, -0.18), Vector2(0.02, -0.06),
				Vector2(0.06, -0.24), Vector2(0.26, -0.32)]
		"bald":
			cap = [Vector2(-0.30, -0.12), Vector2(-0.44, -0.10), Vector2(-0.42, 0.08), Vector2(-0.24, 0.10), Vector2(-0.14, -0.06)]
		"curly":
			cap = [Vector2(0.32, -0.38), Vector2(0.24, -0.62), Vector2(-0.06, -0.74), Vector2(-0.40, -0.62), Vector2(-0.58, -0.28),
				Vector2(-0.56, 0.12), Vector2(-0.40, 0.30), Vector2(-0.22, 0.10), Vector2(-0.02, -0.10), Vector2(0.02, -0.26),
				Vector2(0.22, -0.30)]
		_:
			cap = [Vector2(0.32, -0.38), Vector2(0.18, -0.58), Vector2(-0.10, -0.64), Vector2(-0.38, -0.52), Vector2(-0.48, -0.20),
				Vector2(-0.44, 0.12), Vector2(-0.30, 0.20), Vector2(-0.20, -0.08), Vector2(-0.04, -0.16), Vector2(0.02, -0.04),
				Vector2(0.08, -0.26), Vector2(0.24, -0.30)]
	var hair_polys: Array = [_xf(smooth(cap, 4), hc, tilt)]
	if style == "bun":
		hair_polys.append(_xf(smooth([Vector2(-0.30, -0.56), Vector2(-0.30, -0.76), Vector2(-0.48, -0.84), Vector2(-0.64, -0.70),
			Vector2(-0.62, -0.48), Vector2(-0.46, -0.40)], 4), hc, tilt))
	elif style == "bob":
		hair_polys.append(_xf(smooth([Vector2(-0.04, -0.30), Vector2(0.04, 0.14), Vector2(-0.06, 0.40), Vector2(-0.30, 0.42),
			Vector2(-0.52, 0.26), Vector2(-0.50, -0.20)], 4), hc, tilt))
	if hat == "":
		_g(hair, hair_polys)
	# a hat over it all
	match hat:
		"cap":
			_g(look.get("hat_col", Color(0.3, 0.28, 0.26)), [_xf(smooth([Vector2(0.40, -0.30), Vector2(0.56, -0.30), Vector2(0.52, -0.38),
				Vector2(0.30, -0.56), Vector2(-0.04, -0.66), Vector2(-0.38, -0.56), Vector2(-0.46, -0.32), Vector2(-0.10, -0.40)], 4), hc, tilt)])
		"beanie":
			_g(look.get("hat_col", Color(0.5, 0.2, 0.2)), [_xf(smooth([Vector2(0.34, -0.30), Vector2(0.26, -0.62), Vector2(-0.04, -0.80),
				Vector2(-0.36, -0.68), Vector2(-0.50, -0.34), Vector2(-0.44, -0.18), Vector2(-0.06, -0.26)], 4), hc, tilt)])
		"hat":
			_g(look.get("hat_col", Color(0.3, 0.25, 0.2)), [_xf(smooth([Vector2(0.62, -0.32), Vector2(0.60, -0.38), Vector2(0.32, -0.42),
				Vector2(0.30, -0.74), Vector2(-0.10, -0.80), Vector2(-0.40, -0.70), Vector2(-0.42, -0.44), Vector2(-0.66, -0.40),
				Vector2(-0.66, -0.34), Vector2(0.0, -0.30)], 4), hc, tilt)])
	if hat != "":
		var below: Array = []
		if style == "long" or style == "bob" or style == "curly":
			below.append(_xf(smooth([Vector2(-0.30, -0.30), Vector2(-0.10, -0.24), Vector2(-0.04, 0.10), Vector2(-0.30, 0.30),
				Vector2(-0.50, 0.10), Vector2(-0.48, -0.24)], 4), hc, tilt))
		else:
			below.append(_xf(smooth([Vector2(-0.40, -0.30), Vector2(-0.39, -0.10), Vector2(-0.36, 0.05), Vector2(-0.41, 0.07),
				Vector2(-0.45, -0.08), Vector2(-0.46, -0.28)], 3), hc, tilt))
		_groups.insert(_groups.size() - 1, [hair, below])

# the face's few marks, drawn over the head after the rim: an ear, an eye, a brow
func _face_marks(ci: CanvasItem, p: Dictionary, skin: Color) -> void:
	var hc: Vector2 = p["head"]
	var tilt: float = float(p["head_tilt"])
	var dark: Color = skin.darkened(0.45)
	var ear: PackedVector2Array = _xf(smooth([Vector2(-0.06, -0.10), Vector2(-0.01, -0.12), Vector2(0.01, 0.0), Vector2(-0.02, 0.12),
		Vector2(-0.08, 0.13), Vector2(-0.12, 0.04), Vector2(-0.11, -0.06)], 3), hc, tilt)
	if str(look.get("hair", "")) != "long" and str(look.get("hair", "")) != "bob":
		ci.draw_colored_polygon(ear, skin.darkened(0.12))
		ci.draw_polyline(_xf(PackedVector2Array([Vector2(-0.04, -0.06), Vector2(-0.07, 0.0), Vector2(-0.05, 0.07)]), hc, tilt), dark, 0.025, true)
	# the eye: a small dark almond under the brow, a lid line over it
	var eye: PackedVector2Array = _xf(smooth([Vector2(0.235, -0.07), Vector2(0.29, -0.108), Vector2(0.345, -0.078), Vector2(0.30, -0.045)], 3), hc, tilt)
	ci.draw_colored_polygon(eye, Color(0.94, 0.88, 0.82).lerp(skin, 0.45))
	ci.draw_colored_polygon(_xf(smooth([Vector2(0.285, -0.10), Vector2(0.335, -0.083), Vector2(0.325, -0.052), Vector2(0.29, -0.05)], 3), hc, tilt), Color(0.12, 0.08, 0.07))
	ci.draw_polyline(_xf(PackedVector2Array([Vector2(0.23, -0.072), Vector2(0.29, -0.11), Vector2(0.35, -0.08)]), hc, tilt), Color(0.10, 0.06, 0.05), 0.022, true)
	ci.draw_polyline(_xf(PackedVector2Array([Vector2(0.23, -0.15), Vector2(0.30, -0.175), Vector2(0.37, -0.16)]), hc, tilt), Color(look.get("hair_col", dark), 0.9), 0.035, true)
	# a smile line when greeting
	if wave_w > 0.3:
		ci.draw_polyline(_xf(PackedVector2Array([Vector2(0.36, 0.25), Vector2(0.395, 0.26), Vector2(0.415, 0.24)]), hc, tilt), dark, 0.022, true)

# build every group, in drawing order (once a frame: the shadow and the body share it)
var _built_key: Vector3 = Vector3(-1.0, -1.0, -1.0)
var _last_pose: Dictionary = {}

func _build(p: Dictionary) -> void:
	var key: Vector3 = Vector3(dist, wave_w, t)
	if key == _built_key and not _groups.is_empty():
		return
	_built_key = key
	_groups.clear()
	var skin: Color = look.get("skin", Color(0.85, 0.65, 0.5))
	var top_c: Color = look.get("top_col", Color(0.4, 0.4, 0.5))
	var bot_c: Color = look.get("bottom_col", Color(0.25, 0.25, 0.3))
	var shoe_c: Color = look.get("shoe_col", Color(0.18, 0.12, 0.1))
	var hair_c: Color = look.get("hair_col", Color(0.2, 0.14, 0.1))
	var top: String = str(look.get("top", "jacket"))
	var bottom: String = str(look.get("bottom", "trousers"))
	var bare: bool = bottom == "skirt" or bottom == "dress"
	# FAR side first, darker (the body's own shadow)
	_arm(p, "f", top_c.darkened(0.25), skin.darkened(0.25))
	_leg(p, "f", bot_c.darkened(0.22), skin.darkened(0.22), shoe_c.darkened(0.2), bare)
	if top == "coat" or bare:
		_leg(p, "n", bot_c, skin, shoe_c, bare)
		var col_sk: Color = top_c if top == "coat" or bottom == "dress" else bot_c
		var length: float = float(look.get("hem", 0.92))
		_g(col_sk, [_skirt_outline(p, length, float(look.get("flare", 0.05)), 0.34)])
		_g(top_c, [_torso_outline(p, top)])
	else:
		_g(top_c, [_torso_outline(p, top)])
		_leg(p, "n", bot_c, skin, shoe_c, false)
	if look.get("scarf", null) != null:
		var sc: Color = look["scarf"]
		var nk: Vector2 = p["neck"]
		var up: Vector2 = p["up"]
		var fr: Vector2 = up.rotated(PI * 0.5)
		var sway: float = 0.05 * sin(TAU * fposmod(dist / stride, 1.0) * 2.0)
		# the wrap: a thick roll round the base of the neck
		_g(sc, [smooth([nk + fr * 0.30 - up * 0.02, nk + fr * 0.24 + up * 0.20, nk - fr * 0.10 + up * 0.26, nk - fr * 0.30 + up * 0.14,
			nk - fr * 0.30 - up * 0.10, nk + fr * 0.04 - up * 0.16], 3),
			# one end thrown back over the shoulder, lifting a little as he walks
			# (its convex hull: the smoothed curve looped on itself by the neck and would not fill)
			Geometry2D.convex_hull(smooth([nk - fr * 0.20 - up * 0.02, nk - fr * (0.48 + sway) - up * 0.28, nk - fr * (0.64 + sway) - up * 0.60,
				nk - fr * (0.58 + sway) - up * 0.72, nk - fr * (0.46 + sway * 0.5) - up * 0.44, nk - fr * 0.32 - up * 0.12], 3))])
	_head(p, skin, hair_c)
	if look.get("bag", null) != null:
		var bag_c: Color = look["bag"]
		var sh: Vector2 = p["shoulder"]
		var hip: Vector2 = p["hip"]
		var swing: float = 0.10 * sin(TAU * fposmod(dist / stride, 1.0) * 2.0 - 0.8)
		var bag_at: Vector2 = hip + Vector2(-0.30 + swing, 0.10)
		_g(bag_c.darkened(0.2), [_limb(sh + Vector2(0.06, 0.0), bag_at + Vector2(0.10, -0.42), [[0.0, 0.035, 0.035], [1.0, 0.035, 0.035]])])
		_g(bag_c, [smooth([bag_at + Vector2(-0.42, -0.44), bag_at + Vector2(0.30, -0.46), bag_at + Vector2(0.34, 0.20),
			bag_at + Vector2(-0.44, 0.22)], 3)])
	_arm(p, "n", top_c, skin)

# THE LIGHT: every part's color in the shade of a low sun behind it, warmed by the sky; a gold rim on the sun's side
func paint(ci: CanvasItem, xf: Transform2D, light: Vector2, shadow_only: bool, amb: Color, rim: Color) -> void:
	var p: Dictionary = pose()
	_build(p)
	_last_pose = p
	ci.draw_set_transform_matrix(xf)
	if shadow_only:
		for g in _groups:
			for poly in g[1]:
				if (poly as PackedVector2Array).size() >= 3:
					ci.draw_colored_polygon(poly, Color.BLACK)
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)
		return
	var l: Vector2 = light.normalized()
	# the rim ROUND THE WHOLE FIGURE: every part's rim first, then every part over it, so the gold shows only past the
	# figure's outline (drawn per part it ran down the body as seams wherever an arm or a thigh lay over it)
	for g in _groups:
		var base0: Color = g[0]
		var rim_c: Color = rim.lerp(base0.lightened(0.5), 0.25)
		for poly in g[1]:
			var pp: PackedVector2Array = poly
			if pp.size() < 3:
				continue
			ci.draw_colored_polygon(_shift(pp, l * 0.085), Color(rim_c, 0.40))
			ci.draw_colored_polygon(_shift(pp, l * 0.045), rim_c)
	for g in _groups:
		var base: Color = g[0]
		var shade: Color = Color(base.r * 0.50 + amb.r, base.g * 0.50 + amb.g, base.b * 0.50 + amb.b)
		for poly in g[1]:
			var pp2: PackedVector2Array = poly
			if pp2.size() < 3:
				continue
			var c0: Vector2 = Vector2.ZERO
			for q in pp2:
				c0 += q
			c0 /= float(pp2.size())
			var cols: PackedColorArray = PackedColorArray()
			cols.resize(pp2.size())
			for i in pp2.size():
				var nrm: Vector2 = (pp2[i] - c0).normalized()
				var k: float = 0.92 + 0.16 * nrm.dot(l) - 0.06 * nrm.y
				cols[i] = Color(shade.r * k, shade.g * k, shade.b * k)
			ci.draw_polygon(pp2, cols)
		# a part lying over the body is set off from it by a faint dark line on its shaded side (an arm over the coat)
		if g.size() > 2 and bool(g[2]):
			var joints: Array = g[3]
			for poly2 in g[1]:
				var pp3: PackedVector2Array = poly2
				var m: int = pp3.size()
				for i2 in m:
					var q0: Vector2 = pp3[i2]
					var q1: Vector2 = pp3[(i2 + 1) % m]
					var near_joint: bool = false
					for jp in joints:
						if q0.distance_to(jp) < 0.34 or q1.distance_to(jp) < 0.34:
							near_joint = true
							break
					if not near_joint:
						ci.draw_line(q0, q1, Color(0.0, 0.0, 0.0, 0.18), 0.03, true)
	_face_marks(ci, _last_pose, Color(look.get("skin", Color(0.85, 0.65, 0.5)).r * 0.5 + amb.r, look.get("skin", Color(0.85, 0.65, 0.5)).g * 0.5 + amb.g,
		look.get("skin", Color(0.85, 0.65, 0.5)).b * 0.5 + amb.b))
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)

# the shadow on the ground: every part in one flat color under the given (ground-projecting) transform; drawn into a
# CanvasGroup by the poster, so parts lying over each other do not darken
func paint_shadow(ci: CanvasItem, xf: Transform2D, col: Color) -> void:
	_build(pose())
	ci.draw_set_transform_matrix(xf)
	for g in _groups:
		for poly in g[1]:
			if (poly as PackedVector2Array).size() >= 3:
				ci.draw_colored_polygon(poly, col)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)

static func _shift(pts: PackedVector2Array, by: Vector2) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	out.resize(pts.size())
	for i in pts.size():
		out[i] = pts[i] + by
	return out
