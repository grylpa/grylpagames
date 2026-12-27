extends Control
# THE GROUND OF A ROAD GAME, IN ONE PICTURE (2026-12-25; the author: "since we improved the look of the Lights Out board, maybe we can
# improve the look of all road-based games? roads, doors, senders/receivers, backgrounds etc"). Valet, Dispatch, Headlights and Detour. The roads, their
# curbs, what lies beside them and the land round the board are worked out by one shader (road_ground.gdshader) from a small map of the
# board's cells; the trees, bushes, lamps and the rest stand on it as ray-marched pictures (devtools/docks.gdshader, style 9, make_dock_houses.py).
# IT IS PAINTED ONCE, A FEW BANDS AT A TIME (`_paint`): the shader works hard for every pixel, and all at once it froze the game for two seconds
# on a weak graphics chip. THE BOARD IS THERE FROM ITS FIRST FRAME (`_sketch`; the author saw "the background then after a noticeable time, the board"):
# the whole ground at a few hundred thousand pixels, a little soft, in the very frame the board is laid. Over the next half second each frame paints as
# much of the full picture as that machine can without a hitch; it sharpens over the first one, and `sig_done` tells the level it may bake it with the
# rest of its still ground. The shader is compiled for the one world it draws, never for all of them.
# It is laid inside the game's GrassField node (which is sown bare), so it moves with it. Load by path:
#   const ROAD_GROUND: GDScript = preload("res://scripts/road_ground.gd")
#   ROAD_GROUND.lay(field, board, game, ROAD_GROUND.TOWN, look, seed)      # after the board's cells are known
# THE WOODS ARE FOR THE LAND ROUND THE BOARD, never between two roads (the author turned down scenery cell by cell): a tree stands only where its
# crown, which rises up the screen, covers no road and no dock.
const GROUND: Shader = preload("res://scripts/road_ground.gdshader")
const HOUSE: Shader = preload("res://scripts/dock_house.gdshader")
const PIC: Texture2D = preload("res://art/actors/scenery.webp")
const LIGHT: Texture2D = preload("res://art/actors/scenery_light.webp")
const VIEW: float = 120.0                  # a thing's frame, in board units; its foot is FRAME_UP below the middle
const FRAME_UP: float = 12.0

enum { HOTEL, TOWN, COUNTRY, COURT, DUNGEON, PLANT }
enum { OAK, ELM, APPLE, LIME, FIR, SPRUCE, BUSH, BLOOM, ROCKS, LAMP, TOPIARY, BENCH, FOUNTAIN, HAY, LOGS, TULIPS, BRAZIER, FERN, URN, COLUMN, TANK, DRUMS, CRATES, VALVE }
# how far each reaches: to the sides, up the screen, down the screen
const REACH: Dictionary = {OAK: Vector3(27, 44, 14), ELM: Vector3(23, 42, 12), APPLE: Vector3(20, 34, 10), LIME: Vector3(17, 28, 9), FIR: Vector3(21, 42, 14), SPRUCE: Vector3(19, 34, 12),
	BUSH: Vector3(16, 12, 14), BLOOM: Vector3(16, 12, 14), ROCKS: Vector3(17, 11, 11), BENCH: Vector3(14, 13, 8), FOUNTAIN: Vector3(23, 24, 23), HAY: Vector3(16, 16, 14), LOGS: Vector3(13, 12, 9), TULIPS: Vector3(19, 18, 14),
	BRAZIER: Vector3(10, 24, 9), FERN: Vector3(13, 9, 10), URN: Vector3(8, 17, 6), COLUMN: Vector3(18, 20, 13),
	TANK: Vector3(20, 38, 16), DRUMS: Vector3(17, 18, 13), CRATES: Vector3(18, 22, 14), VALVE: Vector3(25, 17, 10)}
