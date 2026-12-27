extends RefCounted

# THE CRASH COUNTER'S ICON (2026-12-06): TWO OF THE GAME'S OWN CARS HITTING HEAD-ON, on the diagonal, their fronts
# crumpled, a burst in the gap between them and strokes flying out across the track. Adapted from Pneumo's crash icon
# (pneumo/scripts/collision_icon.gd, two capsules meeting the same way; copied, not shared -- the games stay
# independent), with the car the strip already shows for the cars to park (`res://art/engine_icon.png`): the counter
# counts cars crashing, so it shows that car. One keeps its yellow paint, the other is repainted red (only the paint's
# hue turns: windshield, lights and outline stay), so they read as two cars. Baked once at ICON_PX.
# A road warning sign drawn from scratch was the first version; the author preferred Pneumo's way.
#
# The arrangement is Pneumo's lesson: laid out as an L the pieces read as a junction; facing each other along one
# diagonal, the gap between their fronts IS the impact, and the picture fills the frame corner to corner.

const ICON_PX: int = 64
const CAR_LONG: int = 30                 # the car along its length, in icon pixels (its width follows its own shape)
const CENTER: Vector2 = Vector2(float(ICON_PX) * 0.5, float(ICON_PX) * 0.5)
const GAP: float = 7.0                   # each crumpled front pulled back from the middle, room for the burst
const DIAG: Vector2 = Vector2(0.70710678, 0.70710678)
const RED_HUE: float = 0.0               # the second car's paint
const SPARK: Color = Color(1.0, 0.86, 0.32, 1.0)
const SPARK_EDGE: Color = Color(1.0, 0.55, 0.15, 1.0)

