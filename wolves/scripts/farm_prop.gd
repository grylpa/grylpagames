class_name WolvesFarmProp
extends Node2D

# WHAT BLOCKS A TILE ON THE FARM (2026-11-12): the three brick types became three farm things -- a HAY
# BALE, a BOULDER and a WATER TROUGH -- seen from above like the animals, and sculpted like them (2026-12-24,
# devtools/make_wolves_things.py). Bricks on a pasture read as a building site. pipe.gd puts one on a tile that
# `has_brick`; the logic is unchanged (still a brick, still blocks the tile).

enum Kind { HAY, BOULDER, TROUGH }

const RELIEF: GDScript = preload("res://scripts/relief.gd")
const PIC: Texture2D = preload("res://wolves/art/things.png")
const SHEETS: Array = [[Vector2(1024, 520), 144.0, 1, 24.0], [Vector2(0, 744), 144.0, 3, 24.0], [Vector2(432, 744), 144.0, 1, 24.0]]

var kind: int = Kind.HAY
var seed_v: int = 0


func _ready() -> void:
	RELIEF.skin(self)


func _draw() -> void:
	var which: int = posmod(seed_v, 3) if kind == Kind.BOULDER else 0
	RELIEF.cast(self, PIC, SHEETS[kind], which, Vector2(3.4, 5.0), 1.0, 0.55)
	RELIEF.stamp(self, PIC, SHEETS[kind], which, Vector2.ZERO, 1.0)
