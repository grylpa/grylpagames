extends "res://scripts/menu_poster3d.gd"

# POCKETS' OPENING POSTER (main.gd menu_backdrop(); a real 3-D world, see scripts/menu_poster3d.gd): A BILLIARD ROOM AT
# NIGHT, seen low over the table -- REAL 3-D since 2026-11-18 (the drawn table and bare room were "flat"): the felt
# running away under a long green-shaded billiard lamp, rubber cushions, polished rails inlaid with diamond sights, a
# leather pocket through the near rail, its net hanging over a pail; wood-paneled walls with a rack of cues, a bead scoreboard and a framed print;
# bottles of beer standing on the far rail; a cue lying across the near corner. The game's own pair of balls
# (scripts/ball_art.gd) rolls up the felt toward the pocket -- placed by the 3-D camera, so its size and place follow
# the table's perspective, its labels turning as it rolls -- and drops through the net; then the next pair. The room is baked, one
# picture per platform (`menu_room.webp`, `menu_room_d.webp`); the balls are live. Made up, never the board.

const PAIRS: Array = [
	[{"text": "7", "color": Color(0.95, 0.75, 0.20)}, {"shape": "★", "color": Color(0.35, 0.60, 0.95)}],
	[{"shape": "●", "color": Color(0.90, 0.30, 0.30)}, {"text": "3", "color": Color(0.40, 0.80, 0.45)}],
	[{"text": "A", "color": Color(0.80, 0.45, 0.90)}, {"shape": "▲", "color": Color(0.95, 0.55, 0.20)}],
]
const ROLL: float = 3.2          # seconds up the felt
const DROP: float = 1.0          # then into the pocket
const TABLE_Y: float = 165.0     # (a table's height off the floor: at 80 it sat on the floor with stubs for legs -- the author)
const FAR_Z: float = -1500.0
const POCKET: Vector3 = Vector3(0.0, TABLE_Y, 34.0)   # the hole's center, on the felt's plane: it goes right through the near rail
const BALL_R: float = 26.0
const HOLE_R: float = 45.0
const RAIL_IN_Z: float = 10.0     # the near rail's inner face: the felt ends here, the rail runs on to RAIL_OUT_Z
const RAIL_OUT_Z: float = 66.0
# THE NET AND THE PAIL (2026-12-26, the author: "we have a very nice drop into the net effect in the game. maybe we can have it in the
# poster, too?"): an open pocket as on an old table -- a brass iron, a leather collar under it, the game's own string net
# (scripts/pocket_net.gd) hanging from that in a gap in the apron -- and an oak pail on the rug, which the balls drop into.
const POCKET_NET: GDScript = preload("res://scripts/pocket_net.gd")
const COLLAR_Y: float = TABLE_Y - 13.0       # the collar's foot: the net's top
const NET_R: float = 43.0
const PAIL: Vector3 = Vector3(0.0, 1.5, 40.0)
const PAIL_R: float = 45.0                    # its rim, outside; its foot is narrower
const PAIL_H: float = 46.0

var _balls: BallArt = null
var _pair: int = -1
var _bsize: Vector2 = Vector2.ZERO
var _net: RefCounted = POCKET_NET.new()
var _net_layer: Control = null

func _baked_path() -> String:
	return "res://bucketmadness/art/menu_room.webp" if mobile else "res://bucketmadness/art/menu_room_d.webp"

func _eye() -> Vector3:
	return Vector3(0.0, 560.0, 860.0) if mobile else Vector3(0.0, 610.0, 1080.0)

func _aim() -> Vector3:
	return Vector3(0.0, 110.0, -520.0) if mobile else Vector3(0.0, 170.0, -600.0)

func _fov() -> float:
	return 48.0

func _lamp_y() -> float:
	return 470.0 if mobile else 480.0

func _environment(env: Environment) -> void:
	env.background_color = Color(0.03, 0.02, 0.02)
	env.ambient_light_color = Color(0.60, 0.48, 0.38)
	env.ambient_light_energy = 0.40

func _build_lights() -> void:
	# the billiard lamp's three bulbs pouring light down onto the felt; a dim warm fill for the room
	# light along the WHOLE table (unlit, its far end vanished into the room and the balls there seemed to float)
	for k in 5:
		spot(Vector3(0.0, _lamp_y(), -200.0 - float(k) * 300.0), Vector3(0.0, TABLE_Y, -200.0 - float(k) * 300.0), Color(1.0, 0.92, 0.74), 3.6, 1000.0, 62.0)
	light(Vector3(0.0, 400.0, 200.0), Color(1.0, 0.80, 0.55), 0.7, 1400.0)
	# a low light from the front and right, so the apron's carving, the beads and the turned legs catch highlights on
	# their clearcoat and read against the rug
	light(Vector3(380.0, 90.0, 700.0), Color(1.0, 0.90, 0.78), 1.4, 1500.0)
	light(Vector3(-420.0, 60.0, 500.0), Color(0.80, 0.86, 1.0), 0.7, 1200.0)
	# picture lights on the far wall, showing the cue rack, the scoreboard and the print
	for wl in [-420.0, 0.0, 380.0]:
		light(Vector3(wl, 520.0, FAR_Z - 300.0), Color(1.0, 0.82, 0.58), 2.2, 380.0)

# --- textures ---------------------------------------------------------------------------------------------------

