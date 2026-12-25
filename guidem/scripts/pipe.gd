extends Area2D

var board_pos := Vector2i.ZERO

# A ROAD CELL: a place on the board, nothing to see (2026-12-25). The road -- its surface, curbs, corners, markings and all that lies
# beside it -- is one picture for the whole board: scripts/road_ground.gd. The scene's four tile pictures stay hidden.
func _ready() -> void:
	for sp: Sprite2D in [$PipeImageLR, $PipeImage4, $PipeImageURD, $PipeImageRD]:
		sp.hide()


func set_rot(_board: Array) -> void:
	pass


func still_parts() -> Array:
	return []
