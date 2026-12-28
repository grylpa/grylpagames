extends "res://scripts/scene_poster.gd"

# WERIS' OPENING POSTER (main.gd menu_backdrop()): A GALLERY WALL SEARCHED WITH A MAGNIFYING GLASS (2026-12-28; the same wall was drawn flat before). The game's own people hang in carved
# gilt, walnut and black frames on green damask; the big one in the middle, under its brass lamp, is WHO IS LOOKED FOR, the name on a plate. The glass goes from face to face, stops at a few, and at
# the right one its frame lights up; then the big portrait gives way to the next. Never the same way twice in a row.
# THE WALL IS A RAY-MARCHED PICTURE with its lamps apart (devtools/scenes/weris.glsl; scripts/scene_poster.gd). The photos are laid over the frames' white insides by multiplying (menu_photos.gdshader),
# so the light and the shadows of the frames lie on them too; in the glass the wall and its photos are drawn once more, larger. MADE UP, NEVER THE BOARD.

const PHOTOS: Shader = preload("res://weris/scripts/menu_photos.gdshader")
const LENS: Shader = preload("res://weris/scripts/menu_lens.gdshader")
const ZOOM: float = 1.75
const GLASS_PIC: Rect2 = Rect2(512.0, 456.0, 308.0, 335.33)          # (make_scene.py prints it)
const GLASS_MADE: Vector3 = Vector3(0.0, 4.6, 0.9)
const GLASS_R: float = 95.0              # its glass, in the picture's units
const CYCLE: float = 7.4
const FOUND: float = 4.55                # when in a search the glass is over the right one, and
const GOES: float = 6.75                 # when it leaves

# WHERE THE PORTRAITS HANG, as in weris.glsl `hung`: x, y, half a photo's width (its height 1.286 of that), kind (+ 4: an oval)
const WALL: Array = [Vector4(0.0, 2.42, 0.90, 0.0), Vector4(-3.16, 7.72, 0.53, 1.0), Vector4(-1.12, 7.88, 0.46, 4.0), Vector4(0.86, 7.66, 0.57, 2.0), Vector4(3.00, 7.84, 0.50, 0.0),
	Vector4(-3.02, 5.66, 0.50, 0.0), Vector4(-1.00, 5.74, 0.57, 2.0), Vector4(1.06, 5.60, 0.50, 5.0), Vector4(3.12, 5.70, 0.55, 1.0), Vector4(-3.06, 3.62, 0.55, 6.0), Vector4(2.98, 3.60, 0.51, 0.0),
	Vector4(-2.88, 1.58, 0.51, 1.0), Vector4(3.08, 1.52, 0.55, 4.0), Vector4(-5.16, 7.60, 0.56, 0.0), Vector4(5.04, 7.70, 0.54, 2.0), Vector4(-5.02, 5.56, 0.50, 5.0), Vector4(5.14, 5.62, 0.50, 4.0),
	Vector4(-5.12, 3.56, 0.54, 2.0), Vector4(5.00, 3.58, 0.55, 1.0), Vector4(-4.96, 1.56, 0.50, 0.0), Vector4(5.12, 1.54, 0.50, 2.0)]
# the faces the glass goes to, one after another: those every screen shows, and none of the lowest row (its handle would hang over the menu's controls)
const SEARCH: Array = [7, 9, 4, 5, 3, 10, 1, 8, 6, 2]

var _people: Array = []
var _tex: Dictionary = {}                # person -> its photo (loaded on threads)
var _came: Dictionary = {}               # person -> how far it has come up on the paper
var _photos: Control = null
var _shine: Control = null
var _shadow: Control = null
var _lens: Control = null                # clips to the glass
var _far: TextureRect = null             # the wall again, in it
var _far_photos: Control = null
var _far_shine: Control = null
var _pane: ColorRect = null
var _rim: Control = null
var _glass: Texture2D = null
var _c: Vector2 = Vector2.ZERO           # the glass's middle on the screen now
var _tilt: float = 0.0
var _there: float = 0.0


func _scene() -> void:
	folder = "weris"
	pic = Vector2(1240.0, 1240.0)
	eye = Vector3(0.0, 4.0, 12.0)
	pitch = 0.0
	focal = 1000.0
	near_by = 6.0
	colors = [Color(1.0, 0.90, 0.72), Color(1.0, 0.76, 0.46), Color(1.0, 0.78, 0.52), Color(1.0, 0.78, 0.52)]
	horizon = 178.0
	foot = 905.0


