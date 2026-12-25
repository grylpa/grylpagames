extends Node2D

# AN EXPLOSION ON A BOARD, SEEN FROM ABOVE (2026-12-25; the thing that blew up used to swell to three times its size and fade). Load
# by path and call `at(who, kind, tint)`: `who` is what blew up -- the blast lies in its parent, at its place, and outlives it.
#   BOMB   a fireball cooling to soot and smoke, a flash that lights the ground, a shock ring, glowing sparks, bits of iron
#          casing thrown out turning (they land and lie a moment), a scorch left on the floor
#   CRASH  two metal things meeting: a smaller fire, more sparks, paint-colored splinters and glass
#   PUFF   a creature gone: a burst of dust in its color with stars flying out -- a knock, not a death
#   WOOL   a sheep caught (Wolves): a small white puff, tufts of wool in the air
# A game calls `hit(actor, kind, tint, seconds, done)`: the blast, the actor gone under its flash, `done` after `seconds`.
# The fire and the dust are FILMS (devtools/make_blast.py: billows in 3-D, 36 frames, one quad a frame, two of them mixed so it
# runs smoothly); the rest is a few dozen shapes for one second. Its light ADDS (premultiplied: a color above its alpha).

enum {BOMB, CRASH, PUFF, WOOL}

const FIRE_PIC: Texture2D = preload("res://art/actors/blast_fire.png")
const PUFF_PIC: Texture2D = preload("res://art/actors/blast_puff.png")
const FILM: Shader = preload("res://scripts/blast.gdshader")
const LIFE: Array = [1.75, 1.35, 1.05, 1.0]           # seconds
const REACH: Array = [74.0, 46.0, 40.0, 27.0]          # half the film's side, in the board's units (a cell is 40)

var _kind: int = BOMB
var _tint: Color = Color.WHITE
var _t: float = 0.0
var _bits: Array = []              # [way, how far, size, turn, spin, color, form, how high]
var _sparks: Array = []            # [way, how far, length, when it dies]
var _film: Sprite2D = null
var _light: Node2D = null
var _over: Node2D = null
static var _soft: GradientTexture2D = null


static func at(who: Node2D, kind: int, tint: Color = Color.WHITE, big: float = 1.0) -> Node2D:
	# two that meet blow up together: one blast, not two on top of each other
	for other: Node in who.get_parent().get_children():
		if other.has_meta("blast") and not other.is_queued_for_deletion() and float(other.get("_t")) < 0.1 \
				and (other as Node2D).position.distance_to(who.position) < 30.0:
			return other
	var b: Node2D = (load("res://scripts/blast.gd") as GDScript).new()
	b.set("_kind", kind)
	b.set("_tint", tint)
	b.set_meta("blast", true)
	b.position = who.position
	b.scale = Vector2.ONE * big
	who.get_parent().add_child(b)
	return b


# What a game calls when one of its actors is hit.
static func hit(who: Node2D, kind: int, tint: Color, seconds: float, done: Callable) -> void:
	at(who, kind, tint)
	var tw: Tween = MainGlobals.make_tween().bind_node(who)
	tw.tween_property(who, "modulate:a", 0.0, 0.14)
	tw.tween_interval(maxf(0.0, seconds - 0.14))
	tw.tween_callback(done)