static func bake() -> Texture2D:
	var img: Image = Image.create(ICON_PX, ICON_PX, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var car: Image = _car()
	if car == null:
		return ImageTexture.create_from_image(img)
	var red: Image = car.duplicate()
	_repaint(red, RED_HUE)
	# the car faces RIGHT in its picture: its front is its right end, aimed at the middle from both sides
	_place(img, car, deg_to_rad(45.0), CENTER - DIAG * GAP)
	_place(img, red, deg_to_rad(225.0), CENTER + DIAG * GAP)
	_burst(img)
	_sparks(img)
	return ImageTexture.create_from_image(img)

# The strip's car, scaled to CAR_LONG along its length, its front crumpled.
static func _car() -> Image:
	var tex: Texture2D = load("res://art/engine_icon.png")
	if tex == null:
		return null
	var img: Image = tex.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var thick: int = maxi(8, int(round(float(CAR_LONG) * float(img.get_height()) / float(maxi(1, img.get_width())))))
	img.resize(CAR_LONG, thick, Image.INTERPOLATE_LANCZOS)
	_crumple(img)
	return img

# Paint only: saturated warm pixels (the yellow body) take the new hue, keeping their own shading.
static func _repaint(img: Image, hue: float) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var c: Color = img.get_pixel(x, y)
			if c.a <= 0.0 or c.s < 0.35 or c.h > 0.22:
				continue
			img.set_pixel(x, y, Color.from_hsv(hue, minf(1.0, c.s * 1.05), c.v * 0.92, c.a))

# A shallow ragged bite out of the front (right) end: a crumpled bonnet, not a snapped tube.
static func _crumple(img: Image) -> void:
	var w: float = float(img.get_width())
	var h: float = float(img.get_height())
	var pts: PackedVector2Array = PackedVector2Array([
		Vector2(w + 1.0, -1.0),
		Vector2(w - 5.0, h * 0.18),
		Vector2(w - 1.5, h * 0.38),
		Vector2(w - 6.0, h * 0.62),
		Vector2(w - 2.0, h * 0.84),
		Vector2(w + 1.0, h + 1.0),
	])
	_fill_poly_in(img, pts, Color(0, 0, 0, 0), true)

# Every icon pixel is mapped BACK into the car and sampled (a forward blit at 45 degrees leaves a lattice of gaps).
# `anchor` is where the middle of the car's front lands.
static func _place(dst: Image, car: Image, angle: float, anchor: Vector2) -> void:
	var cw: int = car.get_width()
	var ch: int = car.get_height()
	var src_anchor: Vector2 = Vector2(float(cw), float(ch) * 0.5)
	var ca: float = cos(-angle)
	var sa: float = sin(-angle)
	for y in ICON_PX:
		for x in ICON_PX:
			var d: Vector2 = Vector2(float(x) + 0.5, float(y) + 0.5) - anchor
			var sp: Vector2 = Vector2(d.x * ca - d.y * sa, d.x * sa + d.y * ca) + src_anchor
			if sp.x < 0.0 or sp.y < 0.0 or sp.x >= float(cw) or sp.y >= float(ch):
				continue
			var col: Color = car.get_pixel(int(sp.x), int(sp.y))
			if col.a > 0.0:
				_blend(dst, x, y, col)

static func _burst(img: Image) -> void:
	var spikes: int = 9
	for ring: Array in [[13.0, 5.5, SPARK_EDGE], [9.0, 3.5, SPARK]]:
		var pts: PackedVector2Array = PackedVector2Array()
		for i in spikes * 2:
			var ang: float = TAU * float(i) / float(spikes * 2) - PI / 2.0
			var r: float = float(ring[0]) if i % 2 == 0 else float(ring[1])
			pts.append(CENTER + Vector2(cos(ang), sin(ang)) * r)
		_fill_poly_in(img, pts, ring[2], false)

# strokes flying out ACROSS the track, into the two corners the cars leave free
static func _sparks(img: Image) -> void:
	for ang_deg: float in [125.0, 145.0, 305.0, 325.0]:
		var ang: float = deg_to_rad(ang_deg)
		var dir: Vector2 = Vector2(cos(ang), sin(ang))
		var perp: Vector2 = Vector2(-dir.y, dir.x)
		var a: Vector2 = CENTER + dir * 15.0
		var b: Vector2 = CENTER + dir * 27.0
		_fill_poly_in(img, PackedVector2Array([a + perp * 3.2, b + perp * 1.5, b - perp * 1.5, a - perp * 3.2]), SPARK_EDGE, false)
		_fill_poly_in(img, PackedVector2Array([a + perp * 1.7, b + perp * 0.7, b - perp * 0.7, a - perp * 1.7]), SPARK, false)

# Even-odd scanline fill over the whole image; `replace` writes the color in (how the crumple erases).
static func _fill_poly_in(img: Image, pts: PackedVector2Array, col: Color, replace: bool) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var min_y: int = h
	var max_y: int = 0
	for p: Vector2 in pts:
		min_y = mini(min_y, int(floor(p.y)))
		max_y = maxi(max_y, int(ceil(p.y)))
	min_y = maxi(min_y, 0)
	max_y = mini(max_y, h - 1)
	var n: int = pts.size()
	for y in range(min_y, max_y + 1):
		var yc: float = float(y) + 0.5
		var xs: Array = []
		for i in n:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[(i + 1) % n]
			if (a.y <= yc and b.y > yc) or (b.y <= yc and a.y > yc):
				xs.append(a.x + (yc - a.y) / (b.y - a.y) * (b.x - a.x))
		xs.sort()
		var k: int = 0
		while k + 1 < xs.size():
			var x0: int = maxi(int(round(float(xs[k]))), 0)
			var x1: int = mini(int(round(float(xs[k + 1]))) - 1, w - 1)
			for x in range(x0, x1 + 1):
				if replace:
					img.set_pixel(x, y, col)
				else:
					_blend(img, x, y, col)
			k += 2

static func _blend(img: Image, x: int, y: int, col: Color) -> void:
	var dst: Color = img.get_pixel(x, y)
	var a: float = col.a + dst.a * (1.0 - col.a)
	if a <= 0.0:
		img.set_pixel(x, y, Color(0, 0, 0, 0))
		return
	img.set_pixel(x, y, Color(
		(col.r * col.a + dst.r * dst.a * (1.0 - col.a)) / a,
		(col.g * col.a + dst.g * dst.a * (1.0 - col.a)) / a,
		(col.b * col.a + dst.b * dst.a * (1.0 - col.a)) / a, a))
