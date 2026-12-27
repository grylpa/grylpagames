extends RefCounted
# THE CARD'S TWO FACES, BAKED ONCE (2026-12-11; the author: "make the cards look like the poster's cards"). The poster's
# cards are glazed memory tiles (menu_card.gd); the game's are the same tiles: the FACE warm white glaze with the number
# in white inside a colored disc ringed with dots, the BACK a pastel of its own with soft white arcs from a corner and a
# flower at its heart, a glaze highlight over both and a fine speckle in the glaze (a fired tile, never a flat fill).
#
# ONE DIFFERENCE, ON PURPOSE: on the poster each number's disc wears its own back's color. Here every face's disc is the
# same ink blue -- with a face colored like its back the player could learn "blue is 3" and never follow the cards. The
# backs differ (as the old nine patterned backs did): nine pastels, each with its own petal count and corner for the arcs,
# so they are told apart without color too.
#
# Each picture is drawn once into an off-screen viewport at BAKE times the card's size, read back, given mipmaps (a card
# is shown at 0.6-1.6x of that on different screens) and kept for the run. Until the read-back the viewport's own
# texture stands in.

const S: float = 80.0                 # the card's side, in level units
const RADIUS: float = 15.0
const BAKE: float = 3.0
const INK: Color = Color(0.17, 0.33, 0.58)
const HUES: Array = [Color(0.95, 0.52, 0.45), Color(0.30, 0.66, 0.70), Color(0.96, 0.74, 0.30), Color(0.62, 0.46, 0.78),
	Color(0.52, 0.74, 0.46), Color(0.44, 0.62, 0.92), Color(0.94, 0.56, 0.70), Color(0.80, 0.58, 0.40), Color(0.52, 0.58, 0.68)]

static var _tex: Dictionary = {}       # "f<n>" / "b<i>" -> Texture2D
static var _holder: Node = null

static func rounded(r: Rect2, rad: float, steps: int = 6) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var corners: Array = [Vector2(r.end.x - rad, r.position.y + rad), Vector2(r.end.x - rad, r.end.y - rad),
		Vector2(r.position.x + rad, r.end.y - rad), Vector2(r.position.x + rad, r.position.y + rad)]
	for c in 4:
		for k in steps:
			var a: float = -PI * 0.5 + PI * 0.5 * float(c) + PI * 0.5 * float(k) / float(steps - 1)
			pts.append(corners[c] + Vector2(cos(a), sin(a)) * rad)
	return pts

static func face(number: int) -> Texture2D:
	return _picture("f%d" % number)

static func back(idx: int) -> Texture2D:
	return _picture("b%d" % (idx % HUES.size()))

# Bakes every picture a round can need (faces 1-9, the nine backs), so none is made in the middle of play.
static func prepare(host: Node) -> void:
	for n in range(1, 10):
		_picture("f%d" % n, host)
	for i in HUES.size():
		_picture("b%d" % i, host)

static func _picture(key: String, host: Node = null) -> Texture2D:
	if _tex.has(key):
		return _tex[key]
	if _holder == null or not is_instance_valid(_holder):
		_holder = Node.new()
		_holder.name = "CardArtBakes"
		var root: Node = host.get_tree().root if host != null else (Engine.get_main_loop() as SceneTree).root
		root.add_child.call_deferred(_holder)
	var px: int = int(S * BAKE)
	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(px, px)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var painter: Node2D = Node2D.new()
	painter.position = Vector2(px, px) * 0.5
	painter.scale = Vector2.ONE * BAKE
	var is_face: bool = key.begins_with("f")
	var arg: int = int(key.substr(1))
	painter.draw.connect(func() -> void:
		if is_face:
			_draw_face(painter, arg)
		else:
			_draw_back(painter, arg))
	vp.add_child(painter)
	_holder.add_child.call_deferred(vp)
	_tex[key] = vp.get_texture()
	_read_back(key, vp)
	return _tex[key]

static func _read_back(key: String, vp: SubViewport) -> void:
	await RenderingServer.frame_post_draw
	if not is_instance_valid(vp):
		return
	var img: Image = vp.get_texture().get_image()
	if img == null or img.is_empty():
		return                          # not drawn yet: the viewport's own texture goes on standing in
	img.generate_mipmaps()
	_tex[key] = ImageTexture.create_from_image(img)
	vp.queue_free()

# --- the drawing (in card units, centered on the origin) ---------------------------------------------------------------

static func _glaze(d: CanvasItem, top: PackedVector2Array, a: Color, b: Color) -> void:
	var r: Rect2 = Rect2(-S * 0.5, -S * 0.5, S, S)
	# the whole square filled first, so the picture is opaque to its edge: the card's own outline cuts the shape when it
	# is laid on the tile (an anti-aliased rim baked in would come out dark, the viewport storing it premultiplied)
	d.draw_rect(r.grow(2.0), b)
	var cols: PackedColorArray = PackedColorArray()
	for p in top:
		var u: float = clampf((p.x - r.position.x + p.y - r.position.y) / (S * 2.0), 0.0, 1.0)
		cols.append(a.lerp(b, u))
	d.draw_polygon(top, cols)

