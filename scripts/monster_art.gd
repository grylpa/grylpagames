class_name MonsterArt
extends Node2D
const UNSEEN: GDScript = preload("res://scripts/unseen.gd")

# The drawn look of the route games' MONSTERS -- the "Enemy" head of scenes/head_anim.tscn (Gorilla,
# Storm, Wolves, Mind Palace, Detour) and Detour's "EnemyBody" segments (parkem/scenes/
# tube_animation.tscn). They were white images tinted per game: a spotted blob for a head and
# ovals ringed with yellow spikes for a body.
#
# Now a menacing bug: the head a shell with a dark armored crown and long swept-back horns, glowing
# amber slit eyes slanted into a scowl, and two curved fangs that snap; a body segment a large
# armored plate (bigger than the old oval) with side spines, two bands, a dark ridge and four long
# jointed legs that scuttle. (A first, rounder version with white eyes and feelers looked friendly.) Facing +x, drawn in the 32 units
# the 128 px frames were shown at.
#
# HOW IT GETS THERE, as with DockArt: `MainGlobals` hands every AnimatedSprite2D entering the tree to
# `watch()`, and one whose frames include a monster animation gets this as a SIBLING of the node
# that carries its color (the head sprite itself; a body's TubeAnimation, which is tinted rather
# than its sprite). The art shows only while a monster animation is playing -- the same head scene
# is also a player's face, a bomb and more -- and hides the sprite's pixels only then. A sibling,
# not a child, so the eyes keep their own glow under any tint.

const HEAD_ANIMS: Array = [&"Enemy"]
# The same head scene plays "Bomb" for the bombs (Gorilla, Storm, Mind Palace and Lights Out agents,
# bomb_scene.tscn, and the bombs Lights Out puts inside its docks). Drawn here too, so one node
# owns the head sprite's visibility.
const BOMB_ANIM: StringName = &"Bomb"
const PLAYER_ANIMS: Array = [&"HeadEyes", &"circular"]
const TAXI_ANIM: StringName = &"HeadTaxi"
const TAXI_YELLOW: Color = Color(0.99, 0.82, 0.16)
const BODY_ANIMS: Array = [&"EnemyBody", &"EnemyBodyShort"]
const LIGHT_DIR: Vector2 = Vector2(-0.45, -0.9)
const SHADOW_OFS: Vector2 = Vector2(1.6, 2.4)
const EYE_GLOW: Color = Color(1.0, 0.78, 0.18)
const PUPIL: Color = Color(0.08, 0.07, 0.10)

var sprite: AnimatedSprite2D = null
var carrier: Node2D = null       # the node whose transform and tint the art copies
var is_body: bool = false
var _phase: float = 0.0
var _turned_once: bool = false
var _in_head: bool = false          # drawn as the head's first child (see _attach)
var _gas: Sprite2D = null           # taxi's fuel overlay, read for the fuel level and hidden
var _hid: bool = false
var _walk: float = 0.0              # the distance traveled, in this drawing's own units: where a planted foot is
var _moving: float = 0.0            # 1 while it travels, easing to 0 once it stands (a foot in the air comes down)
var _last_gp: Vector2 = Vector2.INF
var _path: PathSmoother = PathSmoother.new(18.0)
const BODY_TURN_RATE: float = PI * 0.5 / 0.10
const BOMB_TIP: Vector2 = Vector2(11.6, -14.0)      # the sculpted fuse's end


static func watch(spr: AnimatedSprite2D) -> void:
	if spr.sprite_frames == null or spr.has_meta("monster_art"):
		return
	var head: bool = spr.sprite_frames.has_animation(HEAD_ANIMS[0])
	# head_anim.tscn carries an EnemyBody animation too, so only a sprite WITHOUT the head one is a
	# body segment
	var body: bool = not head and spr.sprite_frames.has_animation(BODY_ANIMS[0])
	if not head and not body:
		return
	spr.set_meta("monster_art", true)
	_attach.call_deferred(spr, body)


