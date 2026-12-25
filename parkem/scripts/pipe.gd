extends Area2D

var board_pos: Vector2i = Vector2i.ZERO
var blocked: bool = false

# A FLOOR CELL: a place on the board with, on some, a pier of bricks (scripts/block_art.gd dresses the sprite) and the path's flash. The
# floor itself -- its slabs, the walls round it and all that lies beyond -- is one picture for the whole board: scripts/road_ground.gd.
func _ready() -> void:
	for sp: Sprite2D in [$PipeImageLR, $PipeImage4, $PipeImageURD, $PipeImageRD]:
		sp.hide()


func show_path(_timeout_ms: int = 3000) -> void:
	$PipePathImage.show()
	await MainGlobals.sleep(_timeout_ms / 1000.0)
	$PipePathImage.hide()


func set_blocked(_blocked: bool) -> void:
	blocked = _blocked
	$Bricks.visible = blocked


func set_rot(_board: Array) -> void:
	pass
