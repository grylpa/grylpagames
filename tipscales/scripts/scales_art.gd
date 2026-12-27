extends RefCounted

# TIP THE SCALES' DRAWINGS (static, drawn into whatever CanvasItem asks), over materials rendered once
# (level.gd _bake: crate.gdshader per color, paper.gdshader, leather.gdshader).
#
# THE LOOK (2026-11-16, second pass: the first followed Mor's desktop screen grab and was "far from
# amazing"): a weigh-house at lamplight.
#   CRATES stand on the rack's shelves: painted pine, worn, iron corners (the baked texture), the letter
#     sprayed through a stencil, and a SLATE fixed to the planks with the weights it may still have CHALKED on
#     it -- a weight crossed out is rubbed off, leaving a smudge. A settled crate wears a BRASS PLATE with
#     its weight stamped in.
#   The WEIGHTS on the workbench are cast-iron bells, lit from above; the settled one is brass.
#   The CLUES are slips of old ledger paper on the counter, a small BRASS BALANCE standing on each (2026-12-25, devtools/make_balance.py;
#     it was an ink sketch), the rack's own crates, small, in its pans; a clue whose crates are all known gets a DONE stamp across it.

const PUZZLE: Script = preload("res://tipscales/scripts/puzzle.gd")

const SET_NAMES: Array = ["Red", "Gold", "Teal", "Violet", "Blue", "Rose"]
const SET_COLORS: Array = [
	Color(0.74, 0.22, 0.18),
	Color(0.88, 0.62, 0.16),
	Color(0.12, 0.52, 0.50),
	Color(0.45, 0.32, 0.68),
	Color(0.20, 0.38, 0.72),
	Color(0.80, 0.38, 0.54),
]
const LETTERS: String = "ABCDEF"
const EITHER: String = " (either order)"

const INK: Color = Color(0.16, 0.11, 0.08)
const PAPER: Color = Color(0.95, 0.91, 0.82)
const BRASS: Color = Color(0.86, 0.68, 0.32)
const BRASS_DARK: Color = Color(0.55, 0.40, 0.16)
const GLOW: Color = Color(1.0, 0.80, 0.40)
# THE RELEVANT PAPERS' MARK: the workbench leather's green (leather.gdshader 0.10, 0.24, 0.17), same hue,
# a little lighter -- baked into a relevant paper's browned EDGE (level.gd _tex_paper_rel). Drawn frames
# needed it light to show and still looked poor; on the paper's own edge it can be this deep (the author).
const RELEVANT: Color = Color(0.20, 0.46, 0.32)
const CHALK: Color = Color(0.95, 0.94, 0.89)
const SLATE: Color = Color(0.15, 0.17, 0.18)

static func set_color(row: int) -> Color:
	return SET_COLORS[row % SET_COLORS.size()]

static func crate_name(row: int, col: int) -> String:
	return "%s %s" % [SET_NAMES[row % SET_NAMES.size()], LETTERS[col]]

static func _soft_shadow(ci: CanvasItem, r: Rect2, off: Vector2, spread: float, alpha: float) -> void:
	for k in 4:
		var g: float = spread * (1.0 - float(k) / 4.0)
		ci.draw_rect(Rect2(r.position + off, r.size).grow(g), Color(0, 0, 0, alpha / 4.0))

static func _vgrad(ci: CanvasItem, r: Rect2, top: Color, bottom: Color) -> void:
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([top, top, bottom, bottom]))

# --- crates -----------------------------------------------------------------------------------------