static func _attach(spr: AnimatedSprite2D, body: bool) -> void:
	if not is_instance_valid(spr) or spr.get_parent() == null:
		return
	# Another drawing already owns this sprite (Wolves' beast_art.gd, the delivery trucks'
	# cargo_train_art.gd hide it in their _ready, before this deferred call): leave it alone, or
	# both would draw, and this would keep un-hiding the sprite.
	if spr.self_modulate.a < 0.01 or spr.has_meta("own_art"):
		return
	var art: MonsterArt = MonsterArt.new()
	art.sprite = spr
	art.is_body = body
	art.carrier = (spr.get_parent() as Node2D) if body else spr
	if art.carrier == null or art.carrier.get_parent() == null:
		return
	art.name = String(art.carrier.name) + "Monster"
	art._phase = randf() * TAU
	# A head with overlays of its own as children (taxi's: the fuel gauge, the Selected, Blocked and
	# Assigned marks) gets the art as its FIRST child, so it draws over the head's picture but under
	# those overlays. Every other head has none and keeps the art as a sibling, so a tint on the
	# head does not reach the eyes.
	if not body and spr.get_child_count() > 0:
		art._in_head = true
		spr.add_child(art)
		spr.move_child(art, 0)
		art._gas = spr.get_node_or_null("GasSprite") as Sprite2D
		UNSEEN.mute(art._gas)
	else:
		var host: Node = art.carrier.get_parent()
		host.add_child(art)
		host.move_child(art, art.carrier.get_index() + 1)
	art._follow()


func _active() -> bool:
	var anims: Array = BODY_ANIMS if is_body else HEAD_ANIMS
	return sprite.animation in anims or _is_bomb() or _is_player() or _is_taxi() or _is_passenger()


# The PLAYER's head (Mind Palace, Storm, Lights Out, Gorilla): the same scene's "HeadEyes" /
# "circular" blob. (The delivery trucks play it too, but their own art hides
# the sprite first, and _attach leaves such a sprite alone.)
func _is_player() -> bool:
	# not taxi's passengers (their heads carry overlays): they keep their own faces, the player's
	# creature does not fit them (the author, 2026-10-29)
	return not is_body and not _in_head and sprite.animation in PLAYER_ANIMS


# Taxi's PASSENGERS (the same blob, inside a head that carries taxi's overlays): a person waiting
# for a cab, seen from above -- shoulders in their color, a head with hair, an arm raised to hail
# that waves now and then. The player's creature did not fit them, and the old blob was dull.
func _is_passenger() -> bool:
	return not is_body and _in_head and sprite.animation in PLAYER_ANIMS


func _is_taxi() -> bool:
	return not is_body and sprite.animation == TAXI_ANIM



func _is_bomb() -> bool:
	return not is_body and sprite.animation == BOMB_ANIM


func _follow() -> void:
	var on: bool = _active()
	# hide the sprite's own picture while this draws, and give back only what this hid
	if on:
		sprite.self_modulate.a = 0.0
		if not _hid:
			UNSEEN.mute(sprite)
			sprite.queue_redraw()
		_hid = true
	elif _hid:
		sprite.self_modulate.a = 1.0
		sprite.queue_redraw()
		_hid = false
	if _in_head:
		# inside the head: its transform, visibility and tint already apply; draw in screen units
		visible = on
		position = Vector2.ZERO
		rotation = 0.0
		scale = Vector2(4.0, 4.0)
		if _gas != null:
			_gas.self_modulate.a = 0.0
		return
	visible = on and carrier.visible and sprite.visible
	if is_body:
		# A body segment sits on its creature's trail, which turns at right angles; draw it on a
		# rounded version of its own path and swing its facing toward that path's heading (a head's
		# carrier is head_anim.gd, which already does both).
		_path.push(carrier.global_position)
		global_position = _path.point()
		var want: float = _path.heading() if _path.has_heading() else carrier.global_rotation
		var diff: float = wrapf(want - global_rotation, -PI, PI)
		var step: float = BODY_TURN_RATE * get_process_delta_time()
		if absf(diff) <= step or not _turned_once:
			global_rotation = want
		else:
			global_rotation += signf(diff) * step
		_turned_once = true
	else:
		position = carrier.position
		# a bomb stands upright, its fuse up, whichever way its creature faces
		if _is_bomb():
			global_rotation = 0.0
		else:
			rotation = carrier.rotation
	scale = carrier.scale * 4.0
	z_index = carrier.z_index
	z_as_relative = carrier.z_as_relative
	modulate = Color(1, 1, 1, carrier.modulate.a)


func _process(delta: float) -> void:
	if not is_instance_valid(sprite) or not is_instance_valid(carrier):
		queue_free()
		return
	_follow()
	if is_visible_in_tree():
		var gp: Vector2 = global_position
		if _last_gp != Vector2.INF:
			var moved: float = gp.distance_to(_last_gp) / maxf(absf(global_scale.x), 0.01)
			_walk += moved
			_moving = move_toward(_moving, 1.0 if moved > 0.01 else 0.0, delta / 0.15)
		_last_gp = gp
		queue_redraw()


