extends RefCounted
# (loaded by path: `const PLAYERS = preload("res://scripts/players.gd")`)

# WHO PLAYS ON THIS DEVICE (2026-12-28). The app never asks for a name: it starts with one unnamed player, and the round button at the
# chooser's top left opens "Who's playing?" (players_screen.gd), where a family sharing a tablet adds, switches and renames players.
#
# A player is a KEY and a NAME. The key is in the names of all their files (MainGlobals.user_file_key) and NEVER CHANGES; the name is
# what is shown, in any alphabet, and renaming changes nothing else. Before, the key was made of the name and typing another name RENAMED
# THE FILES: a sister who typed hers took over her brother's scores.
#
# Switching also has to empty the games' memory: each game's {Game}G keeps the last player's level and options, and a new player, who has
# no settings to read, started where the last one was. So each game's plain values are copied before it is opened for the first time
# (`remember_game`) and put back at a switch (`forget_games`).

const FILE_NAME: String = "players.json"
const FIRST_KEY: String = "guest"          # the player every new device starts with
const MAX_NAME: int = 24

# where the files are: a probe looks into a folder of its own
static var base_dir: String = "user://"

static func look_in(dir: String) -> void:
	base_dir = dir

# every player, oldest first: [{"key", "name"}]; a name "" is a player who never gave one
static func all() -> Array:
	var list: Array = _read()
	if list.is_empty():
		list = _found()
	if _index(list, MainGlobals.user_file_key) < 0:
		list.append({"key": MainGlobals.user_file_key, "name": _name_from_key(MainGlobals.user_file_key)})
	return list

# what to call a player: their name, or "Player 1"
static func shown_name(key: String) -> String:
	var list: Array = all()
	var i: int = _index(list, key)
	if i < 0:
		return ""
	return _shown(list, i)

static func given_name(key: String) -> String:
	var list: Array = all()
	var i: int = _index(list, key)
	return "" if i < 0 else str(list[i]["name"])

static func _shown(list: Array, i: int) -> String:
	var n: String = str(list[i]["name"])
	return n if n != "" else "Player 1"

# a name as it is kept: no spaces round it, one between words
static func tidy(raw: String) -> String:
	var out: String = ""
	for ch: String in raw:
		if ch.unicode_at(0) < 32 or ch == " ":
			if out != "" and not out.ends_with(" "):
				out += " "
		else:
			out += ch
	return out.strip_edges().left(MAX_NAME).strip_edges()

# the key of the player called that, or ""
static func find(raw: String, except_key: String = "") -> String:
	var wanted: String = tidy(raw).to_lower()
	var list: Array = all()
	for i: int in list.size():
		if str(list[i]["key"]) != except_key and _shown(list, i).to_lower() == wanted:
			return str(list[i]["key"])
	return ""

# a new player; "" when the name is empty or taken. THE FIRST NAME GOES TO THE UNNAMED PLAYER WHO HAS PLAYED NOTHING, if there is one: whoever
# installs the app and adds their name is not left with an empty "Player 1" beside it. (One who has played stays: nobody can tell whose scores those are.)
static func add(raw: String) -> String:
	var n: String = tidy(raw)
	if n == "" or find(n) != "":
		return ""
	var list: Array = all()
	for p: Dictionary in list:
		if str(p["name"]) == "" and not has_played(str(p["key"])):
			p["name"] = n
			_write(list)
			return str(p["key"])
	var base: String = MainGlobals.sanitize_guest_name(n)
	if base == "":
		base = "player"                    # (a name in another alphabet)
	var key: String = "guest_" + base
	var k: int = 2
	while _index(list, key) >= 0 or FileAccess.file_exists(_settings_path(key)):
		key = "guest_%s_%d" % [base, k]
		k += 1
	list.append({"key": key, "name": n})
	_write(list)
	return key

static func rename(key: String, raw: String) -> bool:
	var n: String = tidy(raw)
	if n == "" or find(n, key) != "":
		return false
	var list: Array = all()
	var i: int = _index(list, key)
	if i < 0:
		return false
	list[i]["name"] = n
	_write(list)
	return true

# A player and EVERYTHING of theirs, for good (players_screen.gd asks first). Never the one now playing: another takes over before that.
# (`the_last`: the only player there is, and nobody will be playing: MainGlobals.start_over.)
# Their files are named one by one, by the games: "every file with this key in its name" would take guest_dan_2's with guest_dan's.
static func remove(key: String, the_last: bool = false) -> bool:
	var list: Array = all()
	var i: int = _index(list, key)
	if i < 0 or (key == MainGlobals.user_file_key and not the_last):
		return false
	list.remove_at(i)
	_write(list)
	for path: String in files_of(key):
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	return true

