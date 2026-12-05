extends Node

# NIGHT WIRE (was Typit until 2026-12-05; the folder, the autoload TypitG and the save key stay `typit`).

var selected_level: int = 1
var show_instructions: bool = true
var key_size: int = 0                     # TypitLevelConfig.KEY_SIZES index: 0 Large, 1 Medium, 2 Small

# How many past sessions to use for per-key stats (0 = all sessions)
const KEY_STATS_SESSIONS: int = 50

var game: GenericGameUtil = GenericGameUtil.new("Night Wire", "typit", 0, 1, 0)

func num_levels() -> int:
	return TypitLevelConfig.LEVELS.size()

func num_key_sizes() -> int:
	return TypitLevelConfig.KEY_SIZES.size()

func key_size_cfg(i: int = -1) -> Dictionary:
	var k: int = key_size if i < 0 else i
	return TypitLevelConfig.KEY_SIZES[clampi(k, 0, TypitLevelConfig.KEY_SIZES.size() - 1)]

func key_size_names() -> Array:
	var out: Array = []
	for ks: Dictionary in TypitLevelConfig.KEY_SIZES:
		out.append(str(ks["name"]))
	return out

func init_globals() -> void:
	game.init_sizes()
	game.reset(true)

# User-specific file for per-key hit aggregates across sessions.
# v5: also stores actual offset-from-center sums (a*) so the stats graphic can show
# where you really tap, while dx/dy numbers stay spine-relative. Older data ignored.
# Night Wire's sessions carry "ks" (the keyboard size); the Keys tab reads only those.
func get_key_data_path() -> String:
	return "user://keydata_v5_" + MainGlobals.user_file_key + "_typit.gry"

func save_settings() -> void:
	game.save_settings([selected_level, int(show_instructions), key_size])

func load_settings() -> void:
	var settings: Array = game.read_settings()
	if settings.size() > 0:
		selected_level = int(settings[0])
	if settings.size() > 1:
		show_instructions = int(settings[1]) != 0
	if settings.size() > 2:
		key_size = clampi(int(settings[2]), 0, num_key_sizes() - 1)
	elif settings.size() > 0:
		# Typit's settings: its "level" was the key size (1-5). Keep the keys the player chose, start at level 1.
		var old: int = int(settings[0])
		key_size = 0 if old <= 2 else (1 if old == 3 else 2)
		selected_level = 1
	selected_level = clampi(selected_level, 1, num_levels())
