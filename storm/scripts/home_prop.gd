class_name StormHomeProp
extends Node2D

# WHAT BLOCKS A TILE IN THE HOUSE (2026-11-12): the three brick types became three pieces of household
# furniture -- a BOOKCASE, an ARMCHAIR and a CABINET -- seen from above like everything else, lit from
# the top left, each filling its whole tile (the water stops at the edge of a tile it cannot enter, and
# a margin showed a strip of floor between the two). pipe.gd puts one on a tile that `has_brick` (kind =
# has_brick % 3); the logic is unchanged: it is still a brick. A pile of bricks in a living room read as a
# building site. Sculpted since 2026-12-24 (devtools/make_storm_things.py): one lit picture each.

const RELIEF: GDScript = preload("res://scripts/relief.gd")
const PIC: Texture2D = preload("res://storm/art/things.png")

enum Kind { BOOKCASE, ARMCHAIR, CABINET }

var kind: int = Kind.BOOKCASE


func _ready() -> void:
	RELIEF.skin(self)


func _draw() -> void:
	var sheet: Array = [Vector2(224.0 * float(clampi(kind, 0, 2)), 0.0), 224.0, 1, 21]
	RELIEF.cast(self, PIC, sheet, 0, Vector2(2.4, 3.4), 1.0, 0.42)
	RELIEF.stamp(self, PIC, sheet, 0, Vector2.ZERO, 1.0)
