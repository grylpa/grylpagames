extends "res://scripts/menu_poster.gd"

# FRIENDS' OPENING POSTER (main.gd menu_backdrop(); a 2-D poster, see scripts/menu_poster.gd): A WALK IN THE PARK AT
# SUNSET -- the game's own story (2026-12-11, the author: "a park, a path, a person walking and people coming at him. he
# waves at some and they wave back, he ignores some. a warm scene, at sunset. but be extra good with drawing people").
# Seen from the side: a gravel path along a lake, the low sun on the far shore behind a town in haze, big trees in its
# light, lamp posts just lit, a bench. A young man strolls along the near side of the path, left to right; people come
# the other way along its far side and pass behind him. A FRIEND -- he raises his hand and waves, they wave back, and
# both say "Hi!"; a stranger -- they pass. Two people come by on each of his walks across, then he sets off again.
# Everyone is backlit by the sun: in their own shade, warmed by the sky, a gold rim round them, a long shadow falling
# toward us. The people are drawn as bodies (walker.gd): fixed bones, knees and elbows solved, the feet planted.
# Earlier posters (git history): a park of photo cards and 3-D walkers ("both cards and funny people?"), photos on a
# string ("a memorial wall"), women at townhouse windows ("creepy").
# The scenery is still layers -- the sky; the lake; the lawns and the path; the trees; the bench, lamps and flowers -- with
# live parts between them: drifting clouds and birds over the sky, the lake's glitter and SWAYING REEDS over the lake, the
# trees' crowns SWAYING (a shader over their picture), INSECTS round the lamps. The people, their shadows and their
# greetings live on top. Made up, never the board.

const WALKER: GDScript = preload("res://friends/scripts/walker.gd")
const VIEW: GDScript = preload("res://friends/scripts/walkers_view.gd")

const SKY: Array = [[0.00, Color(0.17, 0.15, 0.34)], [0.30, Color(0.36, 0.22, 0.42)], [0.55, Color(0.70, 0.36, 0.44)],
	[0.74, Color(0.93, 0.52, 0.38)], [0.88, Color(0.99, 0.68, 0.38)], [1.00, Color(1.0, 0.85, 0.56)]]
const SUN_COL: Color = Color(1.0, 0.93, 0.74)

# the people who come by, one a walk, in this order (walk n brings PEOPLE[n]); FRIEND says whether he knows them -- the
# FIRST is always a friend, so the poster opens on a greeting (the author)
const PEOPLE: Array = [
	{"friend": true, "skin": Color(0.80, 0.58, 0.45), "female": true, "top": "coat", "top_col": Color(0.66, 0.36, 0.22), "bottom_col": Color(0.20, 0.20, 0.25),
		"hair": "bun", "hair_col": Color(0.30, 0.19, 0.12), "bag": Color(0.46, 0.28, 0.18), "hem": 0.95, "tall": 0.93, "face": "b"},
	{"friend": false, "skin": Color(0.62, 0.44, 0.32), "top": "jacket", "top_col": Color(0.26, 0.40, 0.34), "bottom_col": Color(0.36, 0.32, 0.26),
		"hair": "short", "hair_col": Color(0.10, 0.07, 0.06), "hat": "beanie", "hat_col": Color(0.70, 0.52, 0.22), "tall": 1.08, "face": "a", "beard": true},
	{"friend": true, "skin": Color(0.55, 0.38, 0.28), "female": true, "top": "jacket", "top_col": Color(0.86, 0.76, 0.58),
		"bottom_col": Color(0.22, 0.30, 0.46), "hair": "ponytail", "hair_col": Color(0.10, 0.07, 0.06), "tall": 0.97, "face": "d"},
	{"friend": true, "skin": Color(0.88, 0.72, 0.60), "top": "jacket", "top_col": Color(0.62, 0.22, 0.24), "bottom_col": Color(0.22, 0.24, 0.30),
		"hair": "curly", "hair_col": Color(0.40, 0.24, 0.12), "tall": 1.0, "face": "d"},
	{"friend": false, "skin": Color(0.86, 0.70, 0.58), "female": true, "top": "coat", "top_col": Color(0.28, 0.30, 0.44), "bottom_col": Color(0.18, 0.18, 0.22),
		"hair": "bob", "hair_col": Color(0.78, 0.66, 0.42), "hem": 1.0, "tall": 0.90, "face": "b"},
	{"friend": false, "skin": Color(0.84, 0.68, 0.56), "top": "coat", "top_col": Color(0.34, 0.36, 0.32), "bottom_col": Color(0.30, 0.28, 0.25),
		"hair": "short", "hair_col": Color(0.72, 0.72, 0.70), "hat": "cap", "hat_col": Color(0.44, 0.38, 0.30), "stride": 4.4, "hem": 1.0, "swing": 0.7, "tall": 1.04, "face": "c", "beard": true},
]
const HIM: Dictionary = {"skin": Color(0.86, 0.66, 0.52), "top": "jacket", "top_col": Color(0.30, 0.42, 0.56), "bottom_col": Color(0.24, 0.24, 0.30),
	"hair": "short", "hair_col": Color(0.26, 0.16, 0.10), "scarf": Color(0.80, 0.34, 0.22), "stride": 4.8, "face": "a"}

# the layout, worked out from the screen and the menu's panel
var _w: float = 680.0
var _hs: float = 30.0             # a near person's head, in screen units
var _hz: float = 500.0            # the horizon
var _yn: float = 800.0            # the near side of the path (his feet)
var _yf: float = 760.0            # the far side (theirs)
var _far_k: float = 0.86          # the far side's people a little smaller
var _sun: Vector2 = Vector2.ZERO
var _sun_r: float = 30.0
var _lake: Vector2 = Vector2.ZERO # its top and bottom
var _path: Vector2 = Vector2.ZERO
var _layout_key: String = ""
var _town: Array = []             # the town's outlines, for its reflection in the lake

var _him: RefCounted = null
var _people: Array = []           # a walker per entry of PEOPLE
var _view: Sprite2D = null        # the people, real 3-D (walkers_view.gd): PEOPLE in their order, then him
var _layer: Node2D = null         # their greetings
var _shadows: CanvasGroup = null
var _shadow_draw: Node2D = null
var _birds: Node2D = null
var _glints: MultiMeshInstance2D = null
var _clouds: Node2D = null        # the clouds, drawn once, drifting slowly (wrapping round)
var _cloud_pic: DrawnOnce = null
var _reeds: MeshInstance2D = null  # the reed clumps on the near bank, swaying (on the GPU)
var _flies: MultiMeshInstance2D = null   # insects circling the lamps (on the GPU)
var _trees: CanvasGroup = null     # the trees' still picture, its crowns swayed by a shader
var _tree_pic: Control = null
var _lamp_xs: Array = []

static var _soft_tex: Texture2D = null

# a soft round spot (white, fading to nothing at its edge): clouds and glows drawn with it have no hard edge
static func soft() -> Texture2D:
	if _soft_tex == null:
		var g: Gradient = Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.62))
		var gt: GradientTexture2D = GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 128
		gt.height = 128
		_soft_tex = gt
	return _soft_tex

func _soft_at(d: CanvasItem, c: Vector2, rx: float, ry: float, col: Color) -> void:
	d.draw_texture_rect(soft(), Rect2(c - Vector2(rx, ry), Vector2(rx, ry) * 2.0), false, col)

func _setup() -> void:
	_layout()
	add_still(func(d: Control) -> void: _paint_sky(d))
	_clouds = Node2D.new()
	add_child(_clouds)
	_cloud_pic = DrawnOnce.make(func(d: Control) -> void: _paint_clouds(d))
	_clouds.add_child(_cloud_pic)
	_cloud_pic.set_anchors_preset(Control.PRESET_TOP_LEFT)     # sized by hand (_rebuild_live): under a Node2D anchors give none
	_birds = Node2D.new()
	_birds.draw.connect(_paint_birds)
	add_child(_birds)
	add_still(func(d: Control) -> void: _paint_lake(d))
	_glints = sprinkle(_glint_discs())
	_reeds = MeshInstance2D.new()
	_reeds.material = _gpu_mat(REEDS_SHADER)
	add_child(_reeds)
	add_still(func(d: Control) -> void: _paint_park(d))
	# the trees: a still picture inside a group whose shader sways the crowns (the trunks stay put)
	_trees = CanvasGroup.new()
	_trees.material = _gpu_mat(TREES_SHADER)
	add_child(_trees)
	_tree_pic = add_still(func(d: Control) -> void: _paint_trees(d))
	_tree_pic.reparent(_trees, false)
	_tree_pic.set_anchors_preset(Control.PRESET_TOP_LEFT)      # likewise
	add_still(func(d: Control) -> void: _paint_front(d))
	_flies = MultiMeshInstance2D.new()
	_flies.material = _gpu_mat(FLIES_SHADER)
	add_child(_flies)
	_him = WALKER.new(HIM)
	for lk in PEOPLE:
		_people.append(WALKER.new(lk))
	# the shadows in one group, so where parts (or people) overlap the shade is no darker
	_shadows = CanvasGroup.new()
	_shadows.self_modulate = Color(1.0, 1.0, 1.0, 0.30)
	_shadow_draw = Node2D.new()
	_shadow_draw.draw.connect(_paint_shadows)
	_shadows.add_child(_shadow_draw)
	add_child(_shadows)
	_view = VIEW.new()
	add_child(_view)
	_view.call("build", PEOPLE + [HIM])
	_layer = Node2D.new()
	_layer.draw.connect(_paint_greetings)
	add_child(_layer)
	_rebuild_live()

