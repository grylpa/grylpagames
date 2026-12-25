class_name MosaicPicture
extends RefCounted

# The pictures Mosaic is played on, made on the CPU so a headless probe can make them too.
#
# Four kinds, chosen per level (MosaicLevelConfig "picture"), from most to least help to a player
# who would rather solve it as a jigsaw than remember it -- a continuous picture can be rebuilt by
# matching edges, so the kind is a difficulty dial for how much of the score is memory:
#   scenery    a landscape -- mountains, lakes, coasts, fields, woods, canyons -- coherent, memorable, edges help a lot
#   poster     cut paper: a background and a few large shapes, each casting its shadow: fewer edge cues
#   quilt      every piece its own square of cloth, nothing crosses an edge: pure memory of where it was
#   dino       one of the shared dino cards (res://art/dinos): finite, so an occasional treat
#
# EVERY PIECE MUST LOOK DIFFERENT FROM EVERY OTHER. Two plain-sky squares are interchangeable, so a
# right answer could look wrong and a wrong one right. make() draws, cuts, compares each pair of
# pieces at low resolution, and draws again until they all differ -- and on a level with rotation,
# until no piece looks the same turned, since its correct orientation would be unknowable.
#
# THE LANDSCAPES (2026-12-24; they were flat hills and disc trees drawn here) are nineteen traced pictures, mosaic/art/scenes
# (devtools/make_mosaic_scenes.gd). Each game takes a window of one, somewhere in it, as it is or mirrored, so the same
# landscape comes back cut in other places. The posters and quilts are still made here, as horizontal spans with
# Image.fill_rect (fast, in C++). Both kinds are TRIED SMALL, and only the one that passes the rule is made at full size.

# Every kind there is -- what an empty "picture" list in the level table means.
const KINDS: Array = ["scenery", "poster", "quilt", "dino"]
# The ones that can be rotated: everything but a dino card, which keeps its whole picture, so its
# pieces are not square. (Whether a quilt SHOULD be rotated is the level table's business.)
const ROTATABLE: Array = ["scenery", "poster", "quilt"]

const PIECE_PX: int = 224           # a piece's own resolution (it is shown at 130-340 pixels)
const DRAFT_PX: int = 32            # and that of a try
const SIG_PX: int = 6               # pieces are compared at this size
const SAME_BELOW: float = 0.055     # mean channel difference under which two pieces are "the same"
# ONE visible difference is enough to a person -- a bird in a corner of open sky -- and hardly moves an average. So a pair, or a
# piece against itself turned, also counts as different when its most-changed ninth does by this much.
const SPOT_SAME_BELOW: float = 0.10
const TRIES: int = 24

static var _dino_paths: Array = []

static func make(kind: String, cols: int, rows: int, rotation_on: bool, rng: RandomNumberGenerator) -> Image:
	var best_seed: int = 0
	var best_margin: float = -INF
	for _attempt in TRIES:
		var sd: int = rng.randi()
		var m: float = margin(draw(kind, cols, rows, _seeded(sd), rotation_on, DRAFT_PX), cols, rows, rotation_on)
		if m > best_margin:
			best_margin = m
			best_seed = sd
		if m >= SURE:
			break
	# Out of tries -- possible on the finest grids. Without rotation a quilt always passes -- its squares are independent
	# swatches, each with a shaded corner -- and the rule matters more than the kind. A landscape gets birds instead, in the
	# pieces that need them.
	if best_margin < 1.0 and not rotation_on and kind == "poster":
		return make("quilt", cols, rows, false, rng)
	var img: Image = draw(kind, cols, rows, _seeded(best_seed), rotation_on, PIECE_PX)
	if kind == "scenery" or (kind == "poster" and rotation_on):
		_help(img, kind, cols, rows, rotation_on, rng)
	return img

const SURE: float = 1.12            # a try must clear the rule by this much: the full-size picture is not quite the same

