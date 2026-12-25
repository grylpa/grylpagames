extends RefCounted
# A LEVEL'S TIME BAR (2026-12-24): a groove with a lit rim along its foot and a rounded, shaded filling, in place of two flat
# rectangles. Load it by path and call `draw` from the bar's own _draw.

static func draw(ci: CanvasItem, full: Vector2, filled: float, col: Color, groove: Color = Color(0.03, 0.03, 0.04, 0.92)) -> void:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.set_corner_radius_all(int(full.y * 0.5))
	sb.bg_color = Color(1.0, 0.92, 0.80, 0.15)
	ci.draw_style_box(sb, Rect2(Vector2(0, 1.5), full))
	sb.bg_color = groove
	ci.draw_style_box(sb, Rect2(Vector2.ZERO, full))
	if filled < 2.0:
		return
	var f: Vector2 = Vector2(maxf(full.y - 4.0, filled - 4.0), full.y - 4.0)
	for k in 5:
		var u: float = float(k) / 4.0
		sb.bg_color = col.darkened(0.34).lerp(col.lightened(0.26), u)
		var inset: Vector2 = Vector2(f.y * 0.16, f.y * 0.13) * u
		var part: Rect2 = Rect2(Vector2(2, 2) + Vector2(inset.x, inset.y * 0.5), f - Vector2(inset.x * 2.0, inset.y * 2.6))
		if part.size.x > 1.0 and part.size.y > 1.0:
			ci.draw_style_box(sb, part)