# (told while it is still being set up, too)
func _shown_changed(shown: bool) -> void:
	if _view != null:
		_view.call("show_if", shown)

func set_scene_bottom(y: float) -> void:
	super.set_scene_bottom(y)
	_layout()

func _layout() -> void:
	var full: Vector2 = Vector2(MainGlobals.full_screen_size)
	var bottom: float = scene_bottom if scene_bottom > 0.0 else full.y * 0.80
	var top: float = 240.0 if mobile else 150.0
	_w = full.x
	_hs = maxf(12.0, 0.42 * (bottom - top) / 7.6)
	_yn = bottom - 2.3 * _hs
	_yf = _yn - 1.5 * _hs
	_hz = _yn - 6.3 * _hs
	_sun_r = _hs * 1.15
	_sun = Vector2(_w * 0.56, _hz - _sun_r * 0.35)
	_path = Vector2(_yf - 0.7 * _hs, _yn + 0.9 * _hs)
	_lamp_xs = [_w * 0.04, _w * 0.42, _w * 0.80]
	_lake = Vector2(_hz + 0.25 * _hs, _path.x - 1.1 * _hs)
	var key: String = "%s|%s" % [full, bottom]
	if key != _layout_key:
		_layout_key = key
		if _glints != null:
			sprinkle_set(_glints, _glint_discs())
		_rebuild_live()

# --- the sky: gradient, sun, clouds, a town in haze ----------------------------------------------------------------

func _sky_at(y: float) -> Color:
	var u: float = clampf(y / maxf(1.0, _hz), 0.0, 1.0)
	for i in SKY.size() - 1:
		var a: Array = SKY[i]
		var b: Array = SKY[i + 1]
		if u <= float(b[0]):
			return (a[1] as Color).lerp(b[1], (u - float(a[0])) / (float(b[0]) - float(a[0])))
	return SKY[SKY.size() - 1][1]

func _paint_sky(d: Control) -> void:
	var full: Vector2 = Vector2(MainGlobals.full_screen_size)
	# the sky, in thin bands down to the horizon (and on below it, under the scenery)
	var n: int = 90
	for i in n:
		var y0: float = _hz * float(i) / float(n)
		var y1: float = _hz * float(i + 1) / float(n) + 0.5
		d.draw_rect(Rect2(0.0, y0, full.x, y1 - y0), _sky_at((y0 + y1) * 0.5))
	d.draw_rect(Rect2(0.0, _hz, full.x, full.y - _hz), SKY[SKY.size() - 1][1])
	# the sun's glow, wide and warm, then tighter and brighter
	_soft_at(d, _sun, _sun_r * 18.0, _sun_r * 9.0, Color(1.0, 0.66, 0.36, 0.55))
	_soft_at(d, _sun, _sun_r * 8.0, _sun_r * 5.0, Color(1.0, 0.78, 0.46, 0.55))
	_soft_at(d, _sun, _sun_r * 3.4, _sun_r * 3.0, Color(1.0, 0.90, 0.66, 0.65))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	# the sun itself: a disc with a soft bright edge, a little flattened by the thick air at the horizon
	_soft_at(d, _sun, _sun_r * 1.5, _sun_r * 1.45, Color(1.0, 0.92, 0.70, 0.9))
	_ellipse_on(d, _sun, _sun_r, _sun_r * 0.95, SUN_COL)
	_ellipse_on(d, _sun + Vector2(-_sun_r * 0.12, -_sun_r * 0.12), _sun_r * 0.72, _sun_r * 0.68, Color(1.0, 0.98, 0.90, 0.7))
	# the far shore: a town in the haze, rooftops, spires, a dome -- pale violet, paler toward the sun
	rng.seed = 7
	var x: float = -20.0
	_town = []
	var base: float = _hz + _hs * 0.25
	while x < full.x + 20.0:
		var bw: float = _hs * rng.randf_range(0.6, 1.6)
		var bh: float = _hs * rng.randf_range(0.25, 1.1)
		var haze: float = clampf(1.0 - absf(x + bw * 0.5 - _sun.x) / (full.x * 0.45), 0.0, 1.0)
		var col: Color = Color(0.52, 0.34, 0.46).lerp(Color(0.95, 0.70, 0.52), 0.25 + 0.55 * haze)
		var roof: int = rng.randi() % 4
		var poly: PackedVector2Array = PackedVector2Array([Vector2(x, base), Vector2(x, base - bh), Vector2(x + bw, base - bh), Vector2(x + bw, base)])
		if roof == 1:
			poly = PackedVector2Array([Vector2(x, base), Vector2(x, base - bh), Vector2(x + bw * 0.5, base - bh - bw * 0.45), Vector2(x + bw, base - bh), Vector2(x + bw, base)])
		d.draw_colored_polygon(poly, col)
		_town.append(poly)
		if roof == 2 and rng.randf() < 0.5:
			# a spire
			d.draw_colored_polygon(PackedVector2Array([Vector2(x + bw * 0.4, base - bh), Vector2(x + bw * 0.5, base - bh - _hs * 1.6), Vector2(x + bw * 0.6, base - bh)]), col)
		elif roof == 3 and rng.randf() < 0.4:
			_ellipse_on(d, Vector2(x + bw * 0.5, base - bh), bw * 0.4, bw * 0.36, col)
		x += bw * rng.randf_range(0.7, 1.0)
	# the haze over the town's foot
	_soft_at(d, Vector2(_sun.x, base - _hs * 0.2), full.x * 0.9, _hs * 0.9, Color(1.0, 0.82, 0.60, 0.45))