# The pieces that still look like another, or like themselves turned: open sky gets a bird, cut paper another dot.
static func _help(img: Image, kind: String, cols: int, rows: int, rotation_on: bool, rng: RandomNumberGenerator) -> void:
	for _pass in 5:
		var weak: Array = []
		var sigs: Array = []
		for i in cols * rows:
			sigs.append(signature(img, cols, rows, i % cols, int(float(i) / cols)))
		for i in sigs.size():
			var bad: bool = false
			for j in i:
				bad = bad or not j in weak and apart(sigs[i], sigs[j]) < SURE
			if rotation_on:
				for t in range(1, 4):
					bad = bad or apart(sigs[i], turned_sig(sigs[i], t), false) < SURE
			if bad:
				weak.append(i)
		if weak.is_empty():
			return
		for i: int in weak:
			var r: Rect2i = piece_rect(img, cols, rows, i % cols, int(float(i) / cols))
			var at: Vector2 = Vector2(r.position) + Vector2(r.size) * Vector2(rng.randf_range(0.30, 0.70), 0.28 if rng.randf() < 0.6 else 0.70)
			if kind == "poster":
				_lay(img, [DOTS, [[at.x, at.y, float(r.size.x) * rng.randf_range(0.10, 0.15), Color.from_hsv(rng.randf(), 0.7, 0.30)]]], Color.WHITE, 0.5)
			else:
				_bird(img, at, float(r.size.x) * rng.randf_range(0.42, 0.58), rng.randi_range(0, 3), rng.randf() < 0.5)

static func _bird(img: Image, at: Vector2, wide: float, which: int, mirrored: bool) -> void:
	var b: Image = (load("res://mosaic/art/birds.png") as Texture2D).get_image().get_region(Rect2i(which * 128, 0, 128, 80))
	b.convert(Image.FORMAT_RGBA8)
	b.resize(int(wide), int(wide * 80.0 / 128.0), Image.INTERPOLATE_LANCZOS)
	if mirrored:
		b.flip_x()
	var was: Image.Format = img.get_format()
	img.convert(Image.FORMAT_RGBA8)
	img.blend_rect(b, Rect2i(Vector2i.ZERO, b.get_size()), Vector2i(at) - Vector2i(Vector2(b.get_size()) * 0.5))
	img.convert(was)

static func _seeded(sd: int) -> RandomNumberGenerator:
	var r: RandomNumberGenerator = RandomNumberGenerator.new()
	r.seed = sd
	return r

# How far a picture clears the rule, as a fraction of the threshold it is closest to failing:
# 1 or more passes. The pair test and (with rotation) the turn test both count.
static func margin(img: Image, cols: int, rows: int, rotation_on: bool) -> float:
	var sigs: Array = []
	for r in rows:
		for c in cols:
			sigs.append(signature(img, cols, rows, c, r))
	var worst: float = INF
	for i in sigs.size():
		if rotation_on:
			for t in range(1, 4):
				worst = minf(worst, apart(sigs[i], turned_sig(sigs[i], t), false))
		for j in range(i + 1, sigs.size()):
			worst = minf(worst, apart(sigs[i], sigs[j]))
	return worst

# `busy`: more, smaller things -- for a level with rotation, where every piece also needs a visible
# right way up and a big flat shape covering a whole piece has none. `px`: a piece's side. THE SAME SEED GIVES THE SAME
# PICTURE AT ANY SIZE: nothing here may draw random numbers in a count that depends on the size.
static func draw(kind: String, cols: int, rows: int, rng: RandomNumberGenerator, busy: bool = false, px: int = PIECE_PX) -> Image:
	var w: int = cols * px
	var h: int = rows * px
	match kind:
		"poster":
			return _light(_poster(w, h, rng, busy), rng)
		"quilt":
			return _quilt(cols, rows, rng, px)
		"dino":
			var d: Image = _dino(w, rows, rng)
			if d != null:
				return d
	var img: Image = _scenery(cols, rows, rng, px)
	return _light(img, rng) if busy else img

# A soft light falloff across the whole picture, from one side to the other. A big flat shape can
# cover whole pieces in one colour -- identical to each other, and the same whichever way up -- and
# this gives every such piece a lighter and a darker side. Not the quilt (each square already has
# its shaded corner), and a dino card only on a level with rotation.
static func _light(img: Image, rng: RandomNumberGenerator) -> Image:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var dir: Vector2 = Vector2.from_angle(rng.randf() * TAU)
	var lay: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for gy in 16:
		for gx in 16:
			var t: float = clampf(0.5 + (Vector2(gx, gy) / 15.0 - Vector2(0.5, 0.5)).dot(dir), 0.0, 1.0)
			# light on one side, shade on the other, nothing in between
			if t < 0.5:
				lay.set_pixel(gx, gy, Color(1, 1, 1, (0.5 - t) * 0.50))
			else:
				lay.set_pixel(gx, gy, Color(0, 0, 0, (t - 0.5) * 0.50))
	lay.resize(w, h, Image.INTERPOLATE_BILINEAR)
	img.convert(Image.FORMAT_RGBA8)
	img.blend_rect(lay, Rect2i(0, 0, w, h), Vector2i.ZERO)
	img.convert(Image.FORMAT_RGB8)
	return img