func _felt(n: int) -> ImageTexture:
	var img: Image = Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var nap: float = 0.5 + 0.5 * sin(float(x + y) * 1.4)
			img.set_pixel(x, y, Color(0.05, 0.30, 0.17).lerp(Color(0.08, 0.38, 0.22), nap * 0.5 + 0.5 * h01(x * 13 + y * 7)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _panels(n: int) -> ImageTexture:
	var img: Image = Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var c: Color = Color(0.44, 0.30, 0.16).lerp(Color(0.54, 0.38, 0.22), 0.5 + 0.5 * sin(float(x) * 0.25 + sin(float(y) * 0.05) * 2.0))
			var px: int = x % (n / 2)
			var py: int = y % (n / 2)
			if px < 4 or py < 4:
				c = Color(0.28, 0.17, 0.08)
			elif px < 8 or py < 8:
				c = c.lightened(0.12)
			img.set_pixel(x, y, c.darkened(0.06 * h01(x * 7 + y * 3)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

# A HAND-KNOTTED PERSIAN RUG (2026-11-18; the pale lattice before it "looked like floor tiles" -- the author): an IVORY
# field (pale, so the dark mahogany legs stand out on it -- the author found the contrast poor) with an all-over HERATI pattern -- a lattice of diamonds, a rosette in each, lancet leaves curling round
# it, small palmettes at the crossings -- a navy medallion, a navy border with a running vine of flowers between guard
# stripes. Drawn KNOT BY KNOT (the color is sampled at each knot's center, so the edges step as a real rug's do), each
# knot its own shade, ABRASH (each dye lot a slightly different hue, in bands across the rug), the pile worn thin in the
# middle where the foundation's pale warp shows through; and its PILE as a normal map (`_rug_nrm`): every knot a little
# dome, the rows of knots a fine ridging, so the lamp's light catches it
var _rug_nrm: ImageTexture = null

func _rug_motif(px: float, py: float, w: float, h: float) -> Color:
	var madder: Color = Color(0.50, 0.11, 0.09)
	var navy: Color = Color(0.10, 0.12, 0.26)
	var ivory: Color = Color(0.88, 0.80, 0.64)
	var gold: Color = Color(0.80, 0.58, 0.22)
	var green: Color = Color(0.20, 0.34, 0.24)
	var sky: Color = Color(0.40, 0.55, 0.66)
	var ex: float = minf(px, w - px)
	var ey: float = minf(py, h - py)
	var e: float = minf(ex, ey)
	var bw: float = w * 0.12
	if e < bw:
		var t1: float = e / bw
		var along: float = py if ex < ey else px
		if t1 < 0.07 or (t1 > 0.20 and t1 < 0.24) or (t1 > 0.80 and t1 < 0.84) or t1 > 0.95:
			return madder.darkened(0.25)
		if t1 < 0.20 or (t1 > 0.84 and t1 <= 0.95):
			# the guards: a reciprocal row of little trefoils, gold on madder
			var gp: float = fposmod(along / (bw * 0.22), 1.0)
			var gq: float = ((t1 - 0.07) / 0.13) if t1 < 0.20 else ((t1 - 0.84) / 0.11)
			return gold if absf(gp - 0.5) < 0.30 * (1.0 - gq) + 0.05 else madder
		# the main border: navy, a vine waving along it, flowers on alternate sides, leaves between
		var across: float = (t1 - 0.24) / 0.56 * 2.0 - 1.0
		var period: float = bw * 1.6
		var ph: float = along / period * TAU
		var wave: float = 0.45 * sin(ph)
		if absf(across - wave) < 0.07:
			return gold
		var fl_i: float = floor(along / (period * 0.5))
		var fl_c: Vector2 = Vector2((fl_i + 0.5) * period * 0.5, (-0.45 if int(fl_i) % 2 == 0 else 0.45))
		var dfl: Vector2 = Vector2((along - fl_c.x) / (bw * 0.56), (across - fl_c.y) * 0.5)
		var rr: float = dfl.length() / 0.30
		var petal: float = 1.0 + 0.35 * cos(atan2(dfl.y, dfl.x) * 6.0)
		if rr < 0.95 * petal:
			if rr < 0.25:
				return gold
			return ivory if rr < 0.55 * petal else madder.lightened(0.08)
		var lf: Vector2 = Vector2((along - fl_c.x - period * 0.25) / (bw * 0.56), (across + fl_c.y * 0.3) * 0.5)
		if absf(lf.x) < 0.26 and absf(lf.y) < 0.10 * (1.0 - absf(lf.x) / 0.26) + 0.02:
			return green
		return navy
	var cx: float = px - w * 0.5
	var cy: float = py - h * 0.5
	# THE MEDALLION: lobed navy, an ivory ring, a madder heart with a gold star
	var mr: float = Vector2(cx, cy * 0.55).length() / (w * 0.26)
	var ang: float = atan2(cy * 0.55, cx)
	var lobe: float = 1.0 + 0.12 * cos(ang * 8.0) + 0.05 * cos(ang * 24.0)
	if mr < lobe:
		if mr > lobe - 0.06:
			return ivory
		if mr < 0.40:
			var star: float = 0.30 + 0.08 * cos(ang * 8.0)
			if mr < star:
				return gold if mr > 0.12 else navy
			return madder
		# the medallion's own little flowers, scattered on its navy
		var mfx: float = fposmod(cx / (w * 0.07), 1.0) - 0.5
		var mfy: float = fposmod(cy / (w * 0.07), 1.0) - 0.5
		if Vector2(mfx, mfy).length() < 0.16:
			return sky if (int(floor(cx / (w * 0.07))) + int(floor(cy / (w * 0.07)))) % 2 == 0 else gold
		return navy
	# THE FIELD: the herati lattice
	var cell: float = w * 0.11
	var u: float = (cx + cy) / cell
	var v: float = (cx - cy) / cell
	var fu: float = fposmod(u, 1.0) - 0.5
	var fv: float = fposmod(v, 1.0) - 0.5
	# the diamonds' ivory outline
	if absf(fu) > 0.455 or absf(fv) > 0.455:
		return madder.lightened(0.10)
	var r2: float = Vector2(fu, fv).length()
	var a2: float = atan2(fv, fu)
	# the rosette: eight petals, navy, a gold eye
	var rp: float = 0.17 * (1.0 + 0.30 * cos(a2 * 8.0))
	if r2 < rp:
		return gold if r2 < 0.06 else navy
	# four lancet leaves round it, curling (each a crescent, sky-blue with a green rib)
	for lk in 4:
		var la: float = PI * 0.5 * float(lk) + PI * 0.25
		var lc: Vector2 = Vector2(cos(la), sin(la)) * 0.30
		var d: Vector2 = Vector2(fu, fv) - lc
		var dl: Vector2 = d.rotated(-la - 0.6)
		var leaf: float = (dl.x * dl.x) / (0.14 * 0.14) + (dl.y * dl.y) / (0.045 * 0.045)
		if leaf < 1.0:
			return green if absf(dl.y) < 0.010 else sky
	# small palmettes where the diamonds meet (half of each falls in the next cell)
	for pk in 4:
		var pa: float = PI * 0.5 * float(pk)
		var pc: Vector2 = Vector2(cos(pa), sin(pa)) * 0.5
		var dp: Vector2 = Vector2(fu, fv) - pc
		var pr: float = dp.length()
		if pr < 0.11 * (1.0 + 0.25 * cos(atan2(dp.y, dp.x) * 5.0)):
			return madder if pr > 0.05 else gold
	return ivory

func _rug(w: int, h: int) -> ImageTexture:
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGB8)
	var hgt: PackedFloat32Array = PackedFloat32Array()
	hgt.resize(w * h)
	var knot: int = 2                       # texels per knot
	var abrash: FastNoiseLite = FastNoiseLite.new()
	abrash.seed = 3
	abrash.frequency = 0.02
	var fuzz: FastNoiseLite = FastNoiseLite.new()
	fuzz.seed = 11
	fuzz.frequency = 0.35
	var wear_n: FastNoiseLite = FastNoiseLite.new()
	wear_n.seed = 5
	wear_n.frequency = 0.03
	var row_col: Array = []
	for ky in h / knot + 1:
		row_col.append(abrash.get_noise_1d(float(ky)))
	for ky2 in h / knot:
		for kx in w / knot:
			# the knot's color, from the design at its center, a touch of wool fuzz jittering the sample
			var sx: float = (float(kx) + 0.5) * float(knot) + fuzz.get_noise_2d(float(kx), float(ky2)) * 1.6
			var sy: float = (float(ky2) + 0.5) * float(knot) + fuzz.get_noise_2d(float(kx) + 99.0, float(ky2)) * 1.6
			var c: Color = _rug_motif(sx, sy, float(w), float(h))
			# abrash: each row's dye lot, shifting the hue and value a little
			var ab: float = float(row_col[ky2])
			c = Color(c.r * (1.0 + 0.10 * ab), c.g * (1.0 + 0.04 * ab), c.b * (1.0 - 0.06 * ab))
			# each knot its own shade
			c = c.darkened(0.10 * h01(kx * 7 + ky2 * 9173)) if h01(kx * 3 + ky2 * 31) > 0.5 else c.lightened(0.05 * h01(kx * 11 + ky2 * 7))
			# the pile worn in the middle: thinner, paler, the warp showing in places
			var cx: float = (float(kx * knot) - float(w) * 0.5) / float(w)
			var cy: float = (float(ky2 * knot) - float(h) * 0.5) / float(h)
			var wear: float = clampf(0.9 - Vector2(cx * 1.6, cy * 2.2).length() * 1.8 + 0.4 * wear_n.get_noise_2d(float(kx), float(ky2)), 0.0, 1.0)
			c = c.lerp(Color(0.80, 0.72, 0.58), 0.22 * wear)
			var bare: bool = wear > 0.75 and h01(kx * 5 + ky2 * 3) > 0.7
			for dy in knot:
				for dx in knot:
					var x: int = kx * knot + dx
					var y: int = ky2 * knot + dy
					# the knot's dome: brighter at its crown, a dark seam between rows
					var dome: float = 1.0 - (absf(float(dx) - 0.5) + absf(float(dy) - 0.5)) * 0.5
					var col: Color = c.darkened(0.12 * (1.0 - dome))
					if bare and dx == 0:
						col = Color(0.84, 0.78, 0.66).darkened(0.1)
					img.set_pixel(x, y, col)
					hgt[y * w + x] = (dome * 0.6 + 0.4) * (1.0 - 0.6 * wear)
	img.generate_mipmaps()
	# the pile's normal map from the knot heights
	var nimg: Image = Image.create(w, h, false, Image.FORMAT_RGB8)
	for y2 in h:
		for x2 in w:
			var hx: float = hgt[y2 * w + mini(x2 + 1, w - 1)] - hgt[y2 * w + maxi(x2 - 1, 0)]
			var hy: float = hgt[mini(y2 + 1, h - 1) * w + x2] - hgt[maxi(y2 - 1, 0) * w + x2]
			var nrm: Vector3 = Vector3(-hx * 1.4, -hy * 1.4, 1.0).normalized()
			nimg.set_pixel(x2, y2, Color(nrm.x * 0.5 + 0.5, nrm.y * 0.5 + 0.5, nrm.z * 0.5 + 0.5))
	nimg.generate_mipmaps()
	_rug_nrm = ImageTexture.create_from_image(nimg)
	return ImageTexture.create_from_image(img)

func _labels(n: int, base: Color) -> ImageTexture:
	var img: Image = Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var band: bool = y > n * 4 / 10 and y < n * 7 / 10
			img.set_pixel(x, y, Color(0.92, 0.86, 0.66) if band else base)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

# --- the room and the table: baked --------------------------------------------------------------------------------

# A solid turned from a profile of (radius, height) points, its faces smooth along the profile where it is smooth
func _turned(prof: PackedVector2Array, segs: int = 48) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = prof.size()
	for k in n:
		var along: Vector2 = prof[mini(n - 1, k + 1)] - prof[maxi(0, k - 1)]
		var nr: Vector2 = Vector2(-along.y, along.x).normalized()      # out of the profile, for one drawn from the top down
		if nr.x < 0.0:
			nr = -nr
		for j in segs + 1:
			var a: float = TAU * float(j) / float(segs)
			st.set_normal(Vector3(cos(a) * nr.x, nr.y, sin(a) * nr.x))
			st.set_uv(Vector2(float(j) / float(segs), float(k) / float(n - 1)))
			st.add_vertex(Vector3(cos(a) * prof[k].x, prof[k].y, sin(a) * prof[k].x))
	for k in n - 1:
		for j in segs:
			var i0: int = k * (segs + 1) + j
			for ix in [i0, i0 + segs + 1, i0 + 1, i0 + 1, i0 + segs + 1, i0 + segs + 2]:
				st.add_index(ix)
	return GATHER.commit(st)

# A BILLIARD LAMP: `count` green glass shades going away from `front` along the table, each `r` wide at its rim, under one
# brass bar hung on two chains from `top_y`. The glass glows where its bulb is (brighter toward the rim), white inside
func _shades(front: Vector3, count: int, gap: float, r: float, brass: StandardMaterial3D, top_y: float) -> void:
	var fade: Gradient = Gradient.new()
	fade.set_color(0, Color(0.0, 0.03, 0.015))
	fade.set_color(1, Color(0.10, 0.52, 0.26))
	var fade_t: GradientTexture2D = GradientTexture2D.new()
	fade_t.gradient = fade
	fade_t.fill_from = Vector2(0.0, 0.25)
	fade_t.fill_to = Vector2(0.0, 1.0)
	var glass: StandardMaterial3D = mat(Color(0.03, 0.26, 0.14), 0.12, 0.0)
	glass.clearcoat_enabled = true
	glass.emission_enabled = true
	glass.emission_texture = fade_t
	glass.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	glass.emission = Color.WHITE
	var dome: PackedVector2Array = PackedVector2Array()
	for k in 15:
		var u: float = float(k) / 14.0
		# a bell: a shoulder at the top, flaring out to the rim
		dome.append(Vector2(r * (0.20 + 0.52 * sin(u * PI * 0.5) + 0.28 * u * u * u), r * 0.80 * (1.0 - u)))
	var inner: PackedVector2Array = PackedVector2Array()
	for q: Vector2 in dome:
		inner.append(Vector2(q.x * 0.965, q.y - r * 0.02))
	var rim: TorusMesh = TorusMesh.new()
	rim.inner_radius = r * 0.97
	rim.outer_radius = r * 1.05
	var bar_y: float = r * 1.42
	for k in count:
		var c: Vector3 = front + Vector3(0.0, 0.0, -gap * float(k))
		for mi: MeshInstance3D in [put(_turned(dome), glass, c), put(_turned(inner), glow(Color(1.0, 0.93, 0.74)), c), put(rim, brass, c),
				cyl(r * 0.10, r * 0.24, r * 0.20, brass, c + Vector3(0.0, r * 0.88, 0.0), Vector3.ZERO, null, 24),
				cyl(r * 0.05, r * 0.05, bar_y - r * 0.9, brass, c + Vector3(0.0, (bar_y + r * 0.9) * 0.5, 0.0), Vector3.ZERO, null, 12),
				sphere(r * 0.09, brass, c + Vector3(0.0, bar_y, 0.0)),
				sphere(r * 0.24, glow(Color(1.0, 0.97, 0.86)), c + Vector3(0.0, r * 0.06, 0.0))]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var run: float = gap * float(count - 1)
	cyl(r * 0.05, r * 0.05, run + r * 0.8, brass, front + Vector3(0.0, bar_y, -run * 0.5), Vector3(90.0, 0.0, 0.0), null, 12)
	for e in [0.18, 0.82]:
		var foot: Vector3 = front + Vector3(0.0, bar_y, -run * e)
		cyl(1.3, 1.3, top_y - foot.y, brass, Vector3(foot.x, (foot.y + top_y) * 0.5, foot.z), Vector3.ZERO, null, 8)

# The street through a wet window: dusk blue over dark house fronts, lit windows, soft discs of far lamps and signs, and
# drops running down the glass
func _night_street(w: int, h: int) -> ImageTexture:
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGB8)
	var discs: Array = []
	for k in 26:
		var near: float = h01(k * 13 + 5)
		discs.append([Vector2(h01(k * 31 + 2) * float(w), float(h) * (0.42 + 0.46 * h01(k * 17 + 9))), 5.0 + 13.0 * near,
			[Color(1.0, 0.72, 0.36), Color(1.0, 0.84, 0.58), Color(0.95, 0.30, 0.24), Color(0.42, 0.68, 1.0), Color(1.0, 0.62, 0.28)][k % 5], 0.28 + 0.34 * h01(k * 7)])
	for y in h:
		for x in w:
			var v: float = float(y) / float(h)
			var c: Color = Color(0.05, 0.08, 0.17).lerp(Color(0.16, 0.17, 0.28), v)
			var house: int = x / 52
			var roof: float = 0.20 + 0.22 * h01(house * 19 + 3)
			c = c.lerp(Color(0.045, 0.05, 0.085), smoothstep(roof - 0.012, roof + 0.012, v))
			var wx: float = fposmod(float(x), 52.0)
			var wy: float = fposmod(v * float(h) - roof * float(h), 34.0)
			if v > roof + 0.05 and v < 0.80 and h01(house * 5 + int(wx / 17.0) * 3 + int((v - roof) * float(h) / 34.0) * 11) > 0.55:
				var inside: float = smoothstep(2.0, 5.0, fposmod(wx, 17.0)) * (1.0 - smoothstep(11.0, 14.0, fposmod(wx, 17.0))) * smoothstep(8.0, 11.0, wy) * (1.0 - smoothstep(23.0, 26.0, wy))
				c = c.lerp(Color(0.80, 0.58, 0.30), inside * 0.55)
			for q: Array in discs:
				var d: float = Vector2(float(x), float(y)).distance_to(q[0] as Vector2) / float(q[1])
				if d < 1.1:
					var col: Color = q[2]
					var a: float = float(q[3]) * (1.0 - smoothstep(0.86, 1.08, d)) * (0.72 + 0.28 * smoothstep(0.4, 0.95, d))
					c = Color(c.r + col.r * a, c.g + col.g * a, c.b + col.b * a)
			# the drops' tracks: thin, a little brighter at one side
			var _run: int = x / 9
			var tx: float = fposmod(float(x) + 0.7 * sin(float(y) * 0.05 + float(_run)), 9.0) - 4.5
			if h01(_run * 23 + 1) > 0.74 and v > h01(_run * 41) * 0.6:
				c = c.lerp(c.lightened(0.18), (1.0 - smoothstep(0.4, 1.5, absf(tx))) * 0.35)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

# A dartboard's face: twenty wedges dark and pale, the two narrow rings red and green, the wires between them
func _dartboard(n: int) -> ImageTexture:
	var img: Image = Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var v: Vector2 = (Vector2(float(x), float(y)) + Vector2(0.5, 0.5)) / float(n) * 2.0 - Vector2.ONE
			var d: float = v.length()
			var turn: float = fposmod((v.angle() / TAU) * 20.0 + 0.5, 20.0)
			var odd: bool = int(turn) % 2 == 1
			var c: Color = Color(0.09, 0.08, 0.07) if odd else Color(0.80, 0.71, 0.52)
			if d < 0.05:
				c = Color(0.66, 0.10, 0.09)
			elif d < 0.11:
				c = Color(0.07, 0.36, 0.17)
			elif (d > 0.52 and d < 0.59) or (d > 0.90 and d < 0.97):
				c = Color(0.66, 0.10, 0.09) if odd else Color(0.07, 0.36, 0.17)
			var off: float = minf(fposmod(turn, 1.0), 1.0 - fposmod(turn, 1.0)) * TAU / 20.0 * d
			if d > 0.11 and off < 0.008:
				c = Color(0.62, 0.60, 0.55)
			c = c.darkened(0.12 * h01(x * 11 + y * 17))
			c.a = 1.0 if d < 0.985 else 0.0
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _build_still() -> void:
	var rail_wood: StandardMaterial3D = mat(Color.WHITE, 0.2, 0.0, tex_wood(128, Color(0.36, 0.15, 0.06), 4), Vector3(1, 14, 1))
	rail_wood.clearcoat_enabled = true
	rail_wood.clearcoat = 1.0
	var cushion: StandardMaterial3D = mat(Color(0.05, 0.24, 0.14), 0.9)
	var leather: StandardMaterial3D = mat(Color(0.20, 0.10, 0.05), 0.5)
	var brass: StandardMaterial3D = mat(Color(0.88, 0.68, 0.30), 0.25, 0.85)
	var pearl: StandardMaterial3D = mat(Color(0.95, 0.94, 0.90), 0.2, 0.3)
	var length: float = -FAR_Z + 60.0
	var zc: float = (FAR_Z + 40.0) * 0.5
	# the floor and the paneled walls
	box(Vector3(4000.0, 4.0, 4000.0), mat(Color.WHITE, 0.6, 0.0, tex_wood(128, Color(0.52, 0.36, 0.20), 6), Vector3(12, 12, 1)), Vector3(0.0, -2.0, -800.0))
	var panels: StandardMaterial3D = mat(Color.WHITE, 0.5, 0.0, _panels(128), Vector3(8, 3, 1))
	box(Vector3(4000.0, 1200.0, 10.0), panels, Vector3(0.0, 600.0, FAR_Z - 420.0))
	for sx in [-1.0, 1.0]:
		# along the table already (turned 90 degrees, one stood ACROSS the room and hid the far end)
		box(Vector3(10.0, 1200.0, 4000.0), panels, Vector3(sx * 1150.0, 600.0, -800.0))
	# THE TABLE: the slate bed under the felt, the cushions along its edges, the rails with their diamonds, the legs
	# (the bed, the felt and the near rail are cut round the pocket -- `_notched_slab`: the hole was a disc under solid
	# felt and rail, the balls shrank into the wood -- the author, twice)
	_notched_slab(-300.0, 300.0, FAR_Z - 10.0, RAIL_IN_Z, TABLE_Y - 22.0, TABLE_Y - 2.0, true, mat(Color(0.12, 0.10, 0.09), 0.7), 0.0)
	_notched_slab(-300.0, 300.0, FAR_Z - 10.0, RAIL_IN_Z, TABLE_Y - 2.0, TABLE_Y, true, mat(Color.WHITE, 0.95, 0.0, _felt(128)), 150.0)
	for sx2 in [-1.0, 1.0]:
		# the cushion: a rubber wedge along the rail, its face sloping to the felt (a tilted cylinder lay across the table)
		box(Vector3(13.0, 13.0, length), cushion, Vector3(sx2 * 296.0, TABLE_Y + 2.0, zc), Vector3(0.0, 0.0, 45.0))
		box(Vector3(56.0, 22.0, length + 112.0), rail_wood, Vector3(sx2 * 328.0, TABLE_Y + 4.0, zc))
		for dm in 6:
			var dz: float = FAR_Z + float(dm + 1) * length / 7.0
			var d_m: MeshInstance3D = sphere(3.4, pearl, Vector3(sx2 * 328.0, TABLE_Y + 15.2, dz))
			d_m.scale = Vector3(1.0, 0.25, 1.6)
		# THE BODY under the rails: a deep apron of mahogany with a molded bead, a carved panel between beads
		box(Vector3(20.0, 46.0, length + 112.0), rail_wood, Vector3(sx2 * 346.0, TABLE_Y - 30.0, zc))
		cyl(3.0, 3.0, length + 112.0, brass, Vector3(sx2 * 357.0, TABLE_Y - 9.0, zc), Vector3(90.0, 0.0, 0.0), null, 10)
		# THE LEGS: three a side, turned -- a block under the apron, a bulb, a taper to a brass-shod foot
		for lz in [40.0, zc, FAR_Z - 20.0]:
			var lp: Vector3 = Vector3(sx2 * 320.0, 0.0, float(lz))
			# a square block under the apron, a collar, a turned bulb, a long taper down to a brass-shod foot
			var top_l: float = TABLE_Y - 53.0
			box(Vector3(46.0, 30.0, 46.0), rail_wood, lp + Vector3(0.0, top_l - 15.0, 0.0))
			cyl(22.0, 22.0, 6.0, rail_wood, lp + Vector3(0.0, top_l - 33.0, 0.0), Vector3.ZERO, null, 20)
			var bulb: MeshInstance3D = sphere(24.0, rail_wood, lp + Vector3(0.0, top_l - 56.0, 0.0))
			bulb.scale = Vector3(1.0, 1.0, 1.0)
			cyl(15.0, 10.0, top_l - 90.0, rail_wood, lp + Vector3(0.0, 12.0 + (top_l - 90.0) * 0.5 - 2.0, 0.0), Vector3.ZERO, null, 18)
			cyl(12.0, 13.0, 10.0, brass, lp + Vector3(0.0, 5.0, 0.0), Vector3.ZERO, null, 16)
			cyl(10.0, 10.0, 4.0, brass, lp + Vector3(0.0, 1.0, 0.0), Vector3.ZERO, null, 16)
	box(Vector3(712.0, 22.0, 56.0), rail_wood, Vector3(0.0, TABLE_Y + 4.0, FAR_Z - 28.0))
	for half: float in [-1.0, 1.0]:
		_rail_half(half, mat(Color.WHITE, 0.2, 0.0, tex_wood(128, Color(0.36, 0.15, 0.06), 4)))
	# the near end's apron, its carved panels framed in beads, the brass bead along its top
	# (with a gap for the pocket, a turned half-column at each side of it)
	for ah: float in [-1.0, 1.0]:
		var gap: float = HOLE_R + 16.0
		box(Vector3(356.0 - gap, 46.0, 20.0), rail_wood, Vector3(ah * (356.0 + gap) * 0.5, TABLE_Y - 30.0, 66.0))
		cyl(3.0, 3.0, 356.0 - gap, brass, Vector3(ah * (356.0 + gap) * 0.5, TABLE_Y - 9.0, 77.0), Vector3(0.0, 0.0, 90.0), null, 10)
		cyl(7.0, 7.0, 44.0, rail_wood, Vector3(ah * gap, TABLE_Y - 30.0, 72.0), Vector3.ZERO, null, 20)
		sphere(7.6, brass, Vector3(ah * gap, TABLE_Y - 54.0, 72.0))
		for ap in 2:
			box(Vector3(122.0, 26.0, 2.0), mat(Color.WHITE, 0.3, 0.0, tex_wood(64, Color(0.28, 0.11, 0.05), 8)), Vector3(ah * (gap + 76.0 + float(ap) * 140.0), TABLE_Y - 32.0, 77.0))
	box(Vector3(712.0, 46.0, 20.0), rail_wood, Vector3(0.0, TABLE_Y - 30.0, FAR_Z - 66.0))
	# A RUG under the table: hand-knotted, pale, a medallion and border (`_rug`), its fringes at the ends
	var rug_l: float = length + 500.0
	var rug_pm: PlaneMesh = PlaneMesh.new()        # (a box spread the texture over six faces)
	rug_pm.size = Vector2(1100.0, rug_l)
	var rug_m: StandardMaterial3D = mat(Color.WHITE, 0.95, 0.0, _rug(512, 1024))
	rug_m.normal_enabled = true
	rug_m.normal_texture = _rug_nrm
	rug_m.normal_scale = 1.0
	put(rug_pm, rug_m, Vector3(0.0, 1.2, zc))
	# the rug's thickness at its edges, and its FRINGES at both ends: cream warp threads in little knotted bunches
	var wool_edge: StandardMaterial3D = mat(Color(0.20, 0.22, 0.34), 0.95)
	for es in [-1.0, 1.0]:
		box(Vector3(6.0, 1.2, rug_l), wool_edge, Vector3(es * 550.0, 0.6, zc))
	var warp: StandardMaterial3D = mat(Color(0.86, 0.82, 0.72), 0.95)
	for fe in [-1.0, 1.0]:
		var fz: float = zc + fe * rug_l * 0.5
		box(Vector3(1100.0, 1.4, 6.0), wool_edge, Vector3(0.0, 0.7, fz))
		for fk in 110:
			var fx: float = -545.0 + float(fk) * 10.0
			var flen: float = 26.0 + 6.0 * h01(fk + int(fe * 7.0) + 20)
			var fringe: MeshInstance3D = box(Vector3(2.4, 1.0, flen), warp, Vector3(fx + 3.0 * (h01(fk * 3) - 0.5), 0.5, fz + fe * flen * 0.5), Vector3(0.0, (h01(fk * 7) - 0.5) * 14.0, 0.0))
			fringe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	box(Vector3(600.0, 13.0, 13.0), cushion, Vector3(0.0, TABLE_Y + 2.0, FAR_Z + 4.0), Vector3(45.0, 0.0, 0.0))
	# THE POCKET: a real hole through the felt and the rail. Behind and at its sides a leather lining goes down into the dark under
	# the table; at the front it is a COLLAR of saddle leather, stitched and studded, the net hanging from its foot
	var leather_m: StandardMaterial3D = mat(Color.WHITE, 0.62, 0.0, tex_speckle(64, Color(0.30, 0.15, 0.07), 0.25, 9))
	var lining: StandardMaterial3D = mat(Color.WHITE, 0.8, 0.0, tex_speckle(64, Color(0.10, 0.055, 0.03), 0.2, 9))
	put(_band(HOLE_R, HOLE_R * 0.98, TABLE_Y + 14.0, TABLE_Y - 62.0, PI * 0.96, TAU + PI * 0.04), lining, POCKET * Vector3(1.0, 0.0, 1.0))
	put(_band(HOLE_R, HOLE_R * 0.97, TABLE_Y + 14.0, COLLAR_Y, 0.0, PI), lining, POCKET * Vector3(1.0, 0.0, 1.0))
	var a_out: float = asin((RAIL_OUT_Z - POCKET.z) / (HOLE_R + 5.0))
	put(_band(HOLE_R + 6.0, HOLE_R + 2.0, TABLE_Y + 15.0, COLLAR_Y, a_out * 0.7, PI - a_out * 0.7), leather_m, POCKET * Vector3(1.0, 0.0, 1.0))
	for welt: float in [0.0, 1.0]:
		var line: PackedVector3Array = PackedVector3Array()
		for wk in 25:
			var wa: float = lerpf(a_out * 0.7, PI - a_out * 0.7, float(wk) / 24.0)
			line.append(Vector3(POCKET.x + cos(wa) * (HOLE_R + 3.0 + 3.0 * (1.0 - welt)), lerpf(TABLE_Y + 11.0, COLLAR_Y + 1.0, welt), POCKET.z + sin(wa) * (HOLE_R + 3.0 + 3.0 * (1.0 - welt))))
		put(tube_mesh(line, 1.9, 8), leather_m, Vector3.ZERO)
	for sd in 7:
		var sa: float = lerpf(a_out * 0.95, PI - a_out * 0.95, float(sd) / 6.0)
		sphere(2.7, brass, Vector3(POCKET.x + cos(sa) * (HOLE_R + 5.2), TABLE_Y + 1.0, POCKET.z + sin(sa) * (HOLE_R + 5.2)))
	_pail(brass)
	# the pocket iron: the crescent of brass on the rail's top round the cut, its bead
	var dz0: float = RAIL_IN_Z - POCKET.z
	var iron_pts: PackedVector2Array = PackedVector2Array()
	for ring_k in 2:
		var ring_r: float = HOLE_R if ring_k == 0 else HOLE_R + 12.0
		var half_w: float = sqrt(ring_r * ring_r - dz0 * dz0)
		var a_left: float = atan2(dz0, -half_w) + TAU         # round the rail's side of the hole, through +z
		var a_right: float = atan2(dz0, half_w)
		for ik in 25:
			var f: float = float(ik) / 24.0
			var ia: float = lerpf(a_left, a_right, f) if ring_k == 0 else lerpf(a_right, a_left, f)
			iron_pts.append(Vector2(cos(ia), sin(ia)) * ring_r)
	var iron_st: SurfaceTool = SurfaceTool.new()
	iron_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var iron_idx: PackedInt32Array = Geometry2D.triangulate_polygon(iron_pts)
	for ii in iron_idx:
		iron_st.set_normal(Vector3.UP)
		iron_st.add_vertex(Vector3(iron_pts[ii].x, TABLE_Y + 16.2, iron_pts[ii].y))
	var iron_m: StandardMaterial3D = brass.duplicate()
	iron_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	put(iron_st.commit(), iron_m, POCKET * Vector3(1.0, 0.0, 1.0))
	var iron_bead: PackedVector3Array = PackedVector3Array()
	for bk2 in 25:
		iron_bead.append(POCKET * Vector3(1.0, 0.0, 1.0) + Vector3(iron_pts[bk2].x, TABLE_Y + 16.0, iron_pts[bk2].y))
	put(tube_mesh(iron_bead, 2.2, 8), brass, Vector3.ZERO)
	# THE LAMP: three turned green glass shades under a brass bar on two chains (it was one long box: from the table's foot
	# only its end showed, a green block with a picture frame standing on it -- a chess pawn)
	_shades(Vector3(0.0, _lamp_y(), -380.0), 3, 300.0, 62.0, brass, _lamp_y() + 640.0)
	# on the far wall, each with a clear space of its own (the rack hung over the window, the print behind the lamp): a rack
	# of cues, a bead scoreboard, a dartboard
	var rack_x: float = -262.0
	box(Vector3(224.0, 250.0, 6.0), mat(Color.WHITE, 0.45, 0.0, tex_wood(64, Color(0.24, 0.11, 0.05), 12)), Vector3(rack_x, 290.0, FAR_Z - 412.0))
	box(Vector3(236.0, 14.0, 24.0), rail_wood, Vector3(rack_x, 160.0, FAR_Z - 400.0))
	box(Vector3(236.0, 14.0, 24.0), rail_wood, Vector3(rack_x, 420.0, FAR_Z - 400.0))
	for cq in 6:
		var cqx: float = rack_x - 88.0 + float(cq) * 35.0
		cyl(3.0, 5.5, 210.0, mat(Color.WHITE, 0.3, 0.0, tex_wood(64, Color(0.80, 0.58, 0.34), cq)), Vector3(cqx, 338.0, FAR_Z - 390.0), Vector3.ZERO, null, 12)
		cyl(5.6, 6.6, 66.0, mat([Color(0.10, 0.08, 0.08), Color(0.34, 0.08, 0.06), Color(0.07, 0.14, 0.26)][cq % 3], 0.35), Vector3(cqx, 200.0, FAR_Z - 390.0), Vector3.ZERO, null, 12)
		cyl(5.8, 5.8, 3.0, brass, Vector3(cqx, 234.0, FAR_Z - 390.0), Vector3.ZERO, null, 12)
	box(Vector3(300.0, 70.0, 10.0), rail_wood, Vector3(380.0, 420.0, FAR_Z - 405.0))
	for wire in 2:
		cyl(0.8, 0.8, 280.0, brass, Vector3(380.0, 405.0 + float(wire) * 30.0, FAR_Z - 396.0), Vector3(0.0, 0.0, 90.0), null, 6)
		for bead in 14:
			var bxp: float = 250.0 + float(bead) * 12.0 + (90.0 if bead > 5 + wire * 3 else 0.0)
			sphere(5.0, mat(Color(0.95, 0.94, 0.88) if bead % 5 != 4 else Color(0.15, 0.12, 0.10), 0.3), Vector3(bxp, 405.0 + float(wire) * 30.0, FAR_Z - 394.0))
	var dart: Vector3 = Vector3(330.0, 590.0, FAR_Z - 404.0)
	cyl(82.0, 82.0, 10.0, mat(Color(0.05, 0.04, 0.04), 0.6), dart, Vector3(90.0, 0.0, 0.0), null, 48)
	var face: QuadMesh = QuadMesh.new()
	face.size = Vector2(150.0, 150.0)
	var face_m: StandardMaterial3D = mat(Color.WHITE, 0.85, 0.0, _dartboard(256))
	face_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	put(face, face_m, dart + Vector3(0.0, 0.0, 6.0))
	_hall(rail_wood, brass, leather)
	# BOTTLES of beer on the far rail: glass bodies, necks, labels, caps
	for b in 4:
		var bp: Vector3 = Vector3(-220.0 + float(b) * 130.0 + (40.0 if b >= 2 else 0.0), TABLE_Y + 15.0, FAR_Z - 28.0)
		var gc: Color = [Color(0.30, 0.16, 0.05, 0.85), Color(0.10, 0.30, 0.12, 0.85)][b % 2]
		var glass: StandardMaterial3D = mat(gc, 0.05, 0.3)
		cyl(14.0, 14.0, 64.0, glass, bp + Vector3(0.0, 32.0, 0.0), Vector3.ZERO, null, 20)
		cyl(5.0, 14.0, 22.0, glass, bp + Vector3(0.0, 75.0, 0.0), Vector3.ZERO, null, 20)
		cyl(4.6, 5.0, 24.0, glass, bp + Vector3(0.0, 98.0, 0.0), Vector3.ZERO, null, 16)
		cyl(5.4, 5.4, 4.0, mat(Color(0.80, 0.70, 0.30), 0.3, 0.8), bp + Vector3(0.0, 112.0, 0.0), Vector3.ZERO, null, 16)
		cyl(14.4, 14.4, 26.0, mat(Color.WHITE, 0.6, 0.0, _labels(32, Color(0.60, 0.12, 0.10) if b % 2 == 0 else Color(0.85, 0.75, 0.40))), bp + Vector3(0.0, 30.0, 0.0), Vector3.ZERO, null, 20)
	# TWO CUES lying on the felt along the left cushion, one a little across the other, their tips toward the far end
	# (one lay half off the table at a slant that read as the table standing on the floor -- the author)
	for cq in 2:
		var butt: Vector3 = Vector3(-250.0 + float(cq) * 36.0, TABLE_Y + 6.0 + float(cq) * 1.0, -60.0 - float(cq) * 70.0)
		var tip: Vector3 = Vector3(-200.0 + float(cq) * 70.0, TABLE_Y + 3.6 + float(cq) * 1.0, -620.0 - float(cq) * 50.0)
		var dirc: Vector3 = (tip - butt).normalized()
		var lenc: float = butt.distance_to(tip)
		var basis: Basis = Basis(Quaternion(Vector3.UP, dirc))
		var shaft: MeshInstance3D = cyl(3.0, 6.0, lenc, mat(Color.WHITE, 0.3, 0.0, tex_wood(64, [Color(0.86, 0.72, 0.50), Color(0.78, 0.60, 0.40)][cq], 2 + cq)), (butt + tip) * 0.5)
		shaft.basis = basis
		var wrap_m: MeshInstance3D = cyl(6.2, 6.4, lenc * 0.22, mat(Color(0.10, 0.08, 0.08) if cq == 0 else Color(0.30, 0.08, 0.06), 0.6), butt + dirc * lenc * 0.13)
		wrap_m.basis = basis
		var cap: MeshInstance3D = cyl(6.3, 6.3, 6.0, mat(Color(0.12, 0.10, 0.10), 0.4), butt + dirc * 3.0)
		cap.basis = basis
		var ferrule: MeshInstance3D = cyl(3.1, 3.1, 9.0, mat(Color(0.95, 0.94, 0.90), 0.3), tip - dirc * 4.5)
		ferrule.basis = basis
		var chalk: MeshInstance3D = cyl(3.1, 3.1, 2.5, mat(Color(0.30, 0.50, 0.85), 0.6), tip + dirc * 0.5)
		chalk.basis = basis
	# a cube of blue chalk on the rail
	box(Vector3(10.0, 10.0, 10.0), mat(Color(0.25, 0.45, 0.80), 0.8), Vector3(300.0, TABLE_Y + 20.0, 20.0), Vector3(0.0, 20.0, 0.0))

# THE HALL ROUND THE TABLE (the author: "there's not a lot going on here concerning background"): a BAR along the back
# wall at the right -- a counter with a brass foot rail, shelves of bottles lit from behind, stools -- a NEON sign
# glowing over it; at the left a high round table with two stools and glasses on it; a cue stand on the floor at the
# right; a jukebox glowing in the far left corner; wall sconces down the side walls
func _hall(wood: StandardMaterial3D, brass: StandardMaterial3D, leather: StandardMaterial3D) -> void:
	var back_z: float = FAR_Z - 410.0
	# the bar: counter, its top, a foot rail; the back bar's shelves, lit, with bottles
	var bar_x: float = 640.0
	box(Vector3(560.0, 110.0, 70.0), wood, Vector3(bar_x, 55.0, back_z + 120.0))
	box(Vector3(580.0, 8.0, 84.0), mat(Color(0.20, 0.10, 0.05), 0.15, 0.1), Vector3(bar_x, 114.0, back_z + 120.0))
	cyl(3.0, 3.0, 560.0, brass, Vector3(bar_x, 18.0, back_z + 162.0), Vector3(0.0, 0.0, 90.0), null, 12)
	var shelf_glow: StandardMaterial3D = glow(Color(1.0, 0.70, 0.40))
	box(Vector3(500.0, 200.0, 2.0), mat(Color(0.55, 0.36, 0.20), 0.3, 0.2), Vector3(bar_x, 260.0, back_z + 6.0))
	box(Vector3(480.0, 6.0, 2.0), shelf_glow, Vector3(bar_x, 172.0, back_z + 8.0))
	for sh in 3:
		var sy: float = 180.0 + float(sh) * 62.0
		box(Vector3(500.0, 5.0, 26.0), wood, Vector3(bar_x, sy, back_z + 18.0))
		for bt in 10:
			# each a bottle of its own shape -- tall, round-shouldered, squat -- glass lit from behind, a paper label, a cap
			var kind: int = (bt * 7 + sh * 5) % 3
			var bw: float = [11.0, 13.0, 15.5][kind]
			var bh: float = [50.0, 44.0, 36.0][kind] * (0.94 + 0.12 * h01(sh * 30 + bt))
			var at: Vector3 = Vector3(bar_x - 222.0 + float(bt) * 49.0 + 7.0 * h01(sh * 20 + bt), sy + 2.5, back_z + 20.0)
			var gc: Color = [Color(0.42, 0.20, 0.05), Color(0.10, 0.30, 0.13), Color(0.62, 0.50, 0.30), Color(0.40, 0.09, 0.07), Color(0.12, 0.22, 0.34)][(bt * 3 + sh * 2) % 5]
			var gm: StandardMaterial3D = mat(gc, 0.08, 0.1)
			gm.clearcoat_enabled = true
			gm.emission_enabled = true
			gm.emission = gc * 0.35
			var prof: PackedVector2Array = PackedVector2Array([Vector2(bw * 0.30, bh), Vector2(bw * 0.28, bh * 0.80), Vector2(bw * 0.34, bh * 0.72),
				Vector2(bw * 0.72, bh * 0.63), Vector2(bw * 0.96, bh * 0.54), Vector2(bw, bh * 0.44), Vector2(bw, bh * 0.05), Vector2(bw * 0.9, 0.0)])
			put(_turned(prof, 20), gm, at)
			cyl(bw * 0.36, bw * 0.36, 4.0, mat([Color(0.70, 0.56, 0.26), Color(0.10, 0.09, 0.09)][bt % 2], 0.35, 0.6), at + Vector3(0.0, bh + 1.5, 0.0), Vector3.ZERO, null, 12)
			cyl(bw * 1.03, bw * 1.03, bh * 0.22, mat([Color(0.86, 0.80, 0.64), Color(0.72, 0.60, 0.34), Color(0.52, 0.14, 0.11)][(bt + sh) % 3], 0.8), at + Vector3(0.0, bh * 0.24, 0.0), Vector3.ZERO, null, 20)
	light(Vector3(bar_x, 230.0, back_z + 60.0), Color(1.0, 0.70, 0.40), 1.6, 300.0)
	for st in 4:
		var stx: float = bar_x - 200.0 + float(st) * 130.0
		cyl(3.0, 3.0, 80.0, brass, Vector3(stx, 40.0, back_z + 200.0), Vector3.ZERO, null, 10)
		cyl(20.0, 22.0, 8.0, leather, Vector3(stx, 84.0, back_z + 200.0), Vector3.ZERO, null, 20)
		var ring: TorusMesh = TorusMesh.new()
		ring.inner_radius = 12.0
		ring.outer_radius = 14.0
		put(ring, brass, Vector3(stx, 30.0, back_z + 200.0))
	# the neon over the bar: the word in a glowing tube, a second color round it
	var neon: Label3D = label("BILLIARDS", 56.0, Color(1.0, 0.55, 0.30), Vector3(bar_x + 60.0, 540.0, back_z + 8.0))
	neon.outline_size = 14
	neon.outline_modulate = Color(1.0, 0.25, 0.10, 0.7)
	var neon2: Label3D = label("~ cold beer ~", 28.0, Color(0.55, 0.85, 1.0), Vector3(bar_x + 60.0, 492.0, back_z + 8.0))
	neon2.outline_size = 10
	neon2.outline_modulate = Color(0.20, 0.55, 1.0, 0.6)
	light(Vector3(bar_x + 60.0, 520.0, back_z + 60.0), Color(1.0, 0.50, 0.30), 1.2, 320.0)
	# a high round table at the left with two stools, two glasses of beer
	var ht: Vector3 = Vector3(-660.0, 0.0, -420.0)
	cyl(52.0, 52.0, 6.0, wood, ht + Vector3(0.0, 108.0, 0.0), Vector3.ZERO, null, 32)
	cyl(4.0, 4.0, 104.0, brass, ht + Vector3(0.0, 54.0, 0.0), Vector3.ZERO, null, 12)
	cyl(30.0, 34.0, 4.0, brass, ht + Vector3(0.0, 2.0, 0.0), Vector3.ZERO, null, 24)
	for gl in 2:
		var gp: Vector3 = ht + Vector3(-16.0 + float(gl) * 30.0, 111.0, 8.0 - float(gl) * 14.0)
		cyl(8.0, 7.0, 26.0, mat(Color(0.95, 0.70, 0.25, 0.75), 0.05, 0.1), gp + Vector3(0.0, 13.0, 0.0), Vector3.ZERO, null, 16)
		cyl(8.2, 8.2, 5.0, mat(Color(0.98, 0.96, 0.90), 0.8), gp + Vector3(0.0, 28.0, 0.0), Vector3.ZERO, null, 16)
	for sk in [-1.0, 1.0]:
		var sp: Vector3 = ht + Vector3(sk * 80.0, 0.0, 30.0)
		cyl(3.0, 3.0, 76.0, brass, sp + Vector3(0.0, 38.0, 0.0), Vector3.ZERO, null, 10)
		cyl(19.0, 21.0, 8.0, leather, sp + Vector3(0.0, 80.0, 0.0), Vector3.ZERO, null, 20)
	# a floor cue stand at the right, its cues leaning in it
	var cs: Vector3 = Vector3(640.0, 0.0, -360.0)
	box(Vector3(90.0, 10.0, 40.0), wood, cs + Vector3(0.0, 5.0, 0.0))
	box(Vector3(90.0, 8.0, 14.0), wood, cs + Vector3(0.0, 120.0, -10.0))
	for cq in 5:
		var cue: MeshInstance3D = cyl(2.6, 5.0, 300.0, mat(Color.WHITE, 0.3, 0.0, tex_wood(64, Color(0.70, 0.48, 0.26), cq + 9)), cs + Vector3(-34.0 + float(cq) * 17.0, 150.0, -14.0), Vector3(-6.0, 0.0, 0.0), null, 12)
		cue.scale = Vector3.ONE
	# the JUKEBOX in the far left corner: an arched cabinet, its lit front with bubble tubes, chrome grille
	var jb: Vector3 = Vector3(-860.0, 0.0, back_z + 60.0)
	box(Vector3(110.0, 150.0, 60.0), wood, jb + Vector3(0.0, 75.0, 0.0))
	cyl(55.0, 55.0, 60.0, wood, jb + Vector3(0.0, 150.0, 0.0), Vector3(90.0, 0.0, 0.0), null, 32)
	box(Vector3(80.0, 60.0, 2.0), glow(Color(1.0, 0.62, 0.28)), jb + Vector3(0.0, 120.0, 31.0))
	for bb in [-1.0, 1.0]:
		cyl(5.0, 5.0, 140.0, glow(Color(0.40, 0.75, 1.0) if bb < 0.0 else Color(1.0, 0.40, 0.55)), jb + Vector3(bb * 46.0, 110.0, 31.0), Vector3.ZERO, null, 12)
	box(Vector3(70.0, 36.0, 2.0), mat(Color(0.80, 0.80, 0.82), 0.2, 0.9), jb + Vector3(0.0, 40.0, 31.0))
	light(jb + Vector3(0.0, 120.0, 80.0), Color(1.0, 0.60, 0.40), 1.0, 260.0)
	# A SECOND TABLE at the back left under its own lamp, two balls on it, a cue across
	var t2: Vector3 = Vector3(-760.0, 0.0, -1450.0)
	box(Vector3(260.0, 14.0, 460.0), mat(Color(0.06, 0.32, 0.18), 0.9), t2 + Vector3(0.0, TABLE_Y - 2.0, 0.0))
	box(Vector3(290.0, 20.0, 490.0), wood, t2 + Vector3(0.0, TABLE_Y - 14.0, 0.0))
	for l2x in [-1.0, 1.0]:
		for l2z in [-1.0, 1.0]:
			cyl(12.0, 9.0, TABLE_Y - 24.0, wood, t2 + Vector3(l2x * 120.0, (TABLE_Y - 24.0) * 0.5, l2z * 210.0), Vector3.ZERO, null, 12)
	sphere(12.0, mat(Color(0.95, 0.94, 0.88), 0.2), t2 + Vector3(30.0, TABLE_Y + 12.0, 60.0))
	sphere(12.0, mat(Color(0.85, 0.15, 0.12), 0.2), t2 + Vector3(-40.0, TABLE_Y + 12.0, -80.0))
	_shades(t2 + Vector3(0.0, 430.0, 110.0), 2, 200.0, 46.0, brass, 1060.0)
	spot(t2 + Vector3(0.0, 420.0, 0.0), t2 + Vector3(0.0, TABLE_Y, 0.0), Color(1.0, 0.90, 0.70), 3.0, 700.0, 40.0)
	# FRAMED PRINTS on the side walls, each under a little picture light
	for pw in 4:
		var side: float = -1.0 if pw % 2 == 0 else 1.0
		var pz: float = -500.0 - float(pw / 2) * 700.0
		var fr: Vector3 = Vector3(side * 1142.0, 330.0, pz)
		box(Vector3(6.0, 150.0, 200.0), brass, fr)
		box(Vector3(2.0, 130.0, 180.0), mat(Color.WHITE, 0.8, 0.0, _labels(64, [Color(0.20, 0.30, 0.40), Color(0.40, 0.22, 0.18)][pw % 2])), fr + Vector3(-side * 3.5, 0.0, 0.0))
		light(fr + Vector3(-side * 60.0, 110.0, 0.0), Color(1.0, 0.85, 0.62), 1.2, 240.0)
	# A WINDOW onto the street at night in the back wall's left: wet panes, the street's lamps and signs out of focus
	var wz: float = FAR_Z - 404.0
	var pane: QuadMesh = QuadMesh.new()
	pane.size = Vector2(300.0, 260.0)
	var pane_m: StandardMaterial3D = glow(Color.WHITE)
	pane_m.albedo_texture = _night_street(300, 260)
	put(pane, pane_m, Vector3(-560.0, 300.0, wz + 1.0))
	box(Vector3(330.0, 10.0, 30.0), wood, Vector3(-560.0, 156.0, wz + 14.0))
	box(Vector3(300.0, 6.0, 6.0), wood, Vector3(-560.0, 330.0, wz + 4.0))
	for wb in [[Vector3(316.0, 14.0, 10.0), Vector3(-560.0, 436.0, wz + 4.0)], [Vector3(316.0, 14.0, 10.0), Vector3(-560.0, 164.0, wz + 4.0)], [Vector3(12.0, 270.0, 10.0), Vector3(-716.0, 300.0, wz + 4.0)], [Vector3(12.0, 270.0, 10.0), Vector3(-404.0, 300.0, wz + 4.0)], [Vector3(8.0, 260.0, 8.0), Vector3(-560.0, 300.0, wz + 4.0)]]:
		box(wb[0], wood, wb[1])
	light(Vector3(-560.0, 300.0, wz + 120.0), Color(0.55, 0.66, 1.0), 0.7, 360.0)
	# sconces down the side walls, each a pool of warm light on the panelling
	for sw in [-1.0, 1.0]:
		for sz in [-200.0, -900.0, -1600.0]:
			var scp: Vector3 = Vector3(sw * 1140.0, 300.0, sz)
			cyl(10.0, 4.0, 18.0, brass, scp, Vector3(0.0, 0.0, 90.0 * sw), null, 12)
			sphere(9.0, glow(Color(1.0, 0.86, 0.60)), scp + Vector3(-sw * 14.0, 6.0, 0.0))
			light(scp + Vector3(-sw * 30.0, 10.0, 0.0), Color(1.0, 0.80, 0.55), 1.4, 260.0)

# A band round an upright axis: r0 at y0 down to r1 at y1, from angle a0 to a1 (0 is +x, a quarter turn is toward the viewer)
func _band(r0: float, r1: float, y0: float, y1: float, a0: float, a1: float) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 40
	for k in segs + 1:
		var a: float = lerpf(a0, a1, float(k) / float(segs))
		for v in 2:
			st.set_normal(Vector3(cos(a), 0.0, sin(a)))
			st.set_uv(Vector2(a * r0 / 60.0, float(v) * absf(y0 - y1) / 60.0))
			st.add_vertex(Vector3(cos(a) * (r0 if v == 0 else r1), y0 if v == 0 else y1, sin(a) * (r0 if v == 0 else r1)))
	for k2 in segs:
		for ix: int in [0, 1, 2, 2, 1, 3]:
			st.add_index(k2 * 2 + ix)
	return GATHER.commit(st)

# AN OAK PAIL: staves, each its own shade, two brass hoops, its rim's thickness, a dark inside with a few balls already in it
func _pail(brass: StandardMaterial3D) -> void:
	var staves: int = 18
	var foot_r: float = PAIL_R * 0.80
	for k in staves:
		var a0: float = TAU * float(k) / float(staves)
		var a1: float = TAU * (float(k) + 0.955) / float(staves)
		var oak: StandardMaterial3D = mat(Color.WHITE, 0.55, 0.0, tex_wood(64, Color(0.66, 0.43, 0.22).darkened(0.18 * h01(k * 7 + 3)), 30 + k))
		put(_band(PAIL_R, foot_r, PAIL_H, 0.0, a0, a1), oak, PAIL)
		put(_band(PAIL_R - 4.0, foot_r - 4.0, PAIL_H, 3.0, a0, a1), mat(Color(0.13, 0.075, 0.04), 0.9), PAIL)
		var rim: SurfaceTool = SurfaceTool.new()
		rim.begin(Mesh.PRIMITIVE_TRIANGLES)
		for vi: Vector2 in [Vector2(a0, 0.0), Vector2(a1, 0.0), Vector2(a1, 4.0), Vector2(a0, 0.0), Vector2(a1, 4.0), Vector2(a0, 4.0)]:
			rim.set_normal(Vector3.UP)
			rim.set_uv(Vector2(vi.x, vi.y / 20.0))
			rim.add_vertex(Vector3(cos(vi.x) * (PAIL_R - vi.y), PAIL_H, sin(vi.x) * (PAIL_R - vi.y)))
		put(GATHER.commit(rim), oak, PAIL)
	put(_band(foot_r, foot_r, 0.4, 0.0, 0.0, TAU), brass, PAIL)
	for hy: float in [0.22, 0.78]:
		var hr: float = lerpf(foot_r, PAIL_R, hy) + 0.9
		put(_band(hr + 0.4, hr - 0.2, PAIL_H * hy + 4.0, PAIL_H * hy - 4.0, 0.0, TAU), brass, PAIL)
	cyl(foot_r - 4.0, foot_r - 4.0, 2.0, mat(Color(0.07, 0.04, 0.025), 1.0), PAIL + Vector3(0.0, 2.0, 0.0), Vector3.ZERO, null, 32)
	# the pail's own shade on the rug
	for sk in 9:
		var shade: MeshInstance3D = cyl(PAIL_R * (0.84 + 0.05 * float(sk)), PAIL_R * (0.84 + 0.05 * float(sk)), 0.1, mat(Color(0.0, 0.0, 0.0, 0.10), 1.0), PAIL + Vector3(-3.0, 0.2 + 0.12 * float(sk), -4.0), Vector3.ZERO, null, 40)
		shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	light(PAIL + Vector3(-30.0, 62.0, 96.0), Color(1.0, 0.82, 0.58), 0.55, 125.0)

# One half of the near rail, its inner end cut round by the pocket, which goes right through.
func _rail_half(side: float, m: StandardMaterial3D) -> void:
	var a_out: float = asin((RAIL_OUT_Z - POCKET.z) / HOLE_R)
	var a_in: float = asin((RAIL_IN_Z - POCKET.z) / HOLE_R)
	var outline: PackedVector2Array = PackedVector2Array([Vector2(side * 356.0, RAIL_IN_Z), Vector2(side * 356.0, RAIL_OUT_Z)])
	for k in 17:
		var a: float = lerpf(a_out, a_in, float(k) / 16.0)
		outline.append(Vector2(side * cos(a) * HOLE_R, POCKET.z + sin(a) * HOLE_R))
	_slab(outline, TABLE_Y - 7.0, TABLE_Y + 15.0, m, 180.0, true, Vector2(-356.0, RAIL_IN_Z), Vector2(712.0, 56.0))

# A SLAB with a round bite out of one long edge (the pocket): its top and bottom faces triangulated from the outline,
# its outer walls and the bite's curved wall; `bite_far` takes the bite out of its z1 (far from the viewer: the felt's
# near edge) side, else out of its z0 side (the rail's inner edge). uv_per: the top's texture repeat in units (0: one
# texture over the whole top). grain_x: the wood's grain along x
func _notched_slab(x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, bite_far: bool, m: StandardMaterial3D, uv_per: float, grain_x: bool = false) -> void:
	var ze: float = z1 if bite_far else z0
	var dz: float = ze - POCKET.z
	var dx: float = sqrt(maxf(0.0, HOLE_R * HOLE_R - dz * dz))
	var outline: PackedVector2Array = PackedVector2Array()
	var arc: Array = []
	var a_r: float = atan2(dz, dx)
	var a_l: float = atan2(dz, -dx)
	if bite_far:
		# the felt: round the near edge, the bite reaching back into it (through -z)
		if a_l > 0.0:
			a_l -= TAU
		for k in 25:
			arc.append(Vector2(POCKET.x, POCKET.z) + Vector2(cos(lerpf(a_r, a_l, float(k) / 24.0)), sin(lerpf(a_r, a_l, float(k) / 24.0))) * HOLE_R)
		outline.append_array(PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1)]))
		outline.append_array(PackedVector2Array(arc))
		outline.append(Vector2(x0, z1))
	else:
		if a_l < a_r:
			a_l += TAU
		for k2 in 25:
			arc.append(Vector2(POCKET.x, POCKET.z) + Vector2(cos(lerpf(a_l, a_r, float(k2) / 24.0)), sin(lerpf(a_l, a_r, float(k2) / 24.0))) * HOLE_R)
		outline.append(Vector2(x0, z0))
		outline.append_array(PackedVector2Array(arc))
		outline.append_array(PackedVector2Array([Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]))
	_slab(outline, y0, y1, m, uv_per, grain_x, Vector2(x0, z0), Vector2(x1 - x0, z1 - z0))