func _ellipse_on(d: CanvasItem, c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for k in 28:
		var a: float = TAU * float(k) / 28.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	d.draw_colored_polygon(pts, col)

# the sun's track on the lake: glints twinkling in a column under it, widening toward us
func _glint_discs() -> Array:
	var out: Array = []
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	for k in 70:
		var v: float = rng.randf()
		var y: float = lerpf(_lake.x + 2.0, _lake.y - 2.0, v)
		var spread: float = _sun_r * (0.5 + 2.2 * v)
		var x: float = _sun.x + rng.randf_range(-1.0, 1.0) * spread * rng.randf()
		out.append([Vector2(x, y), rng.randf_range(0.8, 2.0) * maxf(1.0, _hs / 30.0), Color(1.0, 0.94, 0.78),
			rng.randf_range(1.5, 4.0), rng.randf() * TAU, 0.05, 0.85])
	return out

# --- the park: the lake, the lawns, trees, lamps, a bench, the path ---------------------------------------------------

func _paint_lake(d: Control) -> void:
	var full: Vector2 = Vector2(MainGlobals.full_screen_size)
	# THE LAKE: the sky upside down and a little darker, the town upside down in it, the sun's track (its glints live),
	# fine ripples
	var n: int = 30
	for i in n:
		var y0: float = lerpf(_lake.x, _lake.y, float(i) / float(n))
		var y1: float = lerpf(_lake.x, _lake.y, float(i + 1) / float(n)) + 0.5
		var mirror: float = _hz - (y0 - _hz) * 2.2
		d.draw_rect(Rect2(0.0, y0, full.x, y1 - y0), _sky_at(maxf(0.0, mirror)).darkened(0.10 + 0.22 * float(i) / float(n)))
	for poly in _town:
		var flip: PackedVector2Array = PackedVector2Array()
		var base_y: float = _hz + _hs * 0.25
		for q in poly:
			flip.append(Vector2(q.x, base_y + (base_y - q.y) * 0.85))
		d.draw_colored_polygon(flip, Color(0.40, 0.24, 0.34, 0.35))
	_soft_at(d, Vector2(_sun.x, lerpf(_lake.x, _lake.y, 0.45)), _sun_r * 3.2, (_lake.y - _lake.x) * 0.7, Color(1.0, 0.80, 0.52, 0.55))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 12
	for k in 90:
		var tk: float = rng.randf()
		var yk: float = lerpf(_lake.x + 1.0, _lake.y - 1.0, tk)
		var spread2: float = _sun_r * (0.5 + 2.4 * tk)
		var fx: float = _sun.x + rng.randfn(0.0, 0.45) * spread2
		var fl: float = _hs * rng.randf_range(0.15, 0.6) * (0.5 + tk)
		d.draw_line(Vector2(fx - fl * 0.5, yk), Vector2(fx + fl * 0.5, yk), Color(1.0, 0.88, 0.64, rng.randf_range(0.2, 0.55) * (1.0 - tk * 0.4)), maxf(1.0, _hs * 0.04), true)
	for k in 60:
		var ry: float = rng.randf_range(_lake.x + 2.0, _lake.y)
		var rx: float = rng.randf_range(0.0, full.x)
		d.draw_line(Vector2(rx, ry), Vector2(rx + _hs * rng.randf_range(0.5, 1.6), ry), Color(0.20, 0.12, 0.20, 0.18), 1.0, true)
	# the near bank: a soft dark edge, and reeds in a few clumps
	d.draw_colored_polygon(PackedVector2Array([Vector2(0, _lake.y - _hs * 0.06), Vector2(full.x, _lake.y - _hs * 0.06), Vector2(full.x, _lake.y + _hs * 0.3),
		Vector2(0, _lake.y + _hs * 0.3)]), Color(0.24, 0.20, 0.14))
	d.draw_line(Vector2(0, _lake.y - _hs * 0.06), Vector2(full.x, _lake.y - _hs * 0.06), Color(1.0, 0.80, 0.50, 0.5), 1.0)

# THE REST OF THE PARK, over the reeds: the lawns, the trees' shadows, the path, the bench, the lamps, the trees
func _paint_park(d: Control) -> void:
	var full: Vector2 = Vector2(MainGlobals.full_screen_size)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 12
	# THE LAWN between the shore and the path, and in front of the path: shaded olive, warm where the light grazes it
	_lawn(d, _lake.y + _hs * 0.2, _path.x, rng, 0.0)
	_lawn(d, _path.y, full.y, rng, 1.0)
	# THE PATH: fine gravel, a stone kerb along each side, catching the sun's glare in front of it
	_path_band(d, rng)
	# each lamp's pool of light on the ground, faint while the sun is still up
	for lx0 in _lamp_xs:
		var lg: Vector2 = Vector2(float(lx0), _path.x + _hs * 0.08)
		_soft_at(d, lg + Vector2(0.0, _hs * 0.3), LAMP_REACH * _hs * 1.1, LAMP_REACH * _hs * DEPTH_K * 1.1, Color(1.0, 0.80, 0.48, 0.16))
		_soft_at(d, lg + Vector2(0.0, _hs * 0.2), LAMP_REACH * _hs * 0.5, LAMP_REACH * _hs * DEPTH_K * 0.5, Color(1.0, 0.86, 0.58, 0.14))
	# EVERY SHADOW FROM EVERY LIGHT (2026-12-13, the author: the trees cast none on the path -- a wedge drawn before the path
	# covered it -- and the bench's and the trees' shadows must follow all the lights): the trees, the bench and the lamp
	# posts each cast one from the sun and one from every lamp (`_cast`)
	for tree0 in TREES:
		var tf0: Dictionary = _tree_form(Vector2(float(tree0[0]) * _w, _path.x - _hs * 0.25), float(tree0[1]), int(tree0[2]))
		_cast(d, _tree_parts(tf0), Vector2(float(tree0[0]) * _w, _path.x - _hs * 0.25), _hs * 0.16 * float(tree0[1]), -1)
		_sun_flecks(d, tf0, Vector2(float(tree0[0]) * _w, _path.x - _hs * 0.25), int(tree0[2]))
	var bf: Vector2 = _bench_foot()
	_cast(d, _bench_parts(bf), bf, _hs * 0.08, -1)
	for li in _lamp_xs.size():
		var lf: Vector2 = Vector2(float(_lamp_xs[li]), _path.x + _hs * 0.08)
		_cast(d, _lamp_parts(lf), lf, _hs * 0.10, li)

# the trees: they stand behind the path but rise over the lake and the sky
func _paint_trees(d: Control) -> void:
	for tr2 in TREES:
		_tree(d, Vector2(float(tr2[0]) * _w, _path.x - _hs * 0.25), float(tr2[1]), int(tr2[2]))

# IN FRONT OF THE TREES (they stand on the near side of them; drawn under the crowns, every lantern was hidden): a bench
# on the far side of the path, lamp posts along it, just lit; a few flowers and tall grasses along the front of the path
func _paint_front(d: Control) -> void:
	var full: Vector2 = Vector2(MainGlobals.full_screen_size)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 14
	_bench(d, _bench_foot())
	for lx in _lamp_xs:
		_lamp(d, Vector2(lx, _path.x + _hs * 0.08))
	# a few flowers and tall grasses along the front of the path
	for k in 70:
		var gx: float = rng.randf_range(0.0, full.x)
		var gy: float = rng.randf_range(_path.y + _hs * 0.15, _path.y + _hs * 1.4)
		var gh: float = _hs * rng.randf_range(0.3, 0.8)
		var gl: float = rng.randf_range(-0.3, 0.3) * gh
		var lit: float = clampf(1.0 - absf(gx - _sun.x) / (_w * 0.6), 0.0, 1.0)
		d.draw_line(Vector2(gx, gy), Vector2(gx + gl, gy - gh), Color(0.20, 0.24, 0.12), maxf(1.0, _hs * 0.04), true)
		d.draw_line(Vector2(gx + gl * 0.6, gy - gh * 0.6), Vector2(gx + gl, gy - gh), Color(1.0, 0.82, 0.5, 0.35 + 0.4 * lit), maxf(1.0, _hs * 0.03), true)
		if rng.randf() < 0.3:
			var fc: Color = [Color(0.98, 0.92, 0.84), Color(0.96, 0.76, 0.30), Color(0.86, 0.50, 0.62)][rng.randi() % 3]
			for pk in 5:
				var pa: float = TAU * float(pk) / 5.0
				d.draw_circle(Vector2(gx + gl, gy - gh) + Vector2(cos(pa), sin(pa)) * _hs * 0.07, _hs * 0.05, fc.darkened(0.15))
			d.draw_circle(Vector2(gx + gl, gy - gh), _hs * 0.035, Color(0.95, 0.70, 0.20))

func _lawn(d: Control, y0: float, y1: float, rng: RandomNumberGenerator, near: float) -> void:
	var n: int = 12
	for i in n:
		var a: float = lerpf(y0, y1, float(i) / float(n))
		var b: float = lerpf(y0, y1, float(i + 1) / float(n)) + 0.5
		var u: float = float(i) / float(n)
		var col: Color = Color(0.36, 0.38, 0.20).lerp(Color(0.20, 0.22, 0.13), u * (0.5 + 0.5 * near))
		# warmer where the light comes across it toward us
		var pts: PackedVector2Array = PackedVector2Array([Vector2(0, a), Vector2(_w, a), Vector2(_w, b), Vector2(0, b)])
		var cols: PackedColorArray = PackedColorArray()
		for p in pts:
			var lit: float = exp(-pow((p.x - _sun.x) / (_w * 0.35), 2.0)) * (1.0 - u * 0.6)
			cols.append(col.lerp(Color(0.80, 0.62, 0.30), 0.35 * lit))
		d.draw_polygon(pts, cols)
	# blades: short strokes, dark with lit tips toward the sun
	var count: int = int((y1 - y0) * _w / (_hs * _hs) * 7.0)
	for k in mini(count, 2600):
		var gx: float = rng.randf_range(0.0, _w)
		var gy: float = rng.randf_range(y0, y1)
		var gh: float = _hs * rng.randf_range(0.10, 0.22) * (0.7 + 0.6 * (gy - y0) / maxf(1.0, y1 - y0))
		var gl: float = rng.randf_range(-0.4, 0.4) * gh
		var lit2: float = exp(-pow((gx - _sun.x) / (_w * 0.4), 2.0))
		d.draw_line(Vector2(gx, gy), Vector2(gx + gl, gy - gh), Color(0.16, 0.18, 0.10, 0.6), 1.0, true)
		if rng.randf() < 0.5:
			d.draw_line(Vector2(gx + gl * 0.5, gy - gh * 0.5), Vector2(gx + gl, gy - gh), Color(1.0, 0.80, 0.45, 0.20 + 0.4 * lit2), 1.0, true)

func _path_band(d: Control, rng: RandomNumberGenerator) -> void:
	var y0: float = _path.x
	var y1: float = _path.y
	# one smooth gradient (bands of it drew seams), the sun's glare a soft pool on it in front of the sun
	var top_c: Color = Color(0.64, 0.48, 0.40)
	var bot_c: Color = Color(0.46, 0.34, 0.32)
	d.draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(_w, y0), Vector2(_w, y1), Vector2(0, y1)]), PackedColorArray([top_c, top_c, bot_c, bot_c]))
	_soft_at(d, Vector2(_sun.x, y0 + (y1 - y0) * 0.35), _w * 0.42, (y1 - y0) * 0.75, Color(1.0, 0.80, 0.54, 0.55))
	_soft_at(d, Vector2(_sun.x, y0 + (y1 - y0) * 0.30), _w * 0.18, (y1 - y0) * 0.45, Color(1.0, 0.88, 0.66, 0.40))
	# the gravel: small stones, a lit top and a shaded foot each
	var count: int = int((y1 - y0) * _w / (_hs * _hs) * 7.0)
	for k in mini(count, 1400):
		var gx: float = rng.randf_range(0.0, _w)
		var gy: float = rng.randf_range(y0 + 2.0, y1 - 2.0)
		var r: float = _hs * rng.randf_range(0.02, 0.045) * (0.7 + 0.6 * (gy - y0) / (y1 - y0))
		d.draw_circle(Vector2(gx, gy + r * 0.4), r, Color(0.24, 0.14, 0.16, 0.22))
		d.draw_circle(Vector2(gx, gy), r * 0.85, Color(0.66, 0.52, 0.44, 0.7).lerp(Color(0.48, 0.36, 0.34, 0.7), rng.randf()))
	# the edges: a low grass verge creeping over the gravel, a soft line of shade where it meets it
	for edge in [y0, y1]:
		var dir: float = -1.0 if edge == y0 else 1.0
		d.draw_colored_polygon(PackedVector2Array([Vector2(0, edge), Vector2(_w, edge), Vector2(_w, edge + dir * _hs * 0.12), Vector2(0, edge + dir * _hs * 0.12)]),
			Color(0.20, 0.20, 0.12, 0.9))
		_soft_at(d, Vector2(_w * 0.5, edge - dir * _hs * 0.05), _w * 0.7, _hs * 0.14, Color(0.15, 0.08, 0.12, 0.35))
		for k3 in int(_w / maxf(2.0, _hs * 0.09)):
			var gx2: float = float(k3) * _hs * 0.09 + rng.randf_range(-2.0, 2.0)
			var gh2: float = _hs * rng.randf_range(0.06, 0.2)
			var lit3: float = exp(-pow((gx2 - _sun.x) / (_w * 0.35), 2.0))
			d.draw_line(Vector2(gx2, edge + dir * _hs * 0.08), Vector2(gx2 + rng.randf_range(-0.3, 0.3) * gh2, edge + dir * _hs * 0.08 - gh2),
				Color(0.22, 0.24, 0.12).lerp(Color(0.95, 0.76, 0.42), 0.5 * lit3 * rng.randf()), 1.0, true)

