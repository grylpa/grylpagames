extends RefCounted

# How every Mind Palace OBJECT looks wherever it is shown -- over the player's head, on an open pedestal,
# in the announcements and the cards at the top (2026-11-15, "much more in-your-face"): a disc in the
# object's own color with a white ring and its symbol in white, so the same object is recognized at a
# glance in all of them.

# THE SYMBOL IS TYPESET AT ONE OF A FEW SIZES AND SCALED (2026-12-24): a font keeps a sheet of letters for every size it is
# ever asked for, so a badge that GROWS -- a safe opening, the recap's pops -- left a sheet of 5 MB behind for every frame of
# its growth: 110 MB of pictures by the third object.
const SIZES: Array[int] = [20, 36, 64, 110]

# xf: the transform the caller is drawing under (draw_set_transform), which it gets back
static func draw(ci: CanvasItem, c: Vector2, r: float, sym: String, col: Color, alpha: float = 1.0, xf: Transform2D = Transform2D.IDENTITY) -> void:
	ci.draw_circle(c + Vector2(r * 0.06, r * 0.10), r * 1.04, Color(0, 0, 0, 0.40 * alpha))
	ci.draw_circle(c, r, Color(1, 1, 1, alpha))
	ci.draw_circle(c, r * 0.86, Color(col.r, col.g, col.b, alpha))
	ci.draw_circle(c + Vector2(-r * 0.25, -r * 0.30), r * 0.38, Color(1, 1, 1, 0.16 * alpha))
	var f: Font = MainGlobals.get_system_sans_font()
	var want: float = maxf(8.0, r * 1.15)
	var fs: int = SIZES[-1]
	for s: int in SIZES:
		if float(s) >= want:
			fs = s
			break
	var k: float = want / float(fs)
	var sz: Vector2 = f.get_string_size(sym, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var base: Vector2 = Vector2(-sz.x * 0.5, (f.get_ascent(fs) - f.get_descent(fs)) * 0.5 - fs * 0.04)
	ci.draw_set_transform_matrix(xf * Transform2D(0.0, Vector2(k, k), 0.0, c))
	ci.draw_string_outline(f, base, sym, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, int(fs * 0.087)), Color(0, 0, 0, 0.35 * alpha))
	ci.draw_string(f, base, sym, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, alpha))
	ci.draw_set_transform_matrix(xf)
