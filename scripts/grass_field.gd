extends RefCounted
class_name GrassField

# ONE lawn over the whole board — a real one, hundreds of thousands of blades, not a green fill with
# specks on it.
#
# What made the boards look tiled was never the background alone: every empty cell of the board
# carries its OWN 40x40 grass sprite, so the playfield is a mosaic of one image whatever the
# background does. The cells' sprites are hidden and this draws the field behind them in a single
# continuous pass — every blade positioned from its own place in the world, with no cell structure
# for the eye to find.
#
# **It is a MultiMesh, not `_draw` calls.** Grass has to be DENSE to read as grass: at one blade per
# 620 square units the field was 2% ink and looked like a flat green with a rash. A real lawn is
# ~60%, which is a quarter of a million blades on a board this size — far past what a canvas item's
# draw list will take, and one MultiMesh instance each is the only way to put them on screen. The
# whole field is one draw call.
#
# Four earlier attempts and why each failed, so none is tried again:
#
#   a drawn lawn on a SCREEN-sized layer   only visible before the board was built; the cells
#                                          covered it the moment they appeared
#   per-cell rotation and flips            the tile is SEAMLESS (its edges wrap), so turning cells
#                                          BREAKS the wrap and adds a grid of seams
#   per-cell brightness                    a lawn lit differently square by square
#   large soft patches                     read as blotches on a bare field, twice
#   small filled "tufts"                   the same mistake at a smaller size — a filled shape of a
#                                          different green is a patch whatever it is called, and a
#                                          thousand of them on a sparse field is a field of patches
#
# The only large-scale variation is a gradient stretched across the entire board, which is far too
# slow to show an edge on screen.

const DARK: Color = Color(0.0, 0.125, 0.047)
const MID: Color = Color(0.0, 0.208, 0.075)
const BLADE_LO: Color = Color(0.0, 0.267, 0.094)
const BLADE_HI: Color = Color(0.106, 0.514, 0.243)

# One blade per this many square units of board. 24 gives roughly 60% ink once the blades overlap,
# which is where a field stops reading as ground with grass on it and starts reading as grass.
const BLADE_AREA: float = 2.2
# Bigger blades rather than more of them: coverage is count x ink, and ink grows with the blade
# while the cost grows with the count. At 1.7 x 9 a quarter of a million blades still only inked
# 32% of the board and read as fuzz on green; at 2.2 x 12 the same count reaches ~66%, which is a
# lawn. A 12-unit blade against a 40-unit cell is about right for the scale the camera shows.
# 2026-10-29: SHORTER AND DENSER, a close-mown lawn rather than long grass -- 0.9 x 1.4 blades, nine
# times as many (one per 2.2 square units), which keeps the coverage near the same while the texture gets
# finer and calmer behind the game.
const BLADE_W: float = 0.9
const BLADE_LEN: float = 1.4