# every file a player can have (whether it is there or not)
static func files_of(key: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray([_settings_path(key)])
	for g: Array in MainCfg.games:
		for what: String in ["settings_v5", "scores_v6", "ongoing_score_v6", "uploaded_v5", "new_best_v1", "trials_v1", "keydata_v5"]:
			var path: String = "%s%s_%s_%s.gry" % [base_dir, what, key, g[0]]
			out.append(path)
			out.append(path + ".pre_nightwire")               # (put aside: stats_migration.gd)
		out.append("%s%s_saved_game_%s.json" % [base_dir, g[0], key])
	return out

# has a player played anything: a level finished, one left halfway, a game saved?
static func has_played(key: String) -> bool:
	if last_played(key) > 0:
		return true
	for g: Array in MainCfg.games:
		var half: String = "%songoing_score_v6_%s_%s.gry" % [base_dir, key, g[0]]
		if FileAccess.file_exists(half):
			var f: FileAccess = FileAccess.open(half, FileAccess.READ)
			var rec: Variant = f.get_var() if f != null and f.get_length() > 0 else null
			if rec is Dictionary and not (rec as Dictionary).is_empty():      # (an empty one is written as a game is opened)
				return true
		var saved: String = "%s%s_saved_game_%s.json" % [base_dir, g[0], key]
		if FileAccess.file_exists(saved) and not SaveManager.load_game(saved).is_empty():
			return true
	return false

# when a player last finished a level (0: never), by their score files' own dates
static func last_played(key: String) -> int:
	var latest: int = 0
	for g: Array in MainCfg.games:
		var path: String = "%sscores_v6_%s_%s.gry" % [base_dir, key, g[0]]
		if FileAccess.file_exists(path):
			latest = maxi(latest, int(FileAccess.get_modified_time(path)))
	return latest

# A game saved halfway (Taxi's station) was one file for the whole device: it goes to who was playing last. Once, as the app starts.
static func give_saved_games() -> void:
	for g: Array in MainCfg.games:
		var shared: String = "%s%s_saved_game.json" % [base_dir, g[0]]
		var own: String = "%s%s_saved_game_%s.json" % [base_dir, g[0], MainGlobals.user_file_key]
		if FileAccess.file_exists(shared) and not FileAccess.file_exists(own):
			DirAccess.rename_absolute(shared, own)

# --- the file ---------------------------------------------------------------------------------------

static func _index(list: Array, key: String) -> int:
	for i: int in list.size():
		if str(list[i]["key"]) == key:
			return i
	return -1

static func _settings_path(key: String) -> String:
	return "%ssettings_v5_%s_main.gry" % [base_dir, key]

static func _read() -> Array:
	var out: Array = []
	if not FileAccess.file_exists(base_dir + FILE_NAME):
		return out
	var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(base_dir + FILE_NAME))
	if got is Array:
		for e: Variant in got:
			if e is Dictionary and str((e as Dictionary).get("key", "")) != "" and _index(out, str(e["key"])) < 0:
				out.append({"key": str(e["key"]), "name": tidy(str((e as Dictionary).get("name", "")))})
	return out

static func _write(list: Array) -> void:
	var f: FileAccess = FileAccess.open(base_dir + FILE_NAME, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(list, "\t"))
		f.close()

# No list yet: the names given in earlier versions, by their files.
static func _found() -> Array:
	var out: Array = []
	var dir: DirAccess = DirAccess.open(base_dir)
	if dir == null:
		return out
	var names: PackedStringArray = dir.get_files()
	names.sort()
	for f: String in names:
		if not f.begins_with("settings_v5_guest") or not f.ends_with("_main.gry"):
			continue
		var key: String = f.trim_prefix("settings_v5_").trim_suffix("_main.gry")
		# the unnamed player of those versions was only a stop on the way to a name: listed if something was played
		if key == FIRST_KEY and key != MainGlobals.user_file_key and last_played(key) == 0:
			continue
		out.append({"key": key, "name": _name_from_key(key)})
	return out

# "guest_aunt_maya" -> "Aunt Maya"
static func _name_from_key(key: String) -> String:
	return key.trim_prefix("guest_").replace("_", " ").capitalize().left(MAX_NAME) if key.begins_with("guest_") else ""

# --- the games' memory -------------------------------------------------------------------------------

static var _fresh: Dictionary = {}         # folder -> [[object, {its variable: value}], ...]

# before a game is opened for the first time: what its globals hold, as they came
static func remember_game(folder: String) -> void:
	if folder == "" or _fresh.has(folder):
		return
	var kept: Array = []
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	for n: Node in root.get_children():
		var s: Script = n.get_script() as Script
		if s == null or s.resource_path != "res://%s/scripts/globals.gd" % folder:
			continue
		kept.append([n, _values(n)])
		for p: Dictionary in n.get_property_list():
			if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and n.get(p["name"]) is GenericGameUtil:
				kept.append([n.get(p["name"]), _values(n.get(p["name"]))])
	_fresh[folder] = kept

static func forget_games() -> void:
	for folder: String in _fresh:
		for pair: Array in _fresh[folder]:
			if not is_instance_valid(pair[0]):
				continue
			var vals: Dictionary = pair[1]
			for v: String in vals:
				(pair[0] as Object).set(v, _copy(vals[v]))

static func _values(o: Object) -> Dictionary:
	var out: Dictionary = {}
	for p: Dictionary in o.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE == 0:
			continue
		var v: Variant = o.get(p["name"])
		if typeof(v) in [TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID]:
			continue
		out[str(p["name"])] = _copy(v)
	return out

static func _copy(v: Variant) -> Variant:
	if v is Array:
		return (v as Array).duplicate(true)
	if v is Dictionary:
		return (v as Dictionary).duplicate(true)
	return v
