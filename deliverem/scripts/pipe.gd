extends Area2D

var board_pos := Vector2i.ZERO

func _ready() -> void:
	# var rng = RandomNumberGenerator.new()
	# $PipeImageLR.rotation = rng.randi_range(0,3)*PI/2.0
	_dress_road()

func set_rot(board):
	var p = board_pos
	var r = p.x+1 < DeliveremG.game.board_size.x and board[p.y][p.x+1].ispipe
	var d = p.y+1 < DeliveremG.game.board_size.y and board[p.y+1][p.x].ispipe
	var l = p.x > 0 and board[p.y][p.x-1].ispipe
	var u = p.y > 0 and board[p.y-1][p.x].ispipe
	_open = [r, d, l, u]
	# a road end that runs into a dock is open for the curbs: the dock covers it, and a curb across
	# it showed as a light line at the dock's edge
	for k in 4:
		var nq: Vector2i = p + [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP][k]
		if not _open[k] and RoadCorners.kind(board, nq) == 2:
			_open[k] = true
	_diag = []
	for i in 4:
		var q: Vector2i = p + [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP][i] \
			+ [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP][(i + 1) % 4]
		_diag.append(q.y >= 0 and q.y < board.size() and q.x >= 0 and q.x < board[q.y].size() and board[q.y][q.x].ispipe)
	_fillets = RoadCorners.corners(board, p)
	_trim = RoadCorners.trims(board, p)
	_convex = RoadCorners.convex(board, p)
	if _mat != null:
		var rc: Vector4 = Vector4.ZERO
		for i: int in _convex:
			rc[i] = 1.0
		_mat.set_shader_parameter("round_corners", rc)
		_mat.set_shader_parameter("round_r", RoadCorners.R)
		_mat.set_shader_parameter("open_sides", Vector4(1.0 if r else 0.0, 1.0 if d else 0.0,
			1.0 if l else 0.0, 1.0 if u else 0.0))
	if _curb != null:
		_curb.queue_redraw()
	if _fill != null:
		_fill.queue_redraw()
	if d and u and r and l:
		$PipeImageLR.hide()
		$PipeImage4.show()
	elif d and r and l:
		$PipeImageLR.hide()
		$PipeImageURD.show()
		$PipeImageURD.rotation = PI/2.0
	elif d and r and u:
		$PipeImageLR.hide()
		$PipeImageURD.show()
		$PipeImageURD.rotation = 0
	elif u and r and l:
		$PipeImageLR.hide()
		$PipeImageURD.show()
		$PipeImageURD.rotation = -PI/2.0
	elif d and l and u:
		$PipeImageLR.hide()
		$PipeImageURD.show()
		$PipeImageURD.rotation = PI		
	elif d and u:
		$PipeImageLR.rotation = PI/2.0
	elif r and l:
		$PipeImageLR.rotation = 0
	elif d and r:
		$PipeImageLR.hide()
		$PipeImageRD.show()
		$PipeImageRD.rotation = 0
	elif d and l:
		$PipeImageLR.hide()
		$PipeImageRD.show()
		$PipeImageRD.rotation = PI/2.0
	elif u and l:
		$PipeImageLR.hide()
		$PipeImageRD.show()
		$PipeImageRD.rotation = PI
	elif u and r:
		$PipeImageLR.hide()
		$PipeImageRD.show()
		$PipeImageRD.rotation = -PI/2.0
	elif d or u:
		$PipeImageLR.rotation = PI/2.0
	elif r or l:
		$PipeImageLR.rotation = 0

# The road is asphalt (asphalt.gdshader, one material shared by every road sprite, the yellow
# markings kept) with a concrete CURB wherever it meets something that is not road (_draw_curb, from
# the neighbors set_rot finds). It was flat gray straight onto the lawn.
static var _asphalt: ShaderMaterial = null
var _open: Array = [true, true, true, true]       # r, d, l, u: is there road that way
var _diag: Array = [true, true, true, true]       # road at the corner between side i and side i+1
var _curb: Node2D = null
var _fill: Node2D = null
var _mat: ShaderMaterial = null
var _convex: Array = []                           # rounded OUTER corners (scripts/road_corners.gd)
var _fillets: Array = []                          # rounded inside corners (scripts/road_corners.gd)
var _trim: Array = [[false, false], [false, false], [false, false], [false, false]]

func _dress_road() -> void:
	if _asphalt == null:
		_asphalt = ShaderMaterial.new()
		_asphalt.shader = preload("res://deliverem/scripts/asphalt.gdshader")
	# this tile's own copy: its outer corners are rounded by a uniform (RoadCorners.convex)
	# the theme's weather (night, rain) on the asphalt; the shared material is set too, for the fillets
	_asphalt.set_shader_parameter("weather", DeliveremG.look)
	_mat = _asphalt.duplicate()
	for sp: Sprite2D in [$PipeImageLR, $PipeImage4, $PipeImageURD, $PipeImageRD]:
		sp.material = _mat
	_curb = Node2D.new()
	_curb.draw.connect(_draw_curb)
	add_child(_curb)
	move_child(_curb, $PipeImageRD.get_index() + 1)
	# above every road surface: a curved curb's ends lie over the neighboring tiles, and a neighbor
	# drawn later used to cover them (the breaks in the outline)
	_curb.z_index = 1
	# the asphalt a rounded inside corner adds (scripts/road_corners.gd), in the road's own material
	_fill = Node2D.new()
	_fill.material = _asphalt
	_fill.draw.connect(_draw_fillets)
	add_child(_fill)
	move_child(_fill, _curb.get_index())