# The whole installation, in one call a game makes from wherever its board geometry becomes known:
# hides the tiled ground it replaces, attaches the field, sizes it to the board with a margin, and
# sows it — but only when the board's extent has actually changed, because sowing a quarter of a
# million blades is not something to redo between rounds.
# `bare`: the game lays a ground of its own over the whole field (Taxi's city, Gorilla's forest floor, Air Tubes' steel, Mind Palace's
# sky, Detour's dungeon, Lights Out's mine): the node, its place and its size, and NOT ONE BLADE. They used to be sown and then hidden or
# covered (2026-12-25): up to 900,000 of them, half a second and more of a level's start, and all their memory, for nothing.
static func fit(parent: Node, tiled_ground: CanvasItem, game, seed_i: int = 1, cam: Camera2D = null, bare: bool = false) -> Control:
	if game == null or parent == null:
		return null
	var f: Control = attach(parent)
	if f.draw.get_connections().is_empty():
		f.draw.connect(func() -> void: draw(f, seed_i))
	var m: float = game.tile_size * 4.0
	var r: Rect2 = Rect2(game.board_to_px(Vector2i(0, 0)) - Vector2(m, m),
		game.board_to_px(game.board_size) - game.board_to_px(Vector2i(0, 0)) + Vector2(m, m) * 2.0)
	# The tile this replaces was anchored to the whole SCREEN, so the field has to reach at least as
	# far. A board smaller than the canvas — most of these games on a 680x1200 phone — otherwise
	# leaves bare bands above and below the grass. full_screen_size, not screen_size: the latter has
	# the 40-unit footer taken off it, and the footer is exactly where a missing strip would show.
	r = r.merge(Rect2(Vector2.ZERO, Vector2(MainGlobals.full_screen_size)))
	# AND everything a camera shows: a game whose camera zooms OUT to fit its board (Wolves) sees more
	# world than one screen's worth, and a bare band showed along the foot of the screen, under the
	# button bar (2026-11-11). The game refits after setting its camera.
	r = r.merge(_camera_view(parent, cam))
	var tl: Vector2 = r.position
	var want: Vector2 = r.size
	# Called from _ready as well, where a game may not have sized its board yet. There is nothing to
	# sow then, and the tile this replaces has to stay up: hiding it first and THEN bailing leaves a
	# bare screen where the ground was.
	if want.x < 4.0 or want.y < 4.0:
		return f
	if tiled_ground != null and is_instance_valid(tiled_ground):
		tiled_ground.hide()
	if bare:
		f.set_meta("gf_bare", true)
		f.remove_meta("gf_pending")
		f.position = tl
		f.size = want
		f.queue_redraw()
		var old: Node = f.get_node_or_null("Blades")
		if old != null:
			f.remove_child(old)
			old.queue_free()
		return f
	var was_bare: bool = f.has_meta("gf_bare")            # (a theme changed: the lawn comes back)
	if was_bare:
		f.remove_meta("gf_bare")
	if f.position == tl and f.size == want and not was_bare and not f.has_meta("gf_pending"):
		return f
	# NOT WHILE THE GAME IS STILL STARTING (2026-11-19): every grass game fits its lawn in its level's _ready "so the
	# lawn is there before the first board" -- but the game opens on its MENU, which covers it, and sowing cost 100-650
	# ms of the menu's opening on a phone (Storm, Mind Palace, Detour, Valet, Taxi ...). While the game's own _ready has
	# not run yet (its children's run first), the fit is only noted: create_board() fits again when play starts, and
	# the note is sown then -- or when the menu closes, whichever is first.
	var g: Node = MainGlobals.active_game
	if g != null and is_instance_valid(g) and not g.is_node_ready():
		f.set_meta("gf_pending", [tl, want, seed_i])
		if not MainGlobals.sig_main_menu_hidden.is_connected(_sow_pending.bind(f)):
			MainGlobals.sig_main_menu_hidden.connect(_sow_pending.bind(f), CONNECT_ONE_SHOT)
		return f
	_apply(f, tl, want, seed_i)
	return f

static func _apply(f: Control, tl: Vector2, want: Vector2, seed_i: int) -> void:
	f.remove_meta("gf_pending")
	f.position = tl
	f.size = want
	f.queue_redraw()
	sow(f, seed_i)

# (`f` untyped: the game may have been left, and its lawn freed, before the menu ever closed -- a typed parameter then
# failed in the signal call itself, "Cannot convert argument 1 from Object to Object")
static func _sow_pending(f) -> void:
	if not is_instance_valid(f) or not (f as Object).has_meta("gf_pending"):
		return
	var fc: Control = f as Control
	var p: Array = fc.get_meta("gf_pending")
	_apply(fc, p[0], p[1], int(p[2]))

static func attach(parent: Node) -> Control:
	var bg: Control = parent.get_node_or_null("GrassField") as Control
	if bg == null:
		bg = Control.new()
		bg.name = "GrassField"
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.set_anchors_preset(Control.PRESET_TOP_LEFT)
		parent.add_child(bg)
		parent.move_child(bg, 0)
	return bg

# The ground under the blades. Drawn by the Control itself; the blades are a MultiMesh on top.
static func draw(bg: Control, _seed_i: int = 1) -> void:
	var w: float = bg.size.x
	var h: float = bg.size.y
	if w < 4.0 or h < 4.0:
		return
	bg.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([MID, MID.lerp(DARK, 0.4), DARK, MID.lerp(DARK, 0.55)]))

# Lays the blades, in squares of CHUNK units, a MultiMesh each, which the engine leaves out when off screen (2026-12-06: one MultiMesh of up to 900,000
# blades was drawn whole wherever the screen was -- 12 of Storm's 22 ms a frame on a laptop's Intel graphics).
#
# TWO PATCHES, GROWN ONCE (2026-12-25): every blade of every lawn was sown one by one for each board -- half a second of Storm's opening, on a computer.
# Now PATCHES squares are grown the first time a lawn is needed and kept, and a field is laid from them, each square one of them, as it is or mirrored.
# The squares at the field's far edges reach a little past it.
const CHUNK: float = 256.0
const PATCHES: int = 2
static var _patches: Array = []