# [thing, how often] for each world
const GROWS: Array = [
	[[OAK, 3], [LIME, 3], [ELM, 2], [BLOOM, 4], [TULIPS, 2], [BENCH, 1], [FOUNTAIN, 1]],
	[[OAK, 4], [ELM, 3], [APPLE, 3], [LIME, 2], [BUSH, 3], [BLOOM, 3], [BENCH, 1], [TULIPS, 1], [ROCKS, 1]],
	[[FIR, 5], [SPRUCE, 5], [OAK, 2], [BUSH, 3], [ROCKS, 3], [HAY, 1], [LOGS, 1]],
	[[OAK, 3], [ELM, 2], [LIME, 2], [FERN, 9], [BUSH, 2], [BLOOM, 3], [URN, 3], [COLUMN, 2], [ROCKS, 1], [FOUNTAIN, 1]],
	[[COLUMN, 2], [ROCKS, 3]],
	[[TANK, 2], [DRUMS, 3], [CRATES, 3], [VALVE, 3]],
]

signal sig_done
var done: bool = false                     # the picture is painted and shown

var _field: Control = null
var _base: ColorRect = null                # the plain ground until the picture is there
var _pic: TextureRect = null
var _sharp: TextureRect = null            # the full picture coming in over the first, soft one
var _vp: SubViewport = null
var _soft: SubViewport = null              # (the soft one)
const SOFT_PIXELS: float = 300000.0
var _brush: ColorRect = null
var _k: float = 0.0                        # picture pixels a board unit
var _serial: int = 0
var _wood: Node2D = null
var _things: Array = []                    # [thing, where, size, color]
var _look: int = 0
var _world: int = 0


static func lay(field: Control, board: Array, game: Object, world: int, look: int, seed_i: int, lamps: Array = []) -> Control:
	var g: Control = field.get_node_or_null("RoadGround") as Control
	if g == null:
		g = (load("res://scripts/road_ground.gd") as GDScript).new()
		g.name = "RoadGround"
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		field.add_child(g)
	g._lay(field, board, game, world, look, seed_i, lamps)
	return g


# the ground shader for one world only: the others' branches are left out of it, so it compiles fast and runs lighter
static var _shaders: Dictionary = {}

static func _shader_for(world: int) -> Shader:
	if not _shaders.has(world):
		var sh: Shader = Shader.new()
		sh.code = GROUND.code.replace("uniform int world = 1;", "const int world = %d;" % world)
		_shaders[world] = sh
	return _shaders[world]


# for a poster's `warm_extra()` (shader_warmer.gd): the ground's shaders compiled while the "Getting it ready" card is up, not when PLAY is pressed
static func warmer(worlds: Array) -> Control:
	var box: Control = Control.new()
	for i in worlds.size():
		var c: ColorRect = ColorRect.new()
		c.position = Vector2(12.0 * i, 0.0)
		c.size = Vector2(8, 8)
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = _shader_for(int(worlds[i]))
		c.material = m
		box.add_child(c)
	return box


func _init() -> void:
	_base = ColorRect.new()
	_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_base)
	_pic = _picture()
	_sharp = _picture()
	_brush = ColorRect.new()
	_brush.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brush.material = ShaderMaterial.new()
	_wood = Node2D.new()
	_wood.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var w: ShaderMaterial = ShaderMaterial.new()
	w.shader = HOUSE
	w.set_shader_parameter("light", LIGHT)
	_wood.material = w
	_wood.draw.connect(_draw_wood)
	add_child(_wood)


func _picture() -> TextureRect:
	var t: TextureRect = TextureRect.new()
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	t.hide()
	add_child(t)
	return t


func _ready() -> void:
	get_viewport().size_changed.connect(_on_resized)


func _on_resized() -> void:
	if done and _world != PLANT and _scale_wanted() > _k * 1.25:
		_paint(false)


func _exit_tree() -> void:
	_serial += 1


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_brush) and _brush.get_parent() == null:
		_brush.free()


# how sharp the picture should be: a little finer than the screen shows it, within what a phone's memory should bear
func _scale_wanted() -> float:
	var k: float = get_screen_transform().get_scale().x * 1.2
	if _world == COUNTRY:
		k = maxf(k, 2.6)                   # Headlights is played zoomed in
	var most: float = sqrt(7.0e6 / maxf(_field.size.x * _field.size.y, 1.0))
	return clampf(minf(k, most), 0.5, 4000.0 / maxf(_field.size.x, _field.size.y))


