extends "res://scripts/menu_poster3d.gd"

# COUPLES' OPENING POSTER (main.gd menu_backdrop(); a real 3-D world, see scripts/menu_poster3d.gd): A NATURALIST'S
# WORKTABLE AT NIGHT, seen across it (a card table in a parlor before -- the author: "stay as far from anything that remotely
# suggests gambling as possible", 2026-11-20). The table and the study round it are RAY-MARCHED since 2026-12-28 (devtools/scenes/
# couples.glsl, make_behind.py): a moonlit window, bookcases, an oil lamp whose light flickers live, dust in it, a skull, an
# ammonite, a notebook. On the table the game's own dino cards (the shared card, as old prints) laid out in a GRID, as in
# the game, each lying flat in the table's perspective (placed by the 3-D camera) -- and among them, two that are THE
# SAME. A soft pool of light goes from card to card, looking; when it comes to the second of the two, both glow, rise
# off the table and stand up toward you side by side, a moment, and lie back down in their places. The table and room
# are pictures (`menu_table.webp`, `menu_table_d.webp`); the cards load on threads and fade in as their photos arrive.
# Made up, never the board.

const CARD: GDScript = preload("res://shared/scripts/card.gd")
const COLS: int = 4
const ROWS: int = 4
const CW: float = 122.0                 # a card's size on the table (units)
const CH: float = 172.0
const PITCH: Vector2 = Vector2(146.0, 198.0)
const GRID_Z: float = -60.0            # the grid's center
# the pictures, row by row: THREE COUPLES among them, found one after another (the author: more couples, and hardly a
# moment with none picked out) -- cards 5 and 14, 12 and 2, 3 and 8
const PICS: Array = [3, 14, 8, 27, 11, 21, 19, 5, 27, 30, 33, 9, 8, 36, 21, 40]
const PAIRS: Array = [[5, 14], [12, 2], [3, 8]]
const ROUND: float = 4.2                # one couple: the light finds it, it rises and meets, lies back down
const CYCLE: float = 12.6
# THE SEARCH, slow enough to follow (it hopped card to card in 0.1 s -- the author: "a brief flash ... too brief and
# minimal to understand", 2026-11-20): the light GLIDES to a card in SEARCH_GLIDE and RESTS on it SEARCH_REST -- a
# card it glances at, the couple's first (which lights), its second (which lights) -- then the two rise
const SEARCH_GLIDE: float = 0.45
const SEARCH_REST: float = 0.3
# each round's quick search: a card it glances at, then the couple's first and second
const GLANCE: Array = [9, 6, 15]

var _layer: Node2D = null
var _under: Control = null
var _cards: Array = []
var _pending: Dictionary = {}       # path -> [card indexes]

func _setup() -> void:
	super._setup()
	if bake_mode:
		return
	_under = Control.new()
	_under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_under.set_anchors_preset(Control.PRESET_FULL_RECT)
	_under.draw.connect(func() -> void: _draw_under(_under))
	add_child(_under)
	_layer = Node2D.new()
	add_child(_layer)
	if _top != null:
		move_child(_top, get_child_count() - 1)

func _make_cards(n: int) -> void:
	for _i in n:
		if _cards.size() >= PICS.size():
			return
		var k: int = _cards.size()
		var c: Node2D = CARD.new()
		_layer.add_child(c)
		c.call("set_frame", 8, 8)
		# a couple's two prints are never scorched alike (that would give them away): opposite sides
		var side: int = k % 4
		for pr in PAIRS:
			if (pr as Array)[1] == k:
				side = ((pr as Array)[0] % 4 + 2) % 4
		c.set("burn_side", side)
		c.call("set_photo", true)
		c.visible = false
		_cards.append(c)
		var p: String = "res://art/dinos/dino%d.jpg" % int(PICS[k])
		if ResourceLoader.exists(p):
			if not _pending.has(p):
				_pending[p] = []
				ResourceLoader.load_threaded_request(p)
			(_pending[p] as Array).append(k)

