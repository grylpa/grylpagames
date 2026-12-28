extends Control

# Set by level.gd after instantiation
var level_node: Node = null

# Mirrors level.gd's POP_LIFE_SEC / POP_RISE_PX; the level owns the timing, this owns the drawing.
const _POP_LIFE: float = 0.9
const _POP_RISE: float = 42.0

static var _font: Font = null

static func _pop_font() -> Font:
	if _font == null:
		var sf: SystemFont = SystemFont.new()
		sf.font_names = PackedStringArray(["Arial Black", "Open Sans Bold", "DejaVu Sans",
			"sans-serif"])
		sf.font_weight = 800
		_font = sf
	return _font

# SCULPTED (2026-12-24, devtools/make_whack_things.py; scripts/relief.gd draws them): the burrow, the padded button in the
# target's color, the white stud, the clods. The button is flat on top with a rounded shoulder, so its shine is a CRESCENT
# along the upper left, never a pale spot: a round light spot looked like the white stud that marks the real target
# (the author, 2026-10-29).
const RELIEF: GDScript = preload("res://scripts/relief.gd")
const PIC: Texture2D = preload("res://whack/art/things.png")
const BURROW: Array = [Vector2(0, 0), 176.0, 3, 18.5]        # (a button's radius is 10 of the sculpture's units)
const BUTTON: Array = [Vector2(528, 0), 160.0, 1, 12.0]
const STUD: Array = [Vector2(688, 0), 64.0, 1, 3.4]
const CLOD: Array = [Vector2(0, 176), 48.0, 4, 4.0]


# THE MALLET (2026-12-28): it comes down on whatever is tapped, a ray-marched thing in 8 frames from raised to down (devtools/make_whack_board.py), and stars fly off a button that was the right one.
# A target gone sinks back under the grass in its own burrow, instead of being there and not. All of it is over before the next one comes up.
const MALLET: Texture2D = preload("res://whack/art/mallet.webp")
const FRAMES: int = 8
const SIDE: float = 340.0
const SINKS: float = 0.24
const SWING: float = 0.42
var _over: Control = null
var _swings: Array = []             # [where, when, was it right]
var _gone: Array = []               # [a target as it was, when]
var _last: Dictionary = {}


func _ready() -> void:
	level_node = get_parent()
	RELIEF.skin(self, true)
	_over = Control.new()            # (over the targets, and without their relief shader)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_over.draw.connect(_draw_over)
	add_child(_over)


static func _secs() -> float:
	return float(Time.get_ticks_msec()) * 0.001


func swing(at_: Vector2, right: bool) -> void:
	_swings.append([at_, _secs(), right])
	_over.queue_redraw()


func _process(_delta: float) -> void:
	if level_node == null:
		return
	# who was here a moment ago and is not now
	var here: Dictionary = {}
	for tg: Dictionary in level_node.get_draw_state()["targets"]:
		here[tg["pos"]] = tg
	for p: Vector2 in _last:
		if not here.has(p):
			_gone.append([_last[p], _secs()])
	_last = here
	if not _gone.is_empty():
		queue_redraw()
		_gone = _gone.filter(func(g: Array) -> bool: return _secs() - float(g[1]) < SINKS)
	if not _swings.is_empty():
		_over.queue_redraw()
		_swings = _swings.filter(func(w: Array) -> bool: return _secs() - float(w[1]) < SWING * 1.6)