# One crate on its shelf. `tex`: its baked front (crate.gdshader, its color); `mask`: the weights still
# open (bit v-1); `rubbed`: weights crossed out (a smudge where the chalk was); `placed`: its weight once
# settled. `ring`: 0 none, 1 selected (lamplight round it), 2 named by the clue in focus, 3 a hint's.
static func draw_crate(ci: CanvasItem, r: Rect2, tex: Texture2D, row: int, col: int, n_w: int, mask: int,
		rubbed: int, placed: int, ring: int, pop: float, face: Font) -> void:
	var c: Color = set_color(row)
	if pop != 1.0:
		var ctr: Vector2 = r.get_center()
		r = Rect2(ctr - r.size * 0.5 * pop, r.size * pop)
	var s: float = minf(r.size.x, r.size.y)
	if ring > 0:
		var rc: Color = GLOW if ring == 1 else (c.lightened(0.45) if ring == 2 else Color(0.60, 1.0, 0.68))
		for k in 5:
			ci.draw_rect(r.grow(s * (0.03 + 0.03 * float(k))), Color(rc, 0.16 - 0.025 * float(k)))
		ci.draw_rect(r.grow(s * 0.035), rc, false, maxf(2.0, s * 0.03))
	_soft_shadow(ci, r, Vector2(s * 0.02, s * 0.03), s * 0.05, 0.55)
	if tex != null:
		ci.draw_texture_rect(tex, r, false)
	else:
		ci.draw_rect(r, c.darkened(0.2))
	# A FLAT CRATE (the big boards, 2026-11-20) gives its slate most of its height and its letter more of it
	var flat: bool = r.size.y < r.size.x * 0.70
	# the letter, sprayed through a stencil on the left of the planks
	var lfs: int = int(s * (0.56 if flat else 0.42))
	var lt: String = LETTERS[col]
	var lw: float = face.get_string_size(lt, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs).x
	var lx: float = r.position.x + r.size.x * 0.17 - lw * 0.5
	var ly: float = r.position.y + r.size.y * 0.5 + lfs * 0.36
	# a dark outline under the cream: on the gold (and rose) crates the cream alone did not stand out
	ci.draw_string_outline(face, Vector2(lx, ly), lt, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs, maxi(3, int(s * 0.06)), Color(0.10, 0.06, 0.03, 0.85))
	ci.draw_string(face, Vector2(lx, ly), lt, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs, Color(0.99, 0.97, 0.90))
	# the board it hangs on: the slate, or the brass plate
	var b: Rect2 = Rect2(r.position.x + r.size.x * 0.31, r.position.y + r.size.y * 0.20,
		r.size.x * 0.61, r.size.y * 0.66)
	if flat:
		b = Rect2(r.position.x + r.size.x * 0.30, r.position.y + r.size.y * 0.13, r.size.x * 0.64, r.size.y * 0.76)
	if placed > 0:
		_soft_shadow(ci, b, Vector2(1.5, 2.5), 3.0, 0.5)
		_vgrad(ci, b, Color(0.98, 0.84, 0.50), Color(0.66, 0.48, 0.20))
		ci.draw_rect(b, Color(0.42, 0.30, 0.12), false, maxf(1.5, s * 0.02))
		ci.draw_rect(Rect2(b.position + Vector2(2, 2), Vector2(b.size.x - 4.0, maxf(1.5, s * 0.02))), Color(1.0, 0.96, 0.80, 0.7))
		for rv in [b.position + Vector2(s * 0.05, s * 0.05), Vector2(b.end.x - s * 0.05, b.position.y + s * 0.05),
				Vector2(b.position.x + s * 0.05, b.end.y - s * 0.05), b.end - Vector2(s * 0.05, s * 0.05)]:
			ci.draw_circle(rv, maxf(1.2, s * 0.018), Color(0.45, 0.33, 0.14))
		var fs: int = int(b.size.y * 0.74)
		var txt: String = str(placed)
		var kfs: int = maxi(8, int(fs * 0.34))
		var w: float = face.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var kw: float = face.get_string_size("kg", HORIZONTAL_ALIGNMENT_LEFT, -1, kfs).x
		var base: Vector2 = Vector2(b.get_center().x - (w + kw + 2.0) * 0.5, b.end.y - b.size.y * 0.18)
		ci.draw_string(face, base + Vector2(0, 1.2), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.95, 0.75, 0.55))
		ci.draw_string(face, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.24, 0.15, 0.05))
		ci.draw_string(face, base + Vector2(w + 2.0, 0), "kg", HORIZONTAL_ALIGNMENT_LEFT, -1, kfs, Color(0.24, 0.15, 0.05, 0.8))
		return
	# the slate, fixed to the planks (it hung on a string from a nail: on the flat crates the string read as a stray wire
	# across each crate -- the author, 2026-11-20)
	_soft_shadow(ci, b, Vector2(1.5, 2.5), 3.0, 0.5)
	ci.draw_rect(b, Color(0.55, 0.40, 0.24))                  # its wooden frame
	var sb: Rect2 = b.grow(-maxf(1.5, s * 0.025))
	_vgrad(ci, sb, SLATE.lightened(0.08), SLATE.darkened(0.15))
	# NOTHING LEFT: every weight rubbed off -- one of them was right (level.gd counts it, once)
	if mask == 0:
		var qfs: int = int(sb.size.y * 0.80)
		var qw: float = face.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, qfs).x
		ci.draw_rect(sb, Color(0.85, 0.25, 0.20), false, maxf(2.0, s * 0.03))
		ci.draw_string(face, Vector2(sb.get_center().x - qw * 0.5, sb.get_center().y + qfs * 0.36), "?",
			HORIZONTAL_ALIGNMENT_LEFT, -1, qfs, Color(1.0, 0.55, 0.45, 0.95))
		return
	# the chalk: the open weights, in a grid; a rubbed-out one leaves a smudge
	var per_row: int = 2 if n_w == 4 else 3
	var nr: int = int(ceil(float(n_w) / float(per_row)))
	var cw: float = sb.size.x / float(per_row)
	var chh: float = sb.size.y / float(nr)
	var fs2: int = int(minf(cw * 0.95, chh * 0.86))
	for v in range(1, n_w + 1):
		var i2: int = v - 1
		var cx: float = sb.position.x + cw * (float(i2 % per_row) + 0.5)
		var cy: float = sb.position.y + chh * (float(i2 / per_row) + 0.5)
		if (mask & PUZZLE.bit(v)) == 0:
			if rubbed & PUZZLE.bit(v):
				ci.draw_circle(Vector2(cx, cy), minf(cw, chh) * 0.34, Color(CHALK, 0.06))
				ci.draw_circle(Vector2(cx + 2.0, cy - 1.0), minf(cw, chh) * 0.22, Color(CHALK, 0.05))
			continue
		var t: String = str(v)
		var tw: float = face.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
		var p: Vector2 = Vector2(cx - tw * 0.5, cy + fs2 * 0.36)
		ci.draw_string(face, p + Vector2(0.6, 0.4), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(CHALK, 0.25))
		ci.draw_string(face, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(CHALK, 0.93))

# --- the cast-iron weights on the workbench ---------------------------------------------------------

