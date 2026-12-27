class_name DockArt
extends Node2D
const UNSEEN: GDScript = preload("res://scripts/unseen.gd")

# THE SENDERS AND RECEIVERS -- every dock and depot of the route games -- each game's a THING OF ITS OWN WORLD with a shape of its own
# (2026-12-25; the author, of small flat-roofed buildings: "still mostly very boring ... the only good ones are the garden's"):
# Valet's are striped hotel tents between clipped trees, Dispatch's and Headlights' nine little SHOPS, each with its giant goods on the roof
# (an ice cream, a cupcake, a teapot, a present, a sunflower, an apple, a goldfish, a doughnut, a duck: one a number) and its number on
# a big sign, their depot a post office, Air Tubes' globes of whirling light in brass cages, Detour's stone beasts' heads with
# glowing mouths, Lights Out's a tub heaped with glowing crystals (the mine) or a glazed basin between bushes (the garden), Taxi's
# a map pin on a lit ring. RAY-MARCHED pictures, a frame for each way the road leaves (devtools/docks.gdshader, make_dock_houses.py).
# They stand as tall as they like: a thing's height goes up the screen, over the road's end, and what drives in goes under it.
# What a dock must SAY it says as before:
#   - its COLOR, on the canvas, the horns, the glass, the crystals; and the light inside it is that color
#   - three ARROWS of lit glass in the ground before it (dock_arrows.gdshader), pointing the way things flow (into the board for a sender, out
#     of it for a receiver -- its node is turned half round). On an ACTIVE dock (a tinted sender/receiver) they light up one after
#     another; on an idle one they stand still and dim, so the live ones are the ones that move
#   - a NUMBER on its sign (the game's own Label), or whatever the game shows inside it (a bomb, an icon): then no arrows
#
# THE COLOR: one hue per dock -- the sprite's tint for a tinted image, the color the image had baked in otherwise (`TEXTURES`).
#
# HOW IT GETS THERE: nothing in the games calls this. `MainGlobals` watches nodes entering the tree and hands every Sprite2D whose
# texture is one of `TEXTURES` to `dress()`, which hides the sprite's pixels and adds this as its SIBLING, which then copies the
# sprite's visibility, place, z and tint every frame. So each game's code still drives its docks exactly as before, and a game added
# later with the same art is dressed too. A sibling, not a child: a child would inherit the sprite's tint and its scale (taxi draws its
# docks at 0.8). All docks of a kind on a board share one material and one picture and are drawn together.
const HOUSE: Shader = preload("res://scripts/dock_house.gdshader")
const ARROWS: Shader = preload("res://scripts/dock_arrows.gdshader")
const VIEW: float = 120.0                # a frame's side, in board units
const FRAME_UP: float = 12.0             # its middle is this far up the screen from the dock's
const SHOP_GROWN: float = 1.22          # the shops stand larger than the rest: the number on their sign wants room round it
const OVER: int = 50                     # drawn over whatever drives in; a game whose docks already are keeps its own order

# style -> [its pictures' name, how far toward the board and how far up the screen the place for a number or a bomb is, drawn OVER]
const STYLES: Dictionary = {
	"guidem": ["tent", 3.0, 10.0, false], "deliverem": ["shop", 4.0, -1.9, true], "delemfp": ["shop", 4.0, -1.9, true], "pneumo": ["globe", 1.0, 9.0, false],
	"parkem": ["beast", 3.0, 8.0, false], "lightsout": ["crystals", 5.0, 9.0, false], "garden": ["basin", 6.7, 2.4, false], "taxi": ["pin", 3.0, 22.0, true], "depot": ["post", 4.0, 0.0, true],
}
static var _white: Texture2D = null
static var _mats: Dictionary = {}
static var _pics: Dictionary = {}        # style -> its picture, held here: a texture only drawn is let go at once, and white is drawn

enum Kind { FLOW, NUMBER, DEPOT }