# Any flat outline (x, z) made a slab from y0 to y1.
func _slab(outline: PackedVector2Array, y0: float, y1: float, m: StandardMaterial3D, uv_per: float, grain_x: bool, at: Vector2, span: Vector2) -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var idx: PackedInt32Array = Geometry2D.triangulate_polygon(outline)
	for face in 2:
		var fy: float = y1 if face == 0 else y0
		for i in idx:
			var o: Vector2 = outline[i]
			st.set_normal(Vector3.UP if face == 0 else Vector3.DOWN)
			var uv: Vector2 = (o - at) / (Vector2(uv_per, uv_per) if uv_per > 0.0 else span)
			st.set_uv(Vector2(uv.y, uv.x) if not grain_x else uv)
			st.add_vertex(Vector3(o.x, fy, o.y))
	# the walls: every outline edge, its normal pointing out of the slab (into the hole on the bite)
	var ccw: bool = _signed_area(outline) > 0.0
	for e in outline.size():
		var a: Vector2 = outline[e]
		var b: Vector2 = outline[(e + 1) % outline.size()]
		var dir: Vector2 = (b - a).normalized()
		var n2: Vector2 = Vector2(dir.y, -dir.x) if ccw else Vector2(-dir.y, dir.x)
		var run: float = a.distance_to(b)
		var quad: Array = [Vector3(a.x, y1, a.y), Vector3(b.x, y1, b.y), Vector3(b.x, y0, b.y), Vector3(a.x, y0, a.y)]
		var quv: Array = [Vector2(0.0, 0.0), Vector2(run / 120.0, 0.0), Vector2(run / 120.0, (y1 - y0) / 120.0), Vector2(0.0, (y1 - y0) / 120.0)]
		for vi in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3(n2.x, 0.0, n2.y))
			st.set_uv(quv[vi])
			st.add_vertex(quad[vi])
	var mm: StandardMaterial3D = m.duplicate()
	mm.cull_mode = BaseMaterial3D.CULL_DISABLED
	put(st.commit(), mm, Vector3.ZERO)