func _home(k: int) -> Vector3:
	var col: int = k % COLS
	var row: int = k / COLS
	return Vector3((float(col) - (COLS - 1) * 0.5) * PITCH.x, 1.0, GRID_Z + (float(row) - (ROWS - 1) * 0.5) * PITCH.y)

# where card k's center is, how far it has stood up (0 flat, 1 up), how much it glows
func _pose(k: int) -> Array:
	var c: Vector3 = _home(k)
	var stand: float = 0.0
	var glow_k: float = 0.0
	for r in PAIRS.size():
		var pi: int = (PAIRS[r] as Array).find(k)
		if pi < 0:
			continue
		var v: float = fmod(t, CYCLE) - float(r) * ROUND
		if v < -1.0:
			v += CYCLE
		# each lights as the light comes to rest on it; both rise once the second is found, meet for most of the round,
		# and lie back down as the next search begins
		var lit_at: float = (SEARCH_GLIDE + SEARCH_REST) * float(pi + 1) + SEARCH_GLIDE
		glow_k = smoothstep(lit_at - 0.05, lit_at + 0.15, v) * (1.0 - smoothstep(4.0, 4.4, v))
		var go: float = smoothstep(2.25, 2.75, v) * (1.0 - smoothstep(3.7, 4.2, v))
		var meet: Vector3 = Vector3((-0.56 if pi == 0 else 0.56) * CW * 1.1, 170.0, GRID_Z + 120.0)
		c = c.lerp(meet, go)
		stand = go
	return [c, stand, glow_k]

# the card's plane on the screen: an affine map of its local pixels (x across, y down from its top edge) taken from the
# 3-D camera at its center -- so it lies in the table's perspective, or stands up toward you
func _card_xform(c: Vector3, stand: float, w_px: float, h_px: float) -> Transform2D:
	var a: float = deg_to_rad(78.0) * stand
	var down: Vector3 = Vector3(0.0, -sin(a), cos(a))
	var top_c: Vector3 = c - down * CH * 0.5
	var o: Vector2 = screen_of(top_c)
	var ex: Vector2 = (screen_of(top_c + Vector3(CW * 0.5, 0.0, 0.0)) - o) / (w_px * 0.5)
	var ey: Vector2 = (screen_of(top_c + down * CH * 0.5) - o) / (h_px * 0.5)
	return Transform2D(ex, ey, o)

func _tick(delta: float) -> void:
	super._tick(delta)
	if bake_mode or _layer == null:
		return
	_make_cards(3)
	for path in _pending.keys():
		var st: int = ResourceLoader.load_threaded_get_status(path)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			var tex: Texture2D = ResourceLoader.load_threaded_get(path)
			for k in _pending[path]:
				var cc: Node2D = _cards[k]
				cc.set("fit", 1)
				cc.set("fixed_aspect", CH / CW)
				cc.call("setup", tex, Color(1, 1, 1))
				cc.call("set_width", 200.0)
				cc.set_meta("photo", true)
				cc.modulate.a = 0.0
			_pending.erase(path)
		elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_pending.erase(path)
	# the standing pair drawn over the rest
	var srch: Array = _search()
	for k in _cards.size():
		var c: Node2D = _cards[k]
		if not c.has_meta("photo"):
			continue
		c.visible = true
		c.modulate.a = fade_in(true, c.modulate.a, delta)
		var pose: Array = _pose(k)
		c.transform = _card_xform(pose[0], pose[1], 200.0, float(c.call("card_height")))
		# the light on it: the searching light passing over, or its own once found -- warmer and brighter
		var lit: float = _card_light(k, srch, float(pose[2]))
		c.modulate = Color(1.0 + 0.30 * lit, 1.0 + 0.24 * lit, 1.0 + 0.12 * lit, c.modulate.a)
		c.z_index = 10 if float(pose[1]) > 0.02 else 0
	_under.queue_redraw()

