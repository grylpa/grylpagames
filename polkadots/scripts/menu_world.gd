extends "res://scripts/scene_poster.gd"

# POLKA DOTS' POSTER (main.gd menu_backdrop(); 2026-12-28): A GARDEN POND ON A SUMMER NIGHT. Fireflies wander over the water, a scatter of lights that says nothing -- then they gather,
# and the scatter is a LETTER, once in the air and once more in the water; a frog on its lily pad watches. Dots that turn out to be a letter: the game. The pond is a ray-marched picture
# (devtools/scenes/polkadots.glsl). Before it: a railway station's board of turning discs. Made up, never the board.

# the letters, as strokes in a box 1 wide and 1.4 tall (y down)
const GLYPHS: Dictionary = {
	"P": [[Vector2(0.06, 1.4), Vector2(0.06, 0.0), Vector2(0.58, 0.0), Vector2(0.84, 0.10), Vector2(0.94, 0.38), Vector2(0.84, 0.66), Vector2(0.58, 0.76), Vector2(0.06, 0.76)]],
	"O": [[Vector2(0.50, 0.0), Vector2(0.20, 0.10), Vector2(0.02, 0.42), Vector2(0.02, 0.98), Vector2(0.20, 1.30), Vector2(0.50, 1.4), Vector2(0.80, 1.30), Vector2(0.98, 0.98), Vector2(0.98, 0.42), Vector2(0.80, 0.10), Vector2(0.50, 0.0)]],
	"L": [[Vector2(0.10, 0.0), Vector2(0.10, 1.4), Vector2(0.92, 1.4)]],
	"K": [[Vector2(0.08, 0.0), Vector2(0.08, 1.4)], [Vector2(0.92, 0.0), Vector2(0.10, 0.82)], [Vector2(0.38, 0.58), Vector2(0.96, 1.4)]],
	"A": [[Vector2(0.0, 1.4), Vector2(0.5, 0.0), Vector2(1.0, 1.4)], [Vector2(0.20, 0.88), Vector2(0.80, 0.88)]],
	"S": [[Vector2(0.92, 0.18), Vector2(0.72, 0.02), Vector2(0.34, 0.0), Vector2(0.08, 0.16), Vector2(0.06, 0.44), Vector2(0.28, 0.64), Vector2(0.72, 0.76), Vector2(0.94, 0.96), Vector2(0.92, 1.24), Vector2(0.66, 1.40), Vector2(0.28, 1.39), Vector2(0.05, 1.20)]],
	"D": [[Vector2(0.08, 0.0), Vector2(0.08, 1.4), Vector2(0.50, 1.4), Vector2(0.82, 1.24), Vector2(0.96, 0.94), Vector2(0.96, 0.46), Vector2(0.82, 0.16), Vector2(0.50, 0.0), Vector2(0.08, 0.0)]],
	"T": [[Vector2(0.02, 0.0), Vector2(0.98, 0.0)], [Vector2(0.5, 0.0), Vector2(0.5, 1.4)]],
}
const ORDER: String = "POLKADOTS"
const EACH: float = 4.6                     # seconds a letter
const HELD: float = 1.7                     # of them it stands
const MANY: int = 30                        # fireflies that make the letters
const LOOSE: int = 14                       # and those that never join in
const HIGH: float = 2.75                    # a letter's height, and its middle
const MIDDLE: Vector3 = Vector3(0.0, 2.36, -3.4)

const APART: float = 0.150                  # how far apart in a letter, of its box

var _count: Dictionary = {}                 # letter -> how many it has places for
var _places: Dictionary = {}                # letter -> MANY points, each firefly's own
var _lights: Control = null


func _scene() -> void:
	folder = "polkadots"
	water = 1.0
	pic = Vector2(1240.0, 1240.0)
	eye = Vector3(0.0, 2.6, 9.0)
	pitch = 0.149
	focal = 1000.0
	near_by = 3.0
	colors = [Color(1.0, 0.66, 0.30), Color(1.0, 0.88, 0.38)]
	haze = Color(0.20, 0.28, 0.42)
	horizon = 215.0
	foot = 890.0


func _more_setup() -> void:
	for ch: String in GLYPHS:
		_places[ch] = _set_out(ch)
	_lights = _layer(_draw_lights, true)


