@tool
extends EditorPlugin
# After every WEB export -- from the editor or `--export-release "Web"` -- the exported pack is cut into a base and one
# pack per game by splitter.gd (see CLAUDE.md, "The web build"). Without it the web build is one pack of
# ~50 MB, every game's files downloaded before the chooser comes up.
# Every other export leaves out the files of the hidden games (hidden_games.gd).

var _exporter: EditorExportPlugin = null
var _hidden: EditorExportPlugin = null

func _enter_tree() -> void:
	_exporter = preload("res://addons/web_pack_split/split_export.gd").new()
	add_export_plugin(_exporter)
	_hidden = preload("res://addons/web_pack_split/hidden_games.gd").new()
	add_export_plugin(_hidden)

func _exit_tree() -> void:
	remove_export_plugin(_exporter)
	remove_export_plugin(_hidden)
	_exporter = null
	_hidden = null