func _draw_over() -> void:
	var one: float = 1.0 if MainGlobals.is_mobile() else 0.72
	for w: Array in _swings:
		var u: float = (_secs() - float(w[1])) / SWING
		var c: Vector2 = w[0]
		# down in the first tenth, a bounce, then up and away
		var f: float = 0.55 + 4.5 * u if u < 0.10 else 1.0 - 0.75 * smoothstep(0.22, 1.0, u)
		var a: float = 1.0 - smoothstep(0.45, 1.0, u)
		if a > 0.0:
			var k: int = clampi(roundi(f * float(FRAMES - 1)), 0, FRAMES - 1)
			var sz: Vector2 = Vector2(SIDE, SIDE) * one
			var from: Rect2 = Rect2(Vector2(float(k % 4), float(floori(float(k) / 4.0))) * 510.0, Vector2(510.0, 510.0))
			_over.draw_texture_rect_region(MALLET, Rect2(c - sz * 0.5 + Vector2(16.0, 22.0) * one * (1.6 - f), sz), from, Color(0.0, 0.0, 0.0, 0.30 * a))
			_over.draw_texture_rect_region(MALLET, Rect2(c - sz * 0.5, sz), from, Color(1.0, 1.0, 1.0, a))
		if w[2]:
			var v: float = clampf(u / 1.6, 0.0, 1.0)
			for i in 9:
				var way_: float = TAU * float(i) / 9.0 + c.x
				var far: float = (46.0 + 74.0 * (1.0 - (1.0 - v) * (1.0 - v))) * one * (0.8 + 0.4 * fposmod(float(i) * 0.618, 1.0))
				_star(_over, c + Vector2.from_angle(way_) * far, (11.0 - 6.0 * v) * one, way_ + v * 4.0, Color(1.0, 0.84, 0.32, 1.0 - v * v))