func _signed_area(poly: PackedVector2Array) -> float:
	var area: float = 0.0
	for i in poly.size():
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		area += a.x * b.y - b.x * a.y
	return area * 0.5

# --- live: the pair of balls rolling up the felt into the pocket ---------------------------------------------------

# WHAT STANDS IN FRONT OF A BALL GOING DOWN: the balls and the net are 2-D over the baked table ("they fall into the table wood",
# the author), so the pocket's near side -- the iron and the collar -- and the pail's front are drawn again from the baked picture OVER them
# between two lines of as many points, the upper and the lower, in strips
func _cover(on: CanvasItem, upper: PackedVector2Array, lower: PackedVector2Array) -> void:
	var off: Vector2 = Vector2(0.0, _cy3 - BAKE_CY)
	var ts: Vector2 = _bg_tex.get_size()
	var pts: PackedVector2Array = upper + lower
	var uvs: PackedVector2Array = PackedVector2Array()
	for p in pts:
		uvs.append((p - off) / ts)
	var idx: PackedInt32Array = PackedInt32Array()
	var n: int = upper.size()
	for k in n - 1:
		idx.append_array(PackedInt32Array([k, k + 1, n + k, n + k, k + 1, n + k + 1]))
	RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), idx, pts, PackedColorArray([Color.WHITE]), uvs, PackedInt32Array(), PackedFloat32Array(), _bg_tex.get_rid())

