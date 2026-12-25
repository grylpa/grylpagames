extends Area2D

var board_pos: Vector2i = Vector2i.ZERO

# A CELL WITHOUT A FLOOR: nothing of its own to see. The ground is one picture for the whole board (scripts/road_ground.gd).
func _ready() -> void:
	$Grass.hide()
	for k in 8:
		get_node("Wall%d" % k).hide()


func show_hide_walls(_board: Array) -> void:
	pass