# --- the rule: no two pieces alike ------------------------------------------------------------

# One piece's rectangle in the picture. Pieces are square except on a dino card, which keeps its
# whole picture and so its own proportions.
static func piece_rect(img: Image, cols: int, rows: int, col: int, row: int) -> Rect2i:
	var pw: int = int(img.get_width() / float(cols))
	var ph: int = int(img.get_height() / float(rows))
	return Rect2i(col * pw, row * ph, pw, ph)

# A piece as 6 x 6 colors (108 bytes), each the average of its part.
static func signature(img: Image, cols: int, rows: int, col: int, row: int) -> PackedByteArray:
	var piece: Image = img.get_region(piece_rect(img, cols, rows, col, row))
	if piece.get_width() > SIG_PX * 8:
		piece.resize(SIG_PX * 4, SIG_PX * 4, Image.INTERPOLATE_TRILINEAR)
	piece.convert(Image.FORMAT_RGB8)
	piece.resize(SIG_PX, SIG_PX, Image.INTERPOLATE_TRILINEAR)
	return piece.get_data()

static func turned_sig(sig: PackedByteArray, turns: int) -> PackedByteArray:
	var out: PackedByteArray = sig
	for _i in turns:
		var from: PackedByteArray = out
		out = PackedByteArray()
		out.resize(from.size())
		for y in SIG_PX:
			for x in SIG_PX:
				for k in 3:
					out[(x * SIG_PX + SIG_PX - 1 - y) * 3 + k] = from[(y * SIG_PX + x) * 3 + k]
	return out

# How different two pieces are: 1 or more is different enough. By their average, or by their most-changed ninth (a piece
# against itself turned: by that alone).
static func apart(a: PackedByteArray, b: PackedByteArray, by_mean: bool = true) -> float:
	var total: int = 0
	var top: PackedInt32Array = PackedInt32Array([0, 0, 0, 0])
	for i in range(0, a.size(), 3):
		var d: int = absi(a[i] - b[i]) + absi(a[i + 1] - b[i + 1]) + absi(a[i + 2] - b[i + 2])
		total += d
		if d > top[0]:
			top[0] = d
			if d > top[1]:
				top[0] = top[1]
				top[1] = d
				if d > top[2]:
					top[1] = top[2]
					top[2] = d
					if d > top[3]:
						top[2] = top[3]
						top[3] = d
	var spot: float = float(top[0] + top[1] + top[2] + top[3]) / (4.0 * 3.0 * 255.0) / SPOT_SAME_BELOW
	return maxf(spot, float(total) / (float(a.size()) * 255.0) / SAME_BELOW) if by_mean else spot

static func pieces_distinct(img: Image, cols: int, rows: int, rotation_on: bool) -> bool:
	return margin(img, cols, rows, rotation_on) >= 1.0

# --- drawing primitives: spans ---------------------------------------------------------------

static func _span(img: Image, y: int, x0: float, x1: float, col: Color) -> void:
	if y < 0 or y >= img.get_height():
		return
	var a: int = clampi(int(roundf(x0)), 0, img.get_width())
	var b: int = clampi(int(roundf(x1)), 0, img.get_width())
	if b > a:
		img.fill_rect(Rect2i(a, y, b - a, 1), col)

static func _disc(img: Image, cx: float, cy: float, r: float, col: Color) -> void:
	for y in range(int(cy - r), int(cy + r) + 1):
		var dy: float = float(y) + 0.5 - cy
		if absf(dy) > r:
			continue
		var hw: float = sqrt(r * r - dy * dy)
		_span(img, y, cx - hw, cx + hw, col)

static func _ring(img: Image, cx: float, cy: float, r_out: float, r_in: float, col: Color) -> void:
	for y in range(int(cy - r_out), int(cy + r_out) + 1):
		var dy: float = float(y) + 0.5 - cy
		if absf(dy) > r_out:
			continue
		var ho: float = sqrt(r_out * r_out - dy * dy)
		if absf(dy) >= r_in:
			_span(img, y, cx - ho, cx + ho, col)
		else:
			var hi: float = sqrt(r_in * r_in - dy * dy)
			_span(img, y, cx - ho, cx - hi, col)
			_span(img, y, cx + hi, cx + ho, col)