# a park bench: two iron end frames, three slats for the seat, two for the back, seen from the front, backlit
func _bench(d: Control, foot: Vector2) -> void:
	var w: float = _hs * 4.2
	var seat: float = _hs * 1.25
	var back: float = _hs * 2.45
	var iron: Color = Color(0.14, 0.10, 0.12)
	var wood: Color = Color(0.40, 0.24, 0.16)
	var rim: Color = Color(1.0, 0.78, 0.48)
	# (its shadows are cast with everything else's, `_bench_parts`)
	for e in [-1.0, 1.0]:
		var ex: float = foot.x + e * w * 0.44
		d.draw_line(Vector2(ex, foot.y), Vector2(ex, foot.y - back), iron, _hs * 0.14, true)
		d.draw_line(Vector2(ex - e * _hs * 0.25, foot.y), Vector2(ex, foot.y - seat * 0.6), iron, _hs * 0.12, true)
		d.draw_circle(Vector2(ex, foot.y - back), _hs * 0.09, iron)
	for k in 2:
		var by: float = foot.y - back + _hs * (0.25 + 0.42 * float(k))
		d.draw_rect(Rect2(foot.x - w * 0.5, by, w, _hs * 0.30), wood)
		d.draw_rect(Rect2(foot.x - w * 0.5, by, w, _hs * 0.06), rim.lerp(wood, 0.4))
	d.draw_rect(Rect2(foot.x - w * 0.52, foot.y - seat - _hs * 0.12, w * 1.04, _hs * 0.26), wood.lightened(0.1))
	d.draw_rect(Rect2(foot.x - w * 0.52, foot.y - seat - _hs * 0.12, w * 1.04, _hs * 0.06), rim.lerp(wood, 0.3))
	d.draw_rect(Rect2(foot.x - w * 0.52, foot.y - seat + _hs * 0.12, w * 1.04, _hs * 0.08), wood.darkened(0.4))

func _bench_foot() -> Vector2:
	return Vector2(_w * 0.20, _path.x + _hs * 0.15)

# what of the bench casts a shadow: the same pieces `_bench` draws
func _bench_parts(foot: Vector2) -> Array:
	var w: float = _hs * 4.2
	var seat: float = _hs * 1.25
	var back: float = _hs * 2.45
	var parts: Array = []
	for e in [-1.0, 1.0]:
		var ex: float = foot.x + e * w * 0.44
		parts.append(_quad(Vector2(ex, foot.y), Vector2(ex, foot.y - back), _hs * 0.07))
		parts.append(_quad(Vector2(ex - e * _hs * 0.25, foot.y), Vector2(ex, foot.y - seat * 0.6), _hs * 0.06))
	for k in 2:
		var by: float = foot.y - back + _hs * (0.25 + 0.42 * float(k))
		parts.append(_rect_pts(Rect2(foot.x - w * 0.5, by, w, _hs * 0.30)))
	parts.append(_rect_pts(Rect2(foot.x - w * 0.52, foot.y - seat - _hs * 0.12, w * 1.04, _hs * 0.32)))
	return parts

# what of a lamp post casts a shadow: its base, its column, its lantern and cap
func _lamp_parts(foot: Vector2) -> Array:
	var h: float = _hs * 6.6
	return [_rect_pts(Rect2(foot.x - _hs * 0.32, foot.y - _hs * 0.35, _hs * 0.64, _hs * 0.35)),
		_rect_pts(Rect2(foot.x - _hs * 0.22, foot.y - _hs * 0.75, _hs * 0.44, _hs * 0.42)),
		PackedVector2Array([Vector2(foot.x - _hs * 0.12, foot.y - _hs * 0.74), Vector2(foot.x + _hs * 0.12, foot.y - _hs * 0.74),
			Vector2(foot.x + _hs * 0.07, foot.y - h), Vector2(foot.x - _hs * 0.07, foot.y - h)]),
		PackedVector2Array([Vector2(foot.x - _hs * 0.22, foot.y - h + _hs * 0.04), Vector2(foot.x + _hs * 0.22, foot.y - h + _hs * 0.04),
			Vector2(foot.x + _hs * 0.34, foot.y - h - _hs * 0.95), Vector2(foot.x + _hs * 0.12, foot.y - h - _hs * 1.35),
			Vector2(foot.x - _hs * 0.12, foot.y - h - _hs * 1.35), Vector2(foot.x - _hs * 0.34, foot.y - h - _hs * 0.95)])]

# a cast-iron lamp post: a fluted column on a stepped base, a lantern with its light just lit, a halo
func _lamp(d: Control, foot: Vector2) -> void:
	var h: float = _hs * 6.6
	var iron: Color = Color(0.12, 0.09, 0.11)
	var rim: Color = Color(1.0, 0.76, 0.46, 0.8)
	d.draw_rect(Rect2(foot.x - _hs * 0.32, foot.y - _hs * 0.35, _hs * 0.64, _hs * 0.35), iron)
	d.draw_rect(Rect2(foot.x - _hs * 0.22, foot.y - _hs * 0.75, _hs * 0.44, _hs * 0.42), iron)
	d.draw_colored_polygon(PackedVector2Array([Vector2(foot.x - _hs * 0.12, foot.y - _hs * 0.75), Vector2(foot.x + _hs * 0.12, foot.y - _hs * 0.75),
		Vector2(foot.x + _hs * 0.07, foot.y - h), Vector2(foot.x - _hs * 0.07, foot.y - h)]), iron)
	d.draw_line(Vector2(foot.x + _hs * 0.09, foot.y - _hs * 0.8), Vector2(foot.x + _hs * 0.06, foot.y - h), rim, 1.0, true)
	# the lantern: a collar, four glass panes lit from inside, a domed cap with a finial
	var lc: Vector2 = Vector2(foot.x, foot.y - h - _hs * 0.55)
	_soft_at(d, lc, _hs * 2.8, _hs * 2.8, Color(1.0, 0.78, 0.44, 0.30))     # (stacked circles showed as rings)
	_soft_at(d, lc, _hs * 1.1, _hs * 1.1, Color(1.0, 0.88, 0.60, 0.45))
	d.draw_rect(Rect2(foot.x - _hs * 0.22, foot.y - h - _hs * 0.08, _hs * 0.44, _hs * 0.12), iron)
	d.draw_colored_polygon(PackedVector2Array([Vector2(foot.x - _hs * 0.22, foot.y - h - _hs * 0.08), Vector2(foot.x + _hs * 0.22, foot.y - h - _hs * 0.08),
		Vector2(foot.x + _hs * 0.34, foot.y - h - _hs * 0.95), Vector2(foot.x - _hs * 0.34, foot.y - h - _hs * 0.95)]), Color(1.0, 0.86, 0.56))
	d.draw_line(Vector2(foot.x, foot.y - h - _hs * 0.08), Vector2(foot.x, foot.y - h - _hs * 0.95), iron, _hs * 0.05)
	d.draw_colored_polygon(PackedVector2Array([Vector2(foot.x - _hs * 0.44, foot.y - h - _hs * 0.95), Vector2(foot.x + _hs * 0.44, foot.y - h - _hs * 0.95),
		Vector2(foot.x + _hs * 0.12, foot.y - h - _hs * 1.35), Vector2(foot.x - _hs * 0.12, foot.y - h - _hs * 1.35)]), iron)
	d.draw_circle(Vector2(foot.x, foot.y - h - _hs * 1.42), _hs * 0.09, iron)

