extends "res://scripts/scene_poster.gd"

# DINO'S POSTER (main.gd menu_backdrop(); 2026-12-28): A TYRANT PLAYS THE GAME. In a clearing by a lagoon a card pops up on the log before him; he lowers his great head and studies it.
# New to him: a snort, and it goes to the row. Seen already: the same card in the row lights up, he throws up his head and roars, and it goes to the pile on the right. When the row is full
# it is cleared, and he begins again. The world is a ray-marched picture (devtools/scenes/dino.glsl); HE IS ONE REAL 3-D BODY over a skeleton (tyrant.gd; devtools/make_tyrant.py) -- the one
# before him, cut-out parts turning about pins and holding the cards in his arms, looked "like a child would" draw it, the author. Made up, never the board.

const BEAT: float = 3.3                    # seconds a card
const STREAM: Array = [7, 19, 7, 3, 24, 19, 11, 3, 14, 24]        # (a card that comes again was SEEN)
const REST: float = 1.8                    # after them, while the log is cleared
const LOG: float = 842.0                   # the row of the picture where the log's top begins: what stands behind it ends there
const FOOT: float = 866.0                  # where the cards on the log stand
const SLOTS: Array = [316.0, 374.0, 432.0, 490.0, 548.0, 606.0]
const PILE: Vector2 = Vector2(884.0, 866.0)
const HELD: Vector2 = Vector2(744.0, 780.0)          # the middle of the card he looks at
const SMALL: Vector2 = Vector2(55.0, 81.0)
const BIG: Vector2 = Vector2(118.0, 173.0)
const TYRANT: Script = preload("res://dino/scripts/tyrant.gd")
const STAND: Vector3 = Vector3(-2.35, 0.10, -2.90)
const YAW: float = -0.92
const FLYERS: Array = [[-16.0, 7.6, -1.05, 1.15, 0.0], [-24.0, 10.2, -0.95, 1.25, 17.0], [-20.0, 8.6, 1.15, 0.95, 31.0]]          # z, height, speed, size, own

var _pics: Dictionary = {}
var _sky_life: Control = null
var _him: Control = null
var _cards: Control = null
var _shine: Control = null
var _falls: Control = null
# how he stands: every reading of it eases after what it should be (x: now, y: how fast it is changing), so nothing about him ever starts or stops at once
var _is: Dictionary = {}


func _scene() -> void:
	folder = "dino"
	water = 0.8
	pic = Vector2(1240.0, 1240.0)
	eye = Vector3(0.0, 3.2, 9.5)
	pitch = 0.0
	focal = 1200.0
	near_by = 3.0
	colors = [Color(1.0, 0.86, 0.55), Color(1.0, 0.96, 0.88)]
	haze = Color(0.60, 0.70, 0.66)
	horizon = 215.0
	foot = 890.0


func _more_setup() -> void:
	for n: int in STREAM:
		_pics[n] = load("res://art/dinos/dino%d.jpg" % n)
	_layer(_draw_shade, false)
	_sky_life = veiled(_draw_flyers)
	(_sky_life.material as ShaderMaterial).set_shader_parameter("from", Vector2(0.06, 0.08))        # (before the cliffs, behind the palms)
	_falls = _layer(_draw_falls, true)
	_layer(_draw_feet, false)
	_him = TYRANT.new()
	_him.setup(self)
	add_child(_him)
	_him.stand(STAND, YAW, 1.24)
	_cards = _layer(_draw_cards, false)
	_cards.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_shine = _layer(_draw_shine, true)


func _live(delta: float) -> void:
	lamp(0, 0.34 + 0.12 * sin(t * 0.31) + 0.05 * sin(t * 0.83 + 1.0))
	lamp(1, 0.9)
	for c: Control in [_sky_life, _falls, _cards, _shine]:
		c.queue_redraw()
	_move_him(minf(delta, 0.05))
	_him.tick(PackedVector3Array())


