@tool
extends EditorExportPlugin
# Leaves the files of the HIDDEN games (MainCfg.HIDDEN_GAMES, and a game whose row in MainCfg.games is commented out) out of every phone and
# desktop build (2026-12-26: 5 MB of sounds and pictures nobody could reach). Nothing in the project changes: a game taken off the list is
# whole again in the next export. (Their scripts stay, 0.3 MB: the engine's own script step comes before this one.) The Web build drops them when its pack is cut (splitter.gd), by the same rules.

const Splitter: GDScript = preload("res://addons/web_pack_split/splitter.gd")

var _out: Dictionary = {}
var _count: int = 0

func _get_name() -> String:
	return "HiddenGames"

func _export_begin(features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
	_out = {}
	_count = 0
	if features.has("web"):
		return
	_out = Splitter.new().hidden_files()
	if _out.is_empty():
		push_warning("Hidden games: nothing was left out of this build -- see the lines above")

func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	if _out.has(path.trim_prefix("res://")):
		_count += 1
		skip()

func _export_end() -> void:
	if not _out.is_empty():
		print("hidden games: %d files left out of this build" % _count)
	_out = {}
