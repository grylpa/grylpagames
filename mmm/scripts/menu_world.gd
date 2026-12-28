extends "res://scripts/menu_poster.gd"

# MIND PALACE'S OPENING POSTER (main.gd menu_backdrop()): A PALACE OF THE MIND afloat in the night (2026-12-25; the last one, plain
# boxes and cones, was "a bit boring"). Six open rooms, each keeping one thing in its own color, a great tower with a stair winding
# up it, bridges to a domed pavilion and a turret on rocks of their own, a waterfall over the rim, crystals under it, stepping
# stones coming down toward you, a sea of clouds below and a big moon behind.
# THE PALACE IS A RAY-MARCHED PICTURE (devtools/palace.gdshader, make_raymarch.gd, make_palace.py; devtools/README.md says how) in FIVE
# LAYERS: the moonlit scene, and four that hold the light of eleven lamps, each apart. palace.gdshader adds them up, so a room truly
# lights up and goes dark, its color falling on the balcony, the terrace, the trees -- rooms remembered and forgotten -- and all it
# costs a phone is one picture. Flags, drifting lights, clouds and stars are 2-D. Made up, never the board.

const SKY: Shader = preload("res://mmm/scripts/poster_sky.gdshader")
const HAZE: Shader = preload("res://mmm/scripts/poster_haze.gdshader")
const PALACE: Shader = preload("res://mmm/scripts/palace.gdshader")
const CLOUDS: Shader = preload("res://mmm/scripts/clouds.gdshader")
const BASE: Texture2D = preload("res://mmm/art/palace_base.webp")
const LIGHTS: Array = [preload("res://mmm/art/palace_light_1.webp"), preload("res://mmm/art/palace_light_2.webp"),
	preload("res://mmm/art/palace_light_3.webp"), preload("res://mmm/art/palace_light_4.webp")]
const CLOUD_PIC: Texture2D = preload("res://mmm/art/clouds.webp")
const MOON: Texture2D = preload("res://mmm/art/moon.webp")
# where the picture lies round the palace's center line, in its own units (devtools/palace.gdshader crop)
const PIC: Rect2 = Rect2(-340.0, -330.0, 680.0, 790.0)
# the camera it was made with, for what is drawn over it
const EYE: Vector3 = Vector3(0.4, 2.4, 10.8)
const AIM: Vector3 = Vector3(0.0, 1.5, 0.0)
const COLORS: Array = [Color(0.95, 0.30, 0.30), Color(1.0, 0.72, 0.36), Color(0.36, 0.60, 1.0), Color(0.35, 0.92, 0.45), Color(0.80, 0.42, 1.0),
	Color(1.0, 0.55, 0.20), Color(0.30, 0.90, 0.92), Color(1.0, 0.82, 0.32), Color(1.0, 0.90, 0.70), Color(0.95, 0.45, 0.75)]
# each flag: the top of its spike, its color
const FLAGS: Array = [[Vector3(0.0, 6.19, -0.30), 0], [Vector3(-1.62, 4.16, 0.42), 6], [Vector3(1.62, 4.16, 0.42), 7], [Vector3(-1.02, 4.80, -0.86), 3],
	[Vector3(1.02, 4.80, -0.86), 4], [Vector3(3.75, 2.43, -0.10), 5]]
# where the drifting lights rise from: the rooms, the towers, the pavilion
const HEARTHS: Array = [Vector3(-0.84, 0.6, 0.7), Vector3(0.0, 0.6, 0.9), Vector3(0.84, 0.6, 0.7), Vector3(-0.84, 1.5, 0.7), Vector3(0.0, 1.5, 0.7),
	Vector3(0.84, 1.5, 0.7), Vector3(-1.62, 2.6, 0.5), Vector3(1.62, 2.6, 0.5), Vector3(0.0, 4.2, 0.0), Vector3(-3.8, 1.1, 0.5)]

var _sky: ColorRect = null
var _haze: SubViewport = null
var _haze_rect: ColorRect = null
var _stars: MultiMeshInstance2D = null
var _behind: Control = null
var _moon: Control = null
var _far: ColorRect = null
var _near: ColorRect = null
var _palace: TextureRect = null
var _over: Control = null
var _c: Vector2 = Vector2.ZERO         # the palace's center on the screen
var _s: float = 1.0                    # how big its picture is drawn
var _for: String = ""
var _soft: GradientTexture2D = null


