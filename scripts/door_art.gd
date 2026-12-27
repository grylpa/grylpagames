class_name DoorArt
extends Node2D
const UNSEEN: GDScript = preload("res://scripts/unseen.gd")

# The look of the route games' DOORS: any Sprite2D showing a door_diag.png or door_open.png, and Detour's own (its door.gd makes these itself).
# EACH GAME HAS ITS OWN (2026-12-25; the author: "maybe we can improve the look of all road-based games? roads, doors ..."; until then one pale
# green bar served them all):
#   Valet     a red velvet rope between brass posts          Dispatch   a red and white road barrier with a lamp at each end
#   Detour    an oak beam bound in iron                      Air Tubes  a steel flap on a brass hub
# OPEN shows what the shut one hangs on -- the four posts, the hub -- so the door reads as the same thing with its bar taken away.
# RAY-MARCHED pictures (devtools/docks.gdshader style 10, make_dock_houses.py 10): a row a game; shut like a backslash, shut like a slash,
# open. They are lit from the screen's upper left and stand up the screen as all else on the board does, so a turned door is another
# picture, never a turned one.
# Hooked like DockArt: `MainGlobals` hands every Sprite2D entering the tree to `dress()`; the art is the sprite's CHILD, so the door's
# own rotation and visibility drive it, and the sprite's pixels are hidden. All doors of a board share one material and one picture.
const HOUSE: Shader = preload("res://scripts/dock_house.gdshader")
const PIC: Texture2D = preload("res://art/actors/gates.webp")
const LIGHT: Texture2D = preload("res://art/actors/gates_light.webp")
const VIEW: float = 64.0                 # a frame's side in board units; the door's middle is UP below the frame's
const UP: float = 4.0
const LAMP: Color = Color(0.45, 1.0, 0.55)
const CHANGE_S: float = 0.09             # one state eases into the next

const ROWS: Dictionary = {"guidem": 0, "deliverem": 1, "parkem": 2, "pneumo": 3}

# file name ending -> kind
const KINDS: Dictionary = {
	"res://art/door_diag.png": "gate", "res://art/door_open.png": "open",
	"res://parkem/art/door_diag.png": "gate", "res://parkem/art/door_open.png": "open",
	"res://taxi/art/door_diag.png": "gate", "res://taxi/art/door_open.png": "open",
}
static var _mats: Dictionary = {}

var kind: String = "gate"
var _row: int = 1
var _frame: int = -1
var _was: int = -1
var _t: float = 1.0
var _shown_ms: int = -1000            # when it was last on the screen

static func dress(spr: Sprite2D) -> void:
	if spr.texture == null or spr.has_node("DoorArt"):
		return
	var k: String = KINDS.get(spr.texture.resource_path, "")
	if k == "":
		return
	var art: DoorArt = DoorArt.new()
	art.name = "DoorArt"
	art.kind = k
	spr.self_modulate = Color(1, 1, 1, 0)
	UNSEEN.mute(spr)
	spr.add_child(art)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var dim: bool = false
	var n: Node = self
	while n != null:
		var f: String = n.scene_file_path.trim_prefix("res://").get_slice("/", 0) if n.scene_file_path != "" else ""
		if ROWS.has(f):
			_row = ROWS[f]
			match f:
				"guidem":
					dim = int(GuidemG.look) == GuidemLevelConfig.LOOK_NIGHT
				"deliverem":
					dim = int(DeliveremG.look) == DeliveremLevelConfig.LOOK_NIGHT
			break
		n = n.get_parent()
	if not _mats.has(dim):
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = HOUSE
		m.set_shader_parameter("light", LIGHT)
		m.set_shader_parameter("day", 0.62 if dim else 0.95)
		m.set_shader_parameter("glow", 1.0)
		m.set_shader_parameter("warm", 0.0)
		_mats[dim] = m
	material = _mats[dim]
	visibility_changed.connect(_came)


# A door is two sprites, the shut one and the open one, and the game shows one of them: the one that comes takes over from what the
# other showed until now, so a door opened by a tap fades to its posts (its bar used to vanish in one frame, 2026-12-26)
func _came() -> void:
	_t = 0.0
	_was = -1
	if not is_visible_in_tree() or get_parent() == null or get_parent().get_parent() == null:
		return
	for spr: Node in get_parent().get_parent().get_children():
		var other: DoorArt = spr.get_node_or_null("DoorArt") as DoorArt
		if other != null and other != self and Time.get_ticks_msec() - other._shown_ms < 120:
			_was = other._frame


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_shown_ms = Time.get_ticks_msec()
	var f: int = 2 if kind != "gate" else posmod(roundi(global_rotation / (PI * 0.5)), 2)
	if f != _frame:
		if _t >= 1.0:
			_was = _frame
		_frame = f
		_t = 0.0
		queue_redraw()
	if _t < 1.0:
		_t = minf(_t + delta / CHANGE_S, 1.0)
		queue_redraw()


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, -global_rotation)          # the frames are drawn turned
	if _t < 1.0 and _was >= 0:
		_put(_was, 1.0 - _t)
	_put(_frame, _t if kind == "gate" else 1.0)


func _put(f: int, a: float) -> void:
	if f < 0 or a <= 0.0:
		return
	var side: float = PIC.get_width() / 4.0
	draw_texture_rect_region(PIC, Rect2(-VIEW * 0.5, -VIEW * 0.5 - UP, VIEW, VIEW), Rect2(side * float(f), side * float(_row), side, side), Color(LAMP, a))