func _star(d: Control, c: Vector2, r: float, turn: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for i in 10:
		pts.append(c + Vector2.from_angle(turn + TAU * float(i) / 10.0) * (r if i % 2 == 0 else r * 0.45))
	d.draw_colored_polygon(pts, col)

func _draw() -> void:
	if level_node == null:
		return
	var state: Dictionary = level_node.get_draw_state()
	var targets: Array = state["targets"]
	var flash_color: Color = state["flash_color"]
	var flash_alpha: float = state["flash_alpha"]
	var flash_pos: Vector2 = state["flash_pos"]
	var flash_radius: float = state["target_radius"]

	# those that have just gone: the button sinks, its burrow closes over it
	for g: Array in _gone:
		var old: Dictionary = g[0]
		var v: float = clampf((_secs() - float(g[1])) / SINKS, 0.0, 1.0)
		var r: float = old["radius"]
		var sv: float = (old["pos"] as Vector2).x * 0.37 + (old["pos"] as Vector2).y * 0.91
		draw_set_transform(old["pos"], fposmod(sv * 0.7, TAU), Vector2.ONE)
		RELIEF.stamp(self, PIC, BURROW, int(sv) % 3, Vector2.ZERO, maxf(r / 10.0, (r + 14.0) / 13.0) * (1.0 - 0.45 * v * v), Color(1, 1, 1, 1.0 - v * v))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var dim: float = 1.0 - 0.7 * v
		RELIEF.stamp(self, PIC, BUTTON, 0, old["pos"], r / 10.0 * (1.0 - 0.55 * v), Color((old["color"] as Color).r * dim, (old["color"] as Color).g * dim, (old["color"] as Color).b * dim, 1.0 - v * v))
	for t in targets:
		var pos: Vector2 = t["pos"]
		var radius: float = t["radius"]
		var color: Color = t["color"]
		var age: float = t["age"]
		# A PADDED BUTTON COME UP OUT OF A BURROW: torn earth and turf round a dark hole, the button's own shadow, the button
		# in the target's color. The color and the white center stud mean what they always did -- the stud is the ONLY
		# difference on a same-color decoy -- so it stays crisp, white and centered.
		var seed_v: float = pos.x * 0.37 + pos.y * 0.91
		var k_s: float = radius / 10.0
		var which: int = int(seed_v) % 3
		draw_set_transform(pos, fposmod(seed_v * 0.7, TAU), Vector2.ONE)
		var k_b: float = maxf(k_s, (radius + 14.0) / 13.0)          # its torn earth shows round the countdown ring (radius + 9)
		RELIEF.cast(self, PIC, BURROW, which, Vector2.ZERO, k_b * 1.05, 0.50)
		RELIEF.stamp(self, PIC, BURROW, which, Vector2.ZERO, k_b)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# THE SOIL IT THROWS UP (2026-11-12): as a target pops up, clods of turned earth are thrown out
		# round its burrow, scatter a little and fade within the first part of its life. Lumps,
		# never discs: a filled circle on this board is a target.
		var burst: float = clampf(age / 0.35, 0.0, 1.0)
		if burst < 1.0:
			for k in 8:
				var hk: float = fposmod(sin(seed_v + float(k) * 12.9898) * 43758.5453, 1.0)
				# IRREGULAR: random angles and distances (spaced evenly they made a spiky ring, like a gear)
				var a: float = TAU * fposmod(hk * 3.7 + seed_v * 0.013, 1.0)
				# thrown out PAST the countdown ring (radius + 9), where they can be seen
				var hk2: float = fposmod(hk * 91.7, 1.0)
				var dist: float = radius + 12.0 + radius * (0.15 + 1.1 * hk2 * hk2 + 0.5 * burst)
				var cc: Vector2 = pos + Vector2(cos(a), sin(a)) * dist
				var cr: float = maxf(3.0, radius * (0.16 + 0.10 * hk))
				var fade: float = 1.0 - burst
				draw_set_transform(cc, hk * 9.0 + burst * 4.0 * (hk - 0.5), Vector2.ONE)
				RELIEF.cast(self, PIC, CLOD, k % 4, Vector2(2.0, 3.0), cr / 2.2, 0.45 * fade)
				RELIEF.stamp(self, PIC, CLOD, k % 4, Vector2.ZERO, cr / 2.2, Color(1, 1, 1, fade))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		RELIEF.cast(self, PIC, BUTTON, 0, pos + Vector2(0.08, 0.14) * radius, k_s, 0.60)
		RELIEF.stamp(self, PIC, BUTTON, 0, pos, k_s, color)
		if t["draw_dot"]:
			RELIEF.stamp(self, PIC, STUD, 0, pos, k_s)
		# Countdown arc: starts full, depletes clockwise as age approaches 1.0
		var remaining: float = 1.0 - age
		var arc_end: float = -PI * 0.5 + remaining * TAU
		var arc_col: Color = Color(1.0, 1.0, 1.0, 0.85).lerp(Color(1.0, 0.25, 0.0, 1.0), age)
		draw_arc(pos, radius + 9.0, 0.0, TAU, 48, Color(0, 0, 0, 0.30), 6.0, true)
		draw_arc(pos, radius + 9.0, -PI * 0.5, arc_end, 48, arc_col, 4.0, true)

	# Flash feedback
	if flash_alpha > 0.0:
		var fc: Color = flash_color
		fc.a = flash_alpha * flash_color.a
		draw_circle(flash_pos, flash_radius * 1.3, fc)

	# What the tap was worth. The flash says something happened; the number says what it cost,
	# which is the part a player is actually trying to learn. It rises and fades so it cannot be
	# confused with a target, and it is drawn LAST so a later round never covers it.
	var pops: Array = state.get("pops", [])
	if not pops.is_empty():
		var f: Font = _pop_font()
		var fs: int = 34 if MainGlobals.is_mobile() else 24
		for p in pops:
			var t: float = clampf(float(p["age"]) / _POP_LIFE, 0.0, 1.0)
			var col: Color = p["color"]
			col.a = 1.0 - t * t                       # holds, then drops away
			var txt: String = p["text"]
			var ss: Vector2 = f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var at: Vector2 = Vector2(float(p["pos"].x) - ss.x * 0.5,
				float(p["pos"].y) - _POP_RISE * t)
			# A dark backing stroke: these land on the playfield, on top of a target as often as
			# not, and a thin colored glyph on a saturated circle is unreadable.
			var shadow: Color = Color(0.0, 0.0, 0.0, col.a * 0.75)
			for off in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2)]:
				draw_string(f, at + off, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, shadow)
			draw_string(f, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