# texture -> [kind, baked hue (white = take the sprite's tint), animated when shown]
const TEXTURES: Dictionary = {
	"res://art/target-4x.png": [Kind.FLOW, Color(1.0, 0.58, 0.10), false],
	"res://art/target-no-arrow-4x.png": [Kind.NUMBER, Color(1.0, 0.58, 0.10), false],
	"res://art/receiver-w-circle-4x.png": [Kind.FLOW, Color.WHITE, true],
	"res://art/receiver-w-grad-4x.png": [Kind.FLOW, Color.WHITE, true],
	"res://art/receiver_torquise-4x.png": [Kind.FLOW, Color(0.13, 0.66, 0.60), true],
	"res://art/receiver_torquise-no-arrow-4x.png": [Kind.DEPOT, Color(0.13, 0.66, 0.60), false],
}

# Nodes their game turns half round (rot + PI): +x points OUT of the board for them, so the neck
# goes on -x while the chevrons still point +x (out: a receiver takes things in from the board).
const REVERSED_NAMES: Array = ["ReceiverImage", "DestinationImage"]

# What a game can show inside a dock: while any of it (or the number) is shown, the dock carries
# no chevrons -- an arrow under a bomb, say, was clutter (Lights Out; the author, 2026-10-28).
const CONTENT_NAMES: Array = ["TargetBomb", "TargetIcon", "GasStation"]

const LABEL_SIZE: int = 28

var kind: int = Kind.FLOW
var base_hue: Color = Color.WHITE
var animated: bool = false
var reversed: bool = false
var sprite: Sprite2D = null
var _label: Label = null
var _contents: Array = []      # things a game shows INSIDE the dock (a bomb, an icon, a gas station)
var _last_key: String = ""
var _style: String = "shop"
var _seat_at: Vector2 = Vector2(4.0, -1.9)
var _over: bool = false
var _way: Node2D = null                # the arrows on the ground before it
var _dim: bool = false                 # a night board
# A DOCK COMES AND GOES IN A FIFTH OF A SECOND (2026-12-26): the game switches an idle dock for a live one, or gives it another color, in one frame
const CHANGE_S: float = 0.2
var _seen: float = -1.0                # 0 gone .. 1 there; below 0: not placed yet (a new board's docks simply stand there)
var _tint: Color = Color.WHITE         # its color as it stands now


static func dress(spr: Sprite2D) -> void:
	if spr.texture == null or spr.has_meta("dock_art"):
		return
	var spec: Array = TEXTURES.get(spr.texture.resource_path, [])
	if spec.is_empty():
		return
	spr.set_meta("dock_art", true)
	_attach.call_deferred(spr, spec)


static func _attach(spr: Sprite2D, spec: Array) -> void:
	if not is_instance_valid(spr) or spr.get_parent() == null:
		return
	var art: DockArt = DockArt.new()
	art.name = String(spr.name) + "Art"
	art.kind = spec[0]
	art.base_hue = spec[1]
	art.animated = spec[2]
	art.sprite = spr
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art.reversed = String(spr.name) in REVERSED_NAMES
	spr.self_modulate = Color(1, 1, 1, 0)
	UNSEEN.mute(spr)
	var parent: Node = spr.get_parent()
	parent.add_child(art)
	parent.move_child(art, spr.get_index() + 1)
	# every dock with a number Label gets it fitted (Lights Out shows one on its live docks), and
	# notes what else the game can show inside it
	art._label = parent.get_node_or_null("TargetText") as Label
	if art._label != null:
		art._fit_label()
	for n: String in CONTENT_NAMES:
		var cn: CanvasItem = parent.get_node_or_null(n) as CanvasItem
		if cn != null:
			art._contents.append(cn)
	art._pick_style()
	art._follow()


