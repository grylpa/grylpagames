extends Node2D

# Draws everything behind the aliens: an alien night sky (gradient, a faint nebula, drifting stars,
# vignette), then the HALL -- the spaceport's deck, dark neutral plates with guide lights round its
# edge (deck.gdshader) -- and each gate: a steel queue ring with its lamps round a raised, lit boarding
# pad (gate.gdshader), plus a "GATE FULL" badge when an outer ring has no room. level.gd owns `areas` and calls
# queue_redraw() on state changes.
#
# ONLY WHAT MOVES IS DRAWN EACH FRAME (2026-12-24): the sky, the deck and the gates are drawn once (StillGround) and shown as
# one picture; the stars, the pads' breathing glow, a legal drop's ring and the badges are drawn live over it. (All of it was
# redrawn every frame, some 400 shapes.)
#
# THE HALL AND THE GATES ARE NEUTRAL (slate, silver, a white glow), never a hue. Color is one of the
# traits the player judges, and the old teal-green sky and green rings sat close to the green alien;
# a neutral ground lets all five colors stand out the same. Nothing back here is round except the
# gates themselves: every circle in this game means one.
#
# The sky is deliberately low-contrast and slow: the aliens are small, numerous and always moving,
# so anything back here that draws the eye competes with the thing the player must actually track.

var areas: Array = []                       # the level's area dictionaries (read-only here)
var field_rect: Rect2 = Rect2(0, 0, 10, 10)
var alien_radius: float = 33.0
var highlight_inner: int = -1               # area index whose inner ring is a legal drop target
var highlight_outer: int = -1               # area index whose outer ring is the drag origin

const PAD_GLOW: Color = Color(0.86, 0.89, 1.0)
const DECK_LOOK: Shader = preload("res://aliens/scripts/deck.gdshader")
const GATE_LOOK: Shader = preload("res://aliens/scripts/gate.gdshader")
const FULL_COL: Color = Color(1.0, 0.45, 0.35, 0.95)

# --- sky ---
const SKY_TOP: Color = Color(0.025, 0.028, 0.055)     # near-black overhead
const SKY_BOTTOM: Color = Color(0.070, 0.060, 0.120)  # deep indigo low down (it was teal-green)
const SKY_BANDS: int = 40
const STAR_COUNT: int = 70
const STAR_DRIFT: float = 3.0                         # px/sec — slow enough to never read as an alien
const VIGNETTE_STEPS: int = 10
const VIGNETTE_DEPTH: float = 0.26                    # fraction of the short side that is darkened

var _stars: Array = []          # [{p: Vector2 (0..1 normalized), r: float, a: float}]
var _drift: float = 0.0
var _clock: float = 0.0
var _nebula: ImageTexture = null
var _sky_size: Vector2 = Vector2(680, 748)

func _ready() -> void:
	_sky_size = Vector2(MainGlobals.full_screen_size)   # to the screen's foot, behind the button bar
	_build_stars()
	set_process(true)

# The sky spans the whole screen, so it has to follow a relayout.
func set_sky_size(sz: Vector2) -> void:
	if sz.x > 1.0 and sz.y > 1.0:
		_sky_size = sz

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_lay()
	_drift += delta * STAR_DRIFT
	_clock += delta
	queue_redraw()

# A fresh scatter each level. Determinism matters for the SIMULATION (so tests are repeatable and
# behavior is reproducible), but the sky is pure decoration — nothing reads it, nothing compares
# it between runs, so pinning it only threw away free variety.
func rebuild_sky() -> void:
	_build_stars()
	if _sky != null:
		_sky.queue_redraw()
	queue_redraw()

func _build_stars() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	_build_nebula(rng.randi())
	_stars.clear()
	for _i in STAR_COUNT:
		var big: bool = rng.randf() < 0.16
		_stars.append({
			"p": Vector2(rng.randf(), rng.randf()),
			"r": rng.randf_range(1.6, 2.6) if big else rng.randf_range(0.7, 1.3),
			"a": rng.randf_range(0.55, 0.95) if big else rng.randf_range(0.20, 0.55),
		})

# --- the still ground --------------------------------------------------------------------------------------------
var _sky: Node2D = null
var _hall: ColorRect = null
var _gates: Array = []
var _still: StillGround = null
var _laid: Array = []