func _more_setup() -> void:
	var dir: DirAccess = DirAccess.open("res://art/people")
	if dir != null:
		for f in dir.get_files():
			var fn: String = f.trim_suffix(".import")
			if fn.ends_with(".jpg") and not _people.has(fn.get_basename()):
				_people.append(fn.get_basename())
	_people.sort()
	_glass = load("res://weris/art/part_glass.webp")
	_photos = _multiplied(_draw_photos.bind(false))
	_shine = _layer(_draw_found.bind(false), true)
	_shadow = _layer(_draw_shadow, false)
	_lens = Control.new()
	_lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lens.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_lens.draw.connect(func() -> void: _lens.draw_circle(_lens.size * 0.5, _lens.size.x * 0.5, Color.WHITE, true, -1.0, true))
	add_child(_lens)
	_far = TextureRect.new()
	_far.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_far.texture = _pic.texture
	_far.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_far.material = _pic.material
	_lens.add_child(_far)
	_far_photos = _multiplied(_draw_photos.bind(true))
	_far_photos.reparent(_lens, false)
	_far_shine = _layer(_draw_found.bind(true), true)
	_far_shine.reparent(_lens, false)
	_pane = ColorRect.new()
	_pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = LENS
	_pane.material = m
	add_child(_pane)
	_rim = _layer(_draw_rim, false)
	for i in WALL.size():
		_ask(_who(i))


func _multiplied(fn: Callable) -> Control:
	var c: Control = _layer(fn, false)
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = PHOTOS
	c.material = m
	c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return c


# --- who hangs where, and who is looked for ----------------------------------------------------------------------------------------------

func _who(i: int) -> String:
	return _people[posmod(i * 11 + 4, _people.size())] if not _people.is_empty() else ""

# the portrait that search n finds
func _target(n: int) -> int:
	return SEARCH[posmod(n, SEARCH.size())]

func _ask(person: String) -> void:
	var path: String = "res://art/people/%s.jpg" % person
	if not _tex.has(person) and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		ResourceLoader.load_threaded_request(path)

func _photo(person: String) -> Texture2D:
	if _tex.has(person):
		return _tex[person]
	var path: String = "res://art/people/%s.jpg" % person
	if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
		_tex[person] = ResourceLoader.load_threaded_get(path)
		_came[person] = 0.0
		return _tex[person]
	return null


# --- the search ----------------------------------------------------------------------------------------------------------------------------

func _spot_of(i: int) -> Vector2:
	return Vector2(WALL[i].x, WALL[i].y)

# where the glass is on the wall, `u` seconds into search n: from the last one found by way of two other faces, a look at each
func _searching(n: int, u: float) -> Vector2:
	var stops: Array = [_spot_of(_target(n - 1)), _spot_of(_other(n, 0)), _spot_of(_other(n, 1)), _spot_of(_target(n))]
	var sets: Array = [0.0, 1.5, 3.0]              # when it sets off from each
	var p: Vector2 = stops[0]
	for k in 3:
		var q: float = clampf((u - float(sets[k])) / 1.45, 0.0, 1.0)
		if q > 0.0:
			var a: Vector2 = stops[k]
			var b: Vector2 = stops[k + 1]
			var s: float = q * q * q * (q * (q * 6.0 - 15.0) + 10.0)
			# (in an arc, as a hand moves)
			p = a.lerp(b, s) + (b - a).orthogonal() * 0.16 * sin(PI * s) * (1.0 if (n + k) % 2 == 0 else -1.0)
	return p + Vector2(sin(t * 1.3), cos(t * 1.7)) * 0.030

# a face it stops at on the way, none of the two it goes between
func _other(n: int, k: int) -> int:
	var i: int = SEARCH[posmod(n * 3 + 4 + k * 4, SEARCH.size())]
	while i == _target(n) or i == _target(n - 1) or (k == 1 and i == _other(n, 0)):
		i = SEARCH[posmod(SEARCH.find(i) + 1, SEARCH.size())]
	return i

func _found(u: float) -> float:
	return smoothstep(FOUND - 0.1, FOUND + 0.25, u) * (1.0 - smoothstep(GOES - 0.1, GOES + 0.45, u))