# Any simple polygon, by scanline: the crossings of each row, sorted, filled in pairs.
static func _poly(img: Image, pts: PackedVector2Array, col: Color) -> void:
	var y0: float = INF
	var y1: float = -INF
	for p: Vector2 in pts:
		y0 = minf(y0, p.y)
		y1 = maxf(y1, p.y)
	for y in range(int(floorf(y0)), int(ceilf(y1)) + 1):
		var sy: float = float(y) + 0.5
		var xs: Array = []
		for i in pts.size():
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[(i + 1) % pts.size()]
			if (a.y <= sy and b.y > sy) or (b.y <= sy and a.y > sy):
				xs.append(a.x + (sy - a.y) / (b.y - a.y) * (b.x - a.x))
		xs.sort()
		var k: int = 0
		while k + 1 < xs.size():
			_span(img, y, xs[k], xs[k + 1], col)
			k += 2

static func _rect(img: Image, x: float, y: float, w: float, h: float, col: Color) -> void:
	img.fill_rect(Rect2i(int(x), int(y), int(w), int(h)).intersection(Rect2i(0, 0, img.get_width(), img.get_height())), col)

# --- scenery ---------------------------------------------------------------------------------

const SCENES: int = 19
static var _small: Dictionary = {}          # number -> the landscape shrunk, for the tries

static func _scene(k: int) -> Image:
	var tex: Texture2D = load("res://mosaic/art/scenes/scene_%02d.webp" % (k + 1)) as Texture2D
	var img: Image = tex.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGB8)
	return img

static func _scenery(cols: int, rows: int, rng: RandomNumberGenerator, px: int) -> Image:
	var k: int = rng.randi_range(0, SCENES - 1)
	var part: float = rng.randf_range(0.80, 1.0)            # how much of the landscape the picture takes in
	var at: Vector2 = Vector2(rng.randf(), rng.randf())
	var mirrored: bool = rng.randf() < 0.5
	var img: Image = null
	if px == DRAFT_PX:
		if not _small.has(k):
			var full: Image = _scene(k)
			full.resize(DRAFT_PX * 7, DRAFT_PX * 7, Image.INTERPOLATE_TRILINEAR)
			_small[k] = full
		img = _small[k]
	else:
		img = _scene(k)
	var side: float = float(img.get_width())
	var win: Vector2 = Vector2(cols, rows) / float(maxi(cols, rows)) * side * part
	var from: Vector2 = (Vector2(side, side) - win) * at
	img = img.get_region(Rect2i(Vector2i(from), Vector2i(win)))
	if mirrored:
		img.flip_x()
	# never blown up by much: past its own pixels a bigger picture shows nothing more
	var p: int = px if px == DRAFT_PX else mini(px, int(ceilf(win.x / float(cols) * 1.2)))
	img.resize(cols * p, rows * p, Image.INTERPOLATE_BILINEAR if px == DRAFT_PX else Image.INTERPOLATE_CUBIC)
	return img

# --- poster ------------------------------------------------------------------------------------