# The number is the game's own Label, a sibling: it sat at the node's corner at font size 30 and
# spilled off its dock. Center it on the pad, size it to fit, ink it in a deep shade of the dock's hue.
func _fit_label() -> void:
	# taller than the digit: a box shorter than the font's line height pushes the digit down
	var box: Vector2 = Vector2(44.0, 48.0)
	_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_label.size = box
	_label.position = -box * 0.5
	_label.pivot_offset = box * 0.5
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# large, heavy, plain figures: thin ones of the display face in a small ring were "hard to read" (the author)
	_label.add_theme_font_override("font", MainGlobals.get_text_font())
	_label.add_theme_font_size_override("font_size", LABEL_SIZE)
	_label.add_theme_constant_override("outline_size", 3)


func _hue() -> Color:
	var t: Color = sprite.modulate
	return Color(base_hue.r * t.r, base_hue.g * t.g, base_hue.b * t.b, t.a)


# which game this dock stands in, by the scene it came with, and that game's look
func _pick_style() -> void:
	var folder: String = ""
	var n: Node = sprite
	while n != null and folder == "":
		if n.scene_file_path.begins_with("res://"):
			var f: String = n.scene_file_path.trim_prefix("res://").get_slice("/", 0)
			if STYLES.has(f):
				folder = f
		n = n.get_parent()
	var key: String = folder if folder != "" else ("guidem" if kind == Kind.FLOW else "deliverem")
	match folder:
		"lightsout":
			if int(LightsG.look) == LightsoutLevelConfig.LOOK_GARDEN:
				key = "garden"
			_dim = true
		"guidem":
			_dim = int(GuidemG.look) != GuidemLevelConfig.LOOK_DAY
		"deliverem":
			_dim = int(DeliveremG.look) != DeliveremLevelConfig.LOOK_DAY
		"delemfp":
			_dim = int(DelemfpG.look) != DelemfpLevelConfig.LOOK_DAY
		"parkem":
			_dim = int(ParkemG.look) == ParkemLevelConfig.LOOK_DUNGEON
		"taxi":
			_dim = true
	if kind == Kind.DEPOT and key in ["deliverem", "guidem", "delemfp"]:
		key = "depot"
	_style = STYLES[key][0]
	_seat_at = Vector2(STYLES[key][1], STYLES[key][2])
	_over = STYLES[key][3]
	if kind == Kind.FLOW and _style != "shop":
		_way = Node2D.new()
		_way.z_as_relative = false
		_way.z_index = 3 if _style != "globe" else OVER
		add_child(_way)
		_way.draw.connect(_draw_way)


# one material for every dock of a style in the same state
func _skin(live: bool) -> ShaderMaterial:
	var key: String = "%s %s %s" % [_style, live, _dim]
	if not _mats.has(key):
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = HOUSE
		m.set_shader_parameter("light", load("res://art/actors/dock_%s_light.webp" % _style))
		m.set_shader_parameter("day", 0.62 if _dim else 1.0)
		m.set_shader_parameter("glow", (1.0 if _dim else 0.75) * (1.0 if live else 0.5))
		m.set_shader_parameter("warm", 1.0 if _dim else 0.55)
		m.set_shader_parameter("breathe", 1.0 if live else 0.0)
		_mats[key] = m
	return _mats[key]


func _way_skin(live: bool) -> ShaderMaterial:
	var key: String = "way %s %s" % [live, reversed]
	if not _mats.has(key):
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = ARROWS
		m.set_shader_parameter("live", 1.0 if live else 0.0)
		m.set_shader_parameter("out_way", -1.0 if reversed else 1.0)
		_mats[key] = m
	return _mats[key]


# where the place for a number or a bomb is, from the node: toward the board, and up the screen
func _seat() -> Vector2:
	return (Vector2(_seat_at.x * (-1.0 if reversed else 1.0), 0.0).rotated(sprite.rotation) + Vector2(0.0, -_seat_at.y).rotated(-_parent_turn())) * _grown()


func _grown() -> float:
	return SHOP_GROWN if _style == "shop" else 1.0


func _parent_turn() -> float:
	return (get_parent() as Node2D).global_rotation if get_parent() is Node2D else 0.0


