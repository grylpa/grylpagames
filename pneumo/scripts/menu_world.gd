extends "res://scripts/scene_poster.gd"

# AIR TUBES' OPENING POSTER (main.gd menu_backdrop()): THE SORTING ROOM OF A PNEUMATIC POST OFFICE (2026-12-25; drawn flat before): a tiled
# wall under two hanging lamps, glass tubes in brass collars, a brass EXCHANGE with an enamel dial, three receivers on an oak counter.
# Canisters shoot in one after another; before each one arrives the dial's hand TURNS to its color's side, the canister takes that tube,
# drops into its receiver and the lamp there comes on, truly lighting the counter and the wall round it: the game's doors, as a picture.
# THE WORLD IS A RAY-MARCHED PICTURE with its lamps apart (devtools/scenes/pneumo.glsl; scripts/scene_poster.gd); the glass's front is its
# sixth lamp, shown over the canisters. One clock (`t`): nothing pops and the loop never jumps. Made up, never the board.

const GAP: float = 1.3               # seconds between canisters
const SPEED: float = 3.3             # units a second
const DEEP: float = 0.85             # the tubes' plane
const ROUTE: Array = [1, 0, 2, 2, 1, 0, 1, 2, 0]      # which receiver each is bound for (0 left, 1 center, 2 right)
const HUES: Array = [Color(0.80, 0.09, 0.05), Color(0.05, 0.48, 0.68), Color(0.95, 0.52, 0.05)]
const EXCHANGE: Vector2 = Vector2(0.10, 3.45)
const HAND: PackedVector2Array = [Vector2(0.42, 0.0), Vector2(0.30, 0.055), Vector2(-0.12, 0.028), Vector2(-0.12, -0.028), Vector2(0.30, -0.055)]

var _feed: Array = []
var _runs: Array = []
var _caps: Array = []
var _glass: TextureRect = null


func _scene() -> void:
	folder = "pneumo"
	eye = Vector3(0.0, 2.6, 9.0)
	pitch = -0.040
	focal = 780.0
	near_by = 6.8
	colors = [Color(1.0, 0.78, 0.50), Color(1.0, 0.22, 0.15), Color(0.20, 0.75, 0.95), Color(1.0, 0.66, 0.15), Color(1.0, 0.74, 0.40), Color(0.85, 1.0, 0.97)]
	horizon = 300.0
	foot = 930.0


static func _turned(c: Vector2, from: float, to: float) -> Array:
	var out: Array = []
	for k in 13:
		out.append(c + Vector2.from_angle(lerpf(from, to, float(k) / 12.0)) * 0.70)
	return out


func _more_setup() -> void:
	# (the same lines as the scene's)
	_feed = way(PackedVector2Array([Vector2(-5.6, 5.15)] + _turned(Vector2(-0.60, 4.45), PI * 0.5, 0.0) + [EXCHANGE]))
	_runs = [way(PackedVector2Array([EXCHANGE] + _turned(Vector2(-1.50, 2.75), PI * 0.5, PI) + [Vector2(-2.20, 0.2)])),
		way(PackedVector2Array([EXCHANGE, Vector2(0.10, 0.2)])),
		way(PackedVector2Array([EXCHANGE] + _turned(Vector2(1.70, 2.75), PI * 0.5, 0.0) + [Vector2(2.40, 0.2)]))]
	for k in 6:
		var c: Control = veiled(_no_draw, preload("res://pneumo/scripts/menu_capsule.gdshader"))
		_veiled.erase(c)
		c.queue_free()
		var n: Node2D = Node2D.new()
		n.material = c.material
		n.draw.connect(func() -> void: n.draw_rect(Rect2(-0.34, -0.20, 0.68, 0.40), Color.WHITE))
		add_child(n)
		_caps.append(n)
	_glass = TextureRect.new()
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glass.texture = load("res://pneumo/art/scene_light_2.webp")
	_glass.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = preload("res://pneumo/scripts/menu_glass.gdshader")
	_glass.material = m
	add_child(_glass)


func _no_draw(_d: Control) -> void:
	pass


func _laid_out() -> void:
	_glass.position = _pic.position
	_glass.size = _pic.size


