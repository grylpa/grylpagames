extends Control
# (loaded by path: `const ChooserGlyph = preload(...)` in game_chooser.gd)

# The game chooser's four buttons as ONE FAMILY (2026-12-05, the author agreed they were four styles, none the app's:
# a flat cyan stock silhouette, neon-yellow squares, and two outlined pills -- About showing the version number).
# Each is a lit dark disc with a gold ring and a sign drawn in gold, in the manner of the stats screens' close X:
#   ACCOUNT  -- the player's initial; an outlined bust for a player who never gave a name (nobody has to)
#   GRID / LIST -- the view the button switches TO (as before), drawn
#   PROGRESS -- three rising bars;  INFO -- the "i"
#   PENCIL, BIN -- "Who's playing?": change a name, delete a player
# It is drawn over a flat Button that keeps the taps; the button feeds it hover and press.

enum Kind { ACCOUNT, GRID, LIST, PROGRESS, INFO, PENCIL, BIN }

const GOLD: Color = ScreenBackdrop.ACCENT

var kind: int = Kind.INFO
var letter: String = ""                    # ACCOUNT: the initial; "" = no name
var badge: Color = Color(0, 0, 0, 0)       # ACCOUNT: a small status dot (a full login), none when transparent
var hot: bool = false
var down: bool = false

func _init(k: int = Kind.INFO) -> void:
	kind = k
	mouse_filter = Control.MOUSE_FILTER_IGNORE

# Hooks the glyph to its button and lays it over it, centered (or at `left` from the button's left edge, for a pill).
func attach_to(btn: BaseButton, d: float, left: float = -1.0) -> void:
	custom_minimum_size = Vector2(d, d)
	size = Vector2(d, d)
	btn.add_child(self)
	var place: Callable = func() -> void:
		var x: float = (btn.size.x - d) * 0.5 if left < 0.0 else left
		position = Vector2(x, (btn.size.y - d) * 0.5)
	btn.resized.connect(place)
	place.call()
	btn.mouse_entered.connect(func() -> void: hot = true; queue_redraw())
	btn.mouse_exited.connect(func() -> void: hot = false; down = false; queue_redraw())
	btn.button_down.connect(func() -> void: down = true; queue_redraw())
	btn.button_up.connect(func() -> void: down = false; queue_redraw())