# (re)build it whenever the layout has changed
func _lay() -> void:
	var key: Array = [field_rect, _sky_size, alien_radius]
	for ar: Dictionary in areas:
		key.append([Vector2(ar["center"]), float(ar["r_in"]), float(ar["r_out"]), float(ar["s_out"])])
	if key == _laid or field_rect.size.x < 50.0:
		return
	_laid = key
	if _sky == null:
		_sky = Node2D.new()
		_sky.show_behind_parent = true
		_sky.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_sky.draw.connect(_draw_sky.bind(_sky))
		add_child(_sky)
		_hall = ColorRect.new()
		_hall.show_behind_parent = true
		_hall.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var dm: ShaderMaterial = ShaderMaterial.new()
		dm.shader = DECK_LOOK
		_hall.material = dm
		add_child(_hall)
		_still = StillGround.attach(self)
	_sky.queue_redraw()
	_hall.position = field_rect.position
	_hall.size = field_rect.size
	var look: ShaderMaterial = _hall.material as ShaderMaterial
	look.set_shader_parameter("size", field_rect.size)
	# whole plates across
	look.set_shader_parameter("plate", field_rect.size.x / roundf(field_rect.size.x / maxf(110.0, alien_radius * 5.0)))
	for g: Node2D in _gates:
		g.queue_free()
	_gates.clear()
	for ar: Dictionary in areas:
		var gate: Node2D = Node2D.new()
		gate.show_behind_parent = true
		var reach: float = float(ar["r_out"]) + 24.0
		var gm: ShaderMaterial = ShaderMaterial.new()
		gm.shader = GATE_LOOK
		gm.set_shader_parameter("r_in", float(ar["r_in"]))
		gm.set_shader_parameter("r_out", float(ar["r_out"]))
		gm.set_shader_parameter("lane", float(ar["s_out"]))
		gm.set_shader_parameter("lane_w", alien_radius * 1.5)
		gate.material = gm
		gate.position = Vector2(ar["center"])
		gate.draw.connect(func() -> void: gate.draw_rect(Rect2(-reach, -reach, reach * 2.0, reach * 2.0), Color.WHITE))
		add_child(gate)
		_gates.append(gate)
	_still.bake([_sky, _hall] + _gates)


func _draw_sky(d: Node2D) -> void:
	var w: float = _sky_size.x
	var h: float = _sky_size.y
	# vertical gradient, as bands (cheap and invisible at this contrast)
	var band_h: float = h / float(SKY_BANDS)
	for i in SKY_BANDS:
		var t: float = float(i) / float(SKY_BANDS - 1)
		d.draw_rect(Rect2(0.0, float(i) * band_h, w, band_h + 1.0), SKY_TOP.lerp(SKY_BOTTOM, t), true)

	# a faint nebula: soft wisps of violet and blue, no edges, no discs
	if _nebula != null:
		d.draw_texture_rect(_nebula, Rect2(Vector2.ZERO, _sky_size), false)

	# NO planets, moons or any other large disc back here: every circle in this game MEANS
	# something (outer ring, inner ring), so a big circle in the background gets read as a target
	# area. Stars are fine — they are far too small to be confused with anything.

	# vignette: darken the edges so the eye settles on the center of the board
	var depth: float = minf(w, h) * VIGNETTE_DEPTH
	var step: float = depth / float(VIGNETTE_STEPS)
	for i in VIGNETTE_STEPS:
		var f: float = 1.0 - float(i) / float(VIGNETTE_STEPS)
		var a: float = 0.30 * f * f
		var o: float = float(i) * step
		d.draw_rect(Rect2(0.0, o, w, step), Color(0, 0, 0, a), true)
		d.draw_rect(Rect2(0.0, h - o - step, w, step), Color(0, 0, 0, a), true)
		d.draw_rect(Rect2(o, 0.0, step, h), Color(0, 0, 0, a), true)
		d.draw_rect(Rect2(w - o - step, 0.0, step, h), Color(0, 0, 0, a), true)