func _hue() -> Color:
	# the carrier's tint times the sprite's own (taxi colors its cabs and passengers through
	# self_modulate; its alpha is what this hides the sprite with, so only the color is read)
	var c: Color = carrier.modulate
	var sm: Color = sprite.self_modulate
	return Color(c.r * sm.r, c.g * sm.g, c.b * sm.b, 1.0)


func _ellipse(ctr: Vector2, r: Vector2, n: int = 28) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for k in n:
		var a: float = TAU * float(k) / float(n)
		pts.append(ctr + Vector2(cos(a) * r.x, sin(a) * r.y))
	return pts


func _shaded(pts: PackedVector2Array, base: Color, ctr: Vector2, half: Vector2, light: Vector2) -> void:
	var cols: PackedColorArray = PackedColorArray()
	for p: Vector2 in pts:
		var t: float = clampf(((p - ctr) / half).dot(light), -1.0, 1.0)
		cols.append(base.lightened(0.28 * t) if t > 0.0 else base.darkened(-0.34 * t))
	draw_polygon(pts, cols)


func _outline(pts: PackedVector2Array, col: Color, w: float) -> void:
	var closed: PackedVector2Array = pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, col, w, true)


func _draw() -> void:
	var inv: Transform2D = get_global_transform().affine_inverse()
	var light: Vector2 = inv.basis_xform(LIGHT_DIR).normalized()
	var ofs: Vector2 = inv.basis_xform(SHADOW_OFS)
	var t: float = float(Time.get_ticks_msec()) * 0.001 + _phase
	if is_body:
		_draw_body(_hue(), light, ofs, t)
	elif _is_bomb():
		_draw_bomb(_hue(), ofs, t)
	elif _is_player():
		_draw_player(_hue(), ofs, t)
	elif _is_taxi():
		_draw_taxi(_hue(), ofs)
	elif _is_passenger():
		_draw_passenger(_hue(), ofs, t)
	else:
		_draw_head(_hue(), light, ofs, t)


# --- the sculpted actors (devtools/make_actors.py) --------------------------------------------------------------------
#
# Since 2026-12-24 the monster, the segment, the player, the bomb and the cab are SCULPTED: pictures that hold their form,
# lit as they turn by relief.gdshader. Each was a few dozen flat shapes worked out and sent every frame; now it is a quad
# or two and its shadow, and all of a board's actors are drawn together (one picture, one material).

const SHEET: Texture2D = preload("res://art/actors/actors.png")
const RELIEF: GDScript = preload("res://scripts/relief.gd")
# where each sheet lies: [its corner, a frame's side, frames in a row, half a frame's side in this drawing's units]
const LEGS: Array = [Vector2(0, 0), 128.0, 6, 25.0]
const BODY: Array = [Vector2(0, 512), 160.0, 4, 25.0]
const SEGMENT: Array = [Vector2(768, 0), 128.0, 4, 27.0]
const BALL: Array = [Vector2(640, 512), 128.0, 4, 14.0]
const BOMB: Array = [Vector2(832, 640), 160.0, 1, 20.0]
const CAB: Array = [Vector2(640, 640), 192.0, 1, 23.0]


func _ready() -> void:
	RELIEF.skin(self, true)


func _stamp(sheet: Array, frame: int, at: Vector2, col: Color) -> void:
	RELIEF.stamp(self, SHEET, sheet, frame, at, 1.0, col)


func _cast(sheet: Array, frame: int, at: Vector2, strength: float) -> void:
	RELIEF.cast(self, SHEET, sheet, frame, at, 1.0, strength)


# A round bomb, its BODY centered on the node (the old picture's body sat well below its center, which put it off-center
# in a dock): glossy black with a band in the game's color, a brass collar, a twisted fuse and a flickering spark.
func _draw_bomb(hue: Color, ofs: Vector2, t: float) -> void:
	_cast(BOMB, 0, ofs * 1.4, 0.45)
	_stamp(BOMB, 0, Vector2.ZERO, hue)
	var tip: Vector2 = BOMB_TIP
	# the spark: a glow, a flickering star and a hot core
	var flick: float = 0.75 + 0.25 * sin(t * 31.0) * sin(t * 17.0)
	draw_circle(tip, 4.5 * flick, Color(1.0, 0.65, 0.15, 0.25), true, -1.0, true)
	for k in 4:
		var a: float = float(k) * PI * 0.25 + t * 2.0
		var v: Vector2 = Vector2(cos(a), sin(a)) * 4.0 * flick
		draw_line(tip - v, tip + v, Color(1.0, 0.85, 0.35, 0.9), 0.9, true)
	draw_circle(tip, 1.5, Color(1.0, 0.97, 0.80), true, -1.0, true)