# the whole ground at once, small: the heights' view stands inside the lit one's, so the engine draws it first, both before the screen of this frame
func _sketch() -> void:
	var k: float = minf(sqrt(SOFT_PIXELS / maxf(_field.size.x * _field.size.y, 1.0)), 1.0)
	var px: Vector2i = Vector2i((_field.size * k).ceil())
	var where: Vector4 = Vector4(_field.position.x, _field.position.y, float(px.x) / k, float(px.y) / k)
	var views: Array = []
	for turn in 2:                             # the lit one, then the heights inside it
		var vp: SubViewport = SubViewport.new()
		vp.disable_3d = true
		vp.size = px
		vp.transparent_bg = turn == 1
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		var m: ShaderMaterial = _brush.material.duplicate()
		m.set_shader_parameter("whole", where)
		m.set_shader_parameter("area", where)
		m.set_shader_parameter("fine_", k)
		m.set_shader_parameter("lighting", turn == 0)
		var c: ColorRect = ColorRect.new()
		c.size = Vector2(px)
		c.material = m
		vp.add_child(c)
		(self if turn == 0 else views[0] as Node).add_child(vp)
		views.append(vp)
	(((views[0] as Node).get_child(0) as ColorRect).material as ShaderMaterial).set_shader_parameter("heights", (views[1] as SubViewport).get_texture())
	if _soft != null and is_instance_valid(_soft):
		_soft.queue_free()
	_soft = views[0]
	_pic.texture = _soft.get_texture()
	_pic.size = Vector2(px) / k
	_pic.show()
	_sharp.hide()
	_wood.show()


func _paint(fresh: bool) -> void:
	_serial += 1
	var mine: int = _serial
	if fresh:
		done = false
	for i in 2:                               # the board's camera takes its place first
		await get_tree().process_frame
		if mine != _serial or not is_inside_tree():
			return
	var t0: int = Time.get_ticks_msec()
	var slow: float = 0.0
	var k: float = _scale_wanted()
	var px: Vector2i = Vector2i((_field.size * k).ceil())
	var m: ShaderMaterial = _brush.material
	m.set_shader_parameter("whole", Vector4(_field.position.x, _field.position.y, float(px.x) / k, float(px.y) / k))
	m.set_shader_parameter("fine_", k)
	var pics: Array = []                       # the heights, then the ground lit from them
	var rows: int = maxi(16, int(60000.0 / px.x))
	for turn in 2:
		var vp: SubViewport = SubViewport.new()
		vp.disable_3d = true
		vp.size = px
		vp.transparent_bg = turn == 0
		vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if _brush.get_parent() != null:
			_brush.get_parent().remove_child(_brush)
		vp.add_child(_brush)
		add_child(vp)
		pics.append(vp)
		m.set_shader_parameter("lighting", turn == 1)
		if turn == 1:
			m.set_shader_parameter("heights", (pics[0] as SubViewport).get_texture())
		var y: int = 0
		while y < px.y:
			var h: int = mini(rows, px.y - y)
			_brush.position = Vector2(0, y)
			_brush.size = Vector2(px.x, h)
			m.set_shader_parameter("area", Vector4(_field.position.x, _field.position.y + float(y) / k, float(px.x) / k, float(h) / k))
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			var from: int = Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			if mine != _serial or not is_inside_tree():
				if _brush.get_parent() == vp:
					vp.remove_child(_brush)
				for q: SubViewport in pics:
					q.queue_free()
				return
			var ms: float = float(Time.get_ticks_usec() - from) / 1000.0
			slow = maxf(slow, ms)
			y += h
			if y > h:                               # (the first band's time is the shader being compiled)
				rows = clampi(int(rows * (1.6 if ms < 22.0 else (1.0 if ms < 34.0 else 0.6))), 12, 900)
	_brush.get_parent().remove_child(_brush)
	m.set_shader_parameter("heights", null)
	(pics[0] as Node).queue_free()
	var lit: SubViewport = pics[1]
	_k = k
	_sharp.texture = lit.get_texture()
	_sharp.size = Vector2(px) / k
	_sharp.modulate.a = 0.0
	_sharp.show()
	var tw: Tween = create_tween()
	tw.tween_property(_sharp, "modulate:a", 1.0, 0.25)
	await tw.finished
	if mine != _serial or not is_inside_tree():
		if is_instance_valid(lit):
			lit.queue_free()
		return
	# the full one takes the soft one's place, and the soft one's memory is given back
	_pic.texture = _sharp.texture
	_pic.size = _sharp.size
	_sharp.hide()
	_sharp.texture = null
	for old: SubViewport in [_vp, _soft]:
		if old != null and is_instance_valid(old):
			old.queue_free()
	_vp = lit
	_soft = null
	done = true
	if OS.get_environment("ROAD_TIME") != "":
		print("ROADPAINT ", px, " in ", Time.get_ticks_msec() - t0, " ms, slowest frame ", slow)
	sig_done.emit()


