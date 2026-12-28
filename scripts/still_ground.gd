class_name StillGround
extends Node
# THE STILL GROUND, DRAWN ONCE (2026-12-06; the author: "all games need to be fast on phones, too, and certainly on
# intels"). A board game's ground -- floor shaders, walls drawn shape by shape, lawn, plants -- does not change while a
# board is played, yet the GPU and the CPU redrew all of it every frame: Gorilla's ground was ~1,500 draw calls and most of
# 15 ms of GPU time a frame on a laptop's Intel graphics (3.5 ms on its NVIDIA card). This renders the nodes a game MARKS
# as still once, at the screen's own pixel size, and shows that picture instead: one draw.
#
# How: the marked nodes move to their own visibility layer (`BIT`). The screen's viewport leaves that layer out
# (`canvas_cull_mask`), and an off-screen SubViewport draws ONLY that layer, of every canvas layer a marked node is on,
# each with the transform the screen gives it (`CanvasLayer.get_final_transform`, then the window's stretch). The nodes
# stay where they are, in the game's tree, doing what they did -- they just are not drawn on the screen. The picture goes
# on a Sprite2D at the very bottom of the lowest of those canvas layers, mapped back pixel for pixel.
#
#   - everything marked must be UNDER everything live: the picture is drawn below the live nodes of every layer;
#   - call bake() again whenever a marked node changes, the board is rebuilt, or the camera moves (a window resize does it
#     by itself). Between a bake's start and its picture being ready the nodes are drawn live, so nothing ever blinks;
#   - a node created later under a marked one is still only drawn in the picture (its parent is on `BIT` alone);
#   - a marked node that REDRAWS is baked again by itself (its `draw` signal), so a layout change is followed;
#   - a marked node's CHILDREN are baked with it: a child that must draw above live things cannot stay live under it.
#
#   var still: StillGround = StillGround.attach(self)    # once; any node of the game (it goes with it)
#   still.bake([floor_node, walls_node, ...])            # after the board is built
#
# A CAMERA THAT PANS (Ants: a world up to 3x3 screens): `bake_world(nodes, world_rect)` draws the ground in WORLD TILES
# instead, each at the screen's own sharpness, made as they come near the view (at most one new tile a frame, the
# nearest first) and dropped when far from it -- one picture of the whole world would be ~75 MB on a phone. While a tile
# the view reaches is not ready yet, the ground is drawn live, so a fast pan never shows a hole. A zoom rebuilds them.
# All the marked nodes must share one canvas (one layer, or layers that follow the camera alike).

const BIT: int = 1 << 19            # visibility layer 20: nothing else in the app uses it

var _host: Node = null
var _vp: SubViewport = null
var _shown: Sprite2D = null
var _nodes: Array = []
var _canvases: Array = []          # canvas RIDs attached to the off-screen viewport
var _serial: int = 0

static func attach(host: Node) -> StillGround:
	var s: StillGround = StillGround.new()
	s.name = "StillGround"
	s._host = host
	host.add_child(s)
	return s

func _ready() -> void:
	get_viewport().size_changed.connect(_on_resized)

func _on_resized() -> void:
	if _nodes.is_empty():
		return
	if _tiles_on:
		bake_world(_nodes.duplicate(), _area, _tile_units)
	else:
		bake(_nodes.duplicate())

# leaving with the game: the screen draws that layer again (nothing else uses it, but nothing should be left hidden)
func _exit_tree() -> void:
	_serial += 1
	var main: Viewport = get_viewport()
	if main != null:
		main.canvas_cull_mask = main.canvas_cull_mask | BIT
	if _shown != null and is_instance_valid(_shown):
		_shown.queue_free()
	_drop_tiles()

# Render `nodes` (and everything under them) once and show the picture in their place.
func bake(nodes: Array) -> void:
	_serial += 1
	var serial: int = _serial
	var main: Viewport = _host.get_viewport()
	_drop_tiles()
	if not _take(nodes):
		return
	for n: CanvasItem in _nodes:
		_mark(n)
	_build_viewport(main)
	_view_still = 0
	set_process(true)
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if serial != _serial or not is_inside_tree():
		return
	main.canvas_cull_mask = main.canvas_cull_mask & ~BIT
	_place_picture(main)

