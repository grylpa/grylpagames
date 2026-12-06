class_name DoorArt
extends Node2D

# The drawn look of the route games' DOORS (Valet, Dispatch, Headlights, pneumo, Lights Out, taxi,
# Storm, Mind Palace, Detour): any Sprite2D showing a door_diag.png or door_open.png. They were flat
# green bars and brackets. The language is kept -- green means door, a diagonal bar is shut, corner
# marks (or, in Detour and taxi, a small ring) mean open -- but drawn with form:
#  - SHUT: a swing gate across the junction -- a rounded bar with a light stripe along it and a dark
#    edge, a steel bolt at each end and the pivot hub in the middle it swings on, over a soft shadow
#  - OPEN: the corner brackets with rounded ends, a lit edge and a shadow; or the pivot ring alone
# Hooked like DockArt: `MainGlobals` hands every Sprite2D entering the tree to `dress()`; the art is
# the sprite's CHILD, so the door's own rotation and visibility drive it, and the sprite's pixels
# are hidden. Drawn in the sprite's pixels; the light and shadow stay fixed on screen.

const GREEN: Color = Color(0.49, 0.77, 0.52)
const INK: Color = Color(0.10, 0.24, 0.13)
const STEEL: Color = Color(0.78, 0.80, 0.84)
const LIGHT_DIR: Vector2 = Vector2(-0.45, -0.9)

# file name ending -> [kind, half extent in the picture's pixels]
const KINDS: Dictionary = {
	"res://art/door_diag.png": ["gate", 19.0],
	"res://art/door_open.png": ["brackets", 19.0],
	"res://parkem/art/door_diag.png": ["gate", 12.5],
	"res://parkem/art/door_open.png": ["ring", 12.5],
	"res://taxi/art/door_diag.png": ["gate", 12.5],
	"res://taxi/art/door_open.png": ["ring", 12.5],
}

var kind: String = "gate"
var half: float = 19.0
var _last_rot: float = INF
var _turning: bool = true          # turned since the last frame: drawn live (a cached picture per angle would pile up)
var _wait: int = 0                 # frames until a just-made picture is surely rendered: drawn live meanwhile

# EACH LOOK IS DRAWN ONCE (2026-12-06; the user: "all games need to be fast on phones, too, and certainly on intels").
# A door was ~30 smoothed shapes every frame: Pneumo's 49 cost 7-8.5 ms of GPU time a frame on a laptop's Intel graphics.
# A board has two or three looks (shut across, shut the other way, open), so each look -- kind, size, the light's way in
# the door's own frame, the screen's pixels a unit -- is rendered once into an off-screen picture shared by every door
# that shows it, and a door is one textured quad. The viewport keeps colors premultiplied; `_SHOW` turns them back and
# takes the node's tint in vertex() (Detour fades its doors). Drawn live only while a door turns and for a frame or two
# while its picture is being made.
static var _looks: Dictionary = {}         # key -> [SubViewport, frame it was made, Rect2 in the door's units]
static var _holder: Node = null
static var _show: ShaderMaterial = null
const _SHOW: String = """shader_type canvas_item;
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	COLOR = vec4(t.rgb / max(t.a, 0.0001), t.a) * tint;
}"""


static func dress(spr: Sprite2D) -> void:
	if spr.texture == null or spr.has_node("DoorArt"):
		return
	var spec: Array = KINDS.get(spr.texture.resource_path, [])
	if spec.is_empty():
		return
	var art: DoorArt = DoorArt.new()
	art.name = "DoorArt"
	art.kind = spec[0]
	art.half = spec[1]
	spr.self_modulate = Color(1, 1, 1, 0)
	spr.add_child(art)


func _process(_delta: float) -> void:
	var gr: float = global_rotation
	if gr != _last_rot:
		_last_rot = gr
		_turning = true
		queue_redraw()
	elif _turning:
		_turning = false
		queue_redraw()
	elif _wait > 0:
		_wait -= 1
		if _wait == 0:
			queue_redraw()


func _draw() -> void:
	var inv: Transform2D = get_global_transform().affine_inverse()
	var light: Vector2 = inv.basis_xform(LIGHT_DIR).normalized()
	var ofs: Vector2 = inv.basis_xform(Vector2(1.2, 1.8))
	if _turning:
		material = null
		paint(self, kind, half, light, ofs)
		return
	var k: float = _px_per_unit()
	var key: String = "%s|%.2f|%.2f,%.2f|%.2f,%.2f|%.1f" % [kind, half, light.x, light.y, ofs.x, ofs.y, k]
	var look: Array = _looks.get(key, [])
	if look.is_empty() or not is_instance_valid(look[0]):
		look = _make_look(kind, half, light, ofs, k)
		_looks[key] = look
	if Engine.get_frames_drawn() - int(look[1]) < 2:
		material = null
		paint(self, kind, half, light, ofs)
		_wait = 2
		return
	if _show == null:
		_show = ShaderMaterial.new()
		var sh: Shader = Shader.new()
		sh.code = _SHOW
		_show.shader = sh
	material = _show
	draw_texture_rect((look[0] as SubViewport).get_texture(), look[2], false)