func _lay(field: Control, board: Array, game: Object, world: int, look: int, seed_i: int, lamps: Array) -> void:
	_field = field
	_look = look
	_world = world
	_base.visible = world != PLANT       # (Air Tubes draws its own floor)
	field.modulate = Color.WHITE
	var tile: float = float(game.tile_size)
	var rows: int = board.size()
	var cols: int = board[0].size()
	var img: Image = Image.create(cols, rows, false, Image.FORMAT_L8)
	for y in rows:
		for x in cols:
			var c: Variant = board[y][x]
			img.set_pixel(x, y, Color.WHITE if _open(c) else Color.BLACK)
	var from: Vector2 = game.board_to_px(Vector2i.ZERO) - Vector2(tile, tile) * 0.5
	_base.size = field.size
	_base.color = [[Color(0.24, 0.36, 0.16), Color(0.05, 0.08, 0.09), Color(0.15, 0.21, 0.14)], [Color(0.24, 0.36, 0.16), Color(0.05, 0.08, 0.09), Color(0.15, 0.21, 0.14)],
		[Color(0.24, 0.36, 0.16), Color(0.05, 0.08, 0.09), Color(0.15, 0.21, 0.14)], [Color(0.24, 0.36, 0.16)], [Color.BLACK, Color(0.06, 0.06, 0.08)], [Color.BLACK]][world][look]
	var m: ShaderMaterial = _brush.material
	m.shader = _shader_for(world)
	m.set_shader_parameter("cells", ImageTexture.create_from_image(img))
	m.set_shader_parameter("cells_at", from)
	m.set_shader_parameter("cells_size", Vector2(cols, rows))
	m.set_shader_parameter("tile", tile)
	m.set_shader_parameter("R", 4.0 if world >= COURT else 8.0)
	m.set_shader_parameter("look", look)
	var spots: Array = []
	for i in 24:
		spots.append(Vector4(lamps[i].x, lamps[i].y - 4.0, 1.0, 0.0) if i < lamps.size() else Vector4.ZERO)
	m.set_shader_parameter("lamps", spots)
	m.set_shader_parameter("lamp_count", mini(lamps.size(), 24))
	var w: ShaderMaterial = _wood.material
	w.set_shader_parameter("day", [1.0, 0.20, 0.52][look] if world != PLANT else 0.80)
	w.set_shader_parameter("warm", [0.0, 1.0, 0.0][look] if world != DUNGEON else 0.55)
	w.set_shader_parameter("glow", 0.0)
	w.set_shader_parameter("tone", [Vector3.ONE, Vector3(0.62, 0.80, 1.25), Vector3(0.90, 1.0, 1.08)][look])
	_plant(board, from, tile, world, seed_i, lamps)
	_wood.position = -field.position
	_wood.queue_redraw()
	if world == PLANT:
		done = true
	else:
		_sketch()
		_paint(true)


# does the road (or the floor) run here? On to a dock too, but in Detour only to one in use: its other docks are never shown
func _open(c: Variant) -> bool:
	return c.ispipe or (c.istarget and (_world < COURT or _world == PLANT or c.target.is_receiver or c.target.is_sender))


# is any road or dock under this rectangle?
func _on_board(board: Array, from: Vector2, tile: float, r: Rect2) -> bool:
	var a: Vector2i = Vector2i(((r.position - from) / tile).floor())
	var b: Vector2i = Vector2i(((r.end - from) / tile).floor())
	for y in range(maxi(a.y, 0), mini(b.y, board.size() - 1) + 1):
		for x in range(maxi(a.x, 0), mini(b.x, board[0].size() - 1) + 1):
			if _open(board[y][x]):
				return true
	return false