# The monster: an armored beetle with swept-back horns, glowing slit eyes and two fangs that swing open and SNAP shut. Its
# legs step with the distance actually traveled, each foot planted while the body passes over it (24 pictures a stride).
const STRIDE: float = 20.0


func _draw_head(hue: Color, _light: Vector2, ofs: Vector2, t: float) -> void:
	var leg: int = int(fposmod(_walk / STRIDE, 1.0) * 24.0) % 24
	var s_: float = 0.5 + 0.5 * sin(t * 3.0)
	var snap: int = roundi((1.0 - pow(s_, 4.0)) * 7.0)
	_cast(LEGS, leg, ofs * 1.3, 0.34)
	_cast(BODY, snap, ofs * 1.8, 0.40)
	_stamp(LEGS, leg, Vector2.ZERO, hue)
	_stamp(BODY, snap, Vector2.ZERO, hue)


func _draw_body(hue: Color, _light: Vector2, ofs: Vector2, t: float) -> void:
	var step: int = int(fposmod(t * 3.0 / TAU, 1.0) * 16.0) % 16
	_cast(SEGMENT, step, ofs * 1.5, 0.42)
	_stamp(SEGMENT, step, Vector2.ZERO, hue)


# A FOOT THAT IS PLANTED (2026-12-06; the author: the feet looked "like those circling feet of games that children pull").
# Each foot stands on the ground for the `stance` share of its cycle -- moving back under the body exactly as fast as the
# body goes forward, so it stays put on the board -- then is lifted and brought forward quickly to plant again. `d` is
# the distance traveled in the units the foot is drawn in, `phase` the foot's place in the cycle (0-1), `a` half its
# stride. Returns its offset along the way of travel, and how high it is lifted (0-1).
func _step(d: float, phase: float, a: float, stance: float = 0.5) -> Vector2:
	var cycle: float = 2.0 * a / stance
	var u: float = fposmod(d / cycle + phase, 1.0)
	if u < stance:
		return Vector2(a - 2.0 * a * u / stance, 0.0)          # planted: +a to -a over 2a of ground
	var sw: float = (u - stance) / (1.0 - stance)
	var e: float = sw * sw * (3.0 - 2.0 * sw)
	return Vector2(-a + 2.0 * a * e, sin(PI * sw) * _moving)   # in the air: forward again, lifted


const FOOT_STRIDE: float = 9.5     # half a stride: the planted foot shows ahead of the body, then behind it

# The PLAYER: a friendly round creature, deliberately unlike the menacing monsters. A glossy ball
# in its color, big eyes looking the way it is heading (the head faces +x), a blink now and then,
# and little feet that paddle with the distance it travels.
func _draw_player(hue: Color, ofs: Vector2, t: float) -> void:
	# drawn 1.3x: at 12 units it came out smaller than the old player (the author, 2026-10-29)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.3, 1.3))
	_cast(BALL, 0, ofs * 1.5, 0.45)
	# NO FEET (2026-12-11, the author: playing Lights Out, the stepping feet "look like strange blue flashes"; taken off in
	# every game that shows the player). The feet are still worked out (_step) for the waddle: the body leans a little
	# toward the foot that would be ahead. (2026-12-06 they were drawn -- planted soles stepping straight along the way
	# it goes, _draw_foot -- after nubs sliding round the rim read as a pull toy's wheel-feet.)
	var feet: Array[Vector2] = []
	for sy: float in [-1.0, 1.0]:
		feet.append(_step(_walk / 1.3, 0.0 if sy > 0.0 else 0.5, FOOT_STRIDE, 0.62))
	var twist: float = (feet[1].x - feet[0].x) / (2.0 * FOOT_STRIDE) * 0.07 * _moving
	draw_set_transform(Vector2.ZERO, twist, Vector2(1.3, 1.3))
	# the ball, its big eyes set into it looking the way it is heading; a blink about every 3.5 s
	var blink: float = fposmod(t + _phase * 2.0, 3.5)
	var open: float = 1.0 if blink > 0.14 else absf(blink - 0.07) / 0.07
	_stamp(BALL, roundi((1.0 - open) * 3.0), Vector2.ZERO, hue)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# A TAXI cab from above, facing +x, in its color (yellow by default): a rounded body lit across,