# the sky a little deeper behind the name
func _draw_shade(d: Control) -> void:
	var h: float = 250.0 * _s
	var top: Color = Color(0.01, 0.08, 0.18, 0.74)
	d.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(d.size.x, 0.0), Vector2(d.size.x, h * 0.62), Vector2(0.0, h * 0.62)]), PackedColorArray([top, top, Color(top, 0.58), Color(top, 0.58)]))
	d.draw_polygon(PackedVector2Array([Vector2(0.0, h * 0.62), Vector2(d.size.x, h * 0.62), Vector2(d.size.x, h * 1.5), Vector2(0.0, h * 1.5)]), PackedColorArray([Color(top, 0.58), Color(top, 0.58), Color(top, 0.0), Color(top, 0.0)]))


# --- what he is doing -------------------------------------------------------------------------------------------------------------

func _round() -> float:
	return BEAT * float(STREAM.size()) + REST

# which card he is at, and how many seconds he has been
func _now() -> Vector2:
	var u: float = fposmod(t + 0.9, _round())
	var k: int = mini(floori(u / BEAT), STREAM.size())
	return Vector2(float(k), u - float(k) * BEAT)

# has card k been seen before it came?
func _seen(k: int) -> bool:
	return k < STREAM.size() and STREAM.find(STREAM[k]) < k

# its place in the row (the first time it came)
func _slot(k: int) -> int:
	var n: int = 0
	for i in STREAM.find(STREAM[k]):
		if not _seen(i):
			n += 1
	return n

# how far card k is on its way from his hands to the log
func _thrown(w: Vector2) -> float:
	return smoothstep(2.25, 2.85, w.y)

func _joy(w: Vector2) -> float:
	return smoothstep(1.62, 1.85, w.y) * (1.0 - smoothstep(2.75, 3.15, w.y)) if _seen(int(w.x)) else 0.0


func _on_pic(p: Vector2) -> Vector2:
	return _o + p * _s

# --- him ---

func _ease(n: String, to: float, quick: float, delta: float) -> float:
	var v: Vector2 = _is.get(n, Vector2(to, 0.0))
	v.y += ((to - v.x) * quick * quick - 2.0 * quick * v.y) * delta
	v.x += v.y * delta
	_is[n] = v
	return v.x


func _move_him(delta: float) -> void:
	var w: Vector2 = _now()
	var busy: bool = int(w.x) < STREAM.size()
	var known: bool = _seen(int(w.x))
	# what he is at: down to the card, looking hard; then up -- with a roar, or a short snort and a shake
	var looks: bool = busy and w.y > 0.22 and w.y < 1.55
	var roars: bool = busy and known and w.y > 1.55 and w.y < 2.65
	var snorts: bool = busy and not known and w.y > 1.55 and w.y < 2.5
	var breath: float = sin(t * 1.45)
	var quick: float = 5.2
	var down: float = 0.74 if looks else (-0.42 if roars else (0.20 if snorts else 0.02))
	var bent: float = _ease("bent", down, quick, delta)
	var close: float = _ease("close", 1.0 if looks else 0.0, 4.2, delta)
	var proud: float = _ease("proud", 1.0 if roars else 0.0, 6.5, delta)
	var puff: float = _ease("puff", 1.0 if snorts and w.y < 1.95 else 0.0, 9.0, delta)
	var turn: float = _ease("turn", 0.30 if looks else (0.02 if roars else 0.14 + 0.16 * sin(t * 0.31)), 4.0, delta)
	var tilt: float = _ease("tilt", (0.30 * (1.0 if int(w.x) % 2 == 0 else -0.7)) if looks and w.y > 0.75 else 0.0, 5.0, delta)
	var shake: float = proud * 0.030 * sin(t * 31.0)
	var on_side: float = _ease("side", 0.07 * sin(t * 0.43), 2.0, delta)
	_him.pose({"time": t * 1.1, "hips": Vector3(-0.10 * bent + 0.05 * proud, -0.055 - 0.10 * maxf(bent, 0.0) + 0.012 * breath, on_side), "roll": -on_side * 0.4,
		"bow": 0.02 + 0.105 * bent - 0.03 * proud, "neck": Vector2(0.06 + 0.44 * bent + 0.018 * breath, turn), "head": Vector3(0.02 + 0.10 * close - 0.24 * proud + 0.10 * puff, turn * 0.45 + shake, tilt),
		"jaw": 0.035 + 0.018 * breath + 0.62 * proud + 0.07 * puff + 0.02 * proud * sin(t * 27.0), "tail": Vector2(0.18 + 0.20 * proud - 0.10 * bent, 0.75 * sin(t * 0.47) - turn), "sway": 0.75,
		"arms": Vector2(0.12 + 0.10 * sin(t * 1.9) + 0.75 * proud, 0.10 + 0.10 * sin(t * 1.7 + 1.0) + 0.60 * proud), "breath": breath, "lids": _lids(proud), "gaze": Vector2(0.10 + 0.25 * close, -0.30 * close + 0.05)})


