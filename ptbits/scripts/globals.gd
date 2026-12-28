extends Node

# PtbitsG autoload. Owns the GenericGameUtil instance, settings, and the
# glow used for light and shade on the board.

var starting_level_id: int = 1
# The display name is "Nudge"; the second argument is file_names_prefix, which names every
# scores/settings/ongoing-score file under user:// — it must stay "ptbits" through any rename.
var game: GenericGameUtil = GenericGameUtil.new("Nudge", "ptbits", 0, 1, 0)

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