func _setup() -> void:
	_soft = GradientTexture2D.new()
	_soft.width = 64
	_soft.height = 64
	_soft.fill = GradientTexture2D.FILL_RADIAL
	_soft.fill_from = Vector2(0.5, 0.5)
	_soft.fill_to = Vector2(1.0, 0.5)
	_soft.gradient = Gradient.new()
	_soft.gradient.offsets = PackedFloat32Array([0.0, 0.18, 0.45, 1.0])
	_soft.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0)])
	_sky = ColorRect.new()
	_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = SKY
	# the clouds, on a small canvas of their own
	_haze = SubViewport.new()
	_haze.disable_3d = true
	_haze.size = Vector2i(170, 300)
	_haze.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_haze_rect = ColorRect.new()
	var hm: ShaderMaterial = ShaderMaterial.new()
	hm.shader = HAZE
	_haze_rect.material = hm
	_haze.add_child(_haze_rect)
	add_child(_haze)
	m.set_shader_parameter("haze", _haze.get_texture())
	_sky.material = m
	add_child(_sky)
	_stars = sprinkle(_star_list())
	_behind = _layer(_draw_behind)
	_moon = cached_layer(func(d: Control) -> void: _draw_moon(d))
	_far = _cloud(Color(0.50, 0.46, 0.74, 0.75), 0.52)
	_palace = TextureRect.new()
	_palace.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_palace.texture = BASE
	_palace.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var pm: ShaderMaterial = ShaderMaterial.new()
	pm.shader = PALACE
	for k in 4:
		pm.set_shader_parameter("light_%d" % (k + 1), LIGHTS[k])
	_palace.material = pm
	add_child(_palace)
	_over = _layer(_draw_over)
	_near = _cloud(Color(0.80, 0.78, 0.98, 0.94), 0.66)


func _shown_changed(shown: bool) -> void:
	super._shown_changed(shown)
	if _haze != null:
		_haze.render_target_update_mode = SubViewport.UPDATE_ALWAYS if shown else SubViewport.UPDATE_DISABLED


func _layer(fn: Callable) -> Control:
	var c: Control = Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.draw.connect(func() -> void: fn.call(c))
	add_child(c)
	return c


func _cloud(shade: Color, wide: float) -> ColorRect:
	var r: ColorRect = ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = CLOUDS
	m.set_shader_parameter("pic", CLOUD_PIC)
	m.set_shader_parameter("shade", shade)
	m.set_shader_parameter("wide", wide)
	r.material = m
	add_child(r)
	return r


# a point of the scene on the screen
func _at(p: Vector3) -> Vector2:
	var f: Vector3 = (AIM - EYE).normalized()
	var r: Vector3 = f.cross(Vector3.UP).normalized()
	var u: Vector3 = r.cross(f)
	var d: Vector3 = p - EYE
	var k: float = 340.0 / tan(deg_to_rad(25.0)) / d.dot(f)
	return _c + Vector2(d.dot(r), -d.dot(u)) * k * _s


func _tick(_delta: float) -> void:
	var full: Vector2 = Vector2(MainGlobals.full_screen_size)
	var key: String = "%s %s" % [full, scene_bottom]
	if key != _for:
		_for = key
		_lay_out(full)
	var pm: ShaderMaterial = _palace.material
	pm.set_shader_parameter("t", fmod(t, 600.0))
	pm.set_shader_parameter("on_a", Vector3(_lit(0), 0.86 + 0.14 * _flicker(), _lit(2)))
	pm.set_shader_parameter("on_b", Vector3(_lit(3), _lit(4), _lit(5)))
	pm.set_shader_parameter("on_c", Vector3(_lit(6), _lit(7), 0.80 + 0.20 * sin(t * 0.9)))
	pm.set_shader_parameter("on_d", Vector2(_lit(9), 0.72 + 0.28 * sin(t * 1.15)))
	(_far.material as ShaderMaterial).set_shader_parameter("at", fmod(t * 0.0045, 1.0))
	(_near.material as ShaderMaterial).set_shader_parameter("at", fmod(t * 0.0095 + 0.37, 1.0))
	(_far.material as ShaderMaterial).set_shader_parameter("t", t)
	(_near.material as ShaderMaterial).set_shader_parameter("t", t + 9.0)
	_behind.queue_redraw()
	_over.queue_redraw()