# stars, drifting slowly and wrapping; only where the sky shows round the hall
func _draw_stars() -> void:
	var w: float = _sky_size.x
	var h: float = _sky_size.y
	var hall: Rect2 = field_rect.grow(1.0)
	for st in _stars:
		var pn: Vector2 = st["p"]
		var at: Vector2 = Vector2(fposmod(pn.x * w + _drift * 0.35, w), fposmod(pn.y * h + _drift, h))
		if not hall.has_point(at):
			draw_circle(at, float(st["r"]), Color(0.86, 0.92, 1.0, float(st["a"])))


# The nebula: one small image of two noise fields (violet and blue wisps), stretched over the sky
# with linear filtering. Low alpha, so it is a tint in the dark and never a shape.
func _build_nebula(seed_val: int) -> void:
	var w: int = 48
	var h: int = 56
	var n1: FastNoiseLite = FastNoiseLite.new()
	n1.seed = seed_val
	n1.frequency = 0.05
	n1.fractal_octaves = 3
	var n2: FastNoiseLite = FastNoiseLite.new()
	n2.seed = seed_val + 7
	n2.frequency = 0.07
	n2.fractal_octaves = 3
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var a: float = smoothstep(0.05, 0.6, n1.get_noise_2d(float(x), float(y)))
			var b: float = smoothstep(0.10, 0.6, n2.get_noise_2d(float(x), float(y)))
			var col: Color = Color(0.45, 0.25, 0.70).lerp(Color(0.20, 0.35, 0.75), b / maxf(a + b, 0.001))
			col.a = clampf(a * 0.16 + b * 0.12, 0.0, 0.22)
			img.set_pixel(x, y, col)
	_nebula = ImageTexture.create_from_image(img)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

# A smooth radial falloff for the pad's glow: one texture, scaled, so there are no stepped rings.
static var _glow: ImageTexture = null

static func _glow_tex() -> Texture2D:
	if _glow == null:
		var n: int = 64
		var img: Image = Image.create(n, n, false, Image.FORMAT_RGBA8)
		var c: float = float(n) * 0.5
		for y in n:
			for x in n:
				var d: float = Vector2(float(x) + 0.5 - c, float(y) + 0.5 - c).length() / c
				img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - d, 0.0, 1.0) ** 1.3))
		_glow = ImageTexture.create_from_image(img)
	return _glow

static var _font: Font = null

static func _badge_font() -> Font:
	if _font == null:
		var sf: SystemFont = SystemFont.new()
		sf.font_names = PackedStringArray(["Arial Black", "Open Sans Bold", "DejaVu Sans", "sans-serif"])
		sf.font_weight = 800
		_font = sf
	return _font

func _draw() -> void:
	_draw_stars()
	var breathe: float = 0.5 + 0.5 * sin(_clock * 1.6)
	for i in areas.size():
		var ar: Dictionary = areas[i]
		var c: Vector2 = Vector2(ar["center"])
		var r_in: float = float(ar["r_in"])
		var r_out: float = float(ar["r_out"])

		# Rings are NOT tinted by polarity. A deny gate is carried by the word NOT in the caption
		# and nothing else — see docs/design.md "Polarity has no color".

		# the pad's glow, breathing slowly
		draw_texture_rect(_glow_tex(), Rect2(c - Vector2(r_in, r_in), Vector2(r_in, r_in) * 2.0), false,
			Color(PAD_GLOW, 0.10 + 0.12 * breathe))
		if highlight_outer == i:
			draw_arc(c, r_out, 0.0, TAU, 72, Color(1.0, 0.95, 0.55, 0.85), 4.0, true)
		if highlight_inner == i:
			draw_arc(c, r_in - 3.4, 0.0, TAU, 64, Color(0.45, 1.0, 0.60, 1.0), 6.0, true)

		if int(ar.get("parked", 0)) >= int(ar.get("capacity", 99)):
			_draw_full_badge(c, r_out)

func _draw_full_badge(c: Vector2, r_out: float) -> void:
	var f: Font = _badge_font()
	var fs: int = maxi(12, int(alien_radius * 0.52))
	var txt: String = "GATE FULL"
	var ss: Vector2 = f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var pos: Vector2 = Vector2(c.x - ss.x * 0.5, c.y + r_out + ss.y * 0.95)
	draw_rect(Rect2(pos.x - 8.0, pos.y - ss.y * 0.82, ss.x + 16.0, ss.y * 1.12),
		Color(0.25, 0.05, 0.03, 0.72), true)
	draw_string(f, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, FULL_COL)
