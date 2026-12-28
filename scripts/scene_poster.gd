extends "res://scripts/menu_poster.gd"

# A POSTER WHOSE WORLD IS A RAY-MARCHED PICTURE (2026-12-25, after Mind Palace's palace, which the author loved; devtools/README.md,
# "Ray-marched pictures"). devtools/scenes/<game>.glsl is the world, devtools/make_scene.py makes its pictures: the scene by its sun or
# moon, and every LAMP ALONE, so lamps truly come on and go out here (`lamp(i, how bright)`), their light on all it falls on -- and all
# it costs a phone is one picture. What MOVES is real 3-D (`body`, scripts/scene_body.gd), seen by the picture's own camera, lit by the picture's
# own lamps and gone behind its houses and trees (`_near`: how near each thing stands); a vehicle's headlamps really light the world (`beam`).
# A poster names its scene in `_scene()`. **devtools/probe_motion.gd must pass for every one**: it drives them for minutes and fails a turn that is too
# sharp, a body inside another or inside a tree, a stretch with nothing going on, and action hidden behind the menu's buttons.

const SHADE: Shader = preload("res://scripts/scene_poster.gdshader")
const BODIES: Script = preload("res://scripts/scene_body.gd")
const VEIL: Shader = preload("res://scripts/scene_veil.gdshader")
const NOWHERE: Vector2 = Vector2(-9999.0, -9999.0)

# --- what `_scene()` sets, all as in the scene's file ---
var folder: String = ""
var stem: String = "scene"                      # what its pictures are called (a game with two scenes: Friends' "park")
var pic: Vector2 = Vector2(920.0, 1240.0)       # the picture, in its own units
var eye: Vector3 = Vector3.ZERO
var pitch: float = 0.0
var focal: float = 600.0
var near_by: float = 4.0                        # CAM_NEAR
var colors: Array = []                          # a color a lamp
var water: float = 0.0                          # the picture's own water moves (1: as a pond on a still night); its plane is y 0
var haze: Color = Color(0.5, 0.35, 0.3)         # what far movers fade into
var haze_from: float = 14.0
var haze_far: float = 34.0
var horizon: float = 0.0                        # a row of the picture that must stay in sight, and
var foot: float = 700.0                         # the lowest row that matters: the panel should not cover it

# (for the bodies, as in the scene's file and in devtools/make_plan.py)
var plan: Rect2 = Rect2(-7.0, -9.0, 14.0, 16.0)
var sun: Vector3 = Vector3(0.0, 1.0, 0.0)
var sun_light: Vector3 = Vector3.ONE
var sky_light: Vector3 = Vector3.ONE * 0.3
var fill: Vector3 = Vector3.ZERO                # a soft light on the bodies from where we look (a scene lit from behind leaves them black)
var sun_least: float = 0.0                      # how much of the sun or moon reaches the bodies wherever they are

var bodies: Control = null
var _beams: Array = []
var _pic: TextureRect = null
var _under: Control = null                      # what is drawn on the world, under the movers (pools of light)
var _over: Control = null                       # and over them
var _on: PackedFloat32Array = PackedFloat32Array()
var _s: float = 1.0
var _o: Vector2 = Vector2.ZERO                  # the picture's top left on the screen
var _laid: String = ""
var _veiled: Array = []                         # layers seen only past what stands in the world
var _near: Texture2D = null
var _near_im: Image = null
var _soft: GradientTexture2D = null


func _scene() -> void:
	pass

func _more_setup() -> void:
	pass

func _laid_out() -> void:
	pass

func _live(_delta: float) -> void:
	pass

func _draw_under(_d: Control) -> void:
	pass

func _draw_over(_d: Control) -> void:
	pass