# state: 0 open, 1 crossed out, 2 taken by another crate of the color, 3 the crate's weight
static func draw_weight(ci: CanvasItem, r: Rect2, v: int, state: int, press: float, face: Font) -> void:
	var ctr: Vector2 = r.get_center()
	var s: float = minf(r.size.x, r.size.y)
	var a: float = 1.0 if state == 0 or state == 3 else 0.30
	var brass: bool = state == 3
	var top_c: Color = Color(0.48, 0.48, 0.52) if not brass else Color(1.0, 0.88, 0.55)
	var mid_c: Color = Color(0.22, 0.22, 0.25) if not brass else Color(0.82, 0.62, 0.26)
	var bot_c: Color = Color(0.09, 0.09, 0.11) if not brass else Color(0.48, 0.33, 0.12)
	var w: float = s * (0.88 - 0.06 * press)
	var h: float = s * (0.66 - 0.05 * press)
	var top: float = ctr.y - h * 0.34
	var bot: float = ctr.y + h * 0.56
	# its shadow on the leather
	ci.draw_colored_polygon(PackedVector2Array([
		Vector2(ctr.x - w * 0.52, bot + 1.0), Vector2(ctr.x + w * 0.56, bot + 1.0),
		Vector2(ctr.x + w * 0.46, bot + s * 0.07), Vector2(ctr.x - w * 0.42, bot + s * 0.07)]), Color(0, 0, 0, 0.45 * a))
	# the bell: lit on its shoulders, dark at the foot
	var poly: PackedVector2Array = PackedVector2Array([
		Vector2(ctr.x - w * 0.34, top), Vector2(ctr.x + w * 0.34, top),
		Vector2(ctr.x + w * 0.50, bot), Vector2(ctr.x - w * 0.50, bot)])
	ci.draw_polygon(poly, PackedColorArray([Color(top_c, a), Color(mid_c, a), Color(bot_c, a), Color(mid_c.darkened(0.2), a)]))
	# the rim at the foot and a highlight down the left
	ci.draw_rect(Rect2(ctr.x - w * 0.52, bot - s * 0.07, w * 1.04, s * 0.07), Color(mid_c.darkened(0.35), a))
	ci.draw_line(Vector2(ctr.x - w * 0.30, top + 2.0), Vector2(ctr.x - w * 0.43, bot - s * 0.08), Color(top_c.lightened(0.3), 0.55 * a), maxf(1.5, s * 0.025))
	ci.draw_line(Vector2(ctr.x - w * 0.34, top), Vector2(ctr.x + w * 0.34, top), Color(top_c.lightened(0.2), a), maxf(2.0, s * 0.03))
	# the ring handle
	ci.draw_arc(Vector2(ctr.x, top - s * 0.07), s * 0.12, PI, TAU, 18, Color(mid_c, a), maxf(2.5, s * 0.05))
	ci.draw_arc(Vector2(ctr.x, top - s * 0.07), s * 0.12, PI * 1.1, PI * 1.5, 8, Color(top_c, 0.8 * a), maxf(1.0, s * 0.018))
	# the cast number, raised: a light edge above, dark below
	var fs: int = int(s * 0.38)
	var t: String = str(v)
	var tw: float = face.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var p: Vector2 = Vector2(ctr.x - tw * 0.5, ctr.y + h * 0.26)
	ci.draw_string(face, p + Vector2(0, 1.5), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.6 * a))
	ci.draw_string(face, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
		Color(0.94, 0.90, 0.80, a) if not brass else Color(0.30, 0.18, 0.05, a))
	if state == 1:
		# chalked out: a stroke across it
		var d: float = s * 0.30
		ci.draw_line(ctr + Vector2(-d, d * 0.6), ctr + Vector2(d, -d * 0.6), Color(CHALK, 0.85), maxf(3.0, s * 0.06))

# --- the clue engravings ----------------------------------------------------------------------------

# A clue as a picture: [left pan crates, right pan crates, brass weight on the right (0 none), tilt]:
# tilt -1 the left pan down, 0 level, 1 the right pan down. BETWEEN is a shelf (see draw_ticket).
static func pans(cl: Dictionary) -> Array:
	var c: Array = cl["c"]
	match int(cl["t"]):
		PUZZLE.T.EQUAL:
			return [[c[0]], [c[1]], 0, 0]
		PUZZLE.T.OFFSET:
			return [[c[0]], [c[1]], int(cl["k"]), 0]
		PUZZLE.T.SUM_EQ:
			return [[c[0], c[1]], [c[2]], 0, 0]
		PUZZLE.T.SUM_LIGHTER:
			return [[c[0], c[1]], [c[2]], 0, 1]
		PUZZLE.T.PAIRS_EQ:
			return [[c[0], c[1]], [c[2], c[3]], 0, 0]
		PUZZLE.T.HEAVIER:
			return [[c[0]], [c[1]], 0, -1]
		PUZZLE.T.SUM_HEAVIER:
			return [[c[0], c[1]], [c[2]], 0, -1]
	return [[], [], 0, 0]

static func caption(cl: Dictionary, cols: int) -> String:
	var n: Array = []
	for i in cl["c"]:
		# a no-break space inside the name: a wrapped rule split "Red / A" across its lines
		n.append(crate_name(i / cols, i % cols).replace(" ", "\u00a0"))
	match int(cl["t"]):
		PUZZLE.T.EQUAL:
			return "%s = %s" % [n[0], n[1]]
		PUZZLE.T.OFFSET:
			return "%s = %s + %d" % [n[0], n[1], int(cl["k"])]
		PUZZLE.T.SUM_EQ:
			return "%s + %s = %s" % [n[0], n[1], n[2]]
		PUZZLE.T.SUM_LIGHTER:
			return "%s + %s < %s" % [n[0], n[1], n[2]]
		PUZZLE.T.PAIRS_EQ:
			return "%s + %s = %s + %s" % [n[0], n[1], n[2], n[3]]
		PUZZLE.T.BETWEEN:
			# EITHER ORDER, said on the paper: read one way only, "D between C and E" lets a player rule out
			# a weight it does not (the author, 2026-11-16; Mor's owner asked the same)
			return "%s is between %s and %s%s" % [n[0], n[1], n[2], EITHER]
		PUZZLE.T.HEAVIER:
			return "%s > %s" % [n[0], n[1]]
		PUZZLE.T.SUM_HEAVIER:
			return "%s + %s > %s" % [n[0], n[1], n[2]]
	return ""