func _lids(proud: float) -> float:
	var shut: float = 0.0
	for b: float in [0.0, 1.7]:
		shut = maxf(shut, 1.0 - smoothstep(0.06, 0.13, absf(fposmod(t + b, 4.7) - 0.15)))
	return clampf(maxf(shut, 0.10 + 0.32 * proud), 0.0, 1.0)


# his shade on the ground, under his body and darker under each foot
func _draw_feet(d: Control) -> void:
	var b: Basis = Basis(Vector3.UP, YAW)
	pool_at(d, STAND + b * Vector3(0.3, 0.0, 0.0) + Vector3(0.6, 0.1, -0.4), 2.6, Color(0.01, 0.03, 0.0, 0.75))
	for z: float in [0.54, -0.54]:
		pool_at(d, STAND + b * Vector3(0.42, 0.0, z) + Vector3(0.0, 0.08, 0.0), 0.75, Color(0.01, 0.02, 0.0, 0.9))


# a card of his: a print with a white edge, its middle at c; `down_to`: what stands lower is behind the log
func _card(d: Control, who: int, c: Vector2, big: Vector2, turn: float, shade: float, down_to: float = 9999.0) -> void:
	var m: Transform2D = Transform2D(0.0, Vector2(_s, _s), 0.0, _o) * Transform2D(turn, c)
	var cut: float = clampf((down_to - (c.y - big.y * 0.5)) / big.y, 0.0, 1.0)
	if cut <= 0.0:
		return
	d.draw_set_transform_matrix(m)
	var r: Rect2 = Rect2(-big * 0.5, Vector2(big.x, big.y * cut))
	d.draw_rect(Rect2(r.position + Vector2(3.0, 4.0), r.size), Color(0.0, 0.05, 0.0, 0.28))
	d.draw_rect(r, Color(0.96, 0.93, 0.85) * Color(shade, shade, shade))
	var edge: float = big.x * 0.055
	var tex: Texture2D = _pics[who]
	var inner: Vector2 = Vector2(big.x - edge * 2.0, big.y - edge * 2.0)
	var part_: float = clampf((big.y * cut - edge) / inner.y, 0.0, 1.0)
	d.draw_texture_rect_region(tex, Rect2(-inner * 0.5, Vector2(inner.x, inner.y * part_)), Rect2(Vector2.ZERO, Vector2(tex.get_width(), tex.get_height() * part_)), Color(shade, shade, shade))
	d.draw_set_transform_matrix(Transform2D.IDENTITY)


# where a card stands on the log
func _spot_of(k: int) -> Vector2:
	if _seen(k):
		var n: int = 0
		for i in k:
			if _seen(i):
				n += 1
		return PILE + Vector2(-26.0 + 15.0 * float(n), -SMALL.y * 0.5)
	return Vector2(float(SLOTS[_slot(k)]), FOOT - SMALL.y * 0.5)


