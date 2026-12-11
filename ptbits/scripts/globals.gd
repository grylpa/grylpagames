extends Node

# PtbitsG autoload. Owns the GenericGameUtil instance, settings, and the
# (swappable) ball texture used by the physics balls.

var starting_level_id: int = 1
# The display name is "Nudge"; the second argument is file_names_prefix, which names every
# scores/settings/ongoing-score file under user:// — it must stay "ptbits" through any rename.
var game: GenericGameUtil = GenericGameUtil.new("Nudge", "ptbits", 0, 1, 0)

# --- Ball texture -----------------------------------------------------------
# The ball is drawn with a texture so an artist can swap it later. A texture is
# square/rect by nature, so the alpha channel masks it into a circle and the
# physics body uses a CircleShape2D (see level.gd). To replace with real art,
# drop a square PNG at res://ptbits/art/ball.png and return preload() below.
var _ball_tex: Texture2D = null

func ball_texture() -> Texture2D:
	if _ball_tex == null:
		_ball_tex = _make_ball_texture(96)
	return _ball_tex

func _make_ball_texture(d: int) -> Texture2D:
	# A GLASS MARBLE (2026-12-11, the poster's marbles): white, so a per-ball modulate tints it. Glass is not lit like a
	# solid ball: it is darker at its rim (the light crosses more glass there), the light coming in at the upper left
	# is gathered by the sphere into a bright crescent at the LOWER RIGHT inside it (a caustic), and a twisted vane of
	# brighter glass runs through its middle, as in a cat's-eye marble. The glints are the sheen's (untinted).
	var img: Image = Image.create(d, d, false, Image.FORMAT_RGBA8)
	var c: float = (d - 1) * 0.5
	var rad: float = c - 1.0
	for y in d:
		for x in d:
			var off: Vector2 = Vector2(float(x) - c, float(y) - c)
			var dist: float = off.length()
			var a: float = clampf(rad - dist + 1.0, 0.0, 1.0)  # 1px anti-aliased edge
			if a <= 0.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var n: Vector2 = off / rad
			var rr: float = n.length()
			# the body: clear in the middle, deepening toward the rim
			var v: float = 0.90 - 0.32 * pow(rr, 3.0)
			# the light from the upper left, faintly
			v += 0.10 * clampf(1.0 - (n - Vector2(-0.4, -0.45)).length(), 0.0, 1.0)
			# the caustic: a soft bright crescent inside the lower right
			var cau: float = clampf(1.0 - (n - Vector2(0.34, 0.40)).length() / 0.42, 0.0, 1.0)
			v += 0.40 * cau * cau
			# the vane: a twisted ribbon of brighter glass through the middle
			var along: float = n.x * 0.8 + n.y * 0.6
			var across: float = -n.x * 0.6 + n.y * 0.8 - 0.22 * sin(along * 3.2)
			var vane: float = clampf(1.0 - absf(across) / 0.12, 0.0, 1.0) * (1.0 - rr * 0.7)
			v = lerpf(v, 1.0, vane * 0.55)
			img.set_pixel(x, y, Color(clampf(v, 0.0, 1.0), clampf(v, 0.0, 1.0), clampf(v, 0.0, 1.0), a))
	return ImageTexture.create_from_image(img)

# Highlight and rim light, kept OUT of the base texture and drawn over it untinted. They have to be
# white, and `modulate` multiplies — white times a saturated red is red, so a specular baked into
# the tinted texture is not a specular at all, just a paler patch of the ball's own color.
var _sheen_tex: Texture2D = null

func ball_sheen_texture() -> Texture2D:
	if _sheen_tex == null:
		_sheen_tex = _make_sheen_texture(96)
	return _sheen_tex

func _make_sheen_texture(d: int) -> Texture2D:
	# The marble's glints, white: the funnel's light as a small sharp window at the upper left (glass gives a crisp
	# highlight, not a broad one), a second faint one at the lower right where it leaves the glass, and a thin bright rim
	# round the lit edge.
	var img: Image = Image.create(d, d, false, Image.FORMAT_RGBA8)
	var c: float = (d - 1) * 0.5
	var rad: float = c - 1.0
	for y in d:
		for x in d:
			var off: Vector2 = Vector2(float(x) - c, float(y) - c)
			var dist: float = off.length()
			var edge_a: float = clampf(rad - dist + 1.0, 0.0, 1.0)
			if edge_a <= 0.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var nrm: Vector2 = off / rad
			# the window: a rounded square, tipped, sharp-edged
			# (curved with the sphere: it bows round the ball's center, brightest at its middle, soft at its ends)
			var q: Vector2 = (nrm - Vector2(-0.34, -0.38)).rotated(0.72)
			q.y += 0.9 * q.x * q.x
			var box: float = pow(pow(absf(q.x) / 0.15, 4.0) + pow(absf(q.y) / 0.075, 4.0), 0.25)
			var win: float = clampf((1.0 - box) * 3.0, 0.0, 1.0) * (0.95 - 1.6 * absf(q.x))
			win += 0.22 * clampf(1.0 - (nrm - Vector2(-0.30, -0.34)).length() / 0.42, 0.0, 1.0)
			var spec2: float = clampf(1.0 - (nrm - Vector2(0.42, 0.46)).length() / 0.10, 0.0, 1.0) * 0.45
			var near_edge: float = clampf(1.0 - (rad - dist) / (rad * 0.10), 0.0, 1.0)
			var facing: float = clampf(nrm.normalized().dot(Vector2(-0.6, -0.8)), 0.0, 1.0)
			var rim: float = near_edge * facing * 0.55
			img.set_pixel(x, y, Color(1, 1, 1, clampf(win + spec2 + rim, 0.0, 1.0) * edge_a))
	return ImageTexture.create_from_image(img)

# One soft radial falloff, tinted at the draw site. Used for the inlet light, the halo around each
# basket, a ball's colored glow and the flash when a bumper is struck.
var _glow_tex: Texture2D = null

func glow_texture() -> Texture2D:
	if _glow_tex == null:
		_glow_tex = _make_glow_texture(128)
	return _glow_tex

func _make_glow_texture(d: int) -> Texture2D:
	var img: Image = Image.create(d, d, false, Image.FORMAT_RGBA8)
	var c: float = (d - 1) * 0.5
	for y in d:
		for x in d:
			var t: float = clampf(1.0 - Vector2(float(x) - c, float(y) - c).length() / c, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, t * t * t))
	return ImageTexture.create_from_image(img)

# --- App integration --------------------------------------------------------

func init_globals() -> void:
	game.init_sizes()
	game.reset(true)

func save_settings() -> void:
	game.save_settings([starting_level_id])

func load_settings() -> void:
	var settings: Array = game.read_settings()
	if settings.size() > 0:
		starting_level_id = settings[0]
