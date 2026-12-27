extends Control
# (loaded by path: `const TouchRoom = preload("res://scripts/touch_room.gd")`)

# ROOM FOR A FINGER ROUND A SMALL CONTROL (2026-12-27, the author: buttons too small on a phone). A control given this script takes a
# tap up to MIN units across and tall about its center, whatever size it is drawn at: for the controls whose size is part of a layout
# that must not move (a menu's level list, its sliders: the posters are laid out, and some baked, over that panel). A phone only.
# What can simply be drawn bigger should be. Where a control has a script of its own it asks `reaches` from its own _has_point.
# devtools/probe_touch.gd checks every screen: nothing to tap under 70 units (7 mm).

const MIN: float = 76.0

static func give(c: Control) -> void:
	if MainGlobals.is_mobile() and c != null and c.get_script() == null:
		c.set_script(load("res://scripts/touch_room.gd"))

# how far a control's touch reaches, in its own coordinates
static func reach_of(c: Control) -> Rect2:
	var r: Rect2 = Rect2(Vector2.ZERO, c.size)
	if not MainGlobals.is_mobile():
		return r
	return r.grow_individual(maxf(0.0, MIN - c.size.x) * 0.5, maxf(0.0, MIN - c.size.y) * 0.5,
		maxf(0.0, MIN - c.size.x) * 0.5, maxf(0.0, MIN - c.size.y) * 0.5)

static func reaches(c: Control, at: Vector2) -> bool:
	return reach_of(c).has_point(at)

func _has_point(at: Vector2) -> bool:
	return reaches(self, at)