# The curbs JOIN at every corner. Each closed side gets a strip (1.5 px) along its edge and a
# shadow (3.0 px) falling onto the road. Where two closed sides meet on one tile (a bend) the strips are
# MITERED -- each ends on the 45-degree diagonal -- so they meet without overlapping; where two open
# sides meet but the tile across the corner is not road (the inside corner of a junction or a bend
# seen from outside), this tile draws the small corner piece that joins its two neighbors' strips,
# with the lit edge and the shadow carried round it. Kept THIN and close to the surface's own
# tone: at 4-8 px with a bright stone and a lit line they read as thick walls and distracted from
# play (user, 2026-10-25). Drawn first as plain full-length strips, they
# overlapped on bends and left a square hole at every inside corner.
# The depot stands on this cell (the truck starts here): its road is not drawn, or it showed past
# the depot's outer end (the depot's pad sits a little toward the board).
func hide_surface() -> void:
	# hidden, not made transparent: the asphalt shader sets COLOR itself and ignores modulate
	for sp: Sprite2D in [$PipeImageLR, $PipeImage4, $PipeImageURD, $PipeImageRD]:
		sp.visible = false
	if _curb != null:
		_curb.hide()
	if _fill != null:
		_fill.hide()

func _draw_fillets() -> void:
	for i: int in _fillets:
		_fill.draw_colored_polygon(RoadCorners.polygon(i, 20.0), Color.WHITE)

func _draw_curb() -> void:
	var t: float = 20.0
	var cw: float = 1.5
	var sh: float = 3.0
	var stone: Color = Color(0.52, 0.51, 0.49)
	var lit: Color = Color(0.80, 0.79, 0.75, 0.35)
	# the curbs in the theme's light: dim and cool at night, darker and wet in the rain
	if DeliveremG.look == DeliveremLevelConfig.LOOK_NIGHT:
		stone = Color(0.27, 0.29, 0.34)
		lit = Color(0.55, 0.60, 0.72, 0.25)
	elif DeliveremG.look == DeliveremLevelConfig.LOOK_RAIN:
		stone = Color(0.38, 0.39, 0.40)
		lit = Color(0.80, 0.84, 0.90, 0.45)
	var shade: Color = Color(0, 0, 0, 0.22)
	var clear: Color = Color(shade, 0.0)
	var shade_cols: PackedColorArray = PackedColorArray([shade, shade, clear, clear])
	var dirs: Array = [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]
	for i in 4:
		if _open[i]:
			continue
		var n: Vector2 = dirs[i]
		var side: Vector2 = dirs[(i + 1) % 4]
		var ka: float = 0.0 if _open[(i + 1) % 4] else 1.0     # the side at end a closed too: miter
		var kb: float = 0.0 if _open[(i + 3) % 4] else 1.0
		var a: Vector2 = n * t + side * t
		var b: Vector2 = n * t - side * t
		if _convex.has(i):
			a -= side * RoadCorners.R
			ka = 0.0
		if _convex.has((i + 3) % 4):
			b += side * RoadCorners.R
			kb = 0.0
		if _trim[i][0]:
			a -= side * RoadCorners.R
		if _trim[i][1]:
			b += side * RoadCorners.R
		var ai: Vector2 = a - n * cw - side * cw * ka
		var bi: Vector2 = b - n * cw + side * cw * kb
		var ao: Vector2 = a - n * (cw + sh) - side * (cw + sh) * ka
		var bo: Vector2 = b - n * (cw + sh) + side * (cw + sh) * kb
		_curb.draw_polygon(PackedVector2Array([ai, bi, bo, ao]), shade_cols)
		_curb.draw_colored_polygon(PackedVector2Array([a, b, bi, ai]), stone)
		_curb.draw_line(ai, bi, lit, 1.0)
	for i in 4:
		var j: int = (i + 1) % 4
		if not _open[i] or not _open[j] or _diag[i]:
			continue
		if _fillets.has(i):
			RoadCorners.draw_arc_curb(_curb, i, t, cw, sh, stone, lit, shade)
			continue
		var e1: Vector2 = dirs[i]
		var e2: Vector2 = dirs[j]
		var c: Vector2 = (e1 + e2) * t
		var p1: Vector2 = c - e1 * cw
		var p2: Vector2 = c - e2 * cw
		var pin: Vector2 = c - (e1 + e2) * cw
		var pout: Vector2 = pin - (e1 + e2) * sh
		_curb.draw_polygon(PackedVector2Array([p1, pin, pout, p1 - e1 * sh]), shade_cols)
		_curb.draw_polygon(PackedVector2Array([p2, pin, pout, p2 - e2 * sh]), shade_cols)
		_curb.draw_colored_polygon(PackedVector2Array([c, p1, pin, p2]), stone)
		_curb.draw_line(p1, pin, lit, 1.0)
		_curb.draw_line(p2, pin, lit, 1.0)
	for i: int in _convex:
		RoadCorners.draw_convex(_curb, i, t, cw, sh, stone, lit, shade)


# what of this tile never changes while a board is played -- the road, its curb and its rounded corners -- for the level's
# baked ground (level.gd _bake_ground, 2026-12-24)
func still_parts() -> Array:
	return [$PipeImageLR, $PipeImage4, $PipeImageURD, $PipeImageRD, _fill, _curb]
