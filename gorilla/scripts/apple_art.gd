extends Node2D

# AN APPLE lying in a maze cell, sculpted (things.gd): two lobes with a dip, a stalk and a leaf -- the marks that say apple.
# Gorilla's floor was once strewn with coins; nobody starves for want of a coin, and the game asks the player to keep eating.

const THINGS: GDScript = preload("res://gorilla/scripts/things.gd")
const SIZE: float = 1.30               # units of the cell to one of the sculpture's (an apple is 10 across there)


func _ready() -> void:
	THINGS.RELIEF.skin(self)


func _draw() -> void:
	THINGS.cast(self, THINGS.APPLE, 0, Vector2(1.6, 3.4), SIZE, 0.55)
	THINGS.stamp(self, THINGS.APPLE, 0, Vector2(0.0, 2.5), SIZE)
