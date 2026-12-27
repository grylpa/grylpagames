extends Control

# VISITORS OF THE CHOOSER (2026-12-26, the author: "some of our best characters transcend it in different angles from time to time without
# interfering with the button presses"). The games' characters cross the screen, each time by another way: the mother snake,
# Detour's monsters, the flying saucer, the small aliens, the ant with her leaf, the robot, the purple beetle after the blue ball (chooser_visit.gd
# is one such visit). **Only characters the author has picked** (from a numbered sheet of fifteen): ask before adding one.
# - THERE IS ALWAYS ONE ON THE SCREEN (the author: "start immediately and always have a visitor on screen"): the first comes in as the chooser
#   opens, the next while the last is still on its way out.
# - NOTHING HERE TAKES A TAP: whatever is under a visitor is pressed as if nobody were there.
# - Over the GRID they walk on the pictures; in the LIST, a night sky, they pass BEHIND the words (whose dark edge keeps them readable:
#   game_chooser.gd `_edge_words`).
# - A visitor's picture is loaded on a thread a little before it is due and given back when it has gone.

const VISIT: GDScript = preload("res://scripts/chooser_visit.gd")
const KINDS: Array[String] = ["snake", "monsters", "saucer", "aliens", "ant", "robot", "beetle"]
const READY: float = 5.0                               # the next one's pictures are asked for this long before the last is out of sight,
const OVERLAP: float = 2.2                             # and it comes in this long before

var over_pictures: bool = true                         # the grid; false: the list
var visits: Array[Control] = []                        # the newest last
var _next: String = ""                                 # who comes next, and the sheets they will wear
var _files: Array[String] = []
var _before: String = ""
var _bag: Array[String] = []                           # who has not come yet, in turn
var _pack: int = 0                                     # the web: 0 not asked for, 1 on its way, 2 it could not be had
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	name = "ChooserGuests"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	clip_contents = true


func _ready() -> void:
	_rng.randomize()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready() and not is_visible_in_tree():
		leave()


# all gone at once (the chooser was hidden, or its view changed); the first of the next ones comes in on the next frame
func leave() -> void:
	for v: Control in visits:
		v.queue_free()
	visits.clear()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or size.x < 10.0:
		return
	delta = minf(delta, 0.05)
	for v: Control in visits.duplicate():
		v.call("tick", delta)
		if v.get("done"):
			visits.erase(v)
			v.queue_free()
	var last: Control = null if visits.is_empty() else visits[-1]
	if _next == "" and (last == null or not last.call("in_sight", READY)):
		choose(_who())
	if _next != "" and (last == null or not last.call("in_sight", OVERLAP)) and _here():
		_send()


# in turn, shuffled: nobody twice before everybody has been
func _who() -> String:
	# on the web their pictures are a pack of their own, 4.2 MB: until it is here, the snake, who needs none, comes again
	if GamePacks.missing("visitors", _file("robot")):
		return "snake"
	if _bag.is_empty():
		_bag = KINDS.duplicate()
		for i: int in range(_bag.size() - 1, 0, -1):
			var j: int = _rng.randi_range(0, i)
			var x: String = _bag[i]
			_bag[i] = _bag[j]
			_bag[j] = x
		_bag.erase(_before)
	return _bag.pop_back()


func _get_pack() -> void:
	_pack = 1
	if not await GamePacks.fetch(self, "visitors", func(_f: float) -> void: pass):
		_pack = 2


func choose(who: String) -> void:
	_next = who
	_files = VISIT.sheets_for(who, _rng)
	for f: String in _files:
		ResourceLoader.load_threaded_request(_file(f))


static func _file(sheet: String) -> String:
	return "res://art/visitors/%s.webp" % sheet


func _here() -> bool:
	for f: String in _files:
		if ResourceLoader.load_threaded_get_status(_file(f)) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
	return true


func _send() -> void:
	var pics: Array[Texture2D] = []
	for f: String in _files:
		var pic: Texture2D = ResourceLoader.load_threaded_get(_file(f)) as Texture2D
		if pic == null:
			_next = "snake"
			_files = []
			return
		pics.append(pic)
	var v: Control = VISIT.new()
	v.size = size
	v.set("over_pictures", over_pictures)
	add_child(v)
	v.call("begin", _next, _files.duplicate(), pics, _rng.randi())
	visits.append(v)
	_before = _next
	_next = ""
	if _pack == 0 and GamePacks.missing("visitors", _file("robot")):
		_get_pack()                  # (while the snake is crossing)