# a dark windshield and rear window, the roof sign with its checker band, headlights and tail
# lights, mirrors. The 160x125 picture it replaces was shown at 0.25: 40 x 31 units.
func _draw_taxi(hue: Color, ofs: Vector2) -> void:
	# an untinted cab is taxi yellow (the old picture had its yellow baked in); any other tint stays
	if hue.r > 0.97 and hue.g > 0.97 and hue.b > 0.97:
		hue = TAXI_YELLOW
	_cast(CAB, 0, ofs * 1.4, 0.45)
	_stamp(CAB, 0, Vector2.ZERO, hue)
	# THE FUEL, over everything and see-through, so the red fills the whole cab and the cab still shows
	# through it (under the windows it was too narrow to see): as the tank empties, red creeps over the cab from the back (taxi's GasSprite region,
	# which the game sets, read for the level -- the overlay itself is hidden)
	if _gas != null and _gas.visible and _gas.texture != null:
		var empty: float = clampf(_gas.region_rect.size.x / float(_gas.texture.get_width()), 0.0, 1.0)
		if empty > 0.01:
			var cut: PackedVector2Array = PackedVector2Array([Vector2(-20.0, -14.0),
				Vector2(-19.0 + 38.0 * empty, -14.0), Vector2(-19.0 + 38.0 * empty, 14.0), Vector2(-20.0, 14.0)])
			for piece: PackedVector2Array in Geometry2D.intersect_polygons(_rbox(Rect2(-19.0, -12.5, 38.0, 25.0), 5.0), cut):
				draw_colored_polygon(piece, Color(0.95, 0.10, 0.08, 0.55))
			draw_line(Vector2(-19.0 + 38.0 * empty, -12.0), Vector2(-19.0 + 38.0 * empty, 12.0),
				Color(1.0, 0.85, 0.80, 0.9), 1.2, true)


func _rbox(r: Rect2, rad: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var cs: Array = [[Vector2(r.end.x - rad, r.position.y + rad), -PI * 0.5],
		[Vector2(r.end.x - rad, r.end.y - rad), 0.0], [Vector2(r.position.x + rad, r.end.y - rad), PI * 0.5],
		[Vector2(r.position.x + rad, r.position.y + rad), PI]]
	for c: Array in cs:
		for k in 5:
			var a: float = float(c[1]) + PI * 0.5 * float(k) / 4.0
			pts.append(Vector2(c[0]) + Vector2(cos(a), sin(a)) * rad)
	return pts


func _draw_passenger(hue: Color, _ofs: Vector2, t: float) -> void:
	# A BOLD BADGE, readable at phone size: a disc in their color with a dark rim and a white person
	# (head and shoulders) on it, over a soft shadow; it bobs gently now and then, as if waving for
	# a cab. (A tiny drawn person with a raised arm could not be read on a small screen.)
	var bob: float = absf(sin(t * 6.0)) * 1.5 if fposmod(t + _phase, 3.0) < 0.8 else 0.0
	draw_set_transform(Vector2(0.0, -bob).rotated(-global_rotation), -global_rotation, Vector2(1.3, 1.3))
	var ink: Color = hue.darkened(0.70)
	draw_circle(Vector2(1.0, 2.0 + bob), 11.0, Color(0, 0, 0, 0.30), true, -1.0, true)
	draw_circle(Vector2.ZERO, 11.0, ink, true, -1.0, true)
	draw_circle(Vector2.ZERO, 9.6, hue, true, -1.0, true)
	draw_arc(Vector2.ZERO, 8.2, PI * 1.1, PI * 1.6, 12, hue.lightened(0.4), 1.4, true)
	# white on the badge, dark on a light one (a white passenger's figure vanished)
	var white: Color = Color(1.0, 1.0, 1.0, 0.97) if hue.get_luminance() < 0.7 else hue.darkened(0.75)
	draw_circle(Vector2(0.0, -2.6), 3.2, white, true, -1.0, true)
	var shoulders: PackedVector2Array = PackedVector2Array()
	for k in 13:
		var a2: float = PI + PI * float(k) / 12.0
		shoulders.append(Vector2(cos(a2) * 6.0, 7.0 + sin(a2) * 5.2))
	draw_colored_polygon(shoulders, white)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
