class_name PneumoPipe
extends Area2D
const UNSEEN: GDScript = preload("res://scripts/unseen.gd")

var board_pos = Vector2i.ZERO

# THE TUBES ARE WORN CLEAR PLASTIC, drawn for the whole network at once by `tube_net.gdshader` (level._build_tube_net,
# 2026-12-07): scratches, scuffs, smudges and grime that change along the tubes, so no stretch repeats. A tile only works
# out its own outline (set_rot) and hands it over (`net_bits`); it draws nothing itself. Until then each tile drew clear
# glass -- a faint tint, a thin bright wall, a sheen -- the same in every cell ("not something without variations", the
# author). The shared road art underneath is kept for its shape only and made invisible. History: asphalt with a dashed
# line and thick stone walls; flat gray with thin walls ("just blocks of gray"); shaded opaque tubes with couplings and
# junction boxes ("way too distracting -- we need to remember the game", the author 2026-10-25).
#
# EVERY INSIDE CORNER IS ROUNDED, outward: where two tubes meet and the cell between them is empty,
# the corner is cut by an arc of FILLET_R into that empty cell (`fillet_corners`), so the tube
# widens into the empty side and never loses any of its own width. The tile that owns the corner
# carries the arc; its two neighbors stop their straight walls FILLET_R short of the corner
# (`_trim`). The floor runs under it all (see-through, `plant_floor.gdshader`) and the
# empty cell's rims stop short too (empty_space.gd).
var _open: Array = [true, true, true, true]       # r, d, l, u: is there tube that way
var _diag: Array = [true, true, true, true]       # tube at the corner between side i and side i+1
var _fillet: Array = [false, false, false, false]   # inside corner i (between side i and i+1) rounded
# per side: [end a, end b] of its wall stops short, because a neighbor rounds the corner there
var _trim: Array = [[false, false], [false, false], [false, false], [false, false]]

const T: float = 20.0                                  # half a tile
const DIRS: Array = [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]
const STEPS: Array = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const FILLET_R: float = 6.0
const ARC_SEGS: int = 10

static func _kind(board: Array, q: Vector2i) -> int:
	if q.y < 0 or q.y >= board.size() or q.x < 0 or q.x >= board[q.y].size():
		return -1
	if board[q.y][q.x].ispipe:
		return 1
	return 2 if board[q.y][q.x].istarget else 0

# The inside corners of tube cell `p` that are rounded: corner i lies between side i and side i+1,
# and is rounded when the tube runs both ways from it and the cell across the corner is plain
# empty floor (not tube, not a dock, not off the board).
static func fillet_corners(board: Array, p: Vector2i) -> Array:
	var out: Array = []
	for i in 4:
		var j: int = (i + 1) % 4
		if _kind(board, p + STEPS[i]) == 1 and _kind(board, p + STEPS[j]) == 1 \
				and _kind(board, p + STEPS[i] + STEPS[j]) == 0:
			out.append(i)
	return out

# The plain bit a rounded corner adds, outside the owner's own tile: from the corner point along
# both walls by FILLET_R, and back along the arc. Local to the owning tile's center.
static func fillet_polygon(i: int, half: float) -> PackedVector2Array:
	var e1: Vector2 = DIRS[i]
	var e2: Vector2 = DIRS[(i + 1) % 4]
	var c: Vector2 = (e1 + e2) * half
	var m: Vector2 = c + (e1 + e2) * FILLET_R
	var pts: PackedVector2Array = PackedVector2Array([c])
	for k in ARC_SEGS + 1:
		var t: float = float(k) / float(ARC_SEGS)
		var v: Vector2 = (-e2).slerp(-e1, t)
		pts.append(m + v * FILLET_R)
	return pts

func _ready() -> void:
	for sp: Sprite2D in [$PipeImageLR, $PipeImage4, $PipeImageURD, $PipeImageRD]:
		sp.self_modulate = Color(1, 1, 1, 0)
		UNSEEN.mute(sp)

# This tile's outline for tube_net.gdshader, one RGBA8 texel: r 1 (a tube), g the sides that are walls (bit i: side i),
# b the wall ends that stop short for a neighbor's rounded corner (bit 2i: side i's end a, toward side i+1; bit 2i+1:
# end b), a the rounded inside corners (bit i: corner i, between side i and i+1) and, in bits 4-7, the corner POSTS --
# the tube runs both ways from the corner but the cell across it is no tube and the corner is not rounded. Bit 4 of g:
# a JUNCTION (three or four ways out) -- open, no plastic over it (2026-12-07, the author: capsules pass the junctions in
# full color, and are inside plastic only in the ducts between them).
func net_bits() -> Color:
	var walls: int = 0
	var trims: int = 0
	var corners: int = 0
	for i in 4:
		var j: int = (i + 1) % 4
		if not _open[i]:
			walls |= 1 << i
		if _trim[i][0]:
			trims |= 1 << (2 * i)
		if _trim[i][1]:
			trims |= 1 << (2 * i + 1)
		if _open[i] and _open[j] and not _diag[i]:
			corners |= (1 << i) if _fillet[i] else (1 << (4 + i))
	var ways: int = 0
	for i in 4:
		ways += 1 if _open[i] else 0
	if ways >= 3:
		walls |= 16
	return Color8(1, walls, trims, corners)

func set_rot(board):
	var p = board_pos
	var r = p.x+1 < PneumoG.game.board_size.x and board[p.y][p.x+1].ispipe
	var d = p.y+1 < PneumoG.game.board_size.y and board[p.y+1][p.x].ispipe
	var l = p.x > 0 and board[p.y][p.x-1].ispipe
	var u = p.y > 0 and board[p.y-1][p.x].ispipe
	_open = [r, d, l, u]
	# a tube's dead end next to a sender or receiver runs on into it, so it is drawn open that way,
	# not capped (drawing only; this changes nothing a capsule does)
	var n_open: int = 0
	for k in 4:
		n_open += 1 if _open[k] else 0
	if n_open == 1:
		for k in 4:
			var q: Vector2i = p + [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP][k]
			if not PneumoG.game.in_board(q) or board[q.y][q.x].istarget:
				_open[k] = true
	_diag = []
	for i in 4:
		var q: Vector2i = p + [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP][i] \
			+ [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP][(i + 1) % 4]
		_diag.append(q.y >= 0 and q.y < board.size() and q.x >= 0 and q.x < board[q.y].size() and board[q.y][q.x].ispipe)
	_fillet = [false, false, false, false]
	for i in fillet_corners(board, p):
		_fillet[i] = true
	# A closed side's wall stops short at an end where the neighbor along it rounds the corner: that
	# neighbor's tube runs on across the closed side's cell (see fillet_corners, seen from there).
	for i in 4:
		var n: Vector2i = STEPS[i]
		var sa: Vector2i = STEPS[(i + 1) % 4]
		var sb: Vector2i = STEPS[(i + 3) % 4]
		var plain: bool = _kind(board, p + n) == 0
		_trim[i] = [plain and _kind(board, p + sa) == 1 and _kind(board, p + sa + n) == 1,
			plain and _kind(board, p + sb) == 1 and _kind(board, p + sb + n) == 1]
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