func _live(_delta: float) -> void:
	lamp(0, 0.92 + 0.06 * sin(t * 6.1) + 0.05 * sin(t * 9.7 + 1.0))
	lamp(1, 0.25 + 0.95 * _together())
	_lights.queue_redraw()


# --- the letters ------------------------------------------------------------------------------------------------------------------

# points along a letter's strokes, APART from each other so that every firefly is seen as one (a short letter was a solid line, 2026-12-28), handed out
# by lot so that nobody flies in line. Those a letter has no place for wait dark where others hang (`_count`)
func _set_out(ch: String) -> PackedVector3Array:
	var pts: Array[Vector2] = []
	for st: Array in GLYPHS[ch]:
		var long: float = 0.0
		for k in st.size() - 1:
			long += (st[k] as Vector2).distance_to(st[k + 1])
		var n: int = maxi(roundi(long / APART), 1)
		for i in n + 1:
			var s: float = long * float(i) / float(n)
			for k in st.size() - 1:
				var one: float = (st[k] as Vector2).distance_to(st[k + 1])
				if s <= one + 0.0001:
					var p: Vector2 = (st[k] as Vector2).lerp(st[k + 1], s / maxf(one, 0.0001))
					if not pts.any(func(q: Vector2) -> bool: return q.distance_to(p) < APART * 0.62):
						pts.append(p)
					break
				s -= one
	var lot: Array[int] = []
	for i in pts.size():
		lot.append(i)
	lot.sort_custom(func(a: int, b: int) -> bool: return h01(a * 7 + 5) < h01(b * 7 + 5))
	_count[ch] = mini(pts.size(), MANY)
	var out: PackedVector3Array = PackedVector3Array()
	for i in MANY:
		var p: Vector2 = pts[lot[i % pts.size()]]
		out.append(MIDDLE + Vector3((p.x - 0.5) * HIGH / 1.4, HIGH * (0.5 - p.y / 1.4), 0.25 * (h01(i * 3 + 1) - 0.5)))
	return out


func _phase() -> Vector2:
	var u: float = t + 1.1
	var k: float = floorf(u / EACH)
	return Vector2(k, u - k * EACH)

# how much of a letter the swarm is: 1 as it stands
func _together() -> float:
	var v: float = _phase().y
	return maxf(1.0 - smoothstep(HELD, HELD + 0.9, v), smoothstep(EACH - 0.7, EACH - 0.05, v))


# where firefly i is
func _fly(i: int) -> Vector3:
	var w: Vector2 = _phase()
	var k: int = int(w.x)
	var late: float = 0.55 * h01(i * 7 + 3)
	var gone: float = smoothstep(0.0, 1.0, clampf((w.y - HELD - late) / 1.0, 0.0, 1.0))
	var back: float = smoothstep(0.0, 1.0, clampf((w.y - (EACH - 1.75) - late) / 1.15, 0.0, 1.0))
	var from: Vector3 = (_places[ORDER[k % ORDER.length()]] as PackedVector3Array)[i]
	var next: Vector3 = (_places[ORDER[(k + 1) % ORDER.length()]] as PackedVector3Array)[i]
	var s: int = i * 13 + (k % 97) * 101
	var loose: Vector3 = Vector3(lerpf(-2.7, 2.7, h01(s)), lerpf(0.75, 4.1, h01(s + 1)), lerpf(-6.5, -1.6, h01(s + 2)))
	loose += Vector3(sin(t * 0.9 + float(i)), 0.7 * sin(t * 1.3 + float(i) * 2.0), cos(t * 0.8 + float(i))) * 0.30
	var p: Vector3 = from.lerp(loose, gone).lerp(next, back)
	# on the wing it is never still; in its letter it hangs there without a move (the author), and only its light on the water dances
	var a: float = 0.05 * gone * (1.0 - back)
	return p + Vector3(sin(t * 2.3 + float(i) * 1.7), sin(t * 2.9 + float(i) * 2.6), 0.0) * a


