extends "res://gorilla/scripts/peripheral_gorilla.gd"

# A LOST BABY GORILLA in the maze (2026-11-09), walking from cell to cell on the level's say-so.
#
# DRAWN AS A BABY, in its own right: a big round head with a pale face, large dark eyes, small ears,
# a round belly, short legs and little arms -- the proportions that read as "baby" at a glance. The
# first version reused the old adult figure (silverback and all) at a smaller size, and players
# took it for a grown gorilla. It still extends the old figure for its views and walk cycle: the
# face looks the way it walks (side), toward you (front) or away (rear).
#
# It appears QUIETLY: no sound, a short fade in. The game is about noticing it out of the corner of
# the eye while eating somewhere else, so its arrival must not announce itself. Once a monster has
# started hunting it, it trembles a little -- something to catch the eye if you are already looking.

var target: Vector2 = Vector2.ZERO
var step_speed: float = 60.0      # px per second between cells
var scared: bool = false
var _age: float = 0.0
const FADE_IN: float = 0.6

func _ready() -> void:
	_view = View.FRONT
	modulate.a = 0.0
	target = position

# Face the way it is about to walk: the side view for left/right, front for down, rear for up.
func head_to(p: Vector2) -> void:
	target = p
	var d: Vector2 = p - position
	if d.length() < 0.5:
		return
	if absf(d.x) >= absf(d.y):
		_view = View.SIDE
		_facing = 1.0 if d.x >= 0.0 else -1.0
	elif d.y > 0.0:
		_view = View.FRONT
	else:
		_view = View.REAR

func _process(delta: float) -> void:
	if game != null and game.paused():
		# THE TUTORIAL HOLDS THE GAME WHILE IT TALKS ABOUT HER (2026-12-09): her fade-in still finishes, or the coach
		# framed an empty patch of floor ("A lost baby"); nothing else of hers moves
		if game.tutorial_mode and _age < FADE_IN:
			_age = minf(FADE_IN, _age + delta)
			modulate.a = clampf(_age / FADE_IN, 0.0, 1.0)
			queue_redraw()
		return
	_age += delta
	modulate.a = clampf(_age / FADE_IN, 0.0, 1.0)
	var d: Vector2 = target - position
	var step: float = step_speed * delta
	if d.length() > step:
		position += d.normalized() * step
		_phase += delta * CADENCE
	else:
		position = target
		_phase += delta * 1.2       # breathing, standing
	queue_redraw()

# SCULPTED (2026-12-24, things.gd): the same proportions as the drawing it replaces, eight pictures a stride from each side
const THINGS: GDScript = preload("res://gorilla/scripts/things.gd")


func _draw() -> void:
	if material == null:
		THINGS.RELIEF.skin(self)
	var u: float = body_height
	var shake: float = sin(_age * 40.0) * u * 0.025 if scared else 0.0
	var walking_now: bool = position.distance_to(target) > 0.5
	var bob: float = -absf(sin(_phase * 0.5)) * u * 0.05 if walking_now else sin(_age * 2.0) * u * 0.01
	var row: int = {View.FRONT: 0, View.SIDE: 1, View.REAR: 2}[_view]
	var step: int = int(fposmod(_phase * 0.5 / TAU, 1.0) * 8.0) % 8 if walking_now else 0
	var k: float = u / 20.0
	draw_set_transform(Vector2(shake, 0.0), 0.0, Vector2(_facing if _view == View.SIDE else 1.0, 1.0))
	THINGS.cast(self, THINGS.BABY, row * 8 + step, Vector2(1.5 * (_facing if _view == View.SIDE else 1.0), 2.5), k, 0.45)
	THINGS.stamp(self, THINGS.BABY, row * 8 + step, Vector2(0.0, bob), k)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
