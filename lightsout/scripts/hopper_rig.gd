extends "res://scripts/scene_body.gd".Rig

# THE ROUND BLUE FELLOW OF THE POSTER (menu_world.gd; the body: devtools/make_bodies.py `make_hopper`): the board's own player. It has no feet and hops, soft as a ball: long in
# the air, wide as it lands. Bones: 0 the body, 1 / 2 its lids (its right, +z, first), 3 / 4 its eyes, 5 the corners of its mouth.
# `how`: squash (- drawn out, + pressed down), nod (+ forward), tilt (to its side), look (turning, + to its left), gaze (Vector2: its eyes, + to its left / up),
# lids (0 half open .. 1 wide, -1 shut), smile (0 .. 1)

const EYE: Vector3 = Vector3(0.265, 0.535, 0.150)


func setup(_kind: String) -> void:
	bones.resize(18)
	_m.resize(18)
	for i in 18:
		bones[i] = Projection.IDENTITY
		_m[i] = Transform3D.IDENTITY


func lay(_pose: Callable, _gone: float, _big: float, how: Dictionary) -> void:
	var sunk: float = float(how.get("squash", 0.0))
	var turn: Basis = Basis(Vector3.UP, float(how.get("look", 0.0))) * Basis(Vector3.RIGHT, float(how.get("tilt", 0.0))) * Basis(Vector3.BACK, -float(how.get("nod", 0.0)))
	var base: Transform3D = about(Vector3(0.0, 0.12, 0.0), turn) * Transform3D(Basis.IDENTITY.scaled(Vector3(1.0 + 0.5 * sunk, 1.0 - sunk, 1.0 + 0.5 * sunk)), Vector3.ZERO)
	_m[0] = base
	var lids: float = float(how.get("lids", 0.6))
	var gaze: Vector2 = how.get("gaze", Vector2.ZERO)
	for i in 2:
		var c: Vector3 = EYE * Vector3(1.0, 1.0, 1.0 if i == 0 else -1.0)
		# (its lid is half a shell over the eye: it rolls back to open and forward to shut)
		_m[1 + i] = base * about(c, Basis(Vector3.BACK, 0.35 + 0.95 * lids if lids > 0.0 else 0.35 + 1.30 * lids))
		_m[3 + i] = base * about(c, Basis(Vector3.UP, gaze.x) * Basis(Vector3.BACK, gaze.y))
	_m[5] = base * Transform3D(Basis.IDENTITY, Vector3(-0.010, 0.045, 0.0) * float(how.get("smile", 0.0)))
	for i in 6:
		bones[i] = Projection(_m[i])