func _lay_out(full: Vector2) -> void:
	var bottom: float = scene_bottom if scene_bottom > 0.0 else full.y * 0.62
	var top: float = 196.0 if mobile else 128.0
	# as big as the space between the pitch and the controls allows: the palace itself (its spire to the rock's middle) must fit
	_s = clampf((bottom - top) / 560.0, 0.62, 1.12)
	_c = Vector2(full.x * 0.5, top + 330.0 * _s)
	_palace.position = _c + PIC.position * _s
	_palace.size = PIC.size * _s
	_sky.position = Vector2.ZERO
	_sky.size = full
	# (a pixel for every three units, about a fifth of a phone's own each way)
	_haze.size = Vector2i(ceili(full.x / 3.0), ceili(full.y / 3.0))
	_haze_rect.size = Vector2(_haze.size)
	(_haze_rect.material as ShaderMaterial).set_shader_parameter("full", full)
	var sea: float = _c.y + 205.0 * _s
	_far.position = Vector2(0.0, sea - 60.0 * _s)
	_far.size = Vector2(full.x, maxf(230.0, full.y - sea + 60.0 * _s))
	_near.position = Vector2(0.0, sea + 40.0 * _s)
	_near.size = Vector2(full.x, maxf(240.0, full.y - sea - 40.0 * _s))
	sprinkle_set(_stars, _star_list())
	_moon.queue_redraw()


# EACH ROOM ON ITS OWN: remembered and forgotten by turns, easing over half a second (the author: never all off at once)
func _lit(k: int) -> float:
	var period: float = 2.6 + 2.8 * h01(k + 300)
	var tk: float = t + h01(k + 400) * period
	var seg: int = int(floor(tk / period))
	var now_on: float = 1.0 if h01(k * 97 + seg) > 0.34 else 0.05
	var was_on: float = 1.0 if h01(k * 97 + seg - 1) > 0.34 else 0.05
	return lerpf(was_on, now_on, smoothstep(0.0, 0.55, fmod(tk, period)))


func _flicker() -> float:
	return 0.5 + 0.25 * sin(t * 7.3) + 0.25 * sin(t * 11.9 + 1.0)


# --- the sky ------------------------------------------------------------------------------------------------------------------

# the faint stars: [center, radius, color, speed, phase, a0, a1] for `sprinkle`
func _star_list() -> Array:
	var full: Vector2 = Vector2(MainGlobals.full_screen_size)
	var out: Array = []
	for k in 110:
		var sp: Vector2 = Vector2(h01(k * 5 + 1) * full.x, h01(k * 5 + 2) * full.y * 0.70)
		out.append([sp, 0.8 + 1.3 * h01(k * 5 + 3), Color(0.92, 0.90, 1.0), 0.25 + 0.5 * h01(k + 9), float(k) * 1.7, 0.30, 0.45 * h01(k * 5 + 4)])
	return out


# a few bright stars that flare now and then, and every nine seconds or so a shooting star
func _draw_behind(d: Control) -> void:
	var full: Vector2 = Vector2(MainGlobals.full_screen_size)
	for k in 9:
		var bp: Vector2 = Vector2(h01(k * 7 + 500) * full.x, (0.04 + 0.42 * h01(k * 7 + 501)) * full.y)
		var per: float = 2.5 + 3.5 * h01(k + 502)
		var flare: float = pow(maxf(0.0, sin(fmod(t + h01(k + 503) * per, per) / per * PI)), 6.0)
		var hue: Color = Color(0.85, 0.90, 1.0).lerp(Color(1.0, 0.92, 0.78), h01(k + 504))
		_glow(d, bp, 9.0 + 12.0 * flare, Color(hue, 0.35 + 0.5 * flare))
		var ray: float = 4.0 + 14.0 * flare
		d.draw_line(bp - Vector2(ray, 0.0), bp + Vector2(ray, 0.0), Color(hue, 0.12 + 0.5 * flare), 1.1, true)
		d.draw_line(bp - Vector2(0.0, ray), bp + Vector2(0.0, ray), Color(hue, 0.12 + 0.5 * flare), 1.1, true)
	var u: float = fmod(t + 5.0, 9.0) / 0.9
	if u < 1.0:
		var n: int = int((t + 5.0) / 9.0)
		var from: Vector2 = Vector2(full.x * (0.10 + 0.55 * h01(n + 70)), full.y * (0.16 + 0.12 * h01(n + 71)))
		var way: Vector2 = Vector2(0.88, 0.47)
		var head: Vector2 = from + way * 260.0 * u
		var a: float = sin(u * PI)
		for k in 8:
			var q: float = float(k) / 8.0
			d.draw_line(head - way * 90.0 * a * q, head - way * 90.0 * a * (q + 0.125), Color(0.90, 0.94, 1.0, 0.8 * a * (1.0 - q) * (1.0 - q)), 2.2 * (1.0 - q) + 0.4, true)
		_glow(d, head, 7.0, Color(1.0, 1.0, 1.0, 0.9 * a))


