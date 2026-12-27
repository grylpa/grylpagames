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


func _ready() -> void:
	level_node = get_parent()
	RELIEF.skin(self, true)

func _draw() -> void:
	if level_node == null:
		return
	var state: Dictionary = level_node.get_draw_state()
	var targets: Array = state["targets"]
	var flash_color: Color = state["flash_color"]
	var flash_alpha: float = state["flash_alpha"]
	var flash_pos: Vector2 = state["flash_pos"]
	var flash_radius: float = state["target_radius"]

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