func _ready() -> void:
	z_index = 60
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	if _soft == null:
		_soft = GradientTexture2D.new()
		_soft.width = 128
		_soft.height = 128
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.gradient = Gradient.new()
		_soft.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0.10), Color(1, 1, 1, 0)])
		_soft.gradient.offsets = PackedFloat32Array([0.0, 0.30, 0.65, 1.0])
	_light = Node2D.new()
	var add: CanvasItemMaterial = CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_light.material = add
	_light.draw.connect(_draw_light)
	add_child(_light)
	_film = Sprite2D.new()
	_film.texture = PUFF_PIC if _kind >= PUFF else FIRE_PIC
	_film.region_enabled = true
	_film.region_rect = Rect2(0, 0, 160, 160)
	_film.scale = Vector2.ONE * float(REACH[_kind]) / 80.0
	# turned a little each time, never so far that its light comes from another side
	_film.rotation = rng.randf_range(-0.45, 0.45)
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = FILM
	m.set_shader_parameter("tint", _tint.lerp(Color.WHITE, 0.45) if _kind >= PUFF else Color.WHITE)
	_film.material = m
	add_child(_film)
	_over = Node2D.new()
	_over.draw.connect(_draw_over)
	add_child(_over)
	var r: float = REACH[_kind]
	for k in [26, 34, 0, 0][_kind]:
		_sparks.append([Vector2.from_angle(rng.randf() * TAU), r * rng.randf_range(0.7, 1.75), rng.randf_range(5.0, 13.0), rng.randf_range(0.25, 0.80)])
	for k in [11, 12, 9, 10][_kind]:
		var way: Vector2 = Vector2.from_angle(TAU * (float(k) + rng.randf_range(-0.35, 0.35)) / float([11, 12, 9, 10][_kind]))
		var col: Color = Color(0.17, 0.17, 0.19).lerp(Color(0.34, 0.33, 0.35), rng.randf())
		if _kind == CRASH:
			col = _tint.darkened(rng.randf_range(0.0, 0.35)) if k % 3 != 0 else Color(0.80, 0.90, 0.95, 0.85)
		elif _kind == PUFF:
			col = Color(1.0, 0.86, 0.34).lerp(_tint.lightened(0.5), 0.35 if k % 2 == 0 else 0.0)
		elif _kind == WOOL:
			col = Color(0.97, 0.95, 0.90)
		_bits.append([way, r * rng.randf_range(0.65, 1.30), rng.randf_range(2.4, 5.2) * (1.0 if _kind != PUFF else 1.15) * (1.0 if _kind != WOOL else 0.62), rng.randf() * TAU, rng.randf_range(-13.0, 13.0), col, rng.randi() % 3, rng.randf_range(8.0, 22.0)])
	_process(0.0)


func _process(delta: float) -> void:
	_t += minf(delta, 0.05)
	var u: float = _t / float(LIFE[_kind])
	if u >= 1.0:
		queue_free()
		return
	(_film.material as ShaderMaterial).set_shader_parameter("at", u * 35.0)
	queue_redraw()
	_light.queue_redraw()
	_over.queue_redraw()


# Thrown out fast, stopped by the air.
func _out(t: float) -> float:
	return (1.0 - exp(-5.5 * t)) / (1.0 - exp(-5.5))


# --- on the ground: the scorch, the shadows of what flies, the ring of the shock --------------------------------------------

func _draw() -> void:
	var r: float = REACH[_kind]
	var u: float = _t / float(LIFE[_kind])
	if _kind < PUFF:
		var burnt: float = smoothstep(0.02, 0.12, _t) * (1.0 - smoothstep(0.72, 1.0, u))
		for k in 7:
			var c: Vector2 = Vector2.from_angle(float(k) * 2.4) * r * 0.20 * float(k % 3)
			_blob(self, c, r * (0.62 - 0.05 * float(k)), Color(0.05, 0.035, 0.03, 0.30 * burnt))
	else:
		_blob(self, Vector2(3, 5), r * (0.35 + 0.5 * _out(u)), Color(0, 0, 0, 0.32 * (1.0 - smoothstep(0.35, 0.8, u))))
	var ring: float = _t / 0.38
	if ring < 1.0 and _kind != WOOL:
		var rr: float = r * (0.25 + 1.45 * (1.0 - pow(1.0 - ring, 2.2)))
		var a: float = pow(1.0 - ring, 1.4)
		var w: Color = Color(1.0, 0.93, 0.80) if _kind < PUFF else _tint.lightened(0.7)
		draw_arc(Vector2.ZERO, rr, 0.0, TAU, 56, Color(w, 0.55 * a), 1.5 + 5.0 * a, true)
		draw_arc(Vector2.ZERO, rr * 0.93, 0.0, TAU, 56, Color(w, 0.18 * a), 2.0 + 14.0 * a, true)
	for b: Array in _bits:
		var h: float = _height(b)
		var p: Vector2 = _place(b) + Vector2(0.7, 1.0) * (1.5 + h * 0.6)
		_blob(self, p, float(b[2]) * 1.5, Color(0, 0, 0, 0.42 * _shown(b)))


func _blob(ci: Node2D, c: Vector2, r: float, col: Color) -> void:
	ci.draw_texture_rect(_soft, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, col)


# --- the light it throws -------------------------------------------------------------------------------------------------------