# a fine speckle in the glaze, the same on every card of a kind (seeded): a fired tile, not a flat fill
static func _speckle(d: CanvasItem, seed_i: int, dark: Color, light: Color) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_i
	var inner: float = S * 0.5 - 3.0
	for k in 150:
		var p: Vector2 = Vector2(rng.randf_range(-inner, inner), rng.randf_range(-inner, inner))
		var cut: float = RADIUS - 3.0
		var q: Vector2 = Vector2(maxf(absf(p.x) - (inner - cut), 0.0), maxf(absf(p.y) - (inner - cut), 0.0))
		if q.length() > cut:
			continue
		d.draw_circle(p, rng.randf_range(0.25, 0.6), dark if k % 3 != 0 else light)

# the glaze's shine: a broad soft sweep over the upper left and a small sharp catch-light
static func _shine(d: CanvasItem) -> void:
	var r: Rect2 = Rect2(-S * 0.5, -S * 0.5, S, S)
	for k in 6:
		var w: float = 34.0 - float(k) * 4.0
		d.draw_colored_polygon(PackedVector2Array([r.position + Vector2(8, 5), r.position + Vector2(8 + w, 5),
			r.position + Vector2(5, 8 + w), r.position + Vector2(5, 12)]), Color(1, 1, 1, 0.045))
	d.draw_circle(r.position + Vector2(15, 11), 2.2, Color(1, 1, 1, 0.55))
	# a faint lip just inside the rim: the glaze pooled at the edge
	var lip: PackedVector2Array = rounded(r.grow(-1.6), RADIUS - 1.6)
	lip.append(lip[0])
	d.draw_polyline(lip, Color(1, 1, 1, 0.22), 1.2, true)

static func _draw_face(d: CanvasItem, number: int) -> void:
	var r: Rect2 = Rect2(-S * 0.5, -S * 0.5, S, S)
	var top: PackedVector2Array = rounded(r, RADIUS)
	_glaze(d, top, Color(1.0, 0.99, 0.96), Color(0.94, 0.90, 0.82))
	_speckle(d, 17, Color(0.55, 0.45, 0.32, 0.16), Color(1, 1, 1, 0.5))
	# the disc, set a little into the glaze: its rim's shade below, then the disc, its own light at the upper left
	d.draw_circle(Vector2(0, 1.6), 27.5, INK.darkened(0.35))
	d.draw_circle(Vector2.ZERO, 27.0, INK)
	for k in 8:
		d.draw_circle(Vector2(-6, -7), 18.0 - float(k) * 2.0, Color(1, 1, 1, 0.025))
	d.draw_arc(Vector2.ZERO, 26.2, PI * 0.95, PI * 1.65, 18, Color(1, 1, 1, 0.22), 1.2, true)
	for k in 16:
		var a: float = TAU * float(k) / 16.0
		d.draw_circle(Vector2(cos(a), sin(a)) * 33.0, 1.7, Color(INK, 0.55))
	var font: Font = MainGlobals.get_text_font()
	var txt: String = str(number)
	var fs: int = 34
	var tw: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	d.draw_string(font, Vector2(-tw * 0.5 + 0.8, fs * 0.36 + 1.6), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0.1, 0.28))
	d.draw_string(font, Vector2(-tw * 0.5, fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1))
	_shine(d)

static func _draw_back(d: CanvasItem, idx: int) -> void:
	var r: Rect2 = Rect2(-S * 0.5, -S * 0.5, S, S)
	var hue: Color = HUES[idx]
	var top: PackedVector2Array = rounded(r, RADIUS)
	_glaze(d, top, hue.lightened(0.25), hue.darkened(0.06))
	_speckle(d, 40 + idx, Color(hue.darkened(0.45), 0.20), Color(1, 1, 1, 0.35))
	# soft white arcs sweeping in from one corner (each back its own corner)
	var corner: Vector2 = [Vector2(S, S), Vector2(0, S), Vector2(0, 0), Vector2(S, 0)][idx % 4]
	var start: float = [PI, PI * 1.5, 0.0, PI * 0.5][idx % 4]
	for k in 4:
		var rr: float = 20.0 + float(k) * 14.0
		d.draw_arc(r.position + corner, rr, start, start + PI * 0.5, 20, Color(1, 1, 1, 0.20 - 0.035 * float(k)), 4.5, true)
	# the flower: four, five or six petals by the back, each a soft-edged white with a shade toward the heart
	var petals: int = 4 + idx % 3
	for k in petals:
		var a: float = TAU * float(k) / float(petals) - PI * 0.5
		var c: Vector2 = Vector2(cos(a), sin(a)) * 10.0
		d.draw_circle(c + Vector2(0.6, 0.9), 8.2, Color(hue.darkened(0.4), 0.25))
		d.draw_circle(c, 8.0, Color(1, 1, 1, 0.9))
		d.draw_circle(c * 0.55, 4.0, Color(hue.lightened(0.5), 0.5))
	d.draw_circle(Vector2(0.4, 0.8), 6.4, Color(0.75, 0.52, 0.12, 0.6))
	d.draw_circle(Vector2.ZERO, 6.0, Color(1.0, 0.84, 0.38))
	d.draw_circle(Vector2(-1.6, -1.8), 2.2, Color(1, 1, 0.9, 0.7))
	_shine(d)