# the nodes to keep still; false when there are none (or NOMIZO_NO_STILL=1: everything drawn live, as before, to compare
# the two frame for frame). Draws the ground live meanwhile: the old picture may be of the old board.
func _take(nodes: Array) -> bool:
	var main: Viewport = _host.get_viewport()
	main.canvas_cull_mask = main.canvas_cull_mask | BIT
	if _shown != null and is_instance_valid(_shown):
		_shown.visible = false
	_nodes = []
	for n: Object in nodes:
		if n is CanvasItem and is_instance_valid(n) and n != _shown and not _is_tile_sprite(n):
			_nodes.append(n)
	if OS.get_environment("NOMIZO_NO_STILL") != "":
		_nodes = []
	if _nodes.is_empty():
		return false
	for n: CanvasItem in _nodes:
		_mark(n)
		_listen(n)
	return true

# every CanvasItem under a marked node, not only the node: a child that draws itself later (Taxi's city ring, a DrawnOnce
# that renders once it knows the view) was baked EMPTY (2026-12-06)
func _listen(n: Node) -> void:
	if n is SubViewport:
		return
	if n is CanvasItem and not (n as CanvasItem).draw.is_connected(_on_marked_redrawn):
		(n as CanvasItem).draw.connect(_on_marked_redrawn)
	for c: Node in n.get_children():
		_listen(c)

# A marked node that redraws (its layout changed: Pockets' room follows the table) is baked again, once per frame at
# most. Its own redraw is what the bake shows, so this never loops.
var _rebake_due: bool = false

func _on_marked_redrawn() -> void:
	if _rebake_due or _nodes.is_empty():
		return
	_rebake_due = true
	_rebake.call_deferred()

func _rebake() -> void:
	_rebake_due = false
	if _nodes.is_empty() or not is_inside_tree():
		return
	if _tiles_on:
		bake_world(_nodes.duplicate(), _area, _tile_units)
	elif _vp != null and is_instance_valid(_vp):
		# the same nodes, the same layers: only a new render (the screen draws them live until it is ready)
		var serial: int = _serial
		var main: Viewport = get_viewport()
		main.canvas_cull_mask = main.canvas_cull_mask | BIT
		# a frame first: what redrew may show a picture of its own, rendered this frame (a DrawnOnce)
		await RenderingServer.frame_post_draw
		if serial != _serial or not is_inside_tree() or _vp == null or not is_instance_valid(_vp):
			return
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		if serial != _serial or not is_inside_tree():
			return
		main.canvas_cull_mask = main.canvas_cull_mask & ~BIT

# a still node and all under it on BIT alone; every CanvasItem above it on BIT as well (a node is drawn only when it AND
# all its parents share a layer with the viewport)
func _mark(n: CanvasItem) -> void:
	_set_layer_tree(n)
	var p: Node = n.get_parent()
	while p != null and p is CanvasItem:
		(p as CanvasItem).visibility_layer = (p as CanvasItem).visibility_layer | BIT
		p = p.get_parent()

func _set_layer_tree(n: Node) -> void:
	if n is CanvasItem:
		(n as CanvasItem).visibility_layer = BIT
	for c: Node in n.get_children():
		_set_layer_tree(c)