# screen pixels per unit of the door's own drawing, in half steps (a camera that zooms makes a few looks, not one a frame)
func _px_per_unit() -> float:
	var vp: Viewport = get_viewport()
	var w: float = maxf(1.0, vp.get_visible_rect().size.x)
	var real: float = float(get_window().size.x) if get_window() != null else w
	var k: float = absf(get_global_transform_with_canvas().get_scale().x) * real / w
	return clampf(ceilf(k * 2.0) / 2.0, 1.0, 4.0)


static func _make_look(kind_v: String, half_v: float, light: Vector2, ofs: Vector2, k: float) -> Array:
	if _holder == null or not is_instance_valid(_holder):
		_holder = Node.new()
		_holder.name = "DoorArtLooks"
		(Engine.get_main_loop() as SceneTree).root.add_child(_holder)
	var reach: float = half_v * 1.30 + half_v * 0.30 + 4.0 + ofs.length()
	var r: Rect2 = Rect2(-reach, -reach, reach * 2.0, reach * 2.0)
	var vp: SubViewport = SubViewport.new()
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.size = Vector2i(ceili(r.size.x * k), ceili(r.size.y * k))
	_holder.add_child(vp)          # in the tree before its canvas is moved (the canvas is made on entering)
	vp.canvas_transform = Transform2D.IDENTITY.scaled(Vector2.ONE * k) * Transform2D(0.0, -r.position)
	var pen: Node2D = Node2D.new()
	pen.draw.connect(func() -> void: paint(pen, kind_v, half_v, light, ofs))
	vp.add_child(pen)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	return [vp, Engine.get_frames_drawn(), r]


# the door's drawing, on any canvas item: the door itself while it turns, or a look's off-screen pen
static func paint(c: CanvasItem, kind_v: String, half_v: float, light: Vector2, ofs: Vector2) -> void:
	match kind_v:
		"gate":
			_draw_gate(c, half_v, light, ofs)
		"ring":
			_draw_ring(c, ofs, half_v * 0.32)
		_:
			_draw_brackets(c, half_v, ofs)


static func _bar(c: CanvasItem, a: Vector2, b: Vector2, w: float, col: Color) -> void:
	c.draw_line(a, b, col, w, true)
	c.draw_circle(a, w * 0.5, col, true, -1.0, true)
	c.draw_circle(b, w * 0.5, col, true, -1.0, true)


static func _draw_gate(c: CanvasItem, hv: float, light: Vector2, ofs: Vector2) -> void:
	# the picture's bar runs top-left to bottom-right
	var d: Vector2 = Vector2(1.0, 1.0).normalized()
	var reach: float = hv * 1.30
	var a: Vector2 = -d * reach
	var b: Vector2 = d * reach
	var w: float = hv * 0.30
	_bar(c, a + ofs, b + ofs, w + 1.0, Color(0, 0, 0, 0.30))
	_bar(c, a, b, w + 1.6, INK)
	_bar(c, a, b, w, GREEN)
	# a light stripe along the side of the bar that faces the light
	var n: Vector2 = Vector2(-d.y, d.x)
	if n.dot(light) < 0.0:
		n = -n
	_bar(c, a + n * w * 0.22 + d * w * 0.4, b + n * w * 0.22 - d * w * 0.4, w * 0.28, GREEN.lightened(0.45))
	# bolts at the ends, and the pivot hub
	for p: Vector2 in [a + d * w * 0.15, b - d * w * 0.15]:
		c.draw_circle(p, w * 0.24, STEEL, true, -1.0, true)
		c.draw_circle(p, w * 0.24, INK, false, 0.8, true)
	_draw_ring(c, Vector2.ZERO, w * 0.62)


static func _draw_ring(c: CanvasItem, ofs: Vector2, r: float) -> void:
	c.draw_circle(ofs * 0.6, r + 1.0, Color(0, 0, 0, 0.25), true, -1.0, true)
	c.draw_circle(Vector2.ZERO, r + 0.8, INK, true, -1.0, true)
	c.draw_circle(Vector2.ZERO, r, GREEN.darkened(0.15), true, -1.0, true)
	c.draw_circle(Vector2.ZERO, r * 0.55, STEEL, true, -1.0, true)
	c.draw_circle(Vector2(-r * 0.15, -r * 0.18), r * 0.22, Color(1, 1, 1, 0.7), true, -1.0, true)


# OPEN: four nail heads, one where each end of a shut gate's bar would be, drawn exactly like the
# gate's ends -- the bar's width, a dark edge, a steel bolt -- each a short stub reaching toward the
# cell's center, so the door reads as the
# same part with its bar taken away. (Corner brackets were tried: long ones read as a closed cage,
# and at the bar's width they turned into blobs.)
static func _draw_brackets(c: CanvasItem, hv: float, ofs: Vector2) -> void:
	var w: float = hv * 0.30
	var reach: float = hv * 1.30
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var dir: Vector2 = Vector2(sx, sy).normalized()
			var p: Vector2 = dir * reach
			# a stub of the bar, reaching a little toward the cell's center
			var tip: Vector2 = p - dir * w * 0.8
			_bar(c, p + ofs, tip + ofs, w + 1.0, Color(0, 0, 0, 0.30))
			_bar(c, p, tip, w + 1.6, INK)
			_bar(c, p, tip, w, GREEN)
			var bolt: Vector2 = p - dir * w * 0.15
			c.draw_circle(bolt, w * 0.24, STEEL, true, -1.0, true)
			c.draw_circle(bolt, w * 0.24, INK, false, 0.8, true)
