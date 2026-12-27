extends Area2D

signal door_pressed(p)
signal door_type_changed(p)

var rot_idx: int = 0

var board_pos: Vector2i

# THE DOOR IS DRAWN (scripts/door_art.gd), not the two sprites: shut, an oak beam bound in iron across the cell's diagonal, so it reads as
# the solid thing a creature turns away from; open, the iron stud it turns on. (A 2 px pale line and a hollow ring did not look like
# anything a creature could bump into: "where are the walls?", the author, 2026-10-25.)
var _gate: DoorArt = null
var _stud: DoorArt = null

func _ready() -> void:
	$DoorOpen.hide()
	$DoorDiag.hide()
	_gate = DoorArt.new()
	_gate.kind = "gate"
	add_child(_gate)
	_stud = DoorArt.new()
	_stud.kind = "open"
	add_child(_stud)
	set_rot(0)

func set_board_pos(p):
	board_pos = p

var time_to_reset_ms = 0
func set_rot(_rot_idx, dtime_to_reset_ms = -1):
	rot_idx = _rot_idx
	rotation = PI / 2.0 if rot_idx == 2 else 0.0
	modulate = Color(1,1,1,1)
	if _gate != null:
		_gate.visible = rot_idx != 0
		_stud.visible = rot_idx == 0
	if rot_idx == 0:
		time_to_reset_ms = 0
	else:
		if dtime_to_reset_ms > 0:
			time_to_reset_ms = MainGlobals.timems() + dtime_to_reset_ms
	
func _process(_delta: float) -> void:
	if time_to_reset_ms > 0:
		if MainGlobals.timems() >= time_to_reset_ms:
			set_rot(0)		
			time_to_reset_ms = 0
			door_type_changed.emit(board_pos)
			modulate = Color(1,1,1,1)
		else:
			var dt = time_to_reset_ms - MainGlobals.timems()
			if dt < 1000:
				modulate = Color(1,1,1,0.2 + 0.8 * dt / 1000.0)

func _on_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if event.is_action_pressed("lclick"):
		door_pressed.emit(board_pos)