func _draw_light() -> void:
	if _kind >= PUFF:
		return
	var r: float = REACH[_kind]
	var lit: float = exp(-_t * 5.0) * smoothstep(0.0, 0.03, _t)
	_blob(_light, Vector2.ZERO, r * 2.5, Color(1.0, 0.52, 0.18) * Color(1, 1, 1, 0.85 * lit))
	_blob(_light, Vector2.ZERO, r * 1.3, Color(1.0, 0.86, 0.58, 0.95 * exp(-_t * 13.0)))


# --- over the fire: the sparks and what flies -----------------------------------------------------------------------------------

func _place(b: Array) -> Vector2:
	return (b[0] as Vector2) * float(b[1]) * _out(minf(1.0, _t / 0.75))


func _height(b: Array) -> float:
	var f: float = _t / 0.62
	return float(b[7]) * maxf(0.0, 4.0 * f * (1.0 - f)) + (0.0 if f < 1.0 else 3.0 * absf(sin((f - 1.0) * 7.0)) * exp(-(f - 1.0) * 5.0))


func _shown(_b: Array) -> float:
	return smoothstep(0.0, 0.05, _t) * (1.0 - smoothstep(0.70, 0.98, _t / float(LIFE[_kind])))


func _draw_over() -> void:
	for s: Array in _sparks:
		var die: float = s[3]
		if _t < die:
			var f: float = _out(_t / die)
			var g: float = _out(maxf(0.0, _t - 0.035) / die)
			var way: Vector2 = s[0]
			var a: float = 1.0 - pow(_t / die, 2.0)
			var head: Vector2 = way * float(s[1]) * f
			var tail: Vector2 = way * minf(float(s[1]) * g, float(s[1]) * f - 1.0)
			var hot: Color = Color(1.0, 0.95, 0.72).lerp(Color(1.0, 0.45, 0.10), _t / die)
			_over.draw_line(tail, head, Color(hot, 0.35 * a), 3.6, true)
			_over.draw_line(tail.lerp(head, 0.4), head, Color(hot, a), 1.7, true)
	for b: Array in _bits:
		var h: float = _height(b)
		var spin: float = float(b[3]) + float(b[4]) * _out(minf(1.0, _t / 0.75)) * 0.7
		var k: float = float(b[2]) * (1.0 + h * 0.022)
		var a2: float = _shown(b)
		var col: Color = b[5]
		_over.draw_set_transform(_place(b) + Vector2(-0.25, -0.5) * h, spin, Vector2.ONE)
		var pts: PackedVector2Array = PackedVector2Array()
		if _kind == PUFF:
			for j in 10:
				pts.append(Vector2.from_angle(TAU * float(j) / 10.0) * k * (1.35 if j % 2 == 0 else 0.60))
		elif _kind == WOOL:                                # a tuft: three curls together
			for j in 15:
				pts.append(Vector2.from_angle(TAU * float(j) / 15.0) * k * (1.0 + 0.32 * absf(sin(float(j) * PI / 5.0))))
		else:
			var form: int = b[6]
			pts = PackedVector2Array([Vector2(-1.2, -0.6), Vector2(0.2, -1.0), Vector2(1.3, -0.1), Vector2(0.5, 0.9), Vector2(-0.9, 0.6)]) if form == 0 \
				else (PackedVector2Array([Vector2(-1.4, -0.3), Vector2(1.2, -0.7), Vector2(0.9, 0.5)]) if form == 1 else PackedVector2Array([Vector2(-1.0, -0.9), Vector2(0.9, -0.6), Vector2(0.7, 0.8), Vector2(-0.8, 0.6)]))
			for j in pts.size():
				pts[j] *= k
		# lit from the upper left whichever way it is turned: each corner by where it lies
		var toward: Vector2 = Vector2(-0.56, -0.83).rotated(-spin)
		var cols: PackedColorArray = PackedColorArray()
		for p: Vector2 in pts:
			var l: float = 0.80 + 0.55 * p.dot(toward) / k
			cols.append(Color(col.r * l, col.g * l, col.b * l, col.a * a2))
		_over.draw_polygon(pts, cols)
		if _kind == BOMB and _t < 0.5:                     # iron thrown out of a fire still glows
			_over.draw_polygon(pts, _all(Color(1.0, 0.42, 0.08, 0.75 * (1.0 - _t / 0.5)), pts.size()))
	_over.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _all(c: Color, n: int) -> PackedColorArray:
	var out: PackedColorArray = PackedColorArray()
	out.resize(n)
	out.fill(c)
	return out