# THE CRATE ON THE WORKBENCH: the papers that name it are MARKED (level.gd sets this before drawing them),
# the paper itself only -- the crate's stamp inside is left plain (the author). They used to be the only
# papers listed, and the list jumping away and back when a crate was picked was confusing (the author).
static var hl_crate: int = -1

static func set_marked_crate(i: int) -> void:
	hl_crate = i

# THE RACK'S OWN CRATES, small (2026-12-25; they were flat ink stamps): a front per color, baked by level.gd at MINI.
const MINI: Vector2 = Vector2(58.0, 49.0)
static var minis: Array = []

static func set_minis(list: Array) -> void:
	minis = list

static func _stamp(ci: CanvasItem, ctr: Vector2, s: float, idx: int, cols: int, face: Font, ring: bool, a: float) -> void:
	var c: Color = set_color(idx / cols)
	var r: Rect2 = Rect2(ctr - Vector2(s, s * 0.84) * 0.5, Vector2(s, s * 0.84))
	if ring:
		for k in 3:
			ci.draw_rect(r.grow(s * (0.05 + 0.05 * float(k))), Color(BRASS_DARK, (0.34 - 0.08 * float(k)) * a))
	ci.draw_rect(Rect2(r.position + Vector2(s * 0.05, s * 0.05), r.size), Color(0, 0, 0, 0.22 * a))
	var tex: Texture2D = minis[idx / cols] if idx / cols < minis.size() else null
	if tex != null:
		ci.draw_texture_rect(tex, r, false, Color(1.12, 1.12, 1.12, a))
	else:
		ci.draw_rect(r, Color(c.darkened(0.08), 0.92 * a))
	var fs: int = int(s * 0.72)
	var t: String = LETTERS[idx % cols]
	var at: Vector2 = Vector2(ctr.x - face.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5, ctr.y + fs * 0.36)
	ci.draw_string_outline(face, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, int(s * 0.14)), Color(0.10, 0.06, 0.03, 0.88 * a))
	ci.draw_string(face, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.98, 0.92, a))

# THE BRASS BALANCE's parts (devtools/make_balance.py): one sheet, `u` of it to a unit of s
const BALANCE: Texture2D = preload("res://tipscales/art/balance.png")
const BAL_BASE: Rect2 = Rect2(8, 8, 240, 72)
const BAL_SHAFT: Rect2 = Rect2(264, 16, 32, 112)
const BAL_HEAD: Rect2 = Rect2(312, 8, 80, 104)
const BAL_BEAM: Rect2 = Rect2(8, 152, 480, 40)
const BAL_PAN: Rect2 = Rect2(8, 208, 400, 88)
const BAL_LIP: Rect2 = Rect2(8, 230, 400, 66)          # the pan from its middle down: over the feet of what stands in it
const BAL_U: float = 0.0085

static func _part(ci: CanvasItem, r: Rect2, part: Rect2, a: float, shade: Vector2 = Vector2.ZERO) -> void:
	if shade != Vector2.ZERO:
		ci.draw_texture_rect_region(BALANCE, Rect2(r.position + shade, r.size), part, Color(0.10, 0.06, 0.03, 0.26 * a))
	ci.draw_texture_rect_region(BALANCE, r, part, Color(1, 1, 1, a))

