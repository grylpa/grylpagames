extends "res://scripts/scene_poster.gd"

# THE OPENING POSTER (main.gd menu_backdrop()): THE MOSAIC MAKER'S WALL IN THE AFTERNOON SUN (2026-12-28; a small mosaic in a dark hall before). Inside its border the wall
# is bare mortar with the drawing on it, and A PICTURE IS BUILT THERE, thing by thing, by stones that fly up from the bowls: the sea rolls in from the left, a ship is laid
# on it and her sail goes up, the sun grows from its middle and the sky spreads out from it, and last two fish swim in. The whole of it glitters and the sun glows; then it comes down
# from one corner to the other, back into the bowls, and it begins again. (At first patches of a nearly whole picture were filled in, slowly -- the author: "tiles fly up,
# then down, but that's it. nothing is built or dismantled".)
# THE BARE WALL IS A RAY-MARCHED PICTURE (devtools/scenes/mosaic.glsl; scripts/scene_poster.gd). THE FINISHED MOSAIC is a second one (part_whole.webp): a stone
# that lies is its own cell of it. Every stone is one instance of one mesh and works out its flight in the shader (menu_stones.gdshader); their colors are read
# from stones_map.png (devtools/make_mosaic_stones.py).

const SHADER: Shader = preload("res://mosaic/scripts/menu_stones.gdshader")
const WHOLE: Rect2 = Rect2(314.67, 194.67, 610.67, 586.67)        # (make_scene.py prints it)
const FIRST: Vector2i = Vector2i(-30, -31)              # the map's first cell (make_mosaic_stones.py)
const ACROSS: int = 60
const UP: int = 62
# when each thing is laid: from, to (seconds)
const SEA: Vector2 = Vector2(0.0, 3.6)
const HULL: Vector2 = Vector2(3.0, 4.6)
const SAIL: Vector2 = Vector2(4.6, 8.0)
const SUN: Vector2 = Vector2(7.8, 10.0)
const SKY: Vector2 = Vector2(9.6, 13.4)
const FISH: Vector2 = Vector2(12.8, 15.0)
const LAY: float = 15.4                  # (the last stone sets off by then)
const FLIGHT: float = 1.35               # one stone's flight,
const SHINE: float = 5.0                 # the whole picture stands,
const TAKE: float = 3.6                  # and it comes down
const ROUND: float = LAY + FLIGHT + SHINE + TAKE + FLIGHT + 0.4
const HALF: Vector2 = Vector2(2.88, 3.0)
const SUN_AT: Vector2 = Vector2(0.95, 1.05)
const MID: Vector2 = Vector2(0.0, 4.72)
const CELL: float = 0.0960

var _mats: Array[ShaderMaterial] = []
var _nodes: Array[MultiMeshInstance2D] = []
var _count: int = 0
var _lay_turn: PackedFloat32Array = PackedFloat32Array()          # each stone's turn (0 .. 1) as the picture is laid, and as it comes down; under 0: it stays
var _take_turn: PackedFloat32Array = PackedFloat32Array()


func _scene() -> void:
	folder = "mosaic"
	pic = Vector2(1240.0, 1240.0)
	eye = Vector3(0.0, 4.9, 10.8)
	pitch = 0.145
	focal = 960.0
	near_by = 5.0
	colors = [Color(1.0, 0.74, 0.40)]
	horizon = 175.0
	foot = 880.0


func _more_setup() -> void:
	var pic_: Image = (load("res://mosaic/art/stones_map.png") as Texture2D).get_image()
	if pic_.is_compressed():
		pic_.decompress()
	_count = ACROSS * UP
	_lay_turn.resize(_count)
	_take_turn.resize(_count)
	for k in _count:
		var u: Vector2 = (Vector2(FIRST) + Vector2(float(k % ACROSS), floorf(float(k) / float(ACROSS))) + Vector2(0.5, 0.5)) * CELL
		var inner: bool = minf(HALF.x - absf(u.x), HALF.y - absf(u.y)) > 0.74
		_lay_turn[k] = clampf((_when(u, pic_.get_pixel(k % ACROSS, floori(float(k) / float(ACROSS)))) + 0.30 * h01(k * 31 + 97)) / LAY, 0.0, 1.0) if inner else -1.0
		_take_turn[k] = clampf(0.92 * ((u.x - u.y) / 8.8 + 0.5) + 0.10 * h01(k * 17 + 5), 0.0, 1.0) if inner else -1.0
	var mesh: MultiMesh = MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_2D
	mesh.use_colors = true
	mesh.use_custom_data = true
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	mesh.mesh = quad
	mesh.instance_count = _count
	mesh.custom_aabb = AABB(Vector3.ZERO, Vector3(pic.x, pic.y, 1.0))        # (where they fly: without it they are taken for off the screen)
	for k in _count:
		mesh.set_instance_transform_2d(k, Transform2D.IDENTITY)
		mesh.set_instance_color(k, pic_.get_pixel(k % ACROSS, floori(float(k) / float(ACROSS))))
		mesh.set_instance_custom_data(k, Color(_lay_turn[k], _take_turn[k], 0.0, h01(k * 13 + 5)))
	for which in 3:
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("which", which)
		m.set_shader_parameter("whole", load("res://mosaic/art/part_whole.webp"))
		m.set_shader_parameter("whole_at", Vector4(WHOLE.position.x, WHOLE.position.y, WHOLE.size.x, WHOLE.size.y))
		m.set_shader_parameter("times", Vector4(LAY, FLIGHT, LAY + FLIGHT + SHINE, TAKE))
		m.set_shader_parameter("tumble", load("res://mosaic/art/stones_tumble.png"))
		m.set_shader_parameter("eye", eye)
		m.set_shader_parameter("view", Vector3(sin(pitch), cos(pitch), focal))
		m.set_shader_parameter("pic", pic)
		var n: MultiMeshInstance2D = MultiMeshInstance2D.new()
		n.multimesh = mesh
		n.material = m
		add_child(n)
		_mats.append(m)
		_nodes.append(n)