func _build_viewport(main: Viewport) -> void:
	var px: Vector2i = _host.get_window().size if _host.get_window() != null else Vector2i(main.get_visible_rect().size)
	if _vp == null or not is_instance_valid(_vp):
		_vp = SubViewport.new()
		_vp.disable_3d = true
		_vp.transparent_bg = false
		_vp.canvas_cull_mask = BIT
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_vp)
	_vp.size = px
	_vp.use_hdr_2d = main.use_hdr_2d
	_vp.msaa_2d = main.msaa_2d
	var vrid: RID = _vp.get_viewport_rid()
	for c: RID in _canvases:
		RenderingServer.viewport_remove_canvas(vrid, c)
	_canvases = []
	var stretch: Transform2D = main.get_screen_transform()
	var seen: Dictionary = {}
	for n: CanvasItem in _nodes:
		var cl: CanvasLayer = n.get_canvas_layer_node()
		var canvas: RID = n.get_canvas()
		if seen.has(canvas):
			continue
		seen[canvas] = true
		var xf: Transform2D = main.get_canvas_transform()
		var order: int = 0
		if cl != null:
			xf = cl.get_final_transform()
			order = cl.layer
		RenderingServer.viewport_attach_canvas(vrid, canvas)
		RenderingServer.viewport_set_canvas_transform(vrid, canvas, stretch * xf)
		if _canvases.is_empty():
			_baked_view = stretch * xf
		RenderingServer.viewport_set_canvas_stacking(vrid, canvas, order, 0)
		_canvases.append(canvas)

# the picture at the bottom of the lowest canvas layer a still node is on, its pixels on the screen's
func _place_picture(main: Viewport) -> void:
	var lowest: CanvasItem = null
	var lowest_order: int = 1 << 30
	for n: CanvasItem in _nodes:
		if not is_instance_valid(n):
			continue
		var cl: CanvasLayer = n.get_canvas_layer_node()
		var order: int = cl.layer if cl != null else 0
		if order < lowest_order:
			lowest_order = order
			lowest = n
	if lowest == null:
		return
	var layer_node: Node = lowest.get_canvas_layer_node()
	var parent: Node = lowest.get_parent()       # in the game's own tree: it goes with the game
	if _shown == null or not is_instance_valid(_shown):
		_shown = Sprite2D.new()
		_shown.centered = false
		_shown.z_as_relative = false
		_shown.z_index = -4000
		_shown.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _shown.get_parent() != parent:
		if _shown.get_parent() != null:
			_shown.get_parent().remove_child(_shown)
		parent.add_child(_shown)
		parent.move_child(_shown, 0)
	_shown.texture = _vp.get_texture()
	_shown.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var xf: Transform2D = main.get_canvas_transform()
	if layer_node != null:
		xf = (layer_node as CanvasLayer).get_final_transform()
	_shown.transform = (main.get_screen_transform() * xf).affine_inverse()
	_shown.visible = true

# Draw everything live again and drop the picture (a game leaving, or a board with nothing still).
func release() -> void:
	_serial += 1
	if is_inside_tree():
		var main: Viewport = get_viewport()
		main.canvas_cull_mask = main.canvas_cull_mask | BIT
	if _shown != null and is_instance_valid(_shown):
		_shown.queue_free()
	_shown = null
	if _vp != null and is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_canvases = []
	_nodes = []
	_drop_tiles()


# --- world tiles (a camera that pans) -----------------------------------------------------------------------------

var _tiles_on: bool = false
var _area: Rect2 = Rect2()
var _tile_units: float = 512.0
var _k: float = 1.0                  # screen pixels per canvas unit the tiles were made at
var _tiles: Dictionary = {}          # Vector2i -> [SubViewport, Sprite2D, frame it was rendered]
var _tile_parent: Node = null
var _tile_canvas: RID = RID()
static var _premult_mat: CanvasItemMaterial = null

func bake_world(nodes: Array, area: Rect2, tile_units: float = 512.0) -> void:
	_serial += 1
	_drop_tiles()
	if _vp != null and is_instance_valid(_vp):
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if not _take(nodes):
		return
	_tiles_on = true
	_area = area
	_tile_units = tile_units
	var first: CanvasItem = _nodes[0]
	_tile_canvas = first.get_canvas()
	_tile_parent = first.get_parent()
	_k = _scale_now()
	set_process(true)

func _is_tile_sprite(n: Object) -> bool:
	for t: Vector2i in _tiles:
		if _tiles[t][1] == n:
			return true
	return false

