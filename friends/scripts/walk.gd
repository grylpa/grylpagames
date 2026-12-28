extends Control

# WHERE FRIENDS IS PLAYED (2026-12-27; the author asked for its play to be "nicer": a small photo grew in the top third of an empty purple evening,
# while the poster promises a walk in the park). The poster's park at dusk, seen by the one who walks: one ray-marched picture
# (devtools/scenes/friends.glsl; `make_scene.py friends`), its lamps apart so that they brighten as someone passes. People come ALONG THE PATH: `foot(q)`
# says where someone stands whose photo is `q` of its full size, `light_at(q)` how much of the lamps falls on them there. Over the path hang paper LANTERNS,
# one for each right answer the level asks for: a spark rises from the photo and lights the next (`light_next`).

const PIC: Vector2 = Vector2(920.0, 1240.0)
const HORIZON: float = 451.6                   # the picture's row where the path ends
const PITCH: float = 0.185                     # the picture's camera (scenes/friends.glsl)
const FOCAL: float = 900.0
const EYE: Vector3 = Vector3(0.0, 1.65, 7.0)
const LAMP_Z: Array = [1.7, -2.7, -7.1]        # the pairs of lamps, near to far
const ROW: int = 10                            # lanterns on one string
const PAPERS: Array = [Color(1.0, 0.90, 0.78), Color(1.0, 0.70, 0.62), Color(1.0, 0.82, 0.70), Color(1.0, 0.62, 0.62), Color(1.0, 1.0, 0.92)]

var far_size: float = 0.30                     # how big a photo is when it comes in sight
var foot_far: float = 540.0                    # where its foot stands then, and when it has reached us
var foot_near: float = 880.0
var strings_at: Array = [232.0, 292.0]         # the strings' ends, on the screen

var _s: float = 1.0
var _o: Vector2 = Vector2.ZERO
var _pic: TextureRect = null
var _mat: ShaderMaterial = null
var _shade: Control = null
var _hang: Control = null
var _over: Control = null                      # the sparks: over the photos
var _soft: GradientTexture2D = null
var _lantern: Texture2D = null
var _t: float = 0.0
var _dim: float = 0.45
var _dim_to: float = 0.45
var _lamps: Vector3 = Vector3.ONE
var _want: int = 0                             # lanterns in all, and how many are lit
var _lit: PackedFloat32Array = PackedFloat32Array()
var _sparks: Array = []                        # {"from", "to" (a lantern's number), "t"}
var _next: int = 0
var people: Array = []                         # [q, x, how solid]: whose shadows lie on the path


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_soft = GradientTexture2D.new()
	_soft.width = 64
	_soft.height = 64
	_soft.fill = GradientTexture2D.FILL_RADIAL
	_soft.fill_from = Vector2(0.5, 0.5)
	_soft.fill_to = Vector2(1.0, 0.5)
	_soft.gradient = Gradient.new()
	_soft.gradient.offsets = PackedFloat32Array([0.0, 0.25, 0.55, 1.0])
	_soft.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.16), Color(1, 1, 1, 0)])
	_lantern = load("res://friends/art/lantern.webp")
	_pic = TextureRect.new()
	_pic.texture = load("res://friends/art/scene_base.webp")
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://friends/scripts/walk.gdshader")
	_mat.set_shader_parameter("light_1", load("res://friends/art/scene_light_1.webp"))
	_pic.material = _mat
	add_child(_pic)
	_shade = _layer(_draw_shade)
	_hang = _layer(_draw_lanterns)
	_over = _layer(_draw_sparks)
	resized.connect(_lay_out)
	_lay_out()


func _layer(fn: Callable) -> Control:
	var c: Control = Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.draw.connect(fn)
	add_child(c)
	return c


# the sparks fly in front of the photos, which the level adds after this
func bring_sparks_up(to: Node) -> void:
	_over.reparent(to, false)


