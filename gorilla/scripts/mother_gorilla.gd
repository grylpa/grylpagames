extends "res://gorilla/scripts/peripheral_gorilla.gd"

# THE MOTHER (2026-11-09). Each time a baby is rescued, a grown gorilla appears somewhere ELSE in the
# maze holding out a SWORD for a few seconds. Reach her in time and take it: it works as the
# super-food did (it replaced it). A second thing to notice away from where you are, and the reward
# for the first.
#
# The adult figure (silverback, face toward you) from the old peripheral gorilla, standing still and
# breathing, the sword held up beside her and glinting; she fades in, and fades out when the sword
# is taken or her time is up.

var life_ms: float = 8000.0
var _age: float = 0.0
var leaving: bool = false
var _leave_age: float = 0.0
signal gone

func _ready() -> void:
	_view = View.FRONT
	modulate.a = 0.0

func leave() -> void:
	if not leaving:
		leaving = true
		_leave_age = _age

func _process(delta: float) -> void:
	if game != null and game.paused():
		# the tutorial holds the game while it talks about her: her fade-in still finishes (the coach framed an empty
		# patch of floor, 2026-12-09); nothing else moves
		if game.tutorial_mode and not leaving and _age < 0.6:
			_age = minf(0.6, _age + delta)
			modulate.a = clampf(_age / 0.6, 0.0, 1.0)
			queue_redraw()
		return
	_age += delta
	_phase += delta * 1.0
	if leaving:
		modulate.a = clampf(1.0 - (_age - _leave_age) / 0.6, 0.0, 1.0)
		if modulate.a <= 0.0:
			gone.emit()
			queue_free()
			return
	else:
		modulate.a = clampf(_age / 0.6, 0.0, 1.0)
		# the last second of her wait: she starts to fade, a warning
		var left: float = life_ms / 1000.0 - _age
		if left < 1.0:
			modulate.a = 0.4 + 0.6 * left
	queue_redraw()

# She is SCULPTED (2026-12-24, things.gd), one fist closed round the grip; she breathes, and the sword rises with it
const THINGS: GDScript = preload("res://gorilla/scripts/things.gd")
const FIST: Vector2 = Vector2(0.455, -0.115)


func _draw() -> void:
	if material == null:
		THINGS.RELIEF.skin(self)
	var u: float = body_height
	var breath: Vector2 = Vector2(0.0, sin(_age * 2.0) * u * 0.008)
	if not leaving:
		var pulse: float = 0.5 + 0.5 * sin(_age * 4.0)
		for k in 5:
			draw_circle(FIST * u + Vector2(0.09, -0.5) * u, u * (0.30 + 0.08 * pulse) * (1.0 - float(k) / 5.0), Color(0.75, 0.85, 1.0, 0.06))
	THINGS.cast(self, THINGS.MOTHER, 0, Vector2(2.0, 3.0), u / 20.0, 0.5)
	if not leaving:
		THINGS.sword(self, FIST * u + breath, Vector2(0.18, -1.0).normalized(), u * 0.95, _age)
	THINGS.stamp(self, THINGS.MOTHER, 0, breath, u / 20.0)

# What the tutorial frames and keeps its caption off: her figure (head top -0.5, feet +0.5 body heights, arms 0.45 out)
# AND the sword she holds up (tip about 1.0 above her origin, guard 0.63 to her right) -- an off-center box
# (`visual_offset`); it stopped at 0.6 high, so a caption could sit on the blade.
func visual_half() -> Vector2:
	return Vector2(body_height * 0.58, body_height * 0.78)

func visual_offset() -> Vector2:
	return Vector2(body_height * 0.10, -body_height * 0.26)