func _draw() -> void:
	var r: float = minf(size.x, size.y) * 0.5 - 1.5
	var c: Vector2 = size * 0.5 + (Vector2(0, 1.0) if down else Vector2.ZERO)
	# the disc: a soft shadow, a dark body lit from above, a gold rim, a glint on the upper left
	if not down:
		draw_circle(c + Vector2(0, 1.8), r, Color(0, 0, 0, 0.40), true, -1.0, true)
	draw_circle(c, r, Color(0.055, 0.07, 0.11, 0.96), true, -1.0, true)
	var lit: Color = Color(0.17, 0.20, 0.28, 1.0) if not hot else Color(0.22, 0.25, 0.34, 1.0)
	for i: int in 6:
		var t: float = float(i) / 6.0
		draw_circle(c - Vector2(0, r * (0.10 + t * 0.12)), r * (0.88 - t * 0.30), Color(lit.r, lit.g, lit.b, 0.22))
	draw_arc(c, r - 0.5, 0.0, TAU, 48, Color(GOLD.r, GOLD.g, GOLD.b, 0.85 if hot else 0.62), 1.4, true)
	draw_arc(c, r * 0.80, PI * 1.12, PI * 1.55, 12, Color(1, 1, 1, 0.20), 1.2, true)
	var ink: Color = GOLD.lightened(0.15) if hot else GOLD
	var lw: float = maxf(1.8, r * 0.13)
	match kind:
		Kind.ACCOUNT:
			if letter != "":
				_letter(c, r, ink)
			else:
				_bust(c, r, ink, lw)
			if badge.a > 0.0:
				var bc: Vector2 = c + Vector2(r * 0.72, -r * 0.72)
				draw_circle(bc, r * 0.22, Color(0.05, 0.06, 0.09, 1.0))
				draw_circle(bc, r * 0.15, badge)
		Kind.GRID:
			var cell: float = r * 0.30
			var gap: float = r * 0.11
			var span: float = cell * 3.0 + gap * 2.0
			for row: int in 3:
				for col: int in 3:
					var p: Vector2 = c - Vector2(span, span) * 0.5 + Vector2(col, row) * (cell + gap)
					ScoreBook._rr(self, Rect2(p, Vector2(cell, cell)), cell * 0.25, ink)
		Kind.LIST:
			var row_h: float = r * 0.30
			var gap2: float = r * 0.14
			var top: float = c.y - (row_h * 3.0 + gap2 * 2.0) * 0.5
			var x0: float = c.x - r * 0.52
			for k: int in 3:
				var y: float = top + float(k) * (row_h + gap2)
				ScoreBook._rr(self, Rect2(x0, y, row_h, row_h), row_h * 0.25, ink)
				draw_line(Vector2(x0 + row_h * 1.45, y + row_h * 0.5), Vector2(c.x + r * 0.52, y + row_h * 0.5), ink, lw * 0.85, true)
		Kind.PROGRESS:
			var bw: float = r * 0.24
			var base: float = c.y + r * 0.42
			var hs: Array = [0.36, 0.62, 0.92]
			for k2: int in 3:
				var x: float = c.x + (float(k2) - 1.0) * bw * 1.45 - bw * 0.5
				var h: float = r * float(hs[k2])
				ScoreBook._rr(self, Rect2(x, base - h, bw, h), bw * 0.3, ink)
		Kind.INFO:
			draw_circle(c + Vector2(0, -r * 0.40), r * 0.12, ink)
			var sw: float = r * 0.22
			ScoreBook._rr(self, Rect2(c.x - sw * 0.5, c.y - r * 0.14, sw, r * 0.62), sw * 0.4, ink)

		Kind.PENCIL:
			# lying from the upper right to the lower left: the body, its rubber, the point
			var along: Vector2 = Vector2(-1.0, 1.0).normalized()
			var side: Vector2 = Vector2(along.y, -along.x) * r * 0.15
			var top_end: Vector2 = c - along * r * 0.56
			var neck: Vector2 = c + along * r * 0.30
			draw_colored_polygon(PackedVector2Array([top_end + side + along * r * 0.20, neck + side, neck - side, top_end - side + along * r * 0.20]), ink)
			draw_colored_polygon(PackedVector2Array([top_end + side, top_end + side + along * r * 0.12, top_end - side + along * r * 0.12, top_end - side]), ink)
			draw_colored_polygon(PackedVector2Array([neck + side, c + along * r * 0.62, neck - side]), Color(ink.r, ink.g, ink.b, 0.62))
			draw_line(top_end + side, neck + side, ink, 1.0, true)
			draw_line(top_end - side, neck - side, ink, 1.0, true)
		Kind.BIN:
			# the lid with its handle, and the can narrowing to its foot, two ribs in it
			var bw2: float = r * 0.36
			var top_y: float = c.y - r * 0.26
			var foot: float = c.y + r * 0.54
			ScoreBook._rr(self, Rect2(c.x - bw2 * 1.28, top_y - r * 0.17, bw2 * 2.56, r * 0.13), r * 0.06, ink)
			draw_polyline(PackedVector2Array([Vector2(c.x - r * 0.15, top_y - r * 0.17), Vector2(c.x - r * 0.12, top_y - r * 0.33),
				Vector2(c.x + r * 0.12, top_y - r * 0.33), Vector2(c.x + r * 0.15, top_y - r * 0.17)]), ink, lw * 0.75, true)
			var can: PackedVector2Array = PackedVector2Array([Vector2(c.x - bw2, top_y + r * 0.06), Vector2(c.x + bw2, top_y + r * 0.06),
				Vector2(c.x + bw2 * 0.80, foot), Vector2(c.x - bw2 * 0.80, foot)])
			draw_colored_polygon(can, ink)
			can.append(can[0])
			draw_polyline(can, ink, 1.2, true)
			for sx: float in [-1.0, 0.0, 1.0]:
				draw_line(Vector2(c.x + sx * bw2 * 0.46, top_y + r * 0.20), Vector2(c.x + sx * bw2 * 0.38, foot - r * 0.13), Color(0.075, 0.09, 0.14, 1.0), maxf(1.2, r * 0.075), true)

# A head and shoulders in outline.
func _bust(c: Vector2, r: float, ink: Color, lw: float) -> void:
	var dim: Color = Color(ink.r, ink.g, ink.b, 0.75)
	draw_arc(c + Vector2(0, -r * 0.22), r * 0.22, 0.0, TAU, 28, dim, lw * 0.85, true)
	draw_arc(c + Vector2(0, r * 0.52), r * 0.42, PI * 1.04, PI * 1.96, 24, dim, lw * 0.85, true)

# The initial, centered by its INK: a font's line box is not its capital's height.
func _letter(c: Vector2, r: float, ink: Color) -> void:
	var font: Font = MainGlobals.get_text_font()
	var fs: int = int(r * 1.15)
	var w: float = font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var cap: float = float(fs) * 0.72
	draw_string(font, Vector2(c.x - w * 0.5, c.y + cap * 0.5), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