func _live(delta: float) -> void:
	if _plate != null:
		_plate.queue_redraw()
	var n: int = floori(t / CYCLE)
	var u: float = t - float(n) * CYCLE
	var all: bool = true
	for i in WALL.size():
		var person: String = _who(i)
		if _photo(person) == null:
			all = false
		else:
			_came[person] = minf(1.0, float(_came[person]) + delta / 0.35)
	_there = move_toward(_there, 1.0 if all else 0.0, delta / 0.4)
	lamp(0, 0.66 + 0.012 * sin(t * 0.9))
	lamp(1, 1.0 + 0.03 * sin(t * 1.7) + 0.55 * _found(u))
	lamp(2, 0.55 + 0.05 * sin(t * 1.1 + 1.0))
	lamp(3, 0.55 + 0.05 * sin(t * 1.3 + 2.0))
	var w: Vector2 = _searching(n, u)
	var before: Vector2 = _searching(n, maxf(u - 0.08, 0.0))
	_tilt = lerpf(_tilt, clampf((w.x - before.x) * 0.55, -0.14, 0.14), 1.0 - exp(-delta * 7.0))
	_c = at(Vector3(w.x, w.y, 0.06))
	var r: float = GLASS_R * _s
	_lens.position = _c - Vector2(r, r)
	_lens.size = Vector2(r, r) * 2.0
	_pane.position = _lens.position
	_pane.size = _lens.size
	_far.position = Vector2(r, r) + (_o - _c) * ZOOM
	_far.size = pic * _s * ZOOM
	for c: Control in [_far_photos, _far_shine]:
		c.set_anchors_preset(Control.PRESET_TOP_LEFT)
		c.position = Vector2.ZERO
		c.size = _lens.size
	for c: Control in [_lens, _pane]:
		c.modulate.a = _there
		c.visible = _there > 0.0
	(_pane.material as ShaderMaterial).set_shader_parameter("there", _there)
	for c: Control in [_photos, _shine, _shadow, _lens, _far_photos, _far_shine, _rim]:
		c.queue_redraw()


# a point of the wall where a layer draws it: on the screen, or enlarged in the glass
func _to(p: Vector3, in_glass: bool) -> Vector2:
	return (at(p) - _c) * ZOOM + _lens.size * 0.5 if in_glass else at(p)

# portrait i's outline, `more` out from the photo's edge: a few points for a square one, many for an oval
func _outline(i: int, more: float, in_glass: bool) -> PackedVector2Array:
	var w: Vector4 = WALL[i]
	var half: Vector2 = w.z * Vector2(1.0, 1.286) + Vector2(more, more)
	var turn: float = 0.0 if i == 0 else -0.009 * sin(float(i) * 2.7)
	var out: PackedVector2Array = PackedVector2Array()
	for q: Vector2 in _around(i):
		var o: Vector2 = (q * half).rotated(turn)
		out.append(_to(Vector3(w.x + o.x, w.y + o.y, 0.02), in_glass))
	return out

func _around(i: int) -> PackedVector2Array:
	if WALL[i].w < 3.5:
		return PackedVector2Array([Vector2(-1.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, -1.0), Vector2(-1.0, -1.0)])
	var out: PackedVector2Array = PackedVector2Array()
	for k in 40:
		out.append(Vector2.from_angle(TAU * float(k) / 40.0))
	return out

func _picture(d: Control, i: int, person: String, how: float, in_glass: bool) -> void:
	var tx: Texture2D = _photo(person)
	if tx == null or how <= 0.0:
		return
	var uvs: PackedVector2Array = PackedVector2Array()
	for q: Vector2 in _around(i):
		uvs.append(Vector2(0.5 + 0.5 * q.x, 0.5 - 0.5 * q.y))
	d.draw_polygon(_outline(i, 0.004, in_glass), PackedColorArray([Color(1.0, 1.0, 1.0, how * float(_came[person]))]), uvs, tx)

func _draw_photos(d: Control, in_glass: bool) -> void:
	var n: int = floori(t / CYCLE)
	var u: float = t - float(n) * CYCLE
	var full: Vector2 = Vector2(MainGlobals.full_screen_size)
	for i in range(1, WALL.size()):
		var mid: Vector2 = _to(Vector3(WALL[i].x, WALL[i].y, 0.0), in_glass)
		var reach: float = unit_at(Vector3(0.0, 4.0, 0.0)) * (ZOOM if in_glass else 1.0) * 0.8
		var room: Rect2 = Rect2(Vector2.ZERO, _lens.size if in_glass else full).grow(reach)
		if room.has_point(mid):
			_picture(d, i, _who(i), 1.0, in_glass)
	# the one looked for: the last one goes, the next one comes
	var turn: float = smoothstep(0.0, 0.75, u)
	_picture(d, 0, _who(_target(n - 1)), 1.0 - turn, in_glass)
	_picture(d, 0, _who(_target(n)), turn, in_glass)