# The paper: the engraving (or the shelf, for BETWEEN) and the caption. state: 0 live, 1 in focus, 2 set
# aside, 3 settled (all its crates known), 4 off balance (settled, its weights do not balance). `tilt_deg`: the paper lies a little askew on the counter.
static func draw_ticket(ci: CanvasItem, r: Rect2, cl: Dictionary, cols: int, state: int, face: Font,
		paper: Texture2D, aside_btn: Rect2, swing: float, tilt_deg: float, show_rule: bool) -> void:
	var a: float = 1.0 if state <= 1 or state == 4 else 0.62
	var ctr: Vector2 = r.get_center()
	ci.draw_set_transform(ctr, deg_to_rad(tilt_deg), Vector2.ONE)
	var lr: Rect2 = Rect2(-r.size * 0.5, r.size)
	var marked: bool = hl_crate >= 0 and (cl["c"] as Array).has(hl_crate)
	# the other papers are NOT dimmed: dimmed is what a paper set aside looks like (the author: the two read
	# the same). A relevant one is drawn on a paper baked with a GREEN browned edge (level.gd passes it) --
	# frames drawn round it, thin or thick, did not look good (the author)
	if state == 1 and not marked:
		for k in 5:
			ci.draw_rect(lr.grow(4.0 + 3.0 * float(k)), Color(GLOW, 0.13 - 0.02 * float(k)))
	elif state == 4:
		# off balance: a red glow round the paper, so it stands out from every other
		for k in 5:
			ci.draw_rect(lr.grow(3.0 + 3.0 * float(k)), Color(1.0, 0.30, 0.22, 0.20 - 0.035 * float(k)))
	_soft_shadow(ci, lr.grow(-2.0), Vector2(3.0, 5.0), 6.0, 0.55)
	if paper != null:
		ci.draw_texture_rect(paper, lr, false, Color(1, 1, 1, 1) if a >= 1.0 else Color(0.78, 0.76, 0.72))
	else:
		ci.draw_rect(lr, PAPER)
	# THE ENGRAVING has the paper to itself unless the rule is written out under it (the menu's switch: the
	# picture says it all, so the written rule is off by default)
	var rule_h: float = clampf(lr.size.y * 0.21, 26.0, 46.0) if show_rule else 0.0
	var pic: Rect2 = Rect2(lr.position.x + 10.0, lr.position.y + 8.0, lr.size.x - 20.0,
		lr.size.y - 14.0 - (rule_h + 4.0 if show_rule else 0.0))
	var s: float = clampf(pic.size.y * 0.31, 14.0, 46.0)
	if int(cl["t"]) == PUZZLE.T.BETWEEN:
		var c: Array = cl["c"]
		var sy: float = pic.position.y + s * 1.85
		var shelf: Rect2 = Rect2(pic.position.x + pic.size.x * 0.14, sy, pic.size.x * 0.72, maxf(4.0, s * 0.18))
		# a walnut shelf on two brass brackets
		for bx: float in [0.12, 0.88]:
			ci.draw_colored_polygon(PackedVector2Array([Vector2(shelf.position.x + shelf.size.x * bx - s * 0.10, shelf.end.y), Vector2(shelf.position.x + shelf.size.x * bx + s * 0.10, shelf.end.y),
				Vector2(shelf.position.x + shelf.size.x * bx, shelf.end.y + s * 0.24)]), Color(BRASS_DARK, a))
		ci.draw_rect(Rect2(shelf.position + Vector2(2.0, 3.5), shelf.size), Color(0.10, 0.06, 0.03, 0.28 * a))
		_vgrad(ci, shelf, Color(0.52, 0.31, 0.16, a), Color(0.25, 0.13, 0.06, a))
		ci.draw_line(shelf.position + Vector2(0.0, 0.7), Vector2(shelf.end.x, shelf.position.y + 0.7), Color(0.86, 0.62, 0.38, 0.9 * a), 1.4)
		var xs: Array = [pic.position.x + pic.size.x * 0.28, pic.get_center().x, pic.position.x + pic.size.x * 0.72]
		_stamp(ci, Vector2(xs[0], sy - s * 0.46), s, c[1], cols, face, false, a)
		_stamp(ci, Vector2(xs[2], sy - s * 0.46), s, c[2], cols, face, false, a)
		_stamp(ci, Vector2(xs[1], sy - s * 1.20), s, c[0], cols, face, true, a)
		ci.draw_dashed_line(Vector2(xs[1], sy - s * 0.70), Vector2(xs[1], sy), Color(INK, 0.5 * a), 1.2, 3.0)
		# EITHER ORDER, drawn: a swap under the shelf, from one outer crate to the other and back (a row of
		# three alone reads as a ruler, lightest on the left: the author, 2026-11-16)
		var ah: float = s * 0.20
		var y1: float = sy + s * 0.50
		var y2: float = sy + s * 0.80
		for arrow in [[xs[0], xs[2], y1], [xs[2], xs[0], y2]]:
			var ax0: float = arrow[0]
			var ax1: float = arrow[1]
			var yy: float = arrow[2]
			var dx: float = signf(ax1 - ax0)
			ci.draw_line(Vector2(ax0, yy), Vector2(ax1, yy), Color(INK, 0.6 * a), 1.4)
			ci.draw_line(Vector2(ax1, yy), Vector2(ax1 - dx * ah, yy - ah * 0.55), Color(INK, 0.6 * a), 1.4)
			ci.draw_line(Vector2(ax1, yy), Vector2(ax1 - dx * ah, yy + ah * 0.55), Color(INK, 0.6 * a), 1.4)
	else:
		var pn: Array = pans(cl)
		var tilt: float = deg_to_rad(10.0) * float(pn[3]) + swing
		var most: int = maxi((pn[0] as Array).size(), (pn[1] as Array).size() + (1 if int(pn[2]) > 0 else 0))
		var u: float = s * BAL_U
		var shade: Vector2 = Vector2(s * 0.07, s * 0.10)
		var pivot: Vector2 = Vector2(pic.get_center().x, pic.position.y + maxf(pic.size.y * 0.12, 58.0 * u))
		# the arms: short enough for the widest pan to stay on the paper, and clear of the button in its corner
		var half: float = minf(pic.size.x * 0.32, pic.size.x * 0.5 - _pan_w(s, most) * 0.5)
		var dir: Vector2 = Vector2(cos(tilt), sin(tilt))
		var ends: Array = [pivot - dir * half, pivot + dir * half]
		# the stand: the shaft, its turned foot, its head
		var foot: float = pic.end.y
		_part(ci, Rect2(pivot.x - 16.0 * u, pivot.y + 30.0 * u, 32.0 * u, foot - pivot.y - 92.0 * u), BAL_SHAFT, a, shade)
		_part(ci, Rect2(pivot.x - 120.0 * u, foot - 72.0 * u, 240.0 * u, 72.0 * u), BAL_BASE, a, shade)
		_part(ci, Rect2(pivot.x - 40.0 * u, pivot.y - 58.0 * u, 80.0 * u, 104.0 * u), BAL_HEAD, a, shade)
		# the beam, turned about the pivot in the paper's own turn (its end rings sit on the two ends)
		var turn: float = deg_to_rad(tilt_deg)
		var bw: float = half * 2.0 * 480.0 / 456.0
		var bh: float = maxf(40.0 * u * 1.15, 7.0)
		ci.draw_set_transform(ctr + pivot.rotated(turn), turn + tilt, Vector2.ONE)
		_part(ci, Rect2(-bw * 0.5, -bh * 0.5, bw, bh), BAL_BEAM, a, shade)
		ci.draw_circle(Vector2.ZERO, s * 0.10, Color(BRASS_DARK, a), true, -1.0, true)
		ci.draw_circle(Vector2(-s * 0.015, -s * 0.02), s * 0.065, Color(1.0, 0.90, 0.62, a), true, -1.0, true)
		ci.draw_set_transform(ctr, turn, Vector2.ONE)
		# the pans, each on three chains
		for side in 2:
			var end: Vector2 = ends[side]
			var items: Array = pn[side]
			var n_items: int = items.size() + (1 if side == 1 and int(pn[2]) > 0 else 0)
			var pw: float = _pan_w(s, n_items)
			var py: float = end.y + s * 1.90
			for k in 3:
				ci.draw_line(end, Vector2(end.x + pw * (-0.47 + 0.47 * float(k)), py - (s * 0.07 if k == 1 else 0.0)), Color(BRASS_DARK, 0.85 * a), maxf(1.0, s * 0.032), true)
			var pan: Rect2 = Rect2(end.x - pw * 0.5, py - s * 0.105, pw, s * 0.42)
			_part(ci, pan, BAL_PAN, a, shade)
			var x0: float = end.x - (float(n_items) - 1.0) * s * 0.52
			for j in items.size():
				_stamp(ci, Vector2(x0 + float(j) * s * 1.04, py - s * 0.35), s * 0.94, items[j], cols, face, false, a)
			if side == 1 and int(pn[2]) > 0:
				# the brass weight, its kilos on it
				_pan_weight(ci, Vector2(x0 + float(items.size()) * s * 1.04, py - s * 0.34), s * 0.98, int(pn[2]), face, a)
			_part(ci, Rect2(pan.position.x, pan.position.y + pan.size.y * 0.25, pw, pan.size.y * 0.75), BAL_LIP, a)
	if show_rule:
		draw_rule(ci, Rect2(lr.position.x + 8.0, pic.end.y + 2.0, lr.size.x - 16.0, rule_h), cl, cols, face, a)
	# DONE: a rubber stamp across a clue whose crates all have their weights -- nothing more to learn from it (it said
	# WEIGHED until 2026-12-11; the author: a crate can be weighed, not a rule); OFF BALANCE, bolder, where they do not balance
	# (OFF BALANCE is smaller and up at the paper's top edge, over the pivot only: across the middle it hid the very
	# crates the player has to look at)
	if state == 3 or state == 4:
		var up: Vector2 = Vector2.ZERO if state == 3 else Vector2(0.0, -lr.size.y * 0.5 + lr.size.y * 0.13)
		ci.draw_set_transform(ctr + up.rotated(deg_to_rad(tilt_deg)), deg_to_rad(tilt_deg - (12.0 if state == 3 else 3.0)), Vector2.ONE)
		var st: String = "DONE" if state == 3 else "OFF BALANCE"
		var sfs: int = int(lr.size.y * (0.20 if state == 3 else 0.13))
		var sw: float = face.get_string_size(st, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs).x
		if sw + 16.0 > lr.size.x * 0.92:
			sfs = int(float(sfs) * lr.size.x * 0.92 / (sw + 16.0))
			sw = face.get_string_size(st, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs).x
		var sr: Rect2 = Rect2(-sw * 0.5 - 8.0, -sfs * 0.62 - 6.0, sw + 16.0, sfs + 12.0)
		var red: Color = Color(0.68, 0.16, 0.14, 0.62) if state == 3 else Color(0.80, 0.10, 0.08, 0.92)
		if state == 4:
			ci.draw_rect(sr, Color(1.0, 0.96, 0.90, 0.85))
		ci.draw_rect(sr, red, false, 2.5)
		ci.draw_rect(sr.grow(-4.0), Color(red, 0.4), false, 1.0)
		ci.draw_string(face, Vector2(-sw * 0.5, sfs * 0.36), st, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs, red)
		ci.draw_set_transform(ctr, deg_to_rad(tilt_deg), Vector2.ONE)
	# the set-aside button, in the corner
	if aside_btn.size.x > 0.0 and state != 3 and state != 4:
		_aside_button(ci, aside_btn.get_center() - ctr, aside_btn.size.x * 0.32, state == 2)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# How wide a pan is with n things in it.