func _setup() -> void:
	_scene()
	_soft = GradientTexture2D.new()
	_soft.width = 64
	_soft.height = 64
	_soft.fill = GradientTexture2D.FILL_RADIAL
	_soft.fill_from = Vector2(0.5, 0.5)
	_soft.fill_to = Vector2(1.0, 0.5)
	_soft.gradient = Gradient.new()
	_soft.gradient.offsets = PackedFloat32Array([0.0, 0.18, 0.45, 1.0])
	_soft.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0)])
	_near = load("res://%s/art/%s_near.webp" % [folder, stem])
	_on.resize(12)
	_on.fill(0.0)
	for i in colors.size():
		_on[i] = 1.0
	_pic = TextureRect.new()
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pic.texture = load("res://%s/art/%s_base.webp" % [folder, stem])
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = SHADE
	for k in ceili(float(colors.size()) / 3.0):
		m.set_shader_parameter("light_%d" % (k + 1), load("res://%s/art/%s_light_%d.webp" % [folder, stem, k + 1]))
	if ResourceLoader.exists("res://%s/art/%s_skin.webp" % [folder, stem]):
		m.set_shader_parameter("skin", load("res://%s/art/%s_skin.webp" % [folder, stem]))
		m.set_shader_parameter("turn_pic", load("res://%s/art/%s_turn.webp" % [folder, stem]))
		m.set_shader_parameter("solid", load("res://%s/art/%s_solid.webp" % [folder, stem]))
		m.set_shader_parameter("plan", Vector4(plan.position.x, plan.position.y, plan.size.x, plan.size.y))
		m.set_shader_parameter("cam", eye)
		m.set_shader_parameter("cam_view", Vector4(sin(pitch), cos(pitch), focal, 0.0))
		m.set_shader_parameter("pic", pic)
		m.set_shader_parameter("fog", Vector2(haze_from, haze_far))
	if water > 0.0:
		m.set_shader_parameter("water", water)
		m.set_shader_parameter("near_pic", _near)
		m.set_shader_parameter("cam", eye)
		m.set_shader_parameter("cam_view", Vector4(sin(pitch), cos(pitch), focal, 0.0))
		m.set_shader_parameter("pic", pic)
	_pic.material = m
	add_child(_pic)
	_under = _layer(_draw_under, true)
	_more_setup()
	_over = _layer(_draw_over, false)


func _layer(fn: Callable, adds_light: bool) -> Control:
	var c: Control = Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	if adds_light:
		var m: CanvasItemMaterial = CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		c.material = m
	c.draw.connect(func() -> void: fn.call(c))
	add_child(c)
	return c


# a layer behind everything that stands in the world (a storm's sky, a bolt); `with` another shader than the plain veil
func veiled(fn: Callable, with: Shader = null) -> Control:
	var c: Control = _layer(fn, false)
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = with if with != null else VEIL
	m.set_shader_parameter("near_pic", _near)
	c.material = m
	_veiled.append(c)
	return c


# lamp i at `how` of its brightness
func lamp(i: int, how: float) -> void:
	_on[i] = how


func _tick(delta: float) -> void:
	var full: Vector2 = Vector2(MainGlobals.full_screen_size)
	var key: String = "%s %s" % [full, scene_bottom]
	if key != _laid:
		_laid = key
		# the whole screen covered; where that leaves the scene too low (a short, wide window), it moves up as far as the horizon allows
		_s = maxf(full.x / pic.x, full.y / pic.y)
		var top: float = 0.0
		var bottom: float = scene_bottom if scene_bottom > 0.0 else full.y * 0.66
		if foot * _s > bottom:
			top = -minf(foot * _s - bottom, maxf(0.0, horizon * _s - (150.0 if mobile else 96.0)))
		top = maxf(top, full.y - pic.y * _s)
		_o = Vector2((full.x - pic.x * _s) * 0.5, top)
		_pic.position = _o
		_pic.size = pic * _s
		for c in _veiled:
			((c as Control).material as ShaderMaterial).set_shader_parameter("where", Vector4(_o.x, _o.y, pic.x * _s, pic.y * _s))
		_laid_out()
	_beams.clear()
	_live(delta)
	var m: ShaderMaterial = _pic.material
	var hues: PackedVector3Array = PackedVector3Array()
	for i in 10:
		hues.append(Vector3.ZERO if i >= colors.size() else Vector3(pow((colors[i] as Color).r, 1.6), pow((colors[i] as Color).g, 1.6), pow((colors[i] as Color).b, 1.6)) * _on[i])
	if bodies != null:
		bodies.tick(hues)
	_light_beams(m)
	for k in 4:
		var cols: Basis = Basis.IDENTITY
		for j in 3:
			var i: int = k * 3 + j
			cols[j] = Vector3.ZERO if i >= colors.size() else Vector3(pow((colors[i] as Color).r, 1.6), pow((colors[i] as Color).g, 1.6), pow((colors[i] as Color).b, 1.6)) * _on[i]
		if k * 3 < colors.size():
			m.set_shader_parameter("hue_%d" % (k + 1), cols)
	_under.queue_redraw()
	_over.queue_redraw()