# half a circle lying level, its near side (or its far one), from left to right on the screen
func _half(c: Vector3, r: float, near: float = 1.0) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for k in 33:
		var a: float = lerpf(PI, 0.0, float(k) / 32.0)
		pts.append(screen_of(c + Vector3(cos(a) * r, 0.0, sin(a) * r * near)))
	return pts

func _covers() -> void:
	if _bg_tex == null or _cam3 == null or _bottom3 < 0.0 or _vpc.size.x < 20.0:
		return            # not laid out yet: every point falls in one place
	var mid: Vector3 = Vector3(POCKET.x, 0.0, POCKET.z)
	_cover(cv, _half(mid + Vector3(0.0, TABLE_Y + 16.2, 0.0), HOLE_R), _half(mid + Vector3(0.0, COLLAR_Y, 0.0), HOLE_R + 2.0))
	# (and the rug before it: a ball is hidden once it is under the rim, and lower than the pail's foot by then)
	_cover(cv, _half(PAIL + Vector3(0.0, PAIL_H, 0.0), PAIL_R - 4.0), _half(PAIL - Vector3(0.0, 36.0, 0.0), PAIL_R))

func _setup() -> void:
	super._setup()
	if bake_mode:
		return
	_net.long_r = 2.05
	_net.gone = 2.0
	_net_layer = Control.new()
	_net_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_net_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_net_layer.draw.connect(_draw_net)
	_net.sway = 0.35
	_net.into_shade = true
	_net.hemp = Color(0.86, 0.73, 0.52)                      # hemp in a warm room (white, it was a basketball hoop's)
	_net.ball_tint = Color(0.94, 0.90, 0.83)
	add_child(_net_layer)