static func _poster(w: int, h: int, rng: RandomNumberGenerator, busy: bool = false) -> Image:
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGB8)
	var h0: float = rng.randf()
	var pal: Array = []
	for i in 5:
		pal.append(Color.from_hsv(fposmod(h0 + i * rng.randf_range(0.15, 0.25), 1.0), rng.randf_range(0.45, 0.85), rng.randf_range(0.55, 0.95)))
	# The ground is a gentle diagonal gradient, not one flat colour: a piece of bare background then
	# still shows which way up it goes, which a level with rotation needs.
	var g0: Color = Color.from_hsv(fposmod(h0 + 0.5, 1.0), 0.18, 0.95)
	var g1: Color = Color.from_hsv(fposmod(h0 + 0.62, 1.0), 0.35, 0.70)
	var gang: Vector2 = Vector2.from_angle(rng.randf() * TAU)
	var lo: Image = Image.create(16, 16, false, Image.FORMAT_RGB8)
	for gy in 16:
		for gx in 16:
			var t: float = clampf(0.5 + (Vector2(gx, gy) / 15.0 - Vector2(0.5, 0.5)).dot(gang) * 0.95, 0.0, 1.0)
			lo.set_pixel(gx, gy, g0.lerp(g1, t))
	lo.resize(w, h, Image.INTERPOLATE_BILINEAR)
	img.blit_rect(lo, Rect2i(0, 0, w, h), Vector2i.ZERO)
	img.convert(Image.FORMAT_RGBA8)
	# the ground is two sheets: the second laid over the first along a slanting cut
	var a: Vector2 = Vector2(rng.randf_range(0, w), -2)
	var b: Vector2 = Vector2(rng.randf_range(0, w), h + 2)
	_lay(img, [CORNERS, PackedVector2Array([a, Vector2(w + 2, -2), Vector2(w + 2, h + 2), b])], g0.lerp(pal[4], 0.45))
	var big: float = minf(w, h)
	var scale_k: float = 0.55 if busy else 1.0
	for k in (rng.randi_range(10, 13) if busy else rng.randi_range(5, 7)):
		var col: Color = pal[k % 4]
		var cx: float = rng.randf_range(0.0, w)
		var cy: float = rng.randf_range(0.0, h)
		var form: int = rng.randi_range(0, 4)
		var r0: float = big * scale_k * rng.randf_range(0.15, 0.30)
		var v: float = rng.randf()
		var turned: float = rng.randf() * TAU
		_lay(img, _cut_out(form, Vector2(cx, cy), r0, v, turned, big), col)
	# a scatter of dots of several sizes, light and dark, so large flat areas carry detail too
	var dots: Array = []
	for _k in (rng.randi_range(60, 80) if busy else rng.randi_range(26, 40)):
		var dc: Color = (pal[0] as Color).darkened(0.35) if rng.randf() < 0.6 else (pal[3] as Color).lightened(0.45)
		dots.append([rng.randf_range(0, w), rng.randf_range(0, h), big * rng.randf_range(0.010, 0.035), dc])
	_lay(img, [DOTS, dots], Color.WHITE, 0.5)
	_over(img, "res://mosaic/art/paper.png", 256 if w > 400 else 0)
	img.convert(Image.FORMAT_RGB8)
	return img

# The sheets of paper: [what, its points or numbers], in the picture's own pixels.
const CORNERS: int = 0              # a polygon
const DISC: int = 1                 # [center, radius, hole's radius]
const DOTS: int = 2                 # [[x, y, radius, color], ...]

static func _cut_out(form: int, c: Vector2, r: float, v: float, turned: float, big: float) -> Array:
	var pts: PackedVector2Array = PackedVector2Array()
	match form:
		0:
			return [DISC, [c, r, 0.0]]
		1:
			return [DISC, [c, r, r * (0.55 + 0.20 * v)]]
		2:
			var u: Vector2 = Vector2.from_angle(turned)
			var side: Vector2 = Vector2(-u.y, u.x) * big * (0.04 + 0.04 * v)
			u *= r * 2.6
			pts = PackedVector2Array([c - u - side, c + u - side, c + u + side, c - u + side])
		3:
			for i in 3:
				pts.append(c + Vector2.from_angle(turned + TAU * float(i) / 3.0) * r * 1.1)
		_:
			for i in 37:
				pts.append(c + Vector2.from_angle(turned + PI * float(i) / 36.0) * r)
	return [CORNERS, pts]

# Draws a sheet moved by `off` and scaled by `k`; `plain`: every part in `col` (its shadow).
static func _paint_sheet(on: Image, sheet: Array, off: Vector2, k: float, col: Color, plain: bool) -> void:
	match int(sheet[0]):
		CORNERS:
			var pts: PackedVector2Array = PackedVector2Array()
			for q: Vector2 in sheet[1]:
				pts.append((q + off) * k)
			_poly(on, pts, col)
		DISC:
			var c: Vector2 = ((sheet[1][0] as Vector2) + off) * k
			if float(sheet[1][2]) > 0.0:
				_ring(on, c.x, c.y, float(sheet[1][1]) * k, float(sheet[1][2]) * k, col)
			else:
				_disc(on, c.x, c.y, float(sheet[1][1]) * k, col)
		DOTS:
			for d: Array in sheet[1]:
				_disc(on, (d[0] + off.x) * k, (d[1] + off.y) * k, d[2] * k, col if plain else d[3])