func _draw_moon(d: Control) -> void:
	var at: Vector2 = _c + Vector2(196.0, -205.0) * _s
	var r: float = 62.0 * _s
	_glow(d, at, r * 4.6, Color(0.55, 0.50, 0.95, 0.42))
	_glow(d, at, r * 2.5, Color(0.88, 0.86, 1.0, 0.42))
	d.draw_texture_rect(MOON, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(1.0, 0.98, 1.0))
	# the night is a little lighter behind the palace, so its towers stand out
	d.draw_texture_rect(_soft, Rect2(_c + Vector2(-430.0, -330.0) * _s, Vector2(860.0, 760.0) * _s), false, Color(0.42, 0.28, 0.85, 0.30))


func _glow(d: Control, at: Vector2, r: float, col: Color) -> void:
	d.draw_texture_rect(_soft, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, col)


# --- over the palace: the flags, and small lights rising from the rooms ----------------------------------------------------------

func _draw_over(d: Control) -> void:
	for k in FLAGS.size():
		_flag(d, _at(FLAGS[k][0]), COLORS[int(FLAGS[k][1])], float(k) * 1.7, 0.80 if k in [3, 4] else 1.0)
	for k in 14:
		var i: int = k % HEARTHS.size()
		var life: float = 7.0 + 5.0 * h01(k + 610)
		var u: float = fmod(t / life + h01(k + 620), 1.0)
		var from: Vector2 = _at(HEARTHS[i])
		var side: float = signf(HEARTHS[i].x + 0.01)
		var p: Vector2 = from + Vector2(side * 70.0 * u * u + 13.0 * sin(t * 0.8 + float(k) * 2.0) * u, -250.0 * u) * _s
		var a: float = smoothstep(0.0, 0.10, u) * (1.0 - smoothstep(0.55, 1.0, u)) * (0.8 + 0.2 * sin(t * 2.7 + float(k)))
		var col: Color = COLORS[i]
		_glow(d, p, 17.0 * _s, Color(col, 0.60 * a))
		_glow(d, p, 5.5 * _s, Color(col.lerp(Color.WHITE, 0.75), a))


# a pennant of cloth: long, tapering, a wave running out along it and growing toward the tip, shaded by its folds
func _flag(d: Control, top: Vector2, col: Color, phase: float, big: float) -> void:
	var L: float = 40.0 * _s * big
	var up: PackedVector2Array = PackedVector2Array()
	var dn: PackedVector2Array = PackedVector2Array()
	var cols: PackedColorArray = PackedColorArray()
	for k in 13:
		var u: float = float(k) / 12.0
		var w: float = u * 7.0 - t * 4.6 - phase
		var mid: Vector2 = top + Vector2(L * u * (0.97 + 0.03 * cos(w)), (5.5 + 3.2 * u * sin(w) + 3.5 * u * u) * _s * big)
		var half: float = 5.8 * _s * big * (1.0 - 0.92 * u)
		up.append(mid - Vector2(0.0, half))
		dn.append(mid + Vector2(0.0, half))
		var l: float = 0.62 + 0.38 * cos(w + 0.6) * (0.3 + 0.7 * u) + 0.12
		cols.append(Color(col.r * l, col.g * l, col.b * l))
	for k in 12:
		d.draw_primitive(PackedVector2Array([up[k], up[k + 1], dn[k + 1], dn[k]]), PackedColorArray([cols[k], cols[k + 1], cols[k + 1], cols[k]]), PackedVector2Array())


func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Mind Palace", "Explore and remember the room colors", Color(0.90, 0.84, 1.0), Color(0.10, 0.06, 0.20),
		Color(0.60, 0.45, 1.0, 0.30))