static func _pan_w(s: float, n: int) -> float:
	return s * (0.55 + 1.04 * float(n)) if n > 1 else s * 1.62

# The brass weight in a pan: a bell with a ring, lit from the upper left, its number cut in.
static func _pan_weight(ci: CanvasItem, c: Vector2, s: float, v: int, face: Font, a: float) -> void:
	var top: float = c.y - s * 0.34
	var bot: float = c.y + s * 0.42
	ci.draw_arc(Vector2(c.x, top - s * 0.05), s * 0.13, PI, TAU, 14, Color(BRASS_DARK, a), maxf(2.0, s * 0.08), true)
	for half: int in 2:
		var x1: float = -1.0 if half == 0 else 1.0
		var edge: Color = Color(0.72, 0.50, 0.18, a) if half == 0 else Color(0.42, 0.27, 0.09, a)
		ci.draw_polygon(PackedVector2Array([Vector2(c.x - s * 0.10, top), Vector2(c.x + s * 0.32 * x1, top), Vector2(c.x + s * 0.47 * x1, bot), Vector2(c.x - s * 0.14, bot)]),
			PackedColorArray([Color(1.0, 0.90, 0.56, a), edge, edge.darkened(0.15), Color(0.92, 0.70, 0.30, a)]))
	ci.draw_rect(Rect2(c.x - s * 0.36, top - s * 0.02, s * 0.72, s * 0.07), Color(1.0, 0.88, 0.55, a))
	var t: String = str(v)
	var fs: int = int(s * 0.66)
	var at: Vector2 = Vector2(c.x - face.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5, c.y + s * 0.30)
	ci.draw_string(face, at + Vector2(0.8, 1.2), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.94, 0.70, 0.7 * a))
	ci.draw_string(face, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.20, 0.11, 0.03, a))