# the second at which the stone at u sets off: what of the picture it belongs to (the same shapes as devtools/scenes/mosaic.glsl `pict`), and where in that it is
func _when(u: Vector2, tint: Color) -> float:
	var h: Vector2 = u - Vector2(-0.52, -0.42)
	if u.y < -0.75:
		var warm: bool = tint.r - tint.b > 0.24          # (a fin's tip, by its color: the water is blue and its crests cream)
		var a: Vector2 = (u - Vector2(-1.05, -1.52)).rotated(0.16)
		if _is_fish(a) or (warm and u.x < 0.0):
			return lerpf(FISH.x, FISH.y - 0.6, clampf((a.x + 1.05) / 1.8, 0.0, 1.0))
		var q: Vector2 = (u - Vector2(0.92, -1.42)).rotated(-0.20)
		q.x = -q.x
		if _is_fish(q) or (warm and u.x > 0.0):
			return lerpf(FISH.x + 0.5, FISH.y, clampf((q.x + 1.05) / 1.8, 0.0, 1.0))
	if maxf(maxf(-h.y - 0.34 + 0.10 * h.x * h.x, h.y - 0.10 - 0.16 * h.x * h.x), absf(h.x) - 1.05 - 0.55 * h.y) < 0.02:
		return lerpf(HULL.x, HULL.y, clampf((h.x + 1.2) / 2.4, 0.0, 1.0))
	if u.y < -0.62 + 0.10 * sin(u.x * 3.3 + 0.6):
		return lerpf(SEA.x, SEA.y, clampf((u.x + 2.2) / 4.4 * 0.80 + (-0.5 - u.y) / 1.8 * 0.20, 0.0, 1.0))
	var sail: bool = maxf(maxf(absf(h.x) - 0.92 + 0.16 * (h.y - 0.35) - 0.10 * sin((h.y - 0.35) * 2.1), 0.36 + 0.16 * h.x * h.x - h.y), h.y - 1.86) < 0.0
	if sail or (absf(h.x + 0.06) < 0.06 and h.y > 0.0 and h.y < 2.15) or (h.x < 0.0 and h.x > -0.52 and absf(h.y - 2.06 - 0.05 * sin((h.x + 0.02) * 9.0)) < 0.13 + 0.17 * h.x):
		return lerpf(SAIL.x, SAIL.y, clampf(h.y / 2.2, 0.0, 1.0))
	var far: float = u.distance_to(SUN_AT)
	if far < 0.75:
		return lerpf(SUN.x, SUN.y, far / 0.75)
	return lerpf(SKY.x, SKY.y, clampf((far - 0.75) / 2.7, 0.0, 1.0))


func _is_fish(a: Vector2) -> bool:
	var body: bool = pow(absf(a.x) / 0.74, 1.7) + pow(absf(a.y) / 0.32, 1.7) < 1.0 or a.distance_to(Vector2(0.50, 0.07)) < 0.15
	var tail: bool = a.x < -0.55 and a.x > -1.08 and absf(a.y) < 0.10 + 0.75 * (-0.55 - a.x)
	var fins: bool = (absf(a.x - 0.02) < 0.28 and absf(a.y - 0.33) < 0.12) or (absf(a.x - 0.10) < 0.16 and absf(a.y + 0.34) < 0.10)
	return body or tail or fins


func _laid_out() -> void:
	for n in _nodes:
		n.position = _o
		n.scale = Vector2(_s, _s)


# (a menu opens on a sea and a hull, with the sail going up)
func _clock() -> float:
	return t + 5.4