static func _box_of(sheet: Array) -> Rect2:
	match int(sheet[0]):
		CORNERS:
			var r: Rect2 = Rect2(sheet[1][0], Vector2.ZERO)
			for q: Vector2 in sheet[1]:
				r = r.expand(q)
			return r
		DISC:
			return Rect2(sheet[1][0], Vector2.ZERO).grow(float(sheet[1][1]))
	var all: Rect2 = Rect2(sheet[1][0][0], sheet[1][0][1], 0, 0)
	for d: Array in sheet[1]:
		all = all.merge(Rect2(d[0], d[1], 0, 0).grow(d[2]))
	return all

# ONE SHEET OF PAPER LAID ON: its shadow on what is under it, itself, a light edge along the upper left. All of it is worked out
# inside the sheet's own box, the shadow at an eighth of the size. The tries (a small image) take the flat shape alone.
static func _lay(img: Image, sheet: Array, col: Color, lift: float = 1.0) -> void:
	var w: int = img.get_width()
	if w <= 400:
		_paint_sheet(img, sheet, Vector2.ZERO, 1.0, col, false)
		return
	var k: float = float(w) / 640.0
	var box: Rect2i = Rect2i(_box_of(sheet).grow(24.0 * k * lift)).intersection(Rect2i(Vector2i.ZERO, img.get_size()).grow(int(24.0 * k)))
	if box.size.x < 2 or box.size.y < 2:
		return
	var off: Vector2 = -Vector2(box.position)
	var all: Rect2i = Rect2i(Vector2i.ZERO, box.size)
	var f: float = 1.0 / (7.0 * k * lift)
	var shade: Image = Image.create(maxi(2, int(box.size.x * f)), maxi(2, int(box.size.y * f)), false, Image.FORMAT_RGBA8)
	_paint_sheet(shade, sheet, off, f, Color(0, 0, 0, 0.44), true)
	shade.resize(box.size.x, box.size.y, Image.INTERPOLATE_BILINEAR)
	img.blend_rect(shade, all, box.position + Vector2i((Vector2(5.0, 8.0) * k * lift).round()))
	var paper: Image = Image.create(box.size.x, box.size.y, false, Image.FORMAT_RGBA8)
	if lift == 1.0:
		_paint_sheet(paper, sheet, off, 1.0, col.lightened(0.34), false)
		img.blend_rect(paper, all, box.position)
		paper.fill(Color(0, 0, 0, 0))
		off += Vector2(maxf(1.0, 1.6 * k), maxf(1.0, 2.0 * k))
	_paint_sheet(paper, sheet, off, 1.0, col, false)
	img.blend_rect(paper, all, box.position)

# Light and shade from a picture (white or black, with alpha) over the whole image, tile by tile; `side` 0: left out.
static var _overlays: Dictionary = {}
static func _over(img: Image, path: String, side: int) -> void:
	if side <= 0:
		return
	var key: String = "%s %d" % [path, side]
	if not _overlays.has(key):
		var o: Image = (load(path) as Texture2D).get_image()
		if o.is_compressed():
			o.decompress()
		o.convert(Image.FORMAT_RGBA8)
		o.resize(side, side, Image.INTERPOLATE_LANCZOS)
		_overlays[key] = o
	for y in range(0, img.get_height(), side):
		for x in range(0, img.get_width(), side):
			img.blend_rect(_overlays[key], Rect2i(0, 0, side, side), Vector2i(x, y))

# --- quilt -------------------------------------------------------------------------------------

const PATTERNS: Array = ["hstripes", "vstripes", "diag", "dots", "checks", "rings", "chevron", "big_dot"]

static func _quilt(cols: int, rows: int, rng: RandomNumberGenerator, p: int) -> Image:
	var img: Image = Image.create(cols * p, rows * p, false, Image.FORMAT_RGBA8)
	var combos: Array = []
	for pat in PATTERNS:
		for hi in 8:
			combos.append([pat, hi])
	for i in range(combos.size() - 1, 0, -1):          # (Array.shuffle takes no generator: the try and the picture must agree)
		var j: int = rng.randi_range(0, i)
		var hold: Array = combos[i]
		combos[i] = combos[j]
		combos[j] = hold
	var h0: float = rng.randf()
	for r in rows:
		for c in cols:
			var combo: Array = combos[(r * cols + c) % combos.size()]
			var hue: float = fposmod(h0 + float(combo[1]) / 8.0, 1.0)
			var base: Color = Color.from_hsv(hue, rng.randf_range(0.45, 0.7), rng.randf_range(0.70, 0.92))
			var ink: Color = Color.from_hsv(fposmod(hue + rng.randf_range(0.35, 0.6), 1.0), 0.6, rng.randf_range(0.25, 0.5))
			img.blit_rect(_swatch(p, str(combo[0]), base, ink, rng), Rect2i(0, 0, p, p), Vector2i(c * p, r * p))
	_over(img, "res://mosaic/art/cloth.png", p if p > DRAFT_PX else 0)
	img.convert(Image.FORMAT_RGB8)
	return img

