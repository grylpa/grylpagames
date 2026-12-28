extends Node2D

# THE GARDEN ROUND THE HOUSE (2026-12-28; it was a bare lawn in the rain, half the screen on a phone): a loose hedge along the outer walls,
# open before the windows, flat stones here and there, and beyond them trees and firs standing thicker the further from the house -- the
# app's own sculpted ones (scripts/nature.gd), in the light of a wet day. In the lawn's layer, under the weather, so the rain falls over it;
# the house covers whatever reaches under it. Planted once a board, when the last corridor is laid (level.gd _plant_garden), and faded in.

const NATURE: GDScript = preload("res://scripts/nature.gd")
const RELIEF: GDScript = preload("res://scripts/relief.gd")

var _all: Array = []          # [sheet, which, place, radius, turn, shade]


func _init() -> void:
	name = "Garden"
	RELIEF.skin(self)


# is_floor(cell) -> bool; at(cell) -> its middle; windows: [middle, along, out]
func plant(area: Rect2, cells: Vector2i, is_floor: Callable, at: Callable, tile: float, windows: Array) -> void:
	_all.clear()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 19 + cells.x * 31 + cells.y
	# how many cells each spot is from the house (a rough one, by growing outward from the floors)
	var near: Dictionary = {}
	var front: Array = []
	for y in range(-1, cells.y + 1):
		for x in range(-1, cells.x + 1):
			if bool(is_floor.call(Vector2i(x, y))):
				near[Vector2i(x, y)] = 0
				front.append(Vector2i(x, y))
	if front.is_empty():
		return
	var origin: Vector2 = at.call(Vector2i.ZERO)
	var lo: Vector2i = Vector2i(((area.position - origin) / tile).floor()) - Vector2i.ONE
	var hi: Vector2i = Vector2i(((area.end - origin) / tile).ceil()) + Vector2i.ONE
	var head: int = 0
	while head < front.size():
		var c: Vector2i = front[head]
		head += 1
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var q: Vector2i = c + Vector2i(dx, dy)
				if near.has(q) or q.x < lo.x or q.y < lo.y or q.x > hi.x or q.y > hi.y:
					continue
				near[q] = int(near[c]) + 1
				front.append(q)
	var trees: Array = []
	for q: Vector2i in near:
		var d: int = near[q]
		var mid: Vector2 = origin + Vector2(q) * tile
		if d == 1:
			# the hedge: a bush or two on this cell, close to the wall it touches
			for dv: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if int(near.get(q + dv, 9)) != 0 or rng.randf() < 0.30:
					continue
				for k in 2:
					var side: Vector2 = Vector2(-dv.y, dv.x)
					var p: Vector2 = mid + Vector2(dv) * tile * rng.randf_range(0.02, 0.08) + side * tile * (float(k) * 0.5 - 0.25 + rng.randf_range(-0.07, 0.07))
					var r: float = tile * rng.randf_range(0.25, 0.35)
					var clear: bool = true
					for w: Array in windows:
						if p.distance_to(w[0]) < tile * 0.72:
							clear = false
					if clear:
						_all.append([NATURE.BUSH, rng.randi_range(0, 11), p, r, rng.randf() * TAU, rng.randf_range(0.92, 1.12)])
		elif d == 2 and rng.randf() < 0.05:
			_all.append([NATURE.STONE, rng.randi_range(0, 11), mid + Vector2(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3)) * tile,
				tile * rng.randf_range(0.10, 0.20), rng.randf() * TAU, 0.62])
		elif d >= 3 and rng.randf() < lerpf(0.10, 0.62, clampf((float(d) - 3.0) / 6.0, 0.0, 1.0)):
			var r2: float = tile * rng.randf_range(0.62, 1.0)
			var p2: Vector2 = mid + Vector2(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.4, 0.4)) * tile
			if float(d) - r2 / tile > 1.7:
				trees.append([NATURE.CONIFER if rng.randf() < 0.45 else NATURE.CROWN, rng.randi_range(0, 11), p2, r2, rng.randf() * TAU,
					rng.randf_range(0.74, 0.92) * lerpf(1.0, 0.74, clampf((float(d) - 3.0) / 7.0, 0.0, 1.0))])
	_all.append_array(trees)
	queue_redraw()


func _draw() -> void:
	for part in [1, 2]:
		for w: Array in _all:
			var k: float = w[5]
			NATURE.put(self, w[0], w[1], w[2], w[3], w[4], Color(k * 0.90, k, k * 1.0), 0.32, part)