# a broad tree against the sun: a trunk with its root flare, limbs into the crown, and the crown as a few big LOBES
# with leafy, scalloped edges -- all one dark mass in the tree's own shade, the gold rim of the sun round its outline
# only (every lobe's rim first, then every lobe over it), darker clumps under each lobe for its volume, a few gaps of
# sky near the crown's edge with a limb across them, and a fringe of single leaves lit along the sun's side
func _lobe(c: Vector2, rx: float, ry: float, ph: float, bumps: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var n: int = 40
	for i in n:
		var a: float = TAU * float(i) / float(n)
		var r: float = 1.0 + 0.07 * sin(a * bumps + ph) + 0.04 * sin(a * bumps * 2.3 + ph * 1.7)
		pts.append(c + Vector2(cos(a) * rx * r, sin(a) * ry * r))
	return pts

# a tree's form -- trunk, limbs, crown lobes -- the same for its picture and its shadow. `rng` is returned part-used:
# the picture goes on drawing its leaves and furrows from it.
func _tree_form(foot: Vector2, k: float, seed_n: int) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_n
	var h: float = _hs * 9.5 * k
	var tw: float = _hs * 0.62 * k
	var toward: Vector2 = (_sun - (foot + Vector2(0.0, -h * 0.6))).normalized()
	var sun_side: float = signf(toward.x)
	var crown: Vector2 = foot + Vector2(sun_side * -tw * 0.2, -h * 0.68)
	# the trunk, a little curved, flaring at the root
	var trunk: PackedVector2Array = PackedVector2Array([foot + Vector2(-tw * 1.05, 0.0), foot + Vector2(-tw * 0.72, -h * 0.025), foot + Vector2(-tw * 0.56, -h * 0.08),
		foot + Vector2(-tw * 0.50, -h * 0.25), foot + Vector2(-tw * 0.44, -h * 0.40), foot + Vector2(-tw * 0.48, -h * 0.54), foot + Vector2(tw * 0.40, -h * 0.54),
		foot + Vector2(tw * 0.44, -h * 0.40), foot + Vector2(tw * 0.52, -h * 0.25), foot + Vector2(tw * 0.58, -h * 0.08), foot + Vector2(tw * 0.76, -h * 0.025),
		foot + Vector2(tw * 1.1, 0.0)])
	# limbs up into the crown
	var limbs: Array = []
	for lb in 4:
		var la: float = -PI * 0.5 + (float(lb) - 1.5) * 0.42 + rng.randf_range(-0.12, 0.12)
		var p0: Vector2 = foot + Vector2(0.0, -h * 0.48)
		var p1: Vector2 = p0 + Vector2.from_angle(la) * h * rng.randf_range(0.28, 0.40)
		limbs.append([p0, p1])
	var lobes: Array = []
	var lobe_n: int = 9
	for m in lobe_n:
		var a2: float = PI + PI * (float(m) + 0.5) / float(lobe_n) + rng.randf_range(-0.15, 0.15)
		var rr: float = rng.randf_range(0.55, 0.95)
		var c: Vector2 = crown + Vector2(cos(a2) * h * 0.30 * rr, sin(a2) * h * 0.20 * rr + h * 0.06)
		lobes.append([c, h * rng.randf_range(0.16, 0.22), h * rng.randf_range(0.13, 0.17), rng.randf() * TAU, rng.randf_range(5.0, 8.0)])
	for m2 in 3:
		lobes.append([crown + Vector2(rng.randf_range(-0.15, 0.15) * h, rng.randf_range(0.0, 0.12) * h), h * 0.22, h * 0.16, rng.randf() * TAU, 6.0])
	return {"rng": rng, "h": h, "tw": tw, "toward": toward, "sun_side": sun_side, "crown": crown, "trunk": trunk,
		"limbs": limbs, "lobes": lobes}

# THE LIGHTS AND THEIR SHADOWS. Two kinds of light: the low SUN behind the scene -- a point H above the ground lands
# 0.30 H nearer us and sx H aside, away from the sun, exactly as the people's shadows (`_paint_shadows`) -- and the
# LAMPS, points LAMP_H above their feet: a point H above the ground lands on the line from the lantern through it,
# Hl / (Hl - H) as far from the lamp's foot (on screen as in the world: the depth's scale cancels). What stands above
# the lantern casts nothing from it on the ground (clipped at 0.85 of its height). A lamp's shade is only where its
# light reaches: it fades with the distance from the lamp (DEPTH_K turns a screen depth into a ground distance).
const LAMP_H: float = 7.15        # the lantern's center, in _hs, over the lamp's foot (`_lamp`)
const LAMP_REACH: float = 5.0     # in _hs: a lamp's light and shade are gone by about here
const LAMP_SHADE: float = 0.55    # a lamp's shade at its foot, against the sun's
const DEPTH_K: float = 0.30

func _lamp_feet() -> Array:
	var out: Array = []
	for lx in _lamp_xs:
		out.append(Vector2(float(lx), _path.x + _hs * 0.08))
	return out

func _lamp_strength(ground: Vector2, lamp_foot: Vector2) -> float:
	var dv: Vector2 = ground - lamp_foot
	var dist: float = Vector2(dv.x, dv.y / DEPTH_K).length() / (LAMP_REACH * _hs)
	return LAMP_SHADE * exp(-2.2 * dist * dist)

# one object's shadows, from the sun and from every lamp but `own_lamp` (a lamp's own light is above its post): its
# parts projected on the ground and MERGED, one shape per light (overlapping parts drawn one by one would darken where
# they overlap; two lights' shades do overlap darker, as they should), the edge softened by a few grown copies
func _cast(d: Control, parts: Array, foot: Vector2, soft_e: float, own_lamp: int) -> void:
	var col: Color = Color(0.12, 0.06, 0.16)
	var sx: float = clampf((foot.x - _sun.x) / _w, -0.6, 0.6) * 0.9
	var sun_parts: Array = []
	for pt in parts:
		sun_parts.append(_on_ground(pt, foot, sx))
	for outline in _merged(sun_parts):
		for g in [1.6, 0.9, 0.3, -0.4, -1.1]:
			for pg in Geometry2D.offset_polygon(outline, soft_e * float(g), Geometry2D.JOIN_ROUND):
				if not Geometry2D.is_polygon_clockwise(pg):
					d.draw_colored_polygon(pg, Color(col, 0.065))
	var feet: Array = _lamp_feet()
	var hl: float = LAMP_H * _hs
	var below: PackedVector2Array = PackedVector2Array([Vector2(-_w, foot.y - hl * 0.85), Vector2(_w * 2.0, foot.y - hl * 0.85),
		Vector2(_w * 2.0, foot.y + _hs), Vector2(-_w, foot.y + _hs)])
	for li in feet.size():
		var lg: Vector2 = feet[li]
		if li == own_lamp or _lamp_strength(foot, lg) < 0.02:
			continue
		var lamp_parts: Array = []
		for pt2 in parts:
			for cl in Geometry2D.intersect_polygons(pt2, below):
				if not Geometry2D.is_polygon_clockwise(cl):
					lamp_parts.append(_by_lamp(cl, foot, lg, hl))
		for outline2 in _merged(lamp_parts):
			for g2 in [1.4, 0.6, -0.2, -1.0]:
				for pg2 in Geometry2D.offset_polygon(outline2, soft_e * 1.3 * float(g2), Geometry2D.JOIN_ROUND):
					if Geometry2D.is_polygon_clockwise(pg2):
						continue
					var cols: PackedColorArray = PackedColorArray()
					cols.resize(pg2.size())
					for vi in pg2.size():
						cols[vi] = Color(col, 0.075 * _lamp_strength(pg2[vi], lg))
					d.draw_polygon(pg2, cols)

# a shape standing at `foot` laid on the ground by the lamp whose foot is `lg`, its lantern `hl` above it
func _by_lamp(pts: PackedVector2Array, foot: Vector2, lg: Vector2, hl: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	out.resize(pts.size())
	for i in pts.size():
		var up: float = clampf(foot.y - pts[i].y, 0.0, hl * 0.85)
		var k: float = hl / (hl - up)
		out[i] = Vector2(lg.x + (pts[i].x - lg.x) * k, lg.y + (foot.y - lg.y) * k)
	return out

# what of a tree casts a shadow: its trunk, its limbs (as quads), its crown's lobes
func _tree_parts(tf: Dictionary) -> Array:
	var parts: Array = [tf["trunk"]]
	for lm in tf["limbs"]:
		var a: Vector2 = lm[0]
		var b: Vector2 = lm[1]
		var nrm: Vector2 = (b - a).orthogonal().normalized() * float(tf["tw"]) * 0.21
		parts.append(PackedVector2Array([a - nrm, b - nrm * 0.6, b + nrm * 0.6, a + nrm]))
	for lo in tf["lobes"]:
		parts.append(_lobe(lo[0], lo[1], lo[2], lo[3], lo[4]))
	return parts

# a few flecks of sun let through a crown onto its shadow
func _sun_flecks(d: Control, tf: Dictionary, foot: Vector2, seed_n: int) -> void:
	var sx: float = clampf((foot.x - _sun.x) / _w, -0.6, 0.6) * 0.9
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_n + 7
	var lobes: Array = tf["lobes"]
	for fl in 6:
		var lo2: Array = lobes[rng.randi() % lobes.size()]
		var c: Vector2 = _on_ground(PackedVector2Array([lo2[0]]), foot, sx)[0]
		var r: float = float(lo2[1]) * rng.randf_range(0.10, 0.22)
		_soft_at(d, c + Vector2(rng.randf_range(-0.4, 0.4) * float(lo2[1]), 0.0), r, r * 0.35, Color(1.0, 0.80, 0.54, 0.16))

static func _quad(a: Vector2, b: Vector2, half_w: float) -> PackedVector2Array:
	var n: Vector2 = (b - a).orthogonal().normalized() * half_w
	return PackedVector2Array([a - n, b - n, b + n, a + n])

static func _rect_pts(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])

# a shape standing at `foot` laid on the ground by the low sun behind it
func _on_ground(pts: PackedVector2Array, foot: Vector2, sx: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	out.resize(pts.size())
	for i in pts.size():
		var up: float = maxf(0.0, foot.y - pts[i].y)
		out[i] = Vector2(pts[i].x + sx * up, foot.y + 0.30 * up)
	return out

# the union of polygons, as outlines (the holes a union leaves are filled: under a crown they are specks)
static func _merged(polys: Array) -> Array:
	var out: Array = []
	for p in polys:
		var cur: PackedVector2Array = p
		var keep: Array = []
		for q in out:
			if Geometry2D.intersect_polygons(cur, q).is_empty():
				keep.append(q)
				continue
			var best: PackedVector2Array = PackedVector2Array()
			for m in Geometry2D.merge_polygons(cur, q):
				var mp: PackedVector2Array = m
				if not Geometry2D.is_polygon_clockwise(mp) and mp.size() > best.size():
					best = mp
			if not best.is_empty():
				cur = best
		keep.append(cur)
		out = keep
	return out

func _tree(d: Control, foot: Vector2, k: float, seed_n: int) -> void:
	var tf: Dictionary = _tree_form(foot, k, seed_n)
	var rng: RandomNumberGenerator = tf["rng"]
	var h: float = tf["h"]
	var tw: float = tf["tw"]
	var toward: Vector2 = tf["toward"]
	var sun_side: float = tf["sun_side"]
	var crown: Vector2 = tf["crown"]
	var trunk: PackedVector2Array = tf["trunk"]
	var limbs: Array = tf["limbs"]
	var lobes: Array = tf["lobes"]
	var bark: Color = Color(0.15, 0.10, 0.11)
	var leaf: Color = Color(0.15, 0.17, 0.13)
	var rim: Color = Color(1.0, 0.76, 0.44)
	# the rim of the whole crown and trunk
	for lo in lobes:
		var pl: PackedVector2Array = _lobe(lo[0], lo[1], lo[2], lo[3], lo[4])
		d.draw_colored_polygon(_moved(pl, toward * _hs * 0.18 * k), Color(rim, 0.35))
		d.draw_colored_polygon(_moved(pl, toward * _hs * 0.08 * k), rim)
	d.draw_colored_polygon(_moved(trunk, toward * _hs * 0.07), Color(rim, 0.8))
	d.draw_colored_polygon(trunk, bark)
	for lm in limbs:
		d.draw_line(lm[0], lm[1], bark, tw * 0.42, true)
	# the crown's mass, then the shade under each lobe
	for lo2 in lobes:
		d.draw_colored_polygon(_lobe(lo2[0], lo2[1], lo2[2], lo2[3], lo2[4]), leaf)
	for lo3 in lobes:
		var c3: Vector2 = lo3[0]
		var shade: PackedVector2Array = _lobe(c3 - toward * float(lo3[1]) * 0.18 + Vector2(0.0, float(lo3[2]) * 0.22), float(lo3[1]) * 0.80, float(lo3[2]) * 0.70, float(lo3[3]) + 1.0, float(lo3[4]))
		d.draw_colored_polygon(shade, leaf.darkened(0.28))
	# light coming through the top lobes from behind: a warmer tone on their sun side
	for lo4 in lobes:
		var c4: Vector2 = lo4[0]
		var glow_k: float = clampf((c4 - crown).dot(toward) / (h * 0.25), 0.0, 1.0)
		if glow_k > 0.2:
			_soft_at(d, c4 + toward * float(lo4[1]) * 0.45, float(lo4[1]) * 0.6, float(lo4[2]) * 0.5, Color(0.80, 0.50, 0.24, 0.30 * glow_k))
	# single leaves along the sun's side of the crown, lit
	for lf in 60:
		var lo5: Array = lobes[rng.randi() % lobes.size()]
		var fa: float = rng.randf() * TAU
		var dirv: Vector2 = Vector2.from_angle(fa)
		if dirv.dot(toward) < 0.3:
			continue
		var lp: Vector2 = (lo5[0] as Vector2) + Vector2(dirv.x * float(lo5[1]), dirv.y * float(lo5[2])) * rng.randf_range(0.96, 1.06)
		var lr: float = _hs * k * rng.randf_range(0.05, 0.09)
		_ellipse_on(d, lp, lr, lr * 0.6, leaf.lerp(rim, rng.randf_range(0.15, 0.5)))
	# the bark's lit edge on the sun's side of the trunk, and a few furrows
	d.draw_line(foot + Vector2(sun_side * tw * 0.62, -h * 0.05), foot + Vector2(sun_side * tw * 0.40, -h * 0.52), Color(rim, 0.55), maxf(1.0, _hs * 0.05), true)
	for fu in 5:
		var fx: float = rng.randf_range(-0.3, 0.3) * tw
		d.draw_line(foot + Vector2(fx, -h * 0.04), foot + Vector2(fx * 0.8, -h * rng.randf_range(0.25, 0.5)), Color(0.08, 0.05, 0.06, 0.6), 1.0, true)

static func _moved(pts: PackedVector2Array, by: Vector2) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	out.resize(pts.size())
	for i in pts.size():
		out[i] = pts[i] + by
	return out

# --- the live parts of the scenery: drifting clouds, swaying reeds, insects --------------------------------------

# the trees: [x as a share of the width, size, seed]
const TREES: Array = [[0.10, 1.25, 3], [0.27, 0.95, 11], [0.86, 1.15, 23], [1.02, 0.9, 31]]

# THE CROWNS SWAY: the trees' picture read back displaced sideways, by nothing at the trunk and more toward the top --
# a slow lean in the breeze, and a little flutter that differs over the crown (its leaves); the shift is in canvas
# units, turned into screen pixels by the screen's own scale
const TREES_SHADER: String = """shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float t = 0.0;
uniform float foot_y = 800.0;
uniform float lo = 100.0;
uniform float hi = 300.0;
uniform float amp = 3.0;
varying vec2 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}
void fragment() {
	float up = smoothstep(lo, hi, foot_y - world.y);
	float sway = 0.7 * sin(t * 0.55 + world.x * 0.006) + 0.3 * sin(t * 1.6 + world.y * 0.045 + world.x * 0.03);
	float off = amp * up * sway;
	float upx = max(abs(dFdx(world.x)), 1e-4);
	vec4 c = textureLod(screen_texture, SCREEN_UV - vec2(off / upx, 0.0) * SCREEN_PIXEL_SIZE, 0.0);
	if (c.a > 0.0001) {
		c.rgb /= c.a;
	}
	COLOR = c;
}
"""

const CLOUD_SPEED: float = 1.0 / 240.0      # a screen's width in four minutes: you see them move only if you look

# the clouds, long soft streaks, violet, lit rose and gold underneath where the sun reaches them; drawn ONCE over two
# screens' width, each cloud repeated a screen apart, so the layer can drift and wrap round without a seam
func _paint_clouds(d: Control) -> void:
	var full: Vector2 = Vector2(MainGlobals.full_screen_size)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 41
	var strokes: Array = []
	for c in 8:
		var cy: float = _hz * rng.randf_range(0.20, 0.80)
		var cx: float = rng.randf_range(-0.1, 1.1) * full.x
		var cw: float = rng.randf_range(0.35, 0.75) * full.x
		var ch: float = _hs * rng.randf_range(0.35, 0.70)
		var near_sun: float = clampf(1.0 - absf(cx - _sun.x) / full.x, 0.0, 1.0)
		var low: float = cy / _hz
		var body: Color = _sky_at(cy).darkened(0.20).lerp(Color(0.40, 0.24, 0.40), 0.4)
		var lit: Color = Color(1.0, 0.62, 0.44).lerp(Color(1.0, 0.86, 0.60), near_sun * low)
		for s2 in 9:
			var sx: float = fposmod(cx + rng.randf_range(-0.5, 0.5) * cw, full.x)
			var sw: float = cw * rng.randf_range(0.20, 0.42)
			var sh: float = ch * rng.randf_range(0.5, 1.0)
			strokes.append([Vector2(sx, cy + sh * 0.30), sw * 0.55, sh * 0.65, Color(lit, 0.50 + 0.35 * low)])
			strokes.append([Vector2(sx, cy - sh * 0.05), sw * 0.52, sh * 0.55, Color(body, 0.85)])
	for k in [-2.0, -1.0, 0.0, 1.0]:
		for st in strokes:
			_soft_at(d, (st[0] as Vector2) + Vector2(k * full.x, 0.0), st[1], st[2], st[3])

# REEDS sway at the top, still at the root; a slow swell with a quicker flutter over it, its phase running along the
# bank (a breath of wind passing). Each stem a strip three vertices wide, its edges see-through (smooth without AA)
const REEDS_SHADER: String = """shader_type canvas_item;
uniform float t = 0.0;
uniform float amp = 4.0;
void vertex() {
	float h = UV.y;
	float ph = UV.x;
	float sw = 0.75 * sin(t * 0.85 - ph) + 0.25 * sin(t * 2.1 + ph * 2.7);
	VERTEX.x += sw * amp * h * h;
	VERTEX.y += abs(sw) * amp * 0.12 * h * h;      // bending, the top comes down a little
}
"""

# INSECTS ROUND THE LAMPS (the author: "closer, higher and much more energetic"; they were fireflies drifting slowly and
# blinking over the lawn): each circles the lantern fast on its own tilted loop, darting in and out, with a quick jitter
# over it, and flickers as its wings catch the light -- a soft green-gold glow round a bright core
const FLIES_SHADER: String = """shader_type canvas_item;
uniform float t = 0.0;
uniform float wander = 20.0;
varying float v_on;
void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	float s = c.y;
	float a = t * s * 2.8 * (c.x > 3.14 ? 1.0 : -1.0) + c.x;
	float r = 0.65 + 0.35 * sin(t * s * 1.9 + c.x * 1.3);          // darting in and out
	vec2 loop = vec2(cos(a), sin(a) * (0.35 + 0.4 * c.z)) * r;
	vec2 jit = vec2(sin(t * 11.0 * s + c.x * 5.0), cos(t * 13.0 * s + c.x * 3.0)) * 0.12;
	VERTEX += (loop + jit) * wander * c.z;
	v_on = 0.55 + 0.45 * sin(t * c.w * 9.0 + c.x * 3.1);
}
void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float core = 1.0 - smoothstep(0.10, 0.20, d);
	float halo = exp(-d * d * 6.0) * (1.0 - smoothstep(0.8, 1.0, d));
	vec3 col = mix(vec3(0.86, 1.0, 0.46), vec3(1.0, 1.0, 0.84), core);
	COLOR = vec4(col, (core + 0.45 * halo * (1.0 - core)) * v_on * COLOR.a);
}
"""

func _gpu_mat(code: String) -> ShaderMaterial:
	var sh: Shader = Shader.new()
	sh.code = code
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = sh
	return m

# everything live that depends on the layout
func _rebuild_live() -> void:
	if _cloud_pic == null:
		return
	var full: Vector2 = Vector2(MainGlobals.full_screen_size)
	_cloud_pic.area = Rect2(-full.x, 0.0, full.x * 2.0, _hz + _hs)
	_cloud_pic.size = full
	_cloud_pic.queue_redraw()
	_tree_pic.size = full
	var tm: ShaderMaterial = _trees.material as ShaderMaterial
	var tall: float = _hs * 9.5
	tm.set_shader_parameter("foot_y", _path.x - _hs * 0.25)
	tm.set_shader_parameter("lo", tall * 0.42)
	tm.set_shader_parameter("hi", tall * 1.05)
	tm.set_shader_parameter("amp", _hs * 0.14)
	_reeds.mesh = _reed_mesh()
	(_reeds.material as ShaderMaterial).set_shader_parameter("amp", _hs * 0.22)
	_build_flies()

# the reed clumps on the near bank: stems and a few cattail heads, a lit tip on each head, as one mesh. UV.x carries a
# stem's phase (its place along the bank, and a little of its own), UV.y how far up the stem a vertex is (0 root, 1 top)
func _reed_mesh() -> ArrayMesh:
	var vs: PackedVector2Array = PackedVector2Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var cols: PackedColorArray = PackedColorArray()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 13
	var stem: Color = Color(0.16, 0.14, 0.10)
	var head: Color = Color(0.30, 0.18, 0.12)
	var tip: Color = Color(1.0, 0.8, 0.5)
	var wid: float = maxf(1.0, _hs * 0.045)
	for cl in [0.04, 0.33, 0.72, 0.95]:
		var cx: float = _w * cl
		for k2 in 26:
			var bx: float = cx + rng.randfn(0.0, _hs * 0.6)
			var bh2: float = _hs * rng.randf_range(0.5, 1.4)
			var lean: float = rng.randf_range(-0.25, 0.25) * bh2
			var ph: float = bx / _w * 5.0 + rng.randf_range(-0.4, 0.4)
			var root: Vector2 = Vector2(bx, _lake.y + _hs * 0.05)
			var top_pt: Vector2 = Vector2(bx + lean, _lake.y - bh2)
			var hk: float = bh2 / (_hs * 1.4)          # taller stems sway further
			_strip(vs, uvs, cols, root, top_pt, wid, wid * 0.6, stem, ph, hk)
			if rng.randf() < 0.18:
				var hc: Vector2 = top_pt + Vector2(0.0, _hs * 0.1)
				_blob(vs, uvs, cols, hc, _hs * 0.05, _hs * 0.16, head, ph, hk)
				_strip(vs, uvs, cols, top_pt, top_pt + Vector2(_hs * 0.02, -_hs * 0.03), 1.0, 0.8, Color(tip, 0.6), ph, hk)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = cols
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

# a stem from a to b, w0 wide at a and w1 at b, in 4 lengths; its edges a unit outside it, see-through
func _strip(vs: PackedVector2Array, uvs: PackedVector2Array, cols: PackedColorArray, a: Vector2, b: Vector2, w0: float, w1: float,
		col: Color, ph: float, hk: float) -> void:
	var dirv: Vector2 = (b - a).normalized()
	var nrm: Vector2 = Vector2(-dirv.y, dirv.x)
	var segs: int = 4
	var rows: Array = []
	for i in segs + 1:
		var u: float = float(i) / float(segs)
		var c: Vector2 = a.lerp(b, u)
		var hw: float = lerpf(w0, w1, u) * 0.5 + 0.5
		var hh: float = lerpf(0.0, hk, u)
		rows.append([c - nrm * hw, c, c + nrm * hw, hh])
	var clear: Color = Color(col, 0.0)
	for i in segs:
		var r0: Array = rows[i]
		var r1: Array = rows[i + 1]
		for side in [[0, 1], [1, 2]]:
			var e0: int = side[0]
			var e1: int = side[1]
			var c00: Color = col if e0 == 1 else clear
			var c01: Color = col if e1 == 1 else clear
			for q in [[r0, e0, c00], [r1, e0, c00], [r1, e1, c01], [r0, e0, c00], [r1, e1, c01], [r0, e1, c01]]:
				var row: Array = q[0]
				vs.append(row[q[1]])
				uvs.append(Vector2(ph, float(row[3])))
				cols.append(q[2])

# a cattail head: an ellipse, opaque inside, see-through at its edge
func _blob(vs: PackedVector2Array, uvs: PackedVector2Array, cols: PackedColorArray, c: Vector2, rx: float, ry: float, col: Color,
		ph: float, hk: float) -> void:
	var n: int = 14
	for k in n:
		var a0: float = TAU * float(k) / float(n)
		var a1: float = TAU * float(k + 1) / float(n)
		var p0: Vector2 = c + Vector2(cos(a0) * (rx + 0.6), sin(a0) * (ry + 0.6))
		var p1: Vector2 = c + Vector2(cos(a1) * (rx + 0.6), sin(a1) * (ry + 0.6))
		for v in [[c, col], [p0, Color(col, 0.0)], [p1, Color(col, 0.0)]]:
			vs.append(v[0])
			uvs.append(Vector2(ph, hk))
			cols.append(v[1])

# the insects: a cloud round each lantern, centered a little above it
func _build_flies() -> void:
	var mesh: QuadMesh = QuadMesh.new()
	var half: float = _hs * 0.40
	mesh.size = Vector2(half, half) * 2.0
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_custom_data = true
	mm.mesh = mesh
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 77
	var per: int = 12
	mm.instance_count = _lamp_xs.size() * per
	var lantern_y: float = _path.x + _hs * 0.08 - _hs * 6.6 - _hs * 0.55
	var i: int = 0
	for lx in _lamp_xs:
		for k in per:
			var at: Vector2 = Vector2(float(lx) + rng.randf_range(-0.25, 0.25) * _hs, lantern_y - _hs * rng.randf_range(0.1, 0.6))
			mm.set_instance_transform_2d(i, Transform2D(0.0, at))
			# [phase (also the way round), speed, loop size, flicker rate]
			mm.set_instance_custom_data(i, Color(rng.randf() * TAU, rng.randf_range(0.7, 1.4), rng.randf_range(0.45, 1.25), rng.randf_range(0.6, 1.4)))
			i += 1
	_flies.multimesh = mm
	(_flies.material as ShaderMaterial).set_shader_parameter("wander", _hs * 1.1)

# --- birds --------------------------------------------------------------------------------------------------------

func _paint_birds() -> void:
	for b in 3:
		var period: float = 26.0 + 6.0 * float(b)
		var u: float = fposmod(t / period + float(b) * 0.37, 1.0)
		var p: Vector2 = Vector2(lerpf(-40.0, _w + 40.0, u), _hz * (0.32 + 0.12 * float(b)) + sin(t * 0.7 + float(b)) * _hs * 0.3)
		var flap: float = sin(t * (7.0 + float(b)) + float(b))
		var s: float = _hs * (0.24 - 0.04 * float(b))
		var col: Color = Color(0.22, 0.14, 0.20, 0.8)
		_birds.draw_polyline(PackedVector2Array([p + Vector2(-s, -s * 0.35 * flap), p + Vector2(-s * 0.4, -s * 0.1 * flap - s * 0.12), p,
			p + Vector2(s * 0.4, -s * 0.1 * flap - s * 0.12), p + Vector2(s, -s * 0.35 * flap)]), col, maxf(1.0, s * 0.16), true)

# --- the people -----------------------------------------------------------------------------------------------------

# his walk across, and the two who come by on each: where they meet him (a share of the screen), who they are
const MEET_AT: Array = [0.47]
const PACE_THEM: float = 1.30      # their cadence against his

func _speed() -> float:
	# head units a second * the head's size: a stroll (with his stride, ~0.92 strides a second)
	return _hs * 4.4

# a person's speed on the screen: their own stride and size at PACE_THEM times his cadence
func _speed_of(idx: int) -> float:
	var lk: Dictionary = PEOPLE[idx]
	return _speed() * _far_k * float(lk.get("tall", 1.0)) * float(lk.get("stride", 4.7)) / float(HIM["stride"]) * PACE_THEM

# his walk across; out at the right, he comes straight back in at the left (the author: "dont wait"). So ONE person comes
# by on each walk, met near the middle (MEET_AT), and the people walk a little FASTER than he strolls (`_speed_of`,
# PACE_THEM): only then is everyone he meets on screen during that walk alone -- the next walk's person comes in at the
# right only after he has gone out there (else he passed them once, then met them), and the last walk's has gone out at
# the left before he comes back in (else he met them, then passed them again). Checked by simulation, phone and desktop.
func _cycle() -> float:
	return (_w + 2.0 * _margin()) / _speed()

func _margin() -> float:
	return _hs * 3.0

func _tick(delta: float) -> void:
	if _him == null:
		return
	_him.t = t
	for w in _people:
		(w as RefCounted).set("t", t)
	if _birds != null:
		_birds.queue_redraw()
	if _clouds != null:
		_clouds.position.x = fposmod(t * CLOUD_SPEED * _w, _w)
		for n in [_reeds, _flies, _trees]:
			((n as CanvasItem).material as ShaderMaterial).set_shader_parameter("t", t)
	if _layer != null:
		_stand_people()
		_layer.queue_redraw()
		_shadow_draw.queue_redraw()
	_wave_state(delta)

# where everyone is at time tt: [his x (or NAN between walks), [[person index, x, wave], ...]]
func _scene_at(tt: float) -> Array:
	var cyc: float = _cycle()
	var v: float = _speed()
	var mg: float = _margin()
	var n: int = int(floor(tt / cyc))
	var local: float = tt - float(n) * cyc
	var his_x: float = -mg + v * local
	var out: Array = []
	# the walkers of this walk and the next (the next walk's first is already on its way as this one ends)
	for wk in [n - 1, n, n + 1]:
		for m in MEET_AT.size():
			var idx: int = posmod(wk * MEET_AT.size() + m, PEOPLE.size())
			var meet_x: float = _w * float(MEET_AT[m])
			var t_meet: float = float(wk) * cyc + (meet_x + mg) / v
			var vk: float = _speed_of(idx)
			var x: float = meet_x - vk * (tt - t_meet)
			if x > -mg and x < _w + mg:
				out.append([idx, x, wk, t_meet])
	return [his_x if his_x < _w + mg else NAN, out, n]

var _wave_his: float = 0.0
var _wave_them: Dictionary = {}
var _greet_start: Dictionary = {}   # when each greeting began: he says "Hi!" first, they answer a beat later
var _say_his: float = 0.0
var _say_them: Dictionary = {}
const SAY_S: float = 0.85
const ANSWER_S: float = 0.30

func _wave_state(delta: float) -> void:
	var sc: Array = _scene_at(t)
	var his_x: float = sc[0]
	var want_his: float = 0.0
	for e in sc[1]:
		var idx: int = e[0]
		var x: float = e[1]
		var key: String = "%d_%d" % [int(e[2]), idx]
		var friend: bool = bool(PEOPLE[idx]["friend"])
		var want: float = 0.0
		# only the people of THIS walk of his, as they come up to him and just after they pass
		if friend and not is_nan(his_x) and int(e[2]) == int(sc[2]):
			var gap: float = x - his_x
			# from a little before they meet until a little after they have passed
			if gap < _hs * 10.5 and gap > _hs * 1.8:
				want = 1.0
				if not _greet_start.has(key):
					_greet_start[key] = t
		if want > 0.0:
			want_his = 1.0
		var cur: float = float(_wave_them.get(key, 0.0))
		_wave_them[key] = move_toward(cur, want, delta * 3.2)
	_wave_his = move_toward(_wave_his, want_his, delta * 3.2)
	# the words: his for SAY_S from the greeting's start, theirs from ANSWER_S later, each fading in and out
	var say_his: float = 0.0
	for e3 in sc[1]:
		var key3: String = "%d_%d" % [int(e3[2]), int(e3[0])]
		if _greet_start.has(key3):
			var since: float = t - float(_greet_start[key3])
			say_his = maxf(say_his, _say_curve(since))
			_say_them[key3] = _say_curve(since - ANSWER_S)
	_say_his = say_his
	# forget the ones gone by
	if _greet_start.size() > 12:
		var keep2: Dictionary = {}
		for e4 in sc[1]:
			var k4: String = "%d_%d" % [int(e4[2]), int(e4[0])]
			if _greet_start.has(k4):
				keep2[k4] = _greet_start[k4]
		_greet_start = keep2
	if _wave_them.size() > 12:
		var keep: Dictionary = {}
		for e2 in sc[1]:
			var k2: String = "%d_%d" % [int(e2[2]), int(e2[0])]
			if _wave_them.has(k2):
				keep[k2] = _wave_them[k2]
		_wave_them = keep

func _say_curve(since: float) -> float:
	if since <= 0.0 or since >= SAY_S:
		return 0.0
	return minf(1.0, minf(since / 0.15, (SAY_S - since) / 0.25))

# everyone on the path now: [walker, x, ground y, head size, facing], the far side first
func _walkers_now() -> Array:
	var sc: Array = _scene_at(t)
	var his_x: float = sc[0]
	var walkers: Array = []
	for e in sc[1]:
		var idx: int = e[0]
		var x: float = e[1]
		var w: RefCounted = _people[idx]
		# each their own height
		var hk: float = _hs * _far_k * float((PEOPLE[idx] as Dictionary).get("tall", 1.0))
		w.set("dist", (_w + _margin() - x) / hk)
		w.set("wave_w", float(_wave_them.get("%d_%d" % [int(e[2]), idx], 0.0)))
		walkers.append([w, x, _yf, hk, -1.0, float(_say_them.get("%d_%d" % [int(e[2]), idx], 0.0))])
	if not is_nan(his_x):
		_him.set("dist", (his_x + _margin()) / _hs)
		_him.set("wave_w", _wave_his)
		walkers.append([_him, his_x, _yn, _hs, 1.0, _say_his])
	return walkers

# the shadows, long, falling toward us and away from the sun
func _paint_shadows() -> void:
	for wv in _walkers_now():
		var x2: float = wv[1]
		var gy: float = wv[2]
		var hk2: float = wv[3]
		var f: float = wv[4]
		var sx: float = clampf((x2 - _sun.x) / _w, -0.6, 0.6) * 0.9
		var xf_s: Transform2D = Transform2D(Vector2(hk2 * f, 0.0), Vector2(-sx * hk2, -0.30 * hk2), Vector2(x2, gy))
		(wv[0] as RefCounted).call("paint_shadow", _shadow_draw, xf_s, Color(0.14, 0.06, 0.18))
		# and one from each lamp they are near: away from it, longer the nearer the lantern (a point light, taken as
		# straight lines from the lantern through the body's middle), as faint as the lamp's light is there
		for lg in _lamp_feet():
			var ground: Vector2 = Vector2(x2, gy)
			var st: float = _lamp_strength(ground, lg)
			if st < 0.02:
				continue
			var per: Vector2 = (ground - (lg as Vector2)) * hk2 / maxf(_hs, LAMP_H * _hs - 2.2 * hk2)
			var xf_l: Transform2D = Transform2D(Vector2(hk2 * f, 0.0), -per, ground)
			(wv[0] as RefCounted).call("paint_shadow", _shadow_draw, xf_l, Color(0.14, 0.06, 0.18, st))

func _stand_people() -> void:
	_view.call("fit", Rect2(0.0, _yf - 8.9 * _hs, _w, _yn - _yf + 9.5 * _hs), _sun, _hs)
	_view.call("hide_all")
	for wv in _walkers_now():
		var who: RefCounted = wv[0]
		var i: int = _people.find(who)
		var him: bool = i < 0
		var look: Dictionary = who.get("look")
		_view.call("stand", PEOPLE.size() if him else i, Vector2(wv[1], wv[2]), float(wv[3]), 4.0 if him else 0.0, who.call("pose"), float(wv[4]),
			float(who.get("wave_w")), float(look.get("swing", 1.0)))

func _paint_greetings() -> void:
	var walkers: Array = _walkers_now()
	# the greetings: "Hi!" over each of them while they wave
	for wv3 in walkers:
		var say: float = wv3[5]
		if say > 0.01:
			var x4: float = wv3[1]
			var hk4: float = wv3[3]
			var f3: float = wv3[4]
			_bubble(Vector2(x4 + f3 * hk4 * 0.9, float(wv3[2]) - hk4 * 8.6), say, f3)

func _bubble(at: Vector2, a: float, facing: float) -> void:
	var font: Font = MainGlobals.get_text_font()
	var fs: int = int(maxf(12.0, _hs * 0.62))
	var tw: float = font.get_string_size("Hi!", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var r: Rect2 = Rect2(at - Vector2(tw * 0.5 + fs * 0.45, fs * 0.95), Vector2(tw + fs * 0.9, fs * 1.3))
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.97, 0.90, 0.92 * a)
	sb.set_corner_radius_all(int(fs * 0.6))
	sb.shadow_color = Color(0.2, 0.08, 0.1, 0.25 * a)
	sb.shadow_size = 4
	_layer.draw_style_box(sb, r)
	var tail: PackedVector2Array = PackedVector2Array([Vector2(at.x - facing * fs * 0.25, r.end.y - 1.0), Vector2(at.x + facing * fs * 0.15, r.end.y - 1.0),
		Vector2(at.x - facing * fs * 0.45, r.end.y + fs * 0.45)])
	_layer.draw_colored_polygon(tail, Color(1.0, 0.97, 0.90, 0.92 * a))
	_layer.draw_string(font, Vector2(r.position.x + fs * 0.45, r.position.y + fs * 0.98), "Hi!", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.55, 0.22, 0.16, a))

func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Friends", "Recognize your friends on an evening stroll", Color(1.0, 0.90, 0.66), Color(0.16, 0.08, 0.16),
		Color(1.0, 0.78, 0.46, 0.25))
