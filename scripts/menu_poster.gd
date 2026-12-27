extends Control

# THE BASE OF A GAME'S OPENING POSTER (2026-11-17). A game's main scene returns one from
# `menu_backdrop()`; the shared main_menu.gd puts it behind a slim panel at the foot (level, PLAY, the
# links) and tells it where that panel starts (`set_scene_bottom`). A poster extends this script
# (`extends "res://scripts/menu_poster.gd"`) and draws its scene in `_paint(full, bottom)`; the name and
# the pitch go on top with `title()`.
#
# The author: the first screen "needs to create interest and elicit the player to continue and play the
# game. it needs to be beautiful, with something that is personal for each game" -- each game's poster
# is a little living scene of what the game is about, its name set in its own style.
# MADE UP, NEVER THE BOARD: the menu also opens mid-game, so a poster must show nothing of the game in play.

var scene_bottom: float = -1.0
# BAKING (devtools): set before the poster enters the tree by a baking tool
var bake_mode: bool = false
# STILL LAYERS, BAKED: a layer that never moves is registered with `add_still(fn)` (fn draws it onto the Control it
# is given). devtools/make_menu_stills.gd draws each into a picture shipped in the game's art/ --
# menu_still_<i>_<m|d>.webp, with menu_still.tres recording the layout it was made for (the panel's top on a phone,
# `bottom_m`, and on a desktop, `bottom_d`). While the layout is the baked one, the layer draws its picture at once;
# otherwise (the settings open, the card taller) it draws itself. Slow posters held the menu up: Wolves took a long
# time to show on a phone (the author).
var _stills: Array = []          # [Control, Callable]
var _still_info: Resource = null
var _still_tex: Dictionary = {}
var t: float = 0.0             # seconds since the poster appeared, for its motion
var mobile: bool = false
var cv: CanvasItem = null      # what the helpers draw on: this poster, or its TOP layer in _paint_top
var _top: Control = null

func menu_draws_title() -> bool:
	return true

func set_scene_bottom(y: float) -> void:
	scene_bottom = y
	queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mobile = MainGlobals.is_mobile()
	cv = self
	var info_path: String = _art_dir() + "menu_still.tres"
	if not bake_mode and ResourceLoader.exists(info_path):
		_still_info = load(info_path)
	_setup()
	# the TOP layer, over any child nodes a poster adds (coins, sprites): the name goes there
	_top = Control.new()
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.set_anchors_preset(Control.PRESET_FULL_RECT)
	_top.draw.connect(func() -> void:
		var f2: Vector2 = Vector2(MainGlobals.full_screen_size)
		cv = _top
		_paint_top(f2, scene_bottom if scene_bottom > 0.0 else f2.y * 0.62)
		cv = self)
	add_child(_top)

# SHOWN AT ONCE (the author: "dont allow the initial menu screen to hold up before showing it" -- Wolves,
# hidden until its animals' pictures were rendered, took a noticeable time to appear): the poster is on
# screen from its first frame. A PART whose art is rendered after it appears (baked pictures, atlases) is
# held back and fades in on its own when ready -- drawn half-made it popped or was swapped in front of the
# player (Tip the Scales' "strange flicker") -- with `fade_in(part_ready, current, delta)`.
static func fade_in(part_ready: bool, current: float, delta: float) -> float:
	if part_ready or current > 0.0:
		return minf(1.0, current + delta * 4.0)
	return 0.0

# SHOWN OR HIDDEN: the menu is hidden, not freed, while the game is played, and its poster with it. A poster's
# drawing stops by itself then (`_process` below), but anything that runs on its own -- a 3-D view rendering every
# frame -- must be stopped by the poster: it is told here (the author: "everything is slower now ... can it be that the
# main menu animation never stops but keeps running in the bk?" -- it was: the 3-D views kept rendering)
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		_shown_changed(is_visible_in_tree())

func _shown_changed(_shown: bool) -> void:
	pass

func _process(delta: float) -> void:
	if is_visible_in_tree():
		t += delta
		_tick(delta)
		if not _sprinkles.is_empty():
			_sprinkle_clock()
		queue_redraw()
		if _top != null:
			_top.queue_redraw()

func _draw() -> void:
	var full: Vector2 = Vector2(MainGlobals.full_screen_size)
	var bottom: float = scene_bottom if scene_bottom > 0.0 else full.y * 0.62
	cv = self
	_paint(full, bottom)

# --- for the poster to fill in ----------------------------------------------------------------------

func _art_dir() -> String:
	return str(get_script().resource_path).get_base_dir().get_base_dir() + "/art/"

func _plat() -> String:
	return "m" if mobile else "d"

func add_still(fn: Callable) -> Control:
	var idx: int = _stills.size()
	# its baked picture when that fits the layout; otherwise drawn ONCE into a picture of the screen's own pixels
	# (DrawnOnce) -- drawn live, a still layer cost hundreds of draw calls EVERY frame (Ants fell to 12 fps on a desktop)
	var c: DrawnOnce = DrawnOnce.make(fn)
	c.picture = func() -> Texture2D: return _still_picture(idx)
	_stills.append([c, fn])
	add_child(c)
	return c

