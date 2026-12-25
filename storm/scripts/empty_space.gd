extends Node2D

# A NODE2D, NOT AN AREA2D (2026-12-06): nothing ever tested a wall cell for touches or overlaps, and ~2,700 Area2D
# cells on a board made one frame in six take ~45 ms on any GPU (engine work between the physics step and _process).

var board_pos := Vector2i.ZERO

# NO grass sprite on a cell. The lawn is one continuous field drawn behind the whole board — see
# scripts/grass_field.gd — and a per-cell tile on top of it would put the mosaic straight back.
#
# (Its own tile does wrap seamlessly, measured: left-to-right 0.034 and top-to-bottom 0.030 against
# an interior baseline of 0.043. So the grid was invisible until something turned the cells — which
# a per-cell random rotation in here did, from the start.)
func _ready() -> void:
	$Grass.hide()

	# nor any wall sprites: the house's walls are one drawing (level._draw_house_walls), which covered these -- eight on every
	# cell beside a room, ~1,800 draws a frame that nobody saw
	for k in 8:
		(get_node("Wall%d" % k) as Sprite2D).hide()