func _light_beams(m: ShaderMaterial) -> void:
	m.set_shader_parameter("beams", _beams.size())
	if _beams.is_empty():
		return
	var a: PackedVector4Array = PackedVector4Array()
	var b: PackedVector4Array = PackedVector4Array()
	var c: PackedVector4Array = PackedVector4Array()
	for k in 8:
		a.append(_beams[k][0] if k < _beams.size() else Vector4.ZERO)
		b.append(_beams[k][1] if k < _beams.size() else Vector4.ZERO)
		c.append(_beams[k][2] if k < _beams.size() else Vector4.ZERO)
	m.set_shader_parameter("beam_at", a)
	m.set_shader_parameter("beam_way", b)
	m.set_shader_parameter("beam_box", c)


# how far ahead of the camera a point is
func ahead(p: Vector3) -> float:
	var d: Vector3 = p - eye
	return -d.y * sin(pitch) - d.z * cos(pitch)

# a point of the world on the screen
func at(p: Vector3) -> Vector2:
	var d: Vector3 = p - eye
	var z: float = ahead(p)
	if z < 0.2:
		return NOWHERE
	var up: float = d.y * cos(pitch) - d.z * sin(pitch)
	return _o + (pic * 0.5 + Vector2(d.x, -up) * focal / z) * _s

# a world unit's length on the screen there
func unit_at(p: Vector3) -> float:
	return focal / maxf(ahead(p), 0.2) * _s

# is this point behind something of the picture? (for what is drawn over it)
func hidden_at(p: Vector3) -> bool:
	if _near_im == null:
		_near_im = _near.get_image()
		if _near_im.is_compressed():
			_near_im.decompress()
	var u: Vector2 = (at(p) - _o) / (pic * _s) * Vector2(_near_im.get_size())
	if u.x < 0.0 or u.y < 0.0 or u.x >= _near_im.get_width() or u.y >= _near_im.get_height():
		return false
	return _near_im.get_pixel(int(u.x), int(u.y)).r > near_by / maxf(ahead(p), 0.2) * 1.02


func soft_at(d: Control, p: Vector2, r: float, col: Color) -> void:
	d.draw_texture_rect(_soft, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, col)

# a pool of light lying on the ground: r wide, as the ground is seen there
func pool_at(d: Control, p: Vector3, r: float, col: Color) -> void:
	var c: Vector2 = at(p)
	if c == NOWHERE:
		return
	var w: float = r * unit_at(p)
	var h: float = absf(at(p + Vector3(0.0, 0.0, r * 0.5)).y - at(p - Vector3(0.0, 0.0, r * 0.5)).y)
	d.draw_texture_rect(_soft, Rect2(c - Vector2(w, h), Vector2(w, h) * 2.0), false, col)


# words on a sign of the world: centered at p, `high` units tall, turned `yaw` from facing us
func sign_at(d: Control, p: Vector3, text: String, high: float, yaw: float, col: Color, thick: int = 0, edge: Color = Color.BLACK) -> void:
	var font: Font = MainGlobals.get_text_font()
	d.draw_set_transform(at(p), 0.0, Vector2(cos(yaw), 0.96) * unit_at(p) * high / 46.0)
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 64).x
	var o: Vector2 = Vector2(-w * 0.5, 23.0)
	if thick > 0:
		d.draw_string_outline(font, o, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 64, thick, edge)
	d.draw_string(font, o, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 64, col)
	d.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# a vehicle or an animal, in real 3-D (scripts/scene_body.gd): "car", "cab", "truck", "cart", "boat", "sheep", "collie", "wolf"
func new_body(kind: String, tint: Color = Color.WHITE, own: Dictionary = {}) -> RefCounted:
	if bodies == null:
		bodies = BODIES.new()
		bodies.setup(self)
		add_child(bodies)
	return bodies.body(kind, tint, own)


