extends ColorRect
# WHILE MIND PALACE IS BUILT AND ITS CARD IS UP (2026-12-25): dark, so nothing of the palace shows before play (its map is the question). It clears as play
# begins. Not Storm: there the house going up behind the card is meant to be seen. Load by path: `draw_over(level, color)`, then `clear()`.

static func draw_over(level: Node, dark: Color) -> ColorRect:
	var v: ColorRect = level.get_node_or_null("BuildVeil") as ColorRect
	if v == null:
		v = (load("res://scripts/build_veil.gd") as GDScript).new()
		v.name = "BuildVeil"
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.z_index = 1000
		v.position = Vector2(-30000, -30000)     # wherever the camera looks
		v.size = Vector2(60000, 60000)
		level.add_child(v)
	v.color = dark
	v.modulate.a = 1.0
	v.show()
	return v


func clear() -> void:
	var tw: Tween = create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.30)
	tw.tween_callback(hide)