func _draw_cards(d: Control) -> void:
	if _pics.is_empty():
		return
	var w: Vector2 = _now()
	var at_card: int = int(w.x)
	var clear: float = w.y if at_card >= STREAM.size() else 0.0
	for k in mini(at_card + 1, STREAM.size()):
		var f: float = 1.0 if k < at_card else _thrown(w)
		if f <= 0.0:
			# it pops up from behind the log, and stands there while he looks
			var up: float = clampf(w.y / 0.55, 0.0, 1.0)
			up = 1.0 - pow(1.0 - up, 3.0) * cos(up * 4.2)
			_card(d, STREAM[k], HELD + Vector2(0.0, 200.0 * (1.0 - up)), BIG, 0.10 * (1.0 - up) + 0.012 * sin(t * 2.1), 1.0, LOG + 24.0)
			continue
		var home: Vector2 = _spot_of(k)
		var lean: float = 0.05 * (h01(k * 7 + 3) - 0.5) * 2.0 + (0.10 if _seen(k) else 0.0)
		var c: Vector2 = HELD.lerp(home, f) - Vector2(0.0, 150.0 * sin(PI * f))
		var spin: float = lerpf(0.0, lean - TAU * (1.0 if _seen(k) else -1.0), f) if f < 1.0 else lean
		var size_: Vector2 = BIG.lerp(SMALL, f)
		if f >= 1.0:
			# a hop as it lands, and one more when it is met again
			var since: float = (float(at_card - k) * BEAT + w.y) - 2.85
			c.y -= 7.0 * exp(-since * 6.0) * absf(sin(since * 14.0))
			if not _seen(k) and _seen(at_card) and STREAM[at_card] == STREAM[k]:
				c.y -= 20.0 * _joy(w) * absf(sin(w.y * 9.0))
			# at the end they drop behind the log, one after another
			c.y += 210.0 * smoothstep(0.0, 1.0, clampf((clear - 0.07 * float(k)) / 0.65, 0.0, 1.0))
			d.draw_set_transform_matrix(Transform2D(0.0, Vector2(_s, _s * 0.16), 0.0, _on_pic(Vector2(c.x + 12.0, FOOT + 1.0))))
			if clear <= 0.0:
				d.draw_texture_rect(_soft, Rect2(Vector2(-62.0, -62.0), Vector2(124.0, 124.0)), false, Color(0.10, 0.05, 0.0, 0.75))
			d.draw_set_transform_matrix(Transform2D.IDENTITY)
		_card(d, STREAM[k], c, size_, spin, 0.97, LOG + 24.0 if clear > 0.0 else 9999.0)


func _draw_falls(d: Control) -> void:
	# the falls run: pale streaks coming down them
	for k in 26:
		var fall: int = 0 if k % 3 < 2 else 1
		var x: float = (6.5 if fall == 0 else -9.0) + 0.75 * (h01(k * 3 + 1) - 0.5) * 2.0
		var u: float = fposmod(t * (0.20 + 0.10 * h01(k * 3 + 2)) + h01(k * 5 + 4), 1.0)
		var y: float = lerpf(15.0 if fall == 0 else 16.0, 4.6, u * (0.5 + 0.5 * u))
		var p: Vector3 = Vector3(x, y, -47.5)
		if hidden_at(Vector3(x, y, -44.0)):
			continue
		var q: Vector2 = at(p)
		var one: float = unit_at(p)
		d.draw_texture_rect(_soft, Rect2(q - Vector2(0.20, 1.5) * one, Vector2(0.40, 3.0) * one), false, Color(1.0, 1.0, 1.0, 0.42 * sin(PI * u)))