# under the cards: each card's contact shadow on the table (spreading and paling as the pair rises), the light pool
# that searches the grid, and the couple's glow
# THE SEARCHING LIGHT now: where it is on the table and how strong -- from the last couple to a card it glances at, to
# this couple's first, its second, gliding and resting on each
func _search() -> Array:
	var u: float = fmod(t, CYCLE)
	var r: int = int(u / ROUND)
	var v: float = u - float(r) * ROUND
	var prev: int = (PAIRS[(r + PAIRS.size() - 1) % PAIRS.size()] as Array)[1]
	var hops: Array = [prev, GLANCE[r], (PAIRS[r] as Array)[0], (PAIRS[r] as Array)[1]]
	var step: float = SEARCH_GLIDE + SEARCH_REST
	var hi: int = clampi(int(floor(v / step)), 0, hops.size() - 2)
	var hu: float = smoothstep(0.0, 1.0, clampf((v - float(hi) * step) / SEARCH_GLIDE, 0.0, 1.0))
	var at: Vector3 = _home(hops[hi]).lerp(_home(hops[hi + 1]), hu) if v < step * 3.0 else _home(hops[3])
	# the light shows from the start of the search and fades as the couple rises
	var seek: float = smoothstep(0.0, 0.15, v) * (1.0 - smoothstep(2.3, 2.7, v))
	return [at, seek]

# how much light falls on card k: the searching light where it is over the card, or the card's own glow once found
func _card_light(k: int, srch: Array, glow_k: float) -> float:
	var at: Vector3 = srch[0]
	var h: Vector3 = _home(k)
	var near: float = 1.0 - smoothstep(50.0, 110.0, Vector2(h.x - at.x, h.z - at.z).length())
	return maxf(float(srch[1]) * near, glow_k)

func _draw_under(d: Control) -> void:
	# the searching light's pool on the table, round the card it lights (the card itself is brightened: _tick)
	# the oil lamp's flame is never quite still, nor its light on the wood
	var flame: float = 0.5 + 0.22 * sin(t * 5.3) + 0.16 * sin(t * 8.9 + 1.0) + 0.12 * sin(t * 2.1)
	_pool(d, Vector3(265.0, 0.0, -745.0), 330.0, Color(1.0, 0.66, 0.30, 0.16 * flame))
	_ball(d, Vector3(265.0, 108.0, -755.0), 85.0, Color(1.0, 0.72, 0.36, 0.30 * flame))
	_ball(d, Vector3(265.0, 106.0 + 6.0 * flame, -755.0), 22.0, Color(1.0, 0.92, 0.70, 0.55 * flame))
	# motes of dust in the lamp light
	for i in 16:
		var u: float = fposmod(t * (0.020 + 0.018 * h01(i * 3)) + h01(i * 7 + 1), 1.0)
		var p: Vector3 = Vector3(-430.0 + 860.0 * h01(i * 5 + 2) + 40.0 * sin(t * 0.3 + float(i)), 40.0 + 330.0 * u, -600.0 + 700.0 * h01(i * 11 + 3))
		_ball(d, p, 5.0, Color(1.0, 0.86, 0.60, 0.42 * sin(PI * u)))
	var srch: Array = _search()
	if float(srch[1]) > 0.0:
		_pool(d, srch[0], 150.0, Color(1.0, 0.92, 0.70, 0.40 * float(srch[1])))
	for k in _cards.size():
		var c: Node2D = _cards[k]
		if not c.visible:
			continue
		var pose: Array = _pose(k)
		var stand: float = pose[1]
		var ground: Vector3 = Vector3((pose[0] as Vector3).x, 0.5, (pose[0] as Vector3).z)
		# a contact shadow: the card's footprint, offset away from the lamp, soft
		var sh_a: float = (0.32 - 0.20 * stand) * c.modulate.a
		var grow: float = 6.0 + 40.0 * stand
		var pts: PackedVector2Array = PackedVector2Array()
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			pts.append(screen_of(ground + Vector3(corner.x * (CW * 0.5 + grow) + 6.0, 0.0, corner.y * (CH * 0.5 + grow) * (1.0 - 0.6 * stand) + 10.0 + 40.0 * stand)))
		d.draw_colored_polygon(pts, Color(0.04, 0.02, 0.0, sh_a))
		if float(pose[2]) > 0.0:
			_halo(d, c, float(pose[2]) * (0.85 + 0.15 * sin(t * 5.0)))