# Its headlamps' real light on the world, this frame: call it for each vehicle in _live(). `strong`: 11 on a dark road, 4 in a lit street
func beam(b: RefCounted, strong: float, reach: float = 6.5) -> void:
	if b.seen <= 0.01 or _beams.size() >= 8:
		return
	var fwd: Vector3 = Vector3(cos(b.yaw), 0.0, -sin(b.yaw))
	var o: Vector3 = b.p + fwd * 0.52 * b.big + Vector3(0.0, 0.24 * b.big, 0.0)
	# the part of the picture it can touch
	var lo: Vector2 = Vector2(9.0, 9.0)
	var hi: Vector2 = Vector2(-9.0, -9.0)
	var side: Vector3 = Vector3(-fwd.z, 0.0, fwd.x)
	for c: Vector2 in [Vector2(-3.2, -1.4), Vector2(-3.2, 1.4), Vector2(0.0, -1.2), Vector2(0.0, 1.2), Vector2(reach * 0.5, reach * 0.52), Vector2(reach * 0.5, -reach * 0.52), Vector2(reach, reach * 0.62), Vector2(reach, -reach * 0.62)]:
		for y in [0.0, 2.6 if c.x > 0.0 else 0.0]:
			var w: Vector3 = b.p + fwd * c.x + side * c.y + Vector3(0.0, y, 0.0)
			if ahead(w) < 0.6:
				w = b.p
			var u: Vector2 = (at(w) - _o) / (pic * _s)
			lo = lo.min(u)
			hi = hi.max(u)
	_beams.append([Vector4(o.x, o.y, o.z, strong * b.seen), Vector4(fwd.x * 0.9945, -0.105, fwd.z * 0.9945, reach), Vector4(lo.x, lo.y, hi.x, hi.y)])


# --- a way along points: [points, lengths], and where one is after `s` units: [point, yaw] ------------------------------------------
static func way(pts: PackedVector2Array) -> Array:
	var run: PackedFloat32Array = PackedFloat32Array([0.0])
	for k in range(1, pts.size()):
		run.append(run[k - 1] + pts[k].distance_to(pts[k - 1]))
	return [pts, run]

# a way through a few corners, rounded
static func rounded(corners: Array, rounds: int = 4) -> Array:
	var pts: PackedVector2Array = PackedVector2Array(corners)
	for _k in rounds:
		var out: PackedVector2Array = PackedVector2Array([pts[0]])
		for i in pts.size() - 1:
			out.append(pts[i].lerp(pts[i + 1], 0.25))
			out.append(pts[i].lerp(pts[i + 1], 0.75))
		out.append(pts[-1])
		pts = out
	return way(pts)

# a way with its bends taken wider, as a driver would: `passes` more, wider
static func eased(w: Array, passes: int) -> Array:
	var full: float = w[1][-1]
	var n: int = int(full / 0.12)
	var pts: PackedVector2Array = PackedVector2Array()
	for k in n + 1:
		pts.append(_spot(w[0], w[1], full * float(k) / float(n)))
	for _k in passes:
		var was: PackedVector2Array = pts.duplicate()
		for k in range(1, n):
			pts[k] = was[k] * 0.5 + (was[k - 1] + was[k + 1]) * 0.25
	return way(pts)


# how far something has come after `u` seconds at `v`, that stops at `s0` for `wait` seconds, slowing and starting over `d`
static func with_stop(u: float, v: float, s0: float, d: float, wait: float) -> float:
	var ta: float = (s0 - d) / v
	var td: float = 2.0 * d / v
	if u < ta:
		return v * u
	if u < ta + td:
		var q: float = (u - ta) / td
		return s0 - d + d * (2.0 * q - q * q)
	if u < ta + td + wait:
		return s0
	if u < ta + 2.0 * td + wait:
		var q: float = (u - ta - td - wait) / td
		return s0 + d * q * q
	return s0 + d + v * (u - ta - 2.0 * td - wait)

# how far along a way it comes nearest to p
static func length_to(w: Array, p: Vector2) -> float:
	var best: float = INF
	var out: float = 0.0
	for k in (w[0] as PackedVector2Array).size():
		var far_off: float = (w[0][k] as Vector2).distance_to(p)
		if far_off < best:
			best = far_off
			out = w[1][k]
	return out

static func along(w: Array, s: float) -> Array:
	var pts: PackedVector2Array = w[0]
	var run: PackedFloat32Array = w[1]
	var a: Vector2 = _spot(pts, run, s - 0.16)
	var b: Vector2 = _spot(pts, run, s + 0.16)
	var c: Vector2 = _spot(pts, run, s)
	return [Vector3(c.x, 0.0, c.y), atan2(-(b.y - a.y), b.x - a.x)]

static func _spot(pts: PackedVector2Array, run: PackedFloat32Array, s: float) -> Vector2:
	if s <= 0.0:
		return pts[0] + (pts[0] - pts[1]).normalized() * -s
	var n: int = pts.size()
	if s >= run[n - 1]:
		return pts[n - 1] + (pts[n - 1] - pts[n - 2]).normalized() * (s - run[n - 1])
	var k: int = clampi(run.bsearch(s), 1, n - 1)
	return pts[k - 1].lerp(pts[k], (s - run[k - 1]) / maxf(run[k] - run[k - 1], 0.0001))