# THE SET-ASIDE BUTTON: a round brass push-button, the brass of the crates' plates (it was a plain inked
# square box). Its sign says what it DOES, not a check -- a check reads as "correct", and nothing is checked
# here (the author): up, a double chevron down, "to the bottom"; pushed in (set aside) -- sunk, the light on
# its lower rim, but full brass, not dimmed with its paper since it still works -- a double chevron up.
static func _aside_button(ci: CanvasItem, c: Vector2, rad: float, down: bool) -> void:
	if not down:
		# its shadow on the paper, then the rim and the domed face, lit from the top left
		for k in 3:
			ci.draw_circle(c + Vector2(1.5, 2.5), rad + 2.5 - float(k), Color(INK, 0.10 + 0.06 * float(k)))
		ci.draw_circle(c, rad, BRASS_DARK)
		ci.draw_circle(c, rad * 0.86, BRASS)
		ci.draw_circle(c + Vector2(-rad * 0.22, -rad * 0.24), rad * 0.46, Color(1.0, 0.93, 0.70, 0.45))
		ci.draw_circle(c + Vector2(-rad * 0.30, -rad * 0.34), rad * 0.18, Color(1.0, 0.98, 0.88, 0.55))
		ci.draw_arc(c, rad * 0.86, PI * 0.1, PI * 0.9, 16, Color(BRASS_DARK, 0.8), maxf(1.0, rad * 0.08))
		_file_sign(ci, c, rad, true, Color(INK, 0.80))
	else:
		# pushed in: a dark ring of the hole round it, the face lower and in shade, lit from below
		# NOT dimmed with its paper: it still works (the author) -- full brass, only sunk
		ci.draw_circle(c, rad + 1.5, Color(INK, 0.45))
		ci.draw_circle(c, rad, BRASS_DARK)
		ci.draw_circle(c + Vector2(0.0, rad * 0.06), rad * 0.84, BRASS)
		ci.draw_arc(c, rad * 0.84, PI * 0.15, PI * 0.85, 16, Color(1.0, 0.95, 0.75, 0.70), maxf(1.0, rad * 0.10))
		ci.draw_arc(c, rad * 0.80, PI * 1.1, PI * 1.9, 16, Color(INK, 0.40), maxf(1.0, rad * 0.14))
		_file_sign(ci, c, rad, false, Color(INK, 0.85))

# a double chevron, down ("to the bottom") or up ("back up"); no line under it -- an arrow onto a line is
# the download sign (the author)
static func _file_sign(ci: CanvasItem, c: Vector2, rad: float, into: bool, col: Color) -> void:
	var w: float = maxf(1.8, rad * 0.17)
	var hw: float = rad * 0.40
	var dy: float = rad * 0.26 * (1.0 if into else -1.0)
	for k in 2:
		var y: float = c.y + rad * (0.20 * float(2 * k - 1)) - dy * 0.5
		ci.draw_polyline(PackedVector2Array([Vector2(c.x - hw, y), Vector2(c.x, y + dy), Vector2(c.x + hw, y)]), col, w, true)

# THE RULE, WRITTEN OUT (when the menu's switch is on): the same colored crate stamps as the engraving, and
# the math between them in large type -- "Red C" in words took the room the signs needed.
static func rule_tokens(cl: Dictionary) -> Array:
	var c: Array = cl["c"]
	match int(cl["t"]):
		PUZZLE.T.EQUAL:
			return [["box", c[0]], ["sign", "="], ["box", c[1]]]
		PUZZLE.T.OFFSET:
			return [["box", c[0]], ["sign", "="], ["box", c[1]], ["sign", "+"], ["kg", int(cl["k"])]]
		PUZZLE.T.SUM_EQ:
			return [["box", c[0]], ["sign", "+"], ["box", c[1]], ["sign", "="], ["box", c[2]]]
		PUZZLE.T.SUM_LIGHTER:
			return [["box", c[0]], ["sign", "+"], ["box", c[1]], ["sign", "<"], ["box", c[2]]]
		PUZZLE.T.PAIRS_EQ:
			return [["box", c[0]], ["sign", "+"], ["box", c[1]], ["sign", "="], ["box", c[2]], ["sign", "+"], ["box", c[3]]]
		PUZZLE.T.BETWEEN:
			return [["box", c[0]], ["word", "between"], ["box", c[1]], ["word", "&"], ["box", c[2]]]
		PUZZLE.T.HEAVIER:
			return [["box", c[0]], ["sign", ">"], ["box", c[1]]]
		PUZZLE.T.SUM_HEAVIER:
			return [["box", c[0]], ["sign", "+"], ["box", c[1]], ["sign", ">"], ["box", c[2]]]
	return []