# A FOUND CARD'S HALO: a soft gold glow round its edge, showing beyond the card (drawn under it) -- lying or standing
func _halo(d: Control, c: Node2D, a: float) -> void:
	var h: float = float(c.call("card_height"))
	var xf: Transform2D = c.transform
	var corners: Array = [xf * Vector2(-100.0, 0.0), xf * Vector2(100.0, 0.0), xf * Vector2(100.0, h), xf * Vector2(-100.0, h)]
	var mid: Vector2 = (corners[0] + corners[2]) * 0.5
	var gold_in: Color = Color(1.0, 0.80, 0.36, 0.75 * a)
	var gold_out: Color = Color(1.0, 0.80, 0.36, 0.0)
	for i in 4:
		var p0: Vector2 = corners[i]
		var p1: Vector2 = corners[(i + 1) % 4]
		var o0: Vector2 = p0 + (p0 - mid).normalized() * 26.0
		var o1: Vector2 = p1 + (p1 - mid).normalized() * 26.0
		d.draw_polygon(PackedVector2Array([p0, p1, o1, o0]), PackedColorArray([gold_in, gold_in, gold_out, gold_out]))

var _glow_tex: Texture2D = null

# a soft round light in the air
func _ball(d: Control, at: Vector3, r: float, col: Color) -> void:
	var o: Vector2 = screen_of(at)
	var rr: float = screen_of(at + Vector3(r, 0.0, 0.0)).distance_to(o)
	if _glow_tex != null:
		d.draw_texture_rect(_glow_tex, Rect2(o - Vector2(rr, rr), Vector2(rr, rr) * 2.0), false, col)

# a soft pool of light lying on the table round a point
func _pool(d: Control, at: Vector3, r: float, col: Color) -> void:
	if _glow_tex == null:
		var gt: GradientTexture2D = GradientTexture2D.new()
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		var g: Gradient = Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.5, Color(1, 1, 1, 0.45))
		gt.gradient = g
		_glow_tex = gt
	var o: Vector2 = screen_of(at)
	var rx: float = screen_of(at + Vector3(r, 0.0, 0.0)).distance_to(o)
	var rz: float = screen_of(at + Vector3(0.0, 0.0, r)).distance_to(o)
	d.draw_texture_rect(_glow_tex, Rect2(o - Vector2(rx, rz), Vector2(rx, rz) * 2.0), false, col)

func _paint_top(_full: Vector2, _bottom: float) -> void:
	# a soft dark behind the words
	var wide: float = float(MainGlobals.full_screen_size.x)
	var high: float = 230.0 if mobile else 150.0
	var ink: Color = Color(0.020, 0.012, 0.006)
	cv.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(wide, 0.0), Vector2(wide, high * 0.72), Vector2(wide, high), Vector2(0.0, high), Vector2(0.0, high * 0.72)]),
		PackedColorArray([Color(ink, 0.62), Color(ink, 0.62), Color(ink, 0.44), Color(ink, 0.0), Color(ink, 0.0), Color(ink, 0.44)]))
	title("Couples", "Find the two identical cards", Color(1.0, 0.88, 0.55), Color(0.12, 0.07, 0.03),
		Color(1.0, 0.85, 0.45, 0.22))

# --- the table: a ray-marched picture, made for these cameras (devtools/make_behind.py couples poster) -----------------------------

func _baked_path() -> String:
	return "res://couples/art/menu_table.webp" if mobile else "res://couples/art/menu_table_d.webp"

func _eye() -> Vector3:
	return Vector3(0.0, 760.0, 560.0) if mobile else Vector3(0.0, 900.0, 900.0)

func _aim() -> Vector3:
	return Vector3(0.0, 0.0, -110.0) if mobile else Vector3(0.0, -40.0, -130.0)

func _fov() -> float:
	return 54.0