func _drop_tiles() -> void:
	for t: Vector2i in _tiles:
		_free_tile(t)
	_tiles = {}
	_tiles_on = false
	set_process(false)

func _free_tile(t: Vector2i) -> void:
	var e: Array = _tiles[t]
	if is_instance_valid(e[0]):
		(e[0] as Node).queue_free()
	if is_instance_valid(e[1]):
		(e[1] as Node).queue_free()

# canvas units -> screen pixels, through the marked nodes' layer (or the camera)
func _canvas_to_px() -> Transform2D:
	var main: Viewport = get_viewport()
	var first: CanvasItem = _nodes[0] if not _nodes.is_empty() and is_instance_valid(_nodes[0]) else null
	var cl: CanvasLayer = first.get_canvas_layer_node() if first != null else null
	var xf: Transform2D = cl.get_final_transform() if cl != null else main.get_canvas_transform()
	return main.get_screen_transform() * xf

func _scale_now() -> float:
	return maxf(0.05, _canvas_to_px().get_scale().x)

# THE VIEW MOVED (2026-12-06): a picture is of one view. A camera set in the same frame as the bake (Taxi, Wolves) is
# applied on its next update, and a game may move its camera later: whenever the baked layer's transform differs from
# the one baked, the ground is drawn live, and once the view has held still for two frames it is baked again.
var _baked_view: Transform2D = Transform2D.IDENTITY
var _view_still: int = 0              # frames the view has differed but held still; -1 while it matches the picture

func _view_now() -> Transform2D:
	var main: Viewport = get_viewport()
	var first: CanvasItem = _nodes[0]
	var cl: CanvasLayer = first.get_canvas_layer_node()
	var xf: Transform2D = cl.get_final_transform() if cl != null else main.get_canvas_transform()
	return main.get_screen_transform() * xf

func _watch_view() -> void:
	if _vp == null or not is_instance_valid(_vp):
		return
	var now: Transform2D = _view_now()
	if now.is_equal_approx(_baked_view):
		return
	if stretch_to > 1.0 and _still_covers(now):
		# (a glide in from a wide view: the picture, stretched a little, until the live ground is cheap)
		_shown.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		if not now.is_equal_approx(_last_view):
			_view_still = 0
			_last_view = now
			return
	var main: Viewport = get_viewport()
	if _view_still == 0 or not now.is_equal_approx(_last_view):
		main.canvas_cull_mask = main.canvas_cull_mask | BIT      # live while it moves
		if _shown != null and is_instance_valid(_shown):
			_shown.visible = false
		_view_still = 1
		_last_view = now
		return
	_view_still += 1
	if _view_still >= 3:
		bake(_nodes.duplicate())

var _last_view: Transform2D = Transform2D.IDENTITY

# A CAMERA THAT ZOOMS IN (Storm's opening glide, 2026-12-28): live, the whole lawn was drawn in the wide view's first ten frames, 100 ms each on a phone. With this over 1 the
# picture stays up while the view moves INSIDE it, until it is stretched by this much; then the ground is live to the glide's end.
var stretch_to: float = 1.0

func _still_covers(now: Transform2D) -> bool:
	if _shown == null or not is_instance_valid(_shown) or not _shown.visible or _shown.texture == null:
		return false
	var move: Transform2D = _baked_view * now.affine_inverse()          # the screen now, in the picture's own pixels
	var px: Vector2 = Vector2(_vp.size)
	return move.get_scale().x * stretch_to >= 1.0 and Rect2(Vector2.ZERO, px).grow(1.0).encloses(move * Rect2(Vector2.ZERO, px))