func _plant(board: Array, from: Vector2, tile: float, world: int, seed_i: int, lamps: Array) -> void:
	_things.clear()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_i * 7919 + board.size() * 31 + board[0].size()
	var land: Rect2 = Rect2(_field.position, _field.size)
	var bag: Array = []
	for g: Array in GROWS[world]:
		for i in int(g[1]):
			bag.append(g[0])
	var groves: FastNoiseLite = FastNoiseLite.new()
	groves.seed = seed_i
	groves.frequency = 0.006
	var taken: Array = []
	var tries: int = int(land.get_area() / 900.0)
	var few: Dictionary = {FOUNTAIN: 1, BENCH: 3, HAY: 3, LOGS: 2, TULIPS: 6, URN: 6, COLUMN: 4, TANK: 5, DRUMS: 6, CRATES: 6, VALVE: 5}
	for i in tries:
		var at: Vector2 = land.position + Vector2(rng.randf(), rng.randf()) * land.size
		var what: int = bag[rng.randi() % bag.size()]
		var sz: float = rng.randf_range(0.84, 1.16) if what < BENCH and what != ROCKS else 1.0
		if few.has(what) and int(few[what]) <= 0:
			continue
		var tall: bool = what <= SPRUCE
		if tall and groves.get_noise_2dv(at) < rng.randf_range(-0.35, 0.15):
			continue
		if not tall and rng.randf() < 0.45 and world != PLANT:
			continue
		if world == PLANT:
			sz = 1.25
		var reach: Vector3 = REACH[what] * sz
		var box: Rect2 = Rect2(at.x - reach.x, at.y - reach.y, reach.x * 2.0, reach.y + reach.z)
		if _on_board(board, from, tile, box.grow([15.0, 15.0, 9.0, 7.0, 10.0, 12.0][world])):
			continue
		# (its shadow falls to the lower right: a little over a road is right, a road in the dark is not)
		if tall and _on_board(board, from, tile, Rect2(at + Vector2(6, 0), Vector2(reach.x * 1.3, reach.x * 0.7))):
			continue
		var close: bool = false
		for t: Array in taken:
			if ((t[0] as Vector2) - at).length() < (float(t[1]) + reach.x) * (0.86 if tall else 1.05):
				close = true
				break
		if close:
			continue
		if few.has(what):
			few[what] = int(few[what]) - 1
		taken.append([at, reach.x])
		_things.append([what, at, sz, _leaf(what, world, rng)])
	for l: Variant in lamps:
		_things.append([BRAZIER if world == DUNGEON else LAMP, l, 0.92, Color.WHITE])
	_things.sort_custom(func(a: Array, b: Array) -> bool: return a[1].y < b[1].y)


func _leaf(what: int, world: int, rng: RandomNumberGenerator) -> Color:
	var c: Color = Color(0.36, 0.58, 0.20)
	match what:
		OAK:
			c = Color(0.34, 0.55, 0.19)
		ELM:
			c = Color(0.44, 0.62, 0.22)
		APPLE:
			c = Color(0.42, 0.63, 0.25)
		LIME:
			c = Color(0.52, 0.68, 0.24)
		FIR, SPRUCE:
			c = Color(0.20, 0.45, 0.30)
		FERN, URN:
			c = Color(0.34, 0.62, 0.22)
		BUSH, BLOOM, TOPIARY:
			c = Color(0.30, 0.56, 0.24)
	if what in [ELM, LIME] and world != COUNTRY and rng.randf() < 0.22:
		c = Color(0.78, 0.50, 0.16)          # one turned gold
	return c.lerp(Color(0.50, 0.62, 0.20), rng.randf() * 0.25)


func _draw_wood() -> void:
	var side: float = PIC.get_width() / 4.0
	for t: Array in _things:
		var k: float = t[2]
		var what: int = t[0]
		var at: Vector2 = t[1]
		@warning_ignore("integer_division")
		_wood.draw_texture_rect_region(PIC, Rect2(at + Vector2(-VIEW * 0.5, -VIEW * 0.5 - FRAME_UP) * k, Vector2(VIEW, VIEW) * k),
			Rect2(side * float(what % 4), side * float(what / 4), side, side), t[3])