func _draw_lights(d: Control) -> void:
	# the moon's road on the water glitters
	for i in 26:
		var u: float = h01(i * 5 + 1)
		var p: Vector3 = Vector3(0.0, 0.0, lerpf(-16.0, -1.5, u * u))
		p.x = -0.195 * (9.0 - p.z) + (h01(i * 5 + 2) - 0.5) * 1.5
		var on: float = pow(maxf(sin(t * (0.9 + 0.8 * h01(i * 5 + 3)) + TAU * h01(i * 5 + 4)), 0.0), 3.0)
		if on < 0.02 or hidden_at(p):
			continue
		var c: Vector2 = at(p)
		var one: float = maxf(unit_at(p), 26.0 * _s)
		d.draw_texture_rect(_soft, Rect2(c - Vector2(0.24, 0.035) * one, Vector2(0.48, 0.07) * one), false, Color(0.80, 0.88, 1.0, 0.75 * on))
	# the lantern's light in the air
	var glow: float = 0.5 + 0.2 * sin(t * 6.1) + 0.15 * sin(t * 9.7 + 1.0)
	soft_at(d, at(Vector3(3.05, 2.05, -0.60)), 95.0 * _s, Color(1.0, 0.62, 0.26, 0.20 * glow))
	var w: Vector2 = _phase()
	var here: int = _count[ORDER[(int(w.x) + (0 if w.y < HELD + 0.9 else 1)) % ORDER.length()]]
	for i in MANY + LOOSE:
		var p: Vector3
		var bright: float
		if i < MANY:
			p = _fly(i)
			bright = lerpf(0.55 + 0.45 * sin(t * (1.6 + 1.2 * h01(i * 11)) + float(i) * 2.0), 1.0 if i < here else 0.0, _together())
		else:          # those that keep to themselves, low over the reeds and the pads
			var f: float = float(i)
			p = Vector3((3.3 if i % 2 == 0 else -3.1) * (0.6 + 0.6 * h01(i * 3)) + 0.7 * sin(t * 0.33 + f), 1.0 + 1.2 * h01(i * 5) + 0.35 * sin(t * 0.61 + f * 2.0), lerpf(-7.0, 3.0, h01(i * 7)) + 0.6 * cos(t * 0.4 + f))
			bright = pow(0.5 + 0.5 * sin(t * (0.8 + 0.7 * h01(i * 9)) + f * 3.0), 2.0) * 0.8
		_glint(d, p, bright)


# a firefly, and its light in the water
func _glint(d: Control, p: Vector3, bright: float) -> void:
	if not hidden_at(p):
		var c: Vector2 = at(p)
		var one: float = unit_at(p)
		soft_at(d, c, 0.38 * one, Color(1.0, 0.78, 0.20, 0.30 * bright))
		soft_at(d, c, 0.150 * one, Color(1.0, 0.90, 0.42, 0.95 * bright))
		soft_at(d, c, 0.085 * one, Color(1.0, 1.0, 0.86, 1.0 * bright))
	var hit: Vector3 = eye.lerp(Vector3(p.x, -p.y, p.z), eye.y / (eye.y + p.y))
	if hidden_at(hit):
		return
	var m: Vector2 = at(Vector3(p.x, -p.y, p.z))
	var u: float = unit_at(p)
	# the ripples break it into pieces that slide aside, one after another, as each comes under it
	for k in 4:
		var y: float = (float(k) - 1.5) * 0.115 + 0.030 * sin(t * 1.7 + hit.z * 2.3 + float(k) * 1.9)
		var way_: float = t * 2.1 + hit.z * 2.6 + hit.x * 1.1 - float(k) * 1.25
		var x: float = 0.105 * sin(way_) + 0.045 * sin(way_ * 1.73 + 1.0)
		var wide: float = 0.115 + 0.040 * sin(way_ * 1.31 + 2.0)
		var on: float = (0.62 if k == 1 or k == 2 else 0.36) * (0.80 + 0.20 * sin(way_ * 1.9))
		d.draw_texture_rect(_soft, Rect2(m + Vector2(x - wide, y - 0.062) * u, Vector2(wide * 2.0, 0.124) * u), false, Color(1.0, 0.80, 0.30, on * bright))


func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Polka Dots", "Identify the scatter of dots", Color(1.0, 0.86, 0.30), Color(0.10, 0.08, 0.02),
		Color(1.0, 0.82, 0.25, 0.22))