# A LAYER DRAWN ONCE (2026-11-19: posters redrew their still parts every frame -- 14-25 fps on a mid-range phone):
# `fn(d)` drawn into a picture once (DrawnOnce, drawn_once.gd), and that shown. Call queue_redraw() on it only when the
# layout changes.
func cached_layer(fn: Callable) -> Control:
	var c: DrawnOnce = DrawnOnce.make(fn)
	add_child(c)
	return c

# MANY SMALL TWINKLING DISCS IN ONE DRAW (2026-11-19): stars, motes, glints -- a poster drew each with draw_circle every
# frame, and on a phone each small shape costs: Lighthouse's 170 stars took 10 ms a frame. Here they are one MultiMesh:
# each disc keeps its own place, radius and color, and its alpha twinkles on the GPU exactly as the poster's code did,
#     alpha = a0 + a1 * (0.5 + 0.5 * sin(t * speed + phase))
# with `t` the poster's own clock. Its place in the drawing order is where it is added, like a layer.
# `discs`: [[center, radius, color, speed, phase, a0, a1], ...] (color's alpha ignored). Returns the node.
const _SPRINKLE: String = """shader_type canvas_item;
uniform float t = 0.0;
varying float v_alpha;
varying float v_edge;
void vertex() {
	v_alpha = INSTANCE_CUSTOM.z + INSTANCE_CUSTOM.w * (0.5 + 0.5 * sin(t * INSTANCE_CUSTOM.x + INSTANCE_CUSTOM.y));
	v_edge = COLOR.a;            // the disc's radius over the quad's half-size
	COLOR.a = 1.0;
}
void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float aa = max(fwidth(d), 1e-4);
	COLOR.a = v_alpha * clamp((v_edge - d) / aa + 0.5, 0.0, 1.0);
}
"""
var _sprinkles: Array = []

func sprinkle(discs: Array) -> MultiMeshInstance2D:
	var mesh: QuadMesh = QuadMesh.new()
	mesh.size = Vector2(2.0, 2.0)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	var node: MultiMeshInstance2D = MultiMeshInstance2D.new()
	node.multimesh = mm
	sprinkle_set(node, discs)
	var sh: Shader = Shader.new()
	sh.code = _SPRINKLE
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = sh
	node.material = mat
	add_child(node)
	_sprinkles.append(mat)
	return node

# the discs again (a new layout): same form as `sprinkle`
func sprinkle_set(node: MultiMeshInstance2D, discs: Array) -> void:
	var mm: MultiMesh = node.multimesh
	mm.instance_count = discs.size()
	for i in discs.size():
		var dsc: Array = discs[i]
		var r: float = float(dsc[1])
		var half: float = r + 1.0                  # a unit of margin for the soft edge
		mm.set_instance_transform_2d(i, Transform2D(0.0, Vector2(half, half), 0.0, Vector2(dsc[0])))
		var col: Color = dsc[2]
		mm.set_instance_color(i, Color(col.r, col.g, col.b, r / half))
		mm.set_instance_custom_data(i, Color(float(dsc[3]), float(dsc[4]), float(dsc[5]), float(dsc[6])))

func _sprinkle_clock() -> void:
	for m in _sprinkles:
		(m as ShaderMaterial).set_shader_parameter("t", t)

# the baked picture of still layer i, while the layout is the one it was baked for (before the menu has told the
# poster where its panel is, the baked layout is assumed: it is the usual one)
func _still_picture(i: int) -> Texture2D:
	if _still_info == null or not _still_info.has_meta("bottom_" + _plat()):
		return null
	var baked_bottom: float = float(_still_info.get_meta("bottom_" + _plat()))
	if scene_bottom > 0.0 and absf(scene_bottom - baked_bottom) > 1.5:
		return null
	var key: String = "%d_%s" % [i, _plat()]
	if not _still_tex.has(key):
		var path: String = _art_dir() + "menu_still_%s.webp" % key
		_still_tex[key] = load(path) if ResourceLoader.exists(path) else null
	return _still_tex[key]

func _setup() -> void:
	pass

func _tick(_delta: float) -> void:
	pass

func _paint(_full: Vector2, _bottom: float) -> void:
	pass

# over the poster's child nodes; the name usually goes here
func _paint_top(_full: Vector2, _bottom: float) -> void:
	pass

# --- helpers ------------------------------------------------------------------------------------------

# The name, centered near the top, and the pitch under it. `face` its color, `edge` a dark outline,
# `glow` a soft halo (alpha 0 for none), `font` the face (the player's display font by default).
# Returns the y under the pitch, where the scene may start.
# THE NAME IS DRAWN ONCE (2026-11-19): called from _paint_top, the title goes into a picture on top of the poster
# (DrawnOnce, a child of the top layer -- so over everything _paint_top draws: call it LAST there), redrawn only when
# its text, colors or the screen change; drawn every frame, its glow, outlines and wrapped pitch cost a phone several
# ms. A poster whose title changes as it plays (Storm's brightens with the lightning) sets `live_title`.
var live_title: bool = false
var _title_layer: DrawnOnce = null
var _title_key: String = ""
var _title_args: Array = []
var _title_y: float = 0.0