# One square of the quilt. A shaded corner, at a random corner, makes every swatch look different
# turned -- stripes and dots alone look the same at 180 degrees, so their right way up would be
# unknowable on a level with rotation.
static func _swatch(p: int, pat: String, base: Color, ink: Color, rng: RandomNumberGenerator) -> Image:
	# Drawn on its own square and copied in, so nothing (the diagonal stripes) spills into a neighbour.
	var img: Image = Image.create(p, p, false, Image.FORMAT_RGBA8)
	img.fill(base)
	var corner: int = rng.randi_range(0, 3)
	var s: float = float(p)
	var cx: float = 0.0 if corner % 2 == 0 else s
	var cy: float = 0.0 if corner < 2 else s
	_poly(img, PackedVector2Array([Vector2(cx, cy), Vector2(cx + (s * 0.7 if corner % 2 == 0 else -s * 0.7), cy),
		Vector2(cx, cy + (s * 0.7 if corner < 2 else -s * 0.7))]), base.darkened(0.45))
	match pat:
		"hstripes":
			for k in 4:
				_rect(img, 0, s * (0.08 + k * 0.25), s, s * 0.09, ink)
		"vstripes":
			for k in 4:
				_rect(img, s * (0.08 + k * 0.25), 0, s * 0.09, s, ink)
		"diag":
			for k in range(-2, 3):
				var o: float = k * s * 0.32
				_poly(img, PackedVector2Array([Vector2(o, s), Vector2(o + s * 0.1, s), Vector2(o + s * 1.1, 0), Vector2(o + s, 0)]), ink)
		"dots":
			for yy in 3:
				for xx in 3:
					_disc(img, s * (0.2 + xx * 0.3), s * (0.2 + yy * 0.3), s * 0.08, ink)
		"checks":
			for yy in 4:
				for xx in 4:
					if (xx + yy) % 2 == 0:
						_rect(img, s * xx * 0.25, s * yy * 0.25, s * 0.25, s * 0.25, ink)
		"rings":
			_ring(img, s * 0.5, s * 0.5, s * 0.40, s * 0.30, ink)
			_ring(img, s * 0.5, s * 0.5, s * 0.20, s * 0.11, ink)
		"chevron":
			for k in 3:
				var yy0: float = s * (0.15 + k * 0.28)
				_poly(img, PackedVector2Array([Vector2(0, yy0), Vector2(s * 0.5, yy0 + s * 0.18), Vector2(s, yy0),
					Vector2(s, yy0 + s * 0.09), Vector2(s * 0.5, yy0 + s * 0.27), Vector2(0, yy0 + s * 0.09)]), ink)
		_:
			_disc(img, s * 0.5, s * 0.5, s * 0.30, ink)
	return img

# --- dino --------------------------------------------------------------------------------------

# THE WHOLE CARD, never cropped: scaled to the board's width, its height following the card's own
# proportions (rounded to whole rows, a difference of under a percent). So the board takes the
# card's shape and its pieces are a little taller than wide -- which is why a dino card is never on a
# level with rotation (a quarter turn would not fit its cell back in).
static func _dino(w: int, rows: int, rng: RandomNumberGenerator) -> Image:
	if _dino_paths.is_empty():
		for i in range(1, 400):
			var path: String = "res://art/dinos/dino%d.jpg" % i
			if ResourceLoader.exists(path):
				_dino_paths.append(path)
	if _dino_paths.is_empty():
		return null
	var tex: Texture2D = load(_dino_paths[rng.randi_range(0, _dino_paths.size() - 1)]) as Texture2D
	if tex == null:
		return null
	var src: Image = tex.get_image()
	if src == null:
		return null
	if src.is_compressed():
		src.decompress()
	src.convert(Image.FORMAT_RGB8)
	var aspect: float = float(src.get_height()) / float(src.get_width())
	var ph: int = maxi(8, int(round(float(w) * aspect / float(rows))))
	src.resize(w, ph * rows, Image.INTERPOLATE_BILINEAR)
	return src
