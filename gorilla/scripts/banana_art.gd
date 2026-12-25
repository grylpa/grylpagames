extends Node2D

# A BUNCH OF BANANAS lying in a maze cell for a few seconds (2026-11-09), somewhere away from the
# player, gone if no one gets there in time. Eating it fills the hunger ring right up (level.gd
# BANANA_FULL_MS), which pays for a trip far from the apples. It arrives quietly (a fade in) and blinks in its
# last second. Sculpted (things.gd): a hand of curved fingers on their stem.

var size: float = 30.0
var life_ms: float = 6000.0
var born_ms: float = 0.0
var now_ms: float = 0.0

const THINGS: GDScript = preload("res://gorilla/scripts/things.gd")


func _ready() -> void:
	THINGS.RELIEF.skin(self)


func _draw() -> void:
	var age: float = now_ms - born_ms
	var a: float = clampf(age / 400.0, 0.0, 1.0)
	if life_ms - age < 1000.0 and int(age / 120.0) % 2 == 0:
		a *= 0.35
	var s: float = size
	THINGS.cast(self, THINGS.BANANAS, 0, Vector2(s * 0.05, s * 0.10), s / 20.0, 0.5 * a)
	THINGS.stamp(self, THINGS.BANANAS, 0, Vector2.ZERO, s / 20.0, Color(1, 1, 1, a))

# Half its drawn extent, for the tutorial's spotlight (it is drawn, so it has no sprite to measure).
func visual_half() -> Vector2:
	return Vector2(size * 0.55, size * 0.55)