func _lay_out() -> void:
	var full: Vector2 = size
	if full.x < 8.0 or full.y < 8.0:
		return
	var phone: bool = MainGlobals.is_mobile()
	var h: float = float(MainGlobals.screen_size.y)
	_s = maxf(full.x / PIC.x, full.y / PIC.y)
	# the path's end at the same place on the screen whatever its shape, as far as the picture reaches
	var end_at: float = full.y * (0.365 if phone else 0.375)
	_o = Vector2((full.x - PIC.x * _s) * 0.5, clampf(end_at - HORIZON * _s, full.y - PIC.y * _s, 0.0))
	_pic.position = _o
	_pic.size = PIC * _s
	var end_y: float = _o.y + HORIZON * _s
	foot_near = h - (285.0 if phone else 148.0)
	foot_far = lerpf(end_y, foot_near, far_size)
	strings_at = [end_y - 212.0, end_y - 146.0] if phone else [end_y - 122.0, end_y - 84.0]
	for c: Control in [_shade, _hang, _over]:
		c.queue_redraw()


# --- the path --------------------------------------------------------------------------------------------------------------------

# where the path's middle lies (scenes/friends.glsl `way`)
static func _way(z: float) -> float:
	return 0.55 * sin((z - 7.0) * 0.105) * (1.0 - smoothstep(-9.0, 3.0, z))

# how far ahead the ground is that is seen at this height of the screen
func _ahead(y: float) -> float:
	var a: float = atan(((y - _o.y) / _s - PIC.y * 0.5) / FOCAL) + PITCH
	return EYE.y / maxf(tan(a), 0.02)

# where someone stands on the path whose photo is q of its full size
func foot(q: float) -> Vector2:
	var y: float = lerpf(foot_far, foot_near, (q - far_size) / (1.0 - far_size))
	var d: float = _ahead(y)
	return Vector2(size.x * 0.5 + _way(EYE.z - d) * FOCAL / d * _s, y)

# the lamps' light on someone there: 0 .. 1
func light_at(q: float) -> float:
	var z: float = EYE.z - _ahead(foot(q).y)
	var sum: float = 0.0
	for i in 3:
		var d: float = (z - float(LAMP_Z[i])) / 1.5
		sum += exp(-d * d)
	return clampf(sum, 0.0, 1.0)


func dim_to(how: float) -> void:
	_dim_to = how


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	_dim = move_toward(_dim, _dim_to, delta * 1.1)
	_mat.set_shader_parameter("dim", _dim)
	var want: Vector3 = Vector3.ONE * 0.80
	for p: Array in people:
		var z: float = EYE.z - _ahead(foot(clampf(float(p[0]), far_size, 1.0)).y)
		for i in 3:
			var d: float = (z - float(LAMP_Z[i])) / 1.7
			want[i] = maxf(want[i], 0.80 + 0.45 * exp(-d * d) * float(p[2]))
	_lamps = _lamps.lerp(want, 1.0 - exp(-delta * 5.0))
	_mat.set_shader_parameter("lamps", _lamps)
	for i in range(_sparks.size() - 1, -1, -1):
		_sparks[i]["t"] = float(_sparks[i]["t"]) + delta / 0.55
		if float(_sparks[i]["t"]) >= 1.0:
			_lit[int(_sparks[i]["to"])] = 0.001
			_sparks.remove_at(i)
	for i in _lit.size():
		if _lit[i] > 0.0:
			_lit[i] = minf(1.0, _lit[i] + delta / 0.45)
	_shade.queue_redraw()
	_hang.queue_redraw()
	_over.queue_redraw()


# --- the shadows under the photos ----------------------------------------------------------------------------------------------------

func _draw_shade() -> void:
	for p: Array in people:
		var q: float = float(p[0])
		var at: Vector2 = foot(q) + Vector2(float(p[1]), 0.0)
		var w: float = 250.0 * q * (1.0 if MainGlobals.is_mobile() else 0.75)
		_shade.draw_texture_rect(_soft, Rect2(at - Vector2(w, w * 0.17), Vector2(w * 2.0, w * 0.34)), false, Color(0.03, 0.015, 0.05, 0.75 * float(p[2])))


# --- the lanterns --------------------------------------------------------------------------------------------------------------------

func new_level(how_many: int) -> void:
	_want = how_many
	_lit.resize(how_many)
	_lit.fill(0.0)
	_sparks.clear()
	_next = 0


# a right answer: a spark goes up from `from` and lights the next lantern
func light_next(from: Vector2) -> void:
	if _next < _want:
		_sparks.append({"from": from, "to": _next, "t": 0.0})
		_next += 1