# the card that was seen, and the one it was
func _draw_shine(d: Control) -> void:
	var w: Vector2 = _now()
	var joy: float = _joy(w)
	if joy < 0.01:
		return
	var gold: Color = Color(1.0, 0.76, 0.28)
	var k: int = int(w.x)
	var a: Vector2 = Vector2(float(SLOTS[_slot(k)]), FOOT - SMALL.y * 0.5 - 20.0 * joy * absf(sin(w.y * 9.0)))
	var f: float = _thrown(w)
	var b: Vector2 = HELD.lerp(_spot_of(k), f) - Vector2(0.0, 150.0 * sin(PI * f))
	for q: Array in [[a, SMALL], [b, BIG.lerp(SMALL, f)]]:
		var half: Vector2 = (q[1] as Vector2) * 1.05
		d.draw_texture_rect(_soft, Rect2(_on_pic((q[0] as Vector2) - half * 1.25), half * 2.5 * _s), false, Color(gold, 0.50 * joy))
		if q[0] == a:
			d.draw_rect(Rect2(_on_pic(a - SMALL * 0.53), SMALL * 1.06 * _s), Color(1.0, 0.90, 0.55, 0.95 * joy), false, 4.0 * _s, true)
	for i in 14:
		var way_: float = TAU * float(i) / 14.0 + 0.3
		var out: float = smoothstep(1.62, 2.6, w.y)
		var p: Vector2 = a + Vector2.from_angle(way_) * Vector2(1.0, 1.2) * (52.0 + 60.0 * out)
		soft_at(d, _on_pic(p), (9.0 - 5.0 * out) * _s, Color(1.0, 0.90, 0.55, 0.9 * joy * (1.0 - out)))


# --- the pterosaurs, over the lagoon ---

func _draw_flyers(d: Control) -> void:
	for f in FLYERS:
		var z: float = float(f[0])
		var wide: float = 0.62 * (9.5 - z) + 5.0          # just past the picture's sides
		var x: float = wrapf(float(f[2]) * t + float(f[4]), -wide, wide)
		var y: float = float(f[1]) + 0.40 * sin(t * 0.37 + float(f[4]))
		_flyer(d, Vector3(x, y, z), signf(float(f[2])), float(f[3]) / 4.4, float(f[4]), Color(0.20, 0.13, 0.12) if z > -20.0 else Color(0.32, 0.27, 0.27))