# the net, hanging from the collar's foot, its size there by the camera's own scale
func _draw_net() -> void:
	if _cam3 == null:
		return
	var top: Vector3 = Vector3(POCKET.x, COLLAR_Y, POCKET.z)
	var r: float = screen_of(top + Vector3(NET_R, 0.0, 0.0)).x - screen_of(top).x
	_net.cord = maxf(0.9, r * 0.026)
	_net.draw(_net_layer, screen_of(top), r)
	# a ball still up in the collar is behind its front: the hole's picture again, over it
	if _bg_tex != null and _vpc.size.x > 20.0:
		var mouth: Vector3 = Vector3(POCKET.x, TABLE_Y + 16.2, POCKET.z)
		_cover(_net_layer, _half(mouth, HOLE_R, -1.0), _half(mouth, HOLE_R))

func _tick(delta: float) -> void:
	super._tick(delta)
	if bake_mode or _cam3 == null:
		return
	var full: Vector2 = Vector2(MainGlobals.full_screen_size)
	if full.x <= 0.0:
		return            # no screen size yet: balls made now would have zero-sized labels
	_net.tick(minf(delta, 0.05))
	_net_layer.queue_redraw()
	var cycle: float = ROLL + DROP
	var n: int = int(t / cycle)
	var u: float = fmod(t, cycle)
	var ref_at: Vector3 = Vector3(0.0, TABLE_Y + BALL_R, POCKET.z - 120.0)
	var ref_px: float = screen_of(ref_at + Vector3(100.0, 0.0, 0.0)).distance_to(screen_of(ref_at))
	if n != _pair or _balls == null:
		_pair = n
		if _balls != null:
			_balls.queue_free()
		var pr: Array = PAIRS[n % PAIRS.size()]
		# the pair's picture at the near end: two balls of BALL_R and the gap, by the camera's own scale there
		_bsize = Vector2(ref_px * 1.15, ref_px * 1.15 * 0.48)
		_balls = BallArt.make(self, _bsize, pr[0], pr[1], 50 + n)
		add_child(_balls)
		if _top != null:
			move_child(_top, get_child_count() - 1)
	# THE ROLL, in perspective and in physics: struck at the far end, the pair travels the table losing speed
	# (constant friction), its size and place given by the 3-D camera, its labels turning by the distance rolled
	var p: float = clampf(u / ROLL, 0.0, 1.0)
	# losing speed but never stopping: it still rolls as it reaches the pocket and drops straight in (decelerating to a
	# stop at the lip, it paused there -- the author)
	var dist: float = p * (1.55 - 0.55 * p)
	var z: float = lerpf(FAR_Z + 125.0, POCKET.z - 50.0, dist)     # struck at the far end, rolling on to the lip
	var world: Vector3 = Vector3(sin(dist * 2.4) * 60.0 * (1.0 - dist), TABLE_Y + BALL_R, z)
	var here_px: float = screen_of(world + Vector3(100.0, 0.0, 0.0)).distance_to(screen_of(world))
	var sc: float = here_px / maxf(1.0, ref_px)
	var ctr: Vector2 = screen_of(world)
	_balls.modulate.a = clampf(u / 0.25, 0.0, 1.0)            # it is there by degrees, never in one frame
	# turned by just the distance it has rolled (BallArt.ROLLS); without that, its one label goes round as it did
	_balls.roll_angle = dist * 26.0
	var down: Vector3 = _cam3.global_position * 100.0 - world          # (the world stands at 1:100)
	_balls.lens = Vector2(down.x, down.z).length() / maxf(down.y, 1.0)
	_balls.roll_to((z - FAR_Z) / BALL_R, (POCKET.z - 260.0 - FAR_Z) / BALL_R)
	_balls.scale = Vector2(sc, sc)
	_balls.position = ctr - _bsize * 0.5 * sc
	if u >= ROLL and not _balls.has_meta("sinking"):
		_balls.set_meta("sinking", true)
		var pocket_px: Vector2 = screen_of(POCKET + Vector3(0.0, -BALL_R * 0.6, 0.0))   # its center goes down into the cup
		# (it goes down behind the pocket's near edge, and shows again in the net)
		var rim_px: float = screen_of(POCKET + Vector3(0.0, 16.0, HOLE_R)).y - pocket_px.y
		_balls.sink_into((pocket_px - _balls.position) / sc, 46.0 / sc, rim_px / sc)
		_net.catch_pair(_balls)

func _paint_top(_full: Vector2, _bottom: float) -> void:
	_covers()
	title("Pockets", "Send rolling balls into the right pocket", Color(0.98, 0.88, 0.60), Color(0.12, 0.06, 0.02), Color(1.0, 0.8, 0.4, 0.22))