static func draw_rule(ci: CanvasItem, area: Rect2, cl: Dictionary, cols: int, face: Font, a: float) -> void:
	var toks: Array = rule_tokens(cl)
	var b: float = area.size.y * 0.80
	var widths: Array = []
	var total: float = 0.0
	# fit: shrink everything together until the row fits the paper
	for _try in 12:
		widths.clear()
		total = 0.0
		var fs: int = int(b * 0.95)
		for t in toks:
			var w: float = b
			if t[0] == "sign":
				w = face.get_string_size(str(t[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			elif t[0] == "word":
				w = face.get_string_size(str(t[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs * 0.62)).x
			elif t[0] == "kg":
				w = b * 0.95
			widths.append(w)
			total += w
		total += b * 0.22 * float(toks.size() - 1)
		if total <= area.size.x:
			break
		b *= 0.92
	var x: float = area.get_center().x - total * 0.5
	var cy: float = area.get_center().y
	var fs2: int = int(b * 0.95)
	for k in toks.size():
		var t: Array = toks[k]
		var w2: float = widths[k]
		if t[0] == "box":
			_stamp(ci, Vector2(x + w2 * 0.5, cy), b, int(t[1]), cols, face, false, a)
		elif t[0] == "sign":
			ci.draw_string(face, Vector2(x, cy + fs2 * 0.34), str(t[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(INK, 0.95 * a))
		elif t[0] == "word":
			ci.draw_string(face, Vector2(x, cy + fs2 * 0.22), str(t[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs2 * 0.62), Color(INK, 0.85 * a))
		elif t[0] == "kg":
			var wc: Vector2 = Vector2(x + w2 * 0.5, cy)
			var ws: float = b * 0.95
			var wp: PackedVector2Array = PackedVector2Array([
				wc + Vector2(-ws * 0.5, ws * 0.42), wc + Vector2(ws * 0.5, ws * 0.42),
				wc + Vector2(ws * 0.32, -ws * 0.36), wc + Vector2(-ws * 0.32, -ws * 0.36)])
			ci.draw_colored_polygon(wp, Color(BRASS, 0.9 * a))
			wp.append(wp[0])
			ci.draw_polyline(wp, Color(INK, 0.9 * a), 1.4)
			var kt: String = str(int(t[1]))
			var kfs: int = int(ws * 0.66)
			var kw: float = face.get_string_size(kt, HORIZONTAL_ALIGNMENT_LEFT, -1, kfs).x
			ci.draw_string(face, wc + Vector2(-kw * 0.5, ws * 0.30), kt, HORIZONTAL_ALIGNMENT_LEFT, -1, kfs, Color(INK, a))
		x += w2 + b * 0.22

# THE CRATE ON THE WORKBENCH, as a weight: a bell in the crate's own color with its letter cast on it (the
# full crate drawn there, and its name in words, were too much -- the author).
static func draw_letter_weight(ci: CanvasItem, r: Rect2, row: int, letter: String, face: Font) -> void:
	var c: Color = set_color(row)
	var ctr: Vector2 = r.get_center()
	var s: float = minf(r.size.x, r.size.y)
	var w: float = s * 0.92
	var h: float = s * 0.70
	var top: float = ctr.y - h * 0.34
	var bot: float = ctr.y + h * 0.56
	ci.draw_colored_polygon(PackedVector2Array([
		Vector2(ctr.x - w * 0.52, bot + 1.0), Vector2(ctr.x + w * 0.56, bot + 1.0),
		Vector2(ctr.x + w * 0.46, bot + s * 0.07), Vector2(ctr.x - w * 0.42, bot + s * 0.07)]), Color(0, 0, 0, 0.45))
	var poly: PackedVector2Array = PackedVector2Array([
		Vector2(ctr.x - w * 0.34, top), Vector2(ctr.x + w * 0.34, top),
		Vector2(ctr.x + w * 0.50, bot), Vector2(ctr.x - w * 0.50, bot)])
	ci.draw_polygon(poly, PackedColorArray([c.lightened(0.35), c, c.darkened(0.45), c.darkened(0.15)]))
	ci.draw_rect(Rect2(ctr.x - w * 0.52, bot - s * 0.07, w * 1.04, s * 0.07), c.darkened(0.5))
	ci.draw_line(Vector2(ctr.x - w * 0.30, top + 2.0), Vector2(ctr.x - w * 0.43, bot - s * 0.08), Color(1, 1, 1, 0.35), maxf(1.5, s * 0.025))
	ci.draw_line(Vector2(ctr.x - w * 0.34, top), Vector2(ctr.x + w * 0.34, top), c.lightened(0.5), maxf(2.0, s * 0.03))
	ci.draw_arc(Vector2(ctr.x, top - s * 0.07), s * 0.12, PI, TAU, 18, c.darkened(0.2), maxf(2.5, s * 0.05))
	var fs: int = int(s * 0.46)
	var tw: float = face.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var p: Vector2 = Vector2(ctr.x - tw * 0.5, ctr.y + h * 0.28)
	ci.draw_string_outline(face, p, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(3, int(s * 0.05)), Color(0.10, 0.06, 0.03, 0.85))
	ci.draw_string(face, p, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.99, 0.97, 0.90))