func _process(_delta: float) -> void:
	if _nodes.is_empty() or not is_instance_valid(_nodes[0]):
		return
	if not _tiles_on:
		_watch_view()
		return
	if absf(_scale_now() - _k) > _k * 0.01:
		bake_world(_nodes.duplicate(), _area, _tile_units)
		return
	var main: Viewport = get_viewport()
	var px: Vector2 = Vector2(get_window().size) if get_window() != null else main.get_visible_rect().size
	var view: Rect2 = _canvas_to_px().affine_inverse() * Rect2(Vector2.ZERO, px)
	var frame: int = Engine.get_frames_drawn()
	# every tile the view touches ready? Then the screen leaves the ground out; else it draws it live this frame
	var _all_in: bool = true
	var want: Array = []                 # [distance, tile]
	var near: Rect2 = view.grow(_tile_units * 0.5)
	for t: Vector2i in _tiles_in(near):
		var in_view: bool = _tile_rect(t).intersects(view)
		if _tiles.has(t):
			if in_view and frame <= int(_tiles[t][2]) + 1:
				_all_in = false
			continue
		if in_view:
			_all_in = false
		want.append([(_tile_rect(t).get_center() - view.get_center()).length_squared(), t])
	if _all_in:
		main.canvas_cull_mask = main.canvas_cull_mask & ~BIT
	else:
		main.canvas_cull_mask = main.canvas_cull_mask | BIT
	# one new tile a frame, the nearest first (several while the view still has holes: the first frame of a board)
	want.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	var budget: int = 1 if _tiles.size() > 0 else want.size()
	for i in mini(budget, want.size()):
		_make_tile(want[i][1], frame)
	# far tiles go
	var keep: Rect2 = view.grow(_tile_units * 2.0)
	for t: Vector2i in _tiles.keys():
		if not _tile_rect(t).intersects(keep):
			_free_tile(t)
			_tiles.erase(t)

func _tiles_in(r: Rect2) -> Array:
	var out: Array = []
	var a: Rect2 = r.intersection(_area)
	if not a.has_area():
		return out
	var t0: Vector2i = Vector2i(floori((a.position.x - _area.position.x) / _tile_units), floori((a.position.y - _area.position.y) / _tile_units))
	var t1: Vector2i = Vector2i(floori((a.end.x - _area.position.x - 0.001) / _tile_units), floori((a.end.y - _area.position.y - 0.001) / _tile_units))
	for ty in range(t0.y, t1.y + 1):
		for tx in range(t0.x, t1.x + 1):
			out.append(Vector2i(tx, ty))
	return out

func _tile_rect(t: Vector2i) -> Rect2:
	var r: Rect2 = Rect2(_area.position + Vector2(t) * _tile_units, Vector2.ONE * _tile_units)
	return r.intersection(_area)

func _make_tile(t: Vector2i, frame: int) -> void:
	var r: Rect2 = _tile_rect(t)
	var vp: SubViewport = SubViewport.new()
	vp.disable_3d = true
	vp.transparent_bg = true
	vp.canvas_cull_mask = BIT
	vp.use_hdr_2d = get_viewport().use_hdr_2d
	vp.size = Vector2i(ceili(r.size.x * _k), ceili(r.size.y * _k))
	add_child(vp)
	var vrid: RID = vp.get_viewport_rid()
	RenderingServer.viewport_attach_canvas(vrid, _tile_canvas)
	RenderingServer.viewport_set_canvas_transform(vrid, _tile_canvas,
		Transform2D.IDENTITY.scaled(Vector2.ONE * _k) * Transform2D(0.0, -r.position))
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var spr: Sprite2D = Sprite2D.new()
	spr.centered = false
	spr.z_as_relative = false
	spr.z_index = -4000
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.material = _premult()
	spr.texture = vp.get_texture()
	spr.position = r.position
	spr.scale = Vector2.ONE / _k
	if is_instance_valid(_tile_parent):
		_tile_parent.add_child(spr)
		_tile_parent.move_child(spr, 0)
	_tiles[t] = [vp, spr, frame]

# what a transparent canvas stores is premultiplied: shown the usual way, every soft edge came out darker
static func _premult() -> CanvasItemMaterial:
	if _premult_mat == null:
		_premult_mat = CanvasItemMaterial.new()
		_premult_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	return _premult_mat