func title(text: String, pitch: String, face: Color, edge: Color, glow: Color = Color(0, 0, 0, 0),
		font: Font = null, size_mobile: int = 80, pitch_col: Color = Color(0.96, 0.93, 0.86)) -> float:
	if live_title or cv != _top or _top == null or bake_mode:
		return _title_draw(text, pitch, face, edge, glow, font, size_mobile, pitch_col)
	var key: String = "%s|%s|%s|%s|%s|%s|%d|%s|%s|%s" % [text, pitch, face, edge, glow, font, size_mobile, pitch_col,
		MainGlobals.full_screen_size, mobile]
	if key != _title_key:
		_title_key = key
		_title_args = [text, pitch, face, edge, glow, font, size_mobile, pitch_col]
		if _title_layer == null:
			_title_layer = DrawnOnce.make(func(d: Control) -> void:
				var keep: CanvasItem = cv
				cv = d
				_title_y = _title_draw(_title_args[0], _title_args[1], _title_args[2], _title_args[3], _title_args[4],
					_title_args[5], _title_args[6], _title_args[7])
				cv = keep)
			_top.add_child(_title_layer)
		else:
			_title_layer.queue_redraw()
		# the y under the pitch, for the caller (measured: nothing is drawn on a null canvas)
		var keep2: CanvasItem = cv
		cv = null
		_title_y = _title_draw(text, pitch, face, edge, glow, font, size_mobile, pitch_col)
		cv = keep2
	return _title_y

func _title_draw(text: String, pitch: String, face: Color, edge: Color, glow: Color, font: Font, size_mobile: int,
		pitch_col: Color) -> float:
	var full: Vector2 = Vector2(MainGlobals.full_screen_size)
	var f: Font = font if font != null else get_theme_default_font()
	var fs: int = size_mobile if mobile else int(float(size_mobile) * 0.72)
	var tw: float = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	while tw > full.x - 40.0 and fs > 28:
		fs -= 2
		tw = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var y: float = (74.0 if mobile else 46.0) + float(fs) * 0.8
	var p: Vector2 = Vector2((full.x - tw) * 0.5, y)
	if cv == null:
		var pf0: Font = MainGlobals.get_text_font()
		var pfs0: int = 23 if mobile else 17
		if pitch == "":
			return y + 20.0
		return y + float(pfs0) * 2.0 + float(pfs0) * 1.35 * float(wrap_text(pf0, pitch, pfs0, full.x - 60.0).size())
	if glow.a > 0.0:
		for g in 3:
			cv.draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 20 - g * 6, Color(glow, glow.a * (0.35 + 0.3 * float(g))))
	cv.draw_string(f, p + Vector2(0, 5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.5))
	cv.draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, edge)
	cv.draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, face)
	if pitch == "":
		return y + 20.0
	var pf: Font = MainGlobals.get_text_font()
	var pfs: int = 23 if mobile else 17
	var py: float = y + float(pfs) * 2.0
	for ln in wrap_text(pf, pitch, pfs, full.x - 60.0):
		var lw: float = pf.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, pfs).x
		cv.draw_string(pf, Vector2((full.x - lw) * 0.5, py + 2.0), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, pfs, Color(0, 0, 0, 0.6))
		cv.draw_string(pf, Vector2((full.x - lw) * 0.5, py), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, pfs, pitch_col)
		py += float(pfs) * 1.35
	return py

static func wrap_text(font: Font, text: String, fs: int, width: float) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var line: String = ""
	for w in text.split(" "):
		var cand: String = w if line == "" else line + " " + w
		if line != "" and font.get_string_size(cand, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
			out.append(line)
			line = w
		else:
			line = cand
	if line != "":
		out.append(line)
	return out

# a vertical gradient over a rect
func vgrad(r: Rect2, top: Color, bot: Color) -> void:
	cv.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([top, top, bot, bot]))

# a soft round glow: rings fading out
func glow_at(c: Vector2, radius: float, col: Color, rings: int = 6) -> void:
	for k in rings:
		cv.draw_circle(c, radius * (1.0 - float(k) / float(rings)), Color(col, col.a / float(rings) * 1.6))

# an ellipse (filled), by squashing a circle
func ellipse(c: Vector2, rx: float, ry: float, col: Color) -> void:
	cv.draw_set_transform(c, 0.0, Vector2(1.0, ry / maxf(rx, 0.001)))
	cv.draw_circle(Vector2.ZERO, rx, col)
	cv.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# deterministic noise in 0..1 for an integer: a proper integer hash (an LCG's neighbors were correlated --
# Wolves' "scattered" grass blades all fell along one diagonal line)
static func h01(i: int) -> float:
	var x: int = (i * 0x9E3779B1) & 0xffffffff
	x ^= x >> 16
	x = (x * 0x85EBCA6B) & 0xffffffff
	x ^= x >> 13
	x = (x * 0xC2B2AE35) & 0xffffffff
	x ^= x >> 16
	return float(x & 0xffffff) / 16777216.0