func _follow(delta: float = 0.0) -> void:
	var there: float = 1.0 if sprite.visible else 0.0
	if _seen < 0.0:
		_seen = there
	if sprite.visible:
		if _seen <= 0.0 or delta <= 0.0:
			_tint = _hue()
		else:
			_tint = _tint.lerp(_hue(), minf(1.0, delta * 14.0))
			if absf(_tint.r - _hue().r) + absf(_tint.g - _hue().g) + absf(_tint.b - _hue().b) < 0.01:
				_tint = _hue()
	_seen = move_toward(_seen, there, delta / CHANGE_S)
	visible = _seen > 0.0
	position = sprite.position
	rotation = -_parent_turn()              # the frames are drawn turned: the building itself always stands upright on the screen
	z_index = OVER if _over else sprite.z_index
	z_as_relative = false if _over else sprite.z_as_relative
	modulate = Color(1, 1, 1, sprite.modulate.a * smoothstep(0.0, 1.0, _seen))
	# what the game shows inside the dock goes on top of the building
	if sprite.visible:
		var seat: Vector2 = position + _seat()
		for cn: CanvasItem in _contents:
			if is_instance_valid(cn) and cn is Node2D:
				(cn as Node2D).position = seat
				if _over:
					cn.z_as_relative = false
					cn.z_index = OVER + 1
		if _label != null and is_instance_valid(_label):
			# dark on a pale sign; cream on a shop's, which is enameled in a deep color of its own
			var ink: Color = Color(1.0, 0.965, 0.88) if _style == "shop" else _hue().darkened(0.90)
			_label.add_theme_color_override("font_color", ink)
			_label.add_theme_color_override("font_outline_color", ink)
			_label.position = seat - _label.size * 0.5
			if _over:
				_label.z_as_relative = false
				_label.z_index = OVER + 1


func _process(delta: float) -> void:
	if not is_instance_valid(sprite):
		queue_free()
		return
	_follow(delta)
	if not is_visible_in_tree():
		return
	var key: String = "%s|%.2f|%s" % [str(_tint), sprite.global_rotation, str(_has_content()) + (_label.text if _label != null else "")]
	if key != _last_key:
		_last_key = key
		queue_redraw()
		if _way != null:
			_way.queue_redraw()


func _has_content() -> bool:
	# a number counts only when there is one: Lights Out shows its live docks' label with no text
	if _label != null and is_instance_valid(_label) and _label.visible and not _label.text.strip_edges().is_empty():
		return true
	for cn: CanvasItem in _contents:
		if is_instance_valid(cn) and cn.visible:
			return true
	return false


func _picture() -> Texture2D:
	if not _pics.has(_style):
		_pics[_style] = load("res://art/actors/dock_%s.webp" % _style)
	return _pics[_style]


func _draw() -> void:
	var hue: Color = _tint
	hue.a = 1.0
	material = _skin(animated and not _has_content())
	# the frame: the way the road leaves it, and which shop it is
	var turn: int = posmod(roundi((sprite.global_rotation + (PI if reversed else 0.0)) / (PI * 0.5)), 4)
	var pic: Texture2D = _picture()
	var side: float = pic.get_width() / 4.0
	var row: int = 0
	if _style == "shop" and _label != null:
		row = posmod(int(_label.text) - 1, 9)
	draw_texture_rect_region(pic, Rect2(Vector2(-VIEW * 0.5, -VIEW * 0.5 - FRAME_UP) * _grown(), Vector2(VIEW, VIEW) * _grown()), Rect2(side * float(turn), side * float(row), side, side), hue)


func _draw_way() -> void:
	if _has_content():
		return
	var hue: Color = _tint
	hue.a = 1.0
	_way.material = _way_skin(animated)
	if _white == null:
		var img: Image = Image.create(2, 2, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(img)
	_way.draw_set_transform(Vector2.ZERO, sprite.rotation + _parent_turn() + (PI if reversed else 0.0))
	_way.draw_texture_rect(_white, Rect2(27.0, -18.0, 40.0, 36.0), false, hue)