# one of them: its bones in three dimensions (ahead, to its side, up), turned a little toward us and banking, so its wings open and
# close as wings do; a few beats, then a glide. Dark against the sky, the skin of its wings thin enough to let some light through
func _flyer(d: Control, where: Vector3, heading: float, big: float, own: float, ink: Color) -> void:
	var u: float = unit_at(where) * big
	var c: Vector2 = at(where)
	var beat: float = 0.30 + 0.70 * smoothstep(-0.45, 0.10, sin(t * 0.50 + own))
	var ph: float = t * 4.4 + own
	var inner: float = 0.20 + 0.52 * beat * sin(ph)
	var outer: float = inner - 0.14 + 0.46 * beat * sin(ph - 0.95)          # (the hand follows the arm)
	var turn: Basis = Basis(Vector3.UP, heading * -0.62 + (0.0 if heading > 0.0 else PI)) * Basis(Vector3.RIGHT, 0.30 + 0.10 * sin(t * 0.43 + own)) * Basis(Vector3.BACK, 0.10)
	var show_at: Callable = func(p: Vector3) -> Vector2:
		var q: Vector3 = turn * p
		return c + Vector2(q.x, -q.y - 0.10 * q.z - 0.06 * beat * sin(ph + 2.6)) * u          # (seen from a little below, and the body bobs against the beat)
	for side in [-1.0, 1.0]:
		var arm: Vector2 = Vector2(cos(inner), sin(inner))
		var hand: Vector2 = Vector2(cos(outer), sin(outer))
		var out: Callable = func(ahead_by: float, reach: float) -> Vector3:
			var h: float = maxf(reach - 0.85, 0.0)
			var a: float = minf(reach, 0.85)
			return Vector3(ahead_by, 0.05 + arm.y * a + hand.y * h, side * (0.08 + arm.x * a + hand.x * h))
		var lead: Array = [out.call(0.24, 0.0), out.call(0.06, 0.40), out.call(0.36, 0.85), out.call(0.20, 1.35), out.call(-0.10, 1.80), out.call(-0.50, 2.20)]
		var trail: Array = [out.call(-0.62, 0.0), out.call(-0.50, 0.40), out.call(-0.46, 0.85), out.call(-0.40, 1.35), out.call(-0.42, 1.80), out.call(-0.50, 2.20)]
		var skin: Color = ink.lerp(Color(0.62, 0.24, 0.17), 0.30 if side < 0.0 else 0.18)
		for k in 5:
			var a0: Vector2 = show_at.call(lead[k])
			var a1: Vector2 = show_at.call(lead[k + 1])
			var b0: Vector2 = show_at.call(trail[k])
			var b1: Vector2 = show_at.call(trail[k + 1])
			d.draw_primitive(PackedVector2Array([a0, a1, b0]), PackedColorArray([ink, ink, skin]), PackedVector2Array())
			d.draw_primitive(PackedVector2Array([a1, b1, b0]), PackedColorArray([ink, skin, skin]), PackedVector2Array())
			d.draw_line(a0, a1, ink, maxf(1.0, (0.09 - 0.013 * float(k)) * u), true)
	# the body, thick at the chest; the neck, the head with its long beak and the crest behind it; the small feet
	var spine: Array = [[Vector3(-0.72, 0.0, 0.0), 0.035], [Vector3(-0.45, 0.02, 0.0), 0.085], [Vector3(-0.10, 0.03, 0.0), 0.135], [Vector3(0.22, 0.05, 0.0), 0.130], [Vector3(0.46, 0.11, 0.0), 0.075], [Vector3(0.68, 0.22, 0.0), 0.065], [Vector3(0.84, 0.26, 0.0), 0.090]]
	for k in spine.size() - 1:
		for j in 4:
			var v: float = float(j) / 4.0
			d.draw_circle(show_at.call((spine[k][0] as Vector3).lerp(spine[k + 1][0], v)), lerpf(float(spine[k][1]), float(spine[k + 1][1]), v) * u, ink)
	var head: Vector3 = Vector3(0.84, 0.26, 0.0)
	for tri in [[Vector3(0.66, 0.05, 0.0), Vector3(0.0, 0.09, 0.0), Vector3(0.0, -0.08, 0.0)], [Vector3(-0.52, 0.30, 0.0), Vector3(0.06, 0.09, 0.0), Vector3(-0.05, -0.05, 0.0)]]:
		d.draw_primitive(PackedVector2Array([show_at.call(head + tri[0]), show_at.call(head + tri[1]), show_at.call(head + tri[2])]), PackedColorArray([ink, ink, ink]), PackedVector2Array())


func _paint_top(full: Vector2, _bottom: float) -> void:
	# (the pitch lies over a bright sky: it is deeper up there, all the way across, and fades out below the words)
	var y: float = 185.0 if mobile else 128.0
	var deep: Color = Color(0.02, 0.13, 0.16, 0.42)
	var none: Color = Color(deep.r, deep.g, deep.b, 0.0)
	cv.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(full.x, 0.0), Vector2(full.x, y), Vector2(0.0, y)]), PackedColorArray([deep, deep, deep, deep]))
	cv.draw_polygon(PackedVector2Array([Vector2(0.0, y), Vector2(full.x, y), Vector2(full.x, y * 1.9), Vector2(0.0, y * 1.9)]), PackedColorArray([deep, deep, none, none]))
	title("Dino", "Swipe to say if you've seen the card already", Color(0.66, 0.92, 0.36), Color(0.08, 0.14, 0.04),
		Color(0.4, 0.8, 0.2, 0.25))