func _live(_delta: float) -> void:
	var first: int = floori(t / GAP) - 4
	for i in range(first, first + 6):
		var n: Node2D = _caps[posmod(i, 6)]
		var s: float = (t - float(i) * GAP) * SPEED
		var b: int = ROUTE[posmod(i, ROUTE.size())]
		var reach: float = _feed[1][-1]
		var w: Array = _feed if s < reach else _runs[b]
		var along_it: float = s if s < reach else s - reach
		n.visible = s > 0.0 and along_it < (w[1] as PackedFloat32Array)[-1]
		if not n.visible:
			continue
		var pose: Array = along(w, along_it)
		var p: Vector3 = Vector3((pose[0] as Vector3).x, (pose[0] as Vector3).z, DEEP)
		# (`along` works on a ground plan, whose second axis runs toward us; here it runs up)
		var turn: float = pose[1]
		n.position = at(p)
		n.rotation = turn
		n.scale = Vector2.ONE * unit_at(p)
		var m: ShaderMaterial = n.material
		m.set_shader_parameter("where", Vector4(_o.x, _o.y, pic.x * _s, pic.y * _s))
		m.set_shader_parameter("near", near_by / (ahead(p) - 0.17))
		m.set_shader_parameter("hue", Vector3((HUES[b] as Color).r, (HUES[b] as Color).g, (HUES[b] as Color).b))
		m.set_shader_parameter("turn", turn)
		m.set_shader_parameter("roll", s * 0.9 + float(i))
		m.set_shader_parameter("lit", lerpf(0.65, 1.15, clampf((p.y - 1.0) / 4.0, 0.0, 1.0)))
	lamp(0, 1.0 + 0.012 * sin(t * 9.0) * sin(t * 1.7))
	for b in 3:
		lamp(b + 1, 0.16 + 1.25 * _flash(b))
	lamp(4, 0.85)
	lamp(5, 0.0)                     # (the glass is drawn over the canisters)


# how brightly a receiver's lamp burns: up as a canister drops in, down over a second
func _flash(b: int) -> float:
	var best: float = 0.0
	var first: int = floori(t / GAP) - 6
	for i in range(first, first + 8):
		if ROUTE[posmod(i, ROUTE.size())] == b:
			var since: float = t - float(i) * GAP - ((_feed[1] as PackedFloat32Array)[-1] + (_runs[b][1] as PackedFloat32Array)[-1] - 0.75) / SPEED
			if since > 0.0 and since < 1.6:
				best = maxf(best, smoothstep(0.0, 0.08, since) * (1.0 - smoothstep(0.25, 1.6, since)))
	return best


# where the dial's hand points: at the next canister's side, turning in the quiet after the last one is through
func _hand() -> float:
	var reach: float = (_feed[1] as PackedFloat32Array)[-1] / SPEED
	var i: int = floori((t - reach) / GAP) + 1
	var was: float = PI * (1.0 - 0.5 * float(ROUTE[posmod(i - 1, ROUTE.size())]))
	var next: float = PI * (1.0 - 0.5 * float(ROUTE[posmod(i, ROUTE.size())]))
	return lerpf(was, next, smoothstep(0.30, 0.95, t - float(i - 1) * GAP - reach))


func _draw_over(d: Control) -> void:
	var p: Vector3 = Vector3(EXCHANGE.x, EXCHANGE.y, DEEP + 0.40)
	var u: float = unit_at(p)
	for sh in 2:
		d.draw_set_transform(at(p) + (Vector2(0.035, 0.05) * u if sh == 0 else Vector2.ZERO), _hand(), Vector2(u, u))
		d.draw_colored_polygon(HAND, Color(0.15, 0.10, 0.05, 0.35) if sh == 0 else Color(0.07, 0.07, 0.09))
		if sh == 1:
			d.draw_colored_polygon(PackedVector2Array([HAND[0], HAND[1], HAND[2], Vector2(-0.12, 0.0)]), Color(0.24, 0.25, 0.30))
	d.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	d.draw_circle(at(p), 0.075 * u, Color(0.42, 0.27, 0.09), true, -1.0, true)
	d.draw_circle(at(p) - Vector2(0.012, 0.016) * u, 0.050 * u, Color(0.86, 0.66, 0.32), true, -1.0, true)
	# steam breathed out over the valve
	var vent: Vector2 = at(Vector3(3.35, 4.45, 0.35))
	for k in 7:
		var su: float = fposmod(t * 0.20 + float(k) / 7.0, 1.0)
		soft_at(d, vent + Vector2((-0.35 * su + 0.08 * sin(t * 0.8 + float(k))) * u, -1.15 * su * u), (0.12 + 0.42 * su) * u, Color(0.86, 0.90, 0.88, 0.26 * sin(su * PI)))


func _paint_top(_full: Vector2, _bottom: float) -> void:
	title("Air Tubes", "Route every capsule to its gate without a crash", Color(1.0, 0.86, 0.52), Color(0.10, 0.06, 0.02),
		Color(1.0, 0.80, 0.40, 0.25))