# the right one's frame, lit
func _draw_found(d: Control, in_glass: bool) -> void:
	var n: int = floori(t / CYCLE)
	var u: float = t - float(n) * CYCLE
	var how: float = _found(u) * _there
	if how <= 0.0:
		return
	var k: float = unit_at(Vector3(0.0, 4.0, 0.0)) * (ZOOM if in_glass else 1.0)
	for i: int in [_target(n), 0]:
		var big: float = 1.55 if i == 0 else 1.0
		var beat: float = 0.85 + 0.15 * sin(t * 5.0)
		for lay: Array in [[0.30, 0.34, 0.10], [0.29, 0.20, 0.16], [0.28, 0.09, 0.34], [0.275, 0.030, 0.85]]:
			var pts: PackedVector2Array = _outline(i, float(lay[0]) * big, in_glass)
			pts.append(pts[0])
			d.draw_polyline(pts, Color(0.40, 1.0, 0.42, float(lay[2]) * how * beat), float(lay[1]) * k, true)


# --- the glass ----------------------------------------------------------------------------------------------------------------------------

func _glass_rect() -> Rect2:
	return Rect2((_o + GLASS_PIC.position * _s) - at(GLASS_MADE), GLASS_PIC.size * _s)

func _draw_shadow(d: Control) -> void:
	for k in 5:
		var o: Vector2 = Vector2(9.0 + 2.6 * float(k), 17.0 + 4.0 * float(k)) * _s
		d.draw_set_transform(_c + o, _tilt)
		d.draw_texture_rect(_glass, _glass_rect(), false, Color(0.0, 0.0, 0.0, 0.17 * _there))
	d.draw_set_transform(Vector2.ZERO)

func _draw_rim(d: Control) -> void:
	d.draw_set_transform(_c, _tilt)
	d.draw_texture_rect(_glass, _glass_rect(), false, Color(1.0, 1.0, 1.0, _there))
	d.draw_set_transform(Vector2.ZERO)


# the glass itself lights up over the right one
func _draw_over(d: Control) -> void:
	var how: float = _found(fposmod(t, CYCLE)) * _there * (0.85 + 0.15 * sin(t * 5.0))
	if how > 0.0:
		for lay: Array in [[14.0, 26.0, 0.10], [12.0, 15.0, 0.18], [10.0, 5.0, 0.80]]:
			d.draw_arc(_c, (GLASS_R + float(lay[0])) * _s, 0.0, TAU, 72, Color(0.40, 1.0, 0.42, float(lay[2]) * how), float(lay[1]) * _s, true)

func _draw_under(_d: Control) -> void:
	pass


func _laid_out() -> void:
	if _plate == null:
		_plate = _layer(_draw_plate, false)
		move_child(_plate, _photos.get_index() + 1)

var _plate: Control = null

# the name on the big one's plate
func _draw_plate(d: Control) -> void:
	var n: int = floori(t / CYCLE)
	var u: float = t - float(n) * CYCLE
	var turn: float = smoothstep(0.0, 0.75, u)
	for e: Array in [[_target(n - 1), 1.0 - smoothstep(0.0, 0.5, turn)], [_target(n), smoothstep(0.5, 1.0, turn)]]:
		if float(e[1]) <= 0.0:
			continue
		var named: String = _who(int(e[0])).replace("_", " ").split(" ")[0]
		sign_at(d, Vector3(0.0, 0.768, 0.27), named, 0.205, 0.0, Color(1.0, 0.92, 0.66, 0.55 * float(e[1])))
		sign_at(d, Vector3(0.0, 0.780, 0.27), named, 0.205, 0.0, Color(0.13, 0.06, 0.02, float(e[1])))


# (for devtools/probe_motion.gd) what moves, as boxes: [what, where, half its size, what it may touch]
func solids() -> Array:
	var n: int = floori(t / CYCLE)
	var w: Vector2 = _searching(n, t - float(n) * CYCLE)
	return [["glass", Transform3D(Basis.IDENTITY, Vector3(w.x, w.y, 0.9)), Vector3(0.9, 0.9, 0.05), ""]]


func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Weris", "Find people in a crowd", Color(1.0, 0.88, 0.60), Color(0.06, 0.12, 0.08), Color(1.0, 0.85, 0.5, 0.22))