func _now() -> float:
	return fposmod(_clock(), ROUND)


func _live(_delta: float) -> void:
	for m in _mats:
		m.set_shader_parameter("now", _now())


# is this stone lying on the wall now? (the shader's own rule)
func _lies(k: int) -> bool:
	return _lay_turn[k] < 0.0 or (_now() > _lay_turn[k] * LAY + FLIGHT and _now() < LAY + FLIGHT + SHINE + _take_turn[k] * TAKE)


# 0, up from a to b, 1, down from c to e
func _hill(x: float, a: float, b: float, c: float, e: float) -> float:
	return smoothstep(a, b, x) * (1.0 - smoothstep(c, e, x))


func _glint(d: Control, p: Vector2, r: float, how: float) -> void:
	soft_at(d, p, r * 0.9, Color(1.0, 0.92, 0.70, 0.75 * how))
	for k in 2:
		d.draw_set_transform(p, PI * 0.25 + PI * 0.5 * float(k), Vector2(1.0, 0.10))
		d.draw_texture_rect(_soft, Rect2(-Vector2(r, r) * 2.0, Vector2(r, r) * 4.0), false, Color(1.0, 0.96, 0.84, 0.9 * how))
	d.draw_set_transform(Vector2.ZERO)


func _draw_over(d: Control) -> void:
	# the glaze catches the sun: here and there all the time, and in one sweep over the whole of it when it is done
	var done: float = (_now() - LAY - FLIGHT + 0.2) / (SHINE * 0.75)
	for k in 46:
		var u: Vector2 = Vector2(h01(k + 11) * 2.0 - 1.0, h01(k + 71) * 2.0 - 1.0) * Vector2(2.76, 2.88)
		var id: Vector2i = Vector2i(floori(u.x / CELL), floori(u.y / CELL)) - FIRST
		if not _lies(clampi(id.y, 0, UP - 1) * ACROSS + clampi(id.x, 0, ACROSS - 1)):
			continue
		var how: float = 0.0
		how = 0.75 * pow(maxf(sin(t * (0.35 + 0.35 * h01(k + 131)) + float(k) * 1.9), 0.0), 40.0)
		var sweep: float = (u.x - u.y) / 11.4 + 0.5
		how = maxf(how, _hill(done, sweep * 0.8, sweep * 0.8 + 0.07, sweep * 0.8 + 0.09, sweep * 0.8 + 0.2))
		if how > 0.02:
			var cell: Vector2 = (Vector2(floorf(u.x / CELL), floorf(u.y / CELL)) + Vector2(0.5, 0.5)) * CELL + MID
			_glint(d, at(Vector3(cell.x, cell.y, 0.14)), (7.0 + 9.0 * h01(k + 191)) * _s, how)
	# and the sun in it glows
	var glow: float = _hill(_now() - LAY - FLIGHT, 0.0, 1.4, SHINE - 1.3, SHINE)
	if glow > 0.01:
		var sun_at: Vector2 = at(Vector3(SUN_AT.x + MID.x, SUN_AT.y + MID.y, 0.14))
		var beat: float = glow * (0.88 + 0.12 * sin(t * 2.1))
		soft_at(d, sun_at, 215.0 * _s, Color(1.0, 0.72, 0.26, 0.34 * beat))
		soft_at(d, sun_at, 100.0 * _s, Color(1.0, 0.90, 0.58, 0.50 * beat))
	# dust in the sun
	for k in 26:
		var q: Vector2 = Vector2(fposmod(h01(k + 301) + t * 0.006 * (0.5 + h01(k + 331)), 1.0), fposmod(h01(k + 361) + t * 0.004, 1.0))
		var p: Vector2 = _o + Vector2(230.0 + 780.0 * q.x + 14.0 * sin(t * 0.5 + float(k)), 180.0 + 640.0 * q.y) * _s
		var fade: float = sin(PI * q.x) * sin(PI * q.y)
		soft_at(d, p, (2.4 + 3.4 * h01(k + 391)) * _s, Color(1.0, 0.90, 0.66, 0.34 * fade * (0.6 + 0.4 * sin(t * 0.8 + float(k) * 2.0))))


func _paint_top(full: Vector2, _bottom: float) -> void:
	# (the pitch lies over the slab's pale edge: the vine's shade behind it)
	var y: float = 173.0 if mobile else 118.0
	for k in 2:
		cv.draw_texture_rect(_soft, Rect2(full.x * 0.5 - full.x * 0.52, y - 34.0, full.x * 1.04, 68.0), false, Color(0.10, 0.05, 0.02, 0.62))
	title("Mosaic", "Rebuild the picture faster every round", Color(0.98, 0.84, 0.50), Color(0.10, 0.06, 0.02), Color(0.0, 0.0, 0.0, 0.35))