static func _grown() -> Array:
	if not _patches.is_empty():
		return _patches
	var n: int = int(CHUNK * CHUNK / BLADE_AREA)
	for which in PATCHES:
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 0x9E3779B9 + which * 2654435761
		var buf: PackedFloat32Array = PackedFloat32Array()
		buf.resize(n * 12)                       # a 2-D transform by rows (8 numbers), then the color (4)
		for i in n:
			var lean: float = rng.randf_range(-0.4, 0.4)
			var k: float = rng.randf_range(0.7, 1.3)
			# Darker at the root end of the range, brighter at the tip end, mixed per blade so the field
			# has depth rather than one flat green.
			var c: Color = BLADE_LO.lerp(BLADE_HI, rng.randf() * rng.randf())
			var o: int = i * 12
			buf[o] = cos(lean) * k
			buf[o + 1] = -sin(lean) * k
			buf[o + 3] = rng.randf() * CHUNK
			buf[o + 4] = sin(lean) * k
			buf[o + 5] = cos(lean) * k
			buf[o + 7] = rng.randf() * CHUNK
			buf[o + 8] = c.r
			buf[o + 9] = c.g
			buf[o + 10] = c.b
			buf[o + 11] = c.a
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_2D
		mm.use_colors = true
		mm.mesh = _blade_mesh()
		mm.instance_count = n
		mm.buffer = buf
		_patches.append(mm)
	return _patches

static func sow(bg: Control, seed_i: int = 1) -> void:
	if bg.size.x < 4.0 or bg.size.y < 4.0:
		return
	# the squares go under ONE node, "Blades", which games hide to lay their own floor (Gorilla); its visibility
	# is kept across a new sowing
	var holder: Node2D = bg.get_node_or_null("Blades") as Node2D
	if holder == null:
		holder = Node2D.new()
		holder.name = "Blades"
		bg.add_child(holder)
	for c: Node in holder.get_children():
		holder.remove_child(c)
		c.queue_free()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7 + seed_i * 7919
	for row in maxi(1, ceili(bg.size.y / CHUNK)):
		for col in maxi(1, ceili(bg.size.x / CHUNK)):
			var part: MultiMeshInstance2D = MultiMeshInstance2D.new()
			part.multimesh = _grown()[rng.randi() % PATCHES]
			var mirrored: bool = rng.randf() < 0.5
			part.position = Vector2(float(col) + (1.0 if mirrored else 0.0), float(row)) * CHUNK
			part.scale = Vector2(-1.0 if mirrored else 1.0, 1.0)
			holder.add_child(part)

# how many blades are sown (the probes)
static func blade_count(bg: Control) -> int:
	var holder: Node = bg.get_node_or_null("Blades") if bg != null else null
	var n: int = 0
	if holder != null:
		for c: Node in holder.get_children():
			if c is MultiMeshInstance2D and (c as MultiMeshInstance2D).multimesh != null:
				n += (c as MultiMeshInstance2D).multimesh.instance_count
	return n

# One blade: a taper from a base of BLADE_W to a point, with its origin AT THE BASE so an instance
# leans about the root rather than about its middle.
static func _blade_mesh() -> ArrayMesh:
	var verts: PackedVector2Array = PackedVector2Array([
		Vector2(-BLADE_W * 0.5, 0.0), Vector2(BLADE_W * 0.5, 0.0), Vector2(0.0, -BLADE_LEN)])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

# The world rect a camera shows, in `parent`'s local space; empty without one. The game passes its
# camera: one created this frame is not yet the viewport's current camera.
static func _camera_view(parent: Node, cam: Camera2D) -> Rect2:
	if not parent.is_inside_tree() or not (parent is CanvasItem or parent is CanvasLayer):
		return Rect2()
	if cam == null:
		cam = parent.get_viewport().get_camera_2d()
	if cam == null or not cam.enabled or cam.zoom.x <= 0.0 or cam.zoom.y <= 0.0:
		return Rect2()
	cam.force_update_scroll()
	var half: Vector2 = Vector2(MainGlobals.full_screen_size) * 0.5 / cam.zoom
	var world: Rect2 = Rect2(cam.get_screen_center_position() - half, half * 2.0)
	# a CanvasLayer that follows the viewport (Wolves' Level) holds world coordinates through its own
	# transform; a CanvasItem through its global one
	if parent is CanvasLayer:
		return (parent as CanvasLayer).transform.affine_inverse() * world
	return (parent as CanvasItem).get_global_transform().affine_inverse() * world