# lantern i: where it hangs from, and how it leans just now
func _hook(i: int) -> Vector2:
	var row: int = floori(float(i) / float(ROW))
	var n: int = mini(ROW, _want - row * ROW)
	var u: float = (float(i % ROW) + 0.5) / float(n)
	return _string(row, u)

func _string(row: int, u: float) -> Vector2:
	var wide: float = 262.0 if row == 0 else 214.0
	var sag: float = (34.0 if MainGlobals.is_mobile() else 24.0) * (1.0 if row == 0 else 0.8)
	return Vector2(size.x * 0.5 + (u * 2.0 - 1.0) * wide, float(strings_at[row]) + sag * 4.0 * u * (1.0 - u) + 1.6 * sin(_t * 0.9 + u * 5.0 + float(row) * 2.0))

func _lantern_size(row: int) -> float:
	return (42.0 if MainGlobals.is_mobile() else 32.0) * (1.0 if row == 0 else 0.84)

func _draw_lanterns() -> void:
	if _want <= 0 or _dim < 0.5:
		return
	var show_: float = smoothstep(0.5, 0.9, _dim)
	for row in range(ceili(float(_want) / float(ROW)) - 1, -1, -1):
		var line: PackedVector2Array = PackedVector2Array()
		for k in 33:
			line.append(_string(row, float(k) / 32.0 * 1.10 - 0.05))
		_hang.draw_polyline(line, Color(0.10, 0.06, 0.09, 0.85 * show_), 1.6, true)
	# every glow, then every lantern: a kind of picture at a time is one draw
	for i in _want:
		var on: float = _lit[i]
		if on > 0.0:
			var paper: Color = _paper(i)
			var w: float = _lantern_size(floori(float(i) / float(ROW)))
			var g: float = w * 2.0 * (1.0 + 0.05 * sin(_t * 3.1 + float(i) * 1.7) + 0.35 * sin(minf(on, 1.0) * PI))
			_hang.draw_texture_rect(_soft, Rect2(_hook(i) + Vector2(0, w * 0.5) - Vector2(g, g), Vector2(g, g) * 2.0), false,
				Color(1.0, paper.g * 0.72, paper.b * 0.40, 0.62 * smoothstep(0.0, 1.0, on) * show_))
	var half: Vector2 = Vector2(_lantern.get_width() * 0.5, _lantern.get_height())
	for i in _want:
		var paper: Color = _paper(i)
		var w: float = _lantern_size(floori(float(i) / float(ROW)))
		var spot: Rect2 = Rect2(-w * 0.5, -w * 0.10, w, w)
		_hang.draw_set_transform(_hook(i), 0.07 * sin(_t * 1.25 + float(i) * 0.9), Vector2.ONE)
		if _lit[i] < 1.0:
			_hang.draw_texture_rect_region(_lantern, spot, Rect2(Vector2.ZERO, half), Color(paper.r * 0.80, paper.g * 0.66, paper.b * 0.78, show_))
		if _lit[i] > 0.0:
			_hang.draw_texture_rect_region(_lantern, spot, Rect2(Vector2(half.x, 0.0), half), Color(paper.r, paper.g, paper.b, smoothstep(0.0, 1.0, _lit[i]) * show_))
	_hang.draw_set_transform(Vector2.ZERO)

func _paper(i: int) -> Color:
	return PAPERS[(i * 3 + floori(float(i) / float(ROW))) % PAPERS.size()]


func _draw_sparks() -> void:
	for s: Dictionary in _sparks:
		var to: Vector2 = _hook(int(s["to"])) + Vector2(0.0, _lantern_size(floori(float(int(s["to"])) / float(ROW))) * 0.45)
		var from: Vector2 = s["from"]
		var bend: Vector2 = from.lerp(to, 0.5) + Vector2((from.x - to.x) * 0.15 + 46.0 * signf(from.x - to.x + 0.1), -20.0)
		for k in 7:
			var u: float = clampf(float(s["t"]) - float(k) * 0.035, 0.0, 1.0)
			var e: float = u * (2.0 - u)
			var at: Vector2 = from.lerp(bend, e).lerp(bend.lerp(to, e), e)
			var r: float = (17.0 - 2.0 * float(k)) * (1.0 - 0.25 * e)
			_over.draw_texture_rect(_soft, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(1.0, 0.80 - 0.05 * float(k), 0.42, (0.95 - 0.12 * float(k)) * smoothstep(0.0, 0.08, float(s["t"]))))
