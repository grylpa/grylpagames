extends Node2D

# THE ANIMALS -- the sheep, the dog and the wolves -- SCULPTED and lit from above (2026-12-24, devtools/make_wolves_things.py,
# one relief picture for all of them; scripts/relief.gd draws it, the light staying at the screen's upper left however they turn):
#
#   sheep  a curly cream fleece (three of them), a dark face with a topknot, two ears sticking out sideways
#   dog    a border collie: black with a white ruff round the neck and a blaze down the face, folded ears, a plumed tail that WAGS
#   wolf   gray with a dark saddle, a shaggy ruff, a long pale snout, tall ears, amber eyes, a bushy tail that sways
#
# THEY WALK: the legs step with the ground covered (`_stride` units a step cycle), so a foot stands where it was put; standing
# still they come back under the body. A child of the animal's `Head` node, so the head's rotation steers it and its scale tweens
# (bark, eat, scare) still play; the head's own sprite is made invisible (self_modulate), not removed. Facing +x, in level pixels
# (the head's scale is undone). An animal is three or four pictures from one sheet, redrawn only when a leg or the tail moves
# or it turns -- a flock of 65 costs a phone next to nothing.
#
# History: a sprite, then shapes drawn live (a flock was ~8000 circles a frame), then those shapes rendered into atlases.

const RELIEF: GDScript = preload("res://scripts/relief.gd")
const PIC: Texture2D = preload("res://wolves/art/things.png")
const FRAMES: int = 12
const LEGS: Dictionary = {"sheep": [Vector2(0, 0), 104.0, 12, 19.0], "dog": [Vector2(0, 104), 104.0, 12, 19.0], "wolf": [Vector2(0, 208), 104.0, 12, 19.0]}
const TAIL: Dictionary = {"dog": [Vector2(0, 312), 104.0, 12, 29.0], "wolf": [Vector2(0, 416), 104.0, 12, 31.0]}
const BODY: Dictionary = {"sheep": [Vector2(0, 520), 192.0, 3, 27.0], "dog": [Vector2(576, 520), 192.0, 1, 25.0], "wolf": [Vector2(768, 520), 208.0, 1, 29.0]}
const STRIDE: Dictionary = {"sheep": 14.4, "dog": 38.9, "wolf": 38.9}       # the ground one cycle of the legs covers
const REST: Dictionary = {"sheep": 0.25, "dog": 0.18, "wolf": 0.18}         # where in the cycle every foot is under its shoulder
const TAIL_ROOT: Vector2 = Vector2(-13.0, 0.0)

const SIZE: float = 0.86            # all three drawn at this scale of the numbers above
# and the dog and the wolf at this: NOSE TO TAIL WITHIN ONE CELL (2026-11-13; 1.6 cells long, they read as lying across two)
const BEAST_SIZE: float = 0.94
# the dog and the wolf STOCKIER across the body than along it: one cell long, they would otherwise be thin gray strokes on
# a phone's zoomed-out board (the poster, where they are large, sets a plain scale)
const BEAST_GIRTH: float = 1.6

var kind: String = "dog"
var _t: float = 0.0
var _phase: float = 0.0
var _was: Vector2 = Vector2.INF
var _shown: Vector3 = Vector3(-1, -1, 1e9)       # the legs' frame, the tail's, the heading: as last drawn
var _contour: Node2D = null
static var _gold: ShaderMaterial = null


func _ready() -> void:
	RELIEF.skin(self)
	var hs: Vector2 = (get_parent() as Node2D).scale
	var k: float = SIZE * (1.0 if kind == "sheep" else BEAST_SIZE)
	scale = Vector2(k / maxf(hs.x, 0.001), k * (1.0 if kind == "sheep" else BEAST_GIRTH) / maxf(hs.y, 0.001))
	_t = float(posmod(hash(get_instance_id()), 1000)) * 0.01
	_phase = REST[kind]
	if kind == "dog":
		_contour = Node2D.new()
		_contour.show_behind_parent = true
		_contour.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		if _gold == null:
			_gold = ShaderMaterial.new()
			_gold.shader = preload("res://wolves/scripts/contour.gdshader")
		_contour.material = _gold
		_contour.draw.connect(_draw_contour)
		add_child(_contour)


func _process(delta: float) -> void:
	_t += delta
	var here: Vector2 = global_position
	var went: float = 0.0
	if _was != Vector2.INF:
		went = global_transform.affine_inverse().basis_xform(here - _was).x
	_was = here
	if absf(went) > 0.02 and absf(went) < 40.0:
		_phase = fposmod(_phase + went / float(STRIDE[kind]), 1.0)
	else:
		# standing: the feet come back under the body, by the shorter way (two of its places are alike, half a cycle apart)
		var off: float = fposmod(_phase - float(REST[kind]) + 0.25, 0.5) - 0.25
		_phase = fposmod(_phase - signf(off) * minf(absf(off), delta * 0.9), 1.0)
	var now: Vector3 = Vector3(_leg_frame(), _tail_frame(), global_rotation)
	if kind == "wolf" or now.x != _shown.x or now.y != _shown.y or absf(angle_difference(now.z, _shown.z)) > 0.03:
		_shown = now
		queue_redraw()
	if _contour != null:
		var a: float = _marked()
		_contour.visible = a > 0.0
		if a > 0.0:
			_contour.modulate.a = a
			_contour.queue_redraw()


func _leg_frame() -> int:
	return roundi(_phase * float(FRAMES)) % FRAMES


func _tail_frame() -> int:
	return int(_t * 9.0 / TAU * float(FRAMES)) % FRAMES if kind == "dog" else 0


func _draw() -> void:
	var fleece: int = posmod(hash(get_instance_id()), 3) if kind == "sheep" else 0
	var legs: int = _leg_frame()
	# the shadow falls to the screen's lower right whichever way the animal faces
	var fall: Vector2 = Vector2(2.6, 4.0).rotated(-global_rotation) / Vector2(1.0, scale.y / maxf(scale.x, 0.001) * _head_ratio())
	RELIEF.cast(self, PIC, LEGS[kind], legs, fall * 0.4, 1.0, 0.35)
	RELIEF.cast(self, PIC, BODY[kind], fleece, fall, 1.0, 0.45)
	RELIEF.stamp(self, PIC, LEGS[kind], legs, Vector2.ZERO, 1.0)
	if kind != "sheep":
		_put_tail(self, fall)
	RELIEF.stamp(self, PIC, BODY[kind], fleece, Vector2.ZERO, 1.0)


func _head_ratio() -> float:
	var hs: Vector2 = (get_parent() as Node2D).scale
	return hs.y / maxf(hs.x, 0.001)


# the dog's wags as a wave down its length (its frames); the wolf's sways slowly from its root, turned smoothly
func _put_tail(ci: CanvasItem, fall: Vector2) -> void:
	var turn: float = 0.0 if kind == "dog" else 0.20 * sin(_t * 2.4)
	ci.draw_set_transform(TAIL_ROOT, turn, Vector2.ONE)
	if ci == self:
		RELIEF.cast(ci, PIC, TAIL[kind], _tail_frame(), -TAIL_ROOT + fall.rotated(-turn), 1.0, 0.35)
	RELIEF.stamp(ci, PIC, TAIL[kind], _tail_frame(), -TAIL_ROOT, 1.0)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# The ACTIVE dog's mark (player.gd mark_strength): a gold contour hugging it, legs and wagging tail too, a soft glow outside
# (contour.gdshader widens the pictures' own outline)
func _marked() -> float:
	var dog: Node = get_parent().get_parent() if get_parent() != null else null
	if dog == null or not dog.has_method("mark_strength"):
		return 0.0
	return float(dog.call("mark_strength"))


func _draw_contour() -> void:
	RELIEF.stamp(_contour, PIC, LEGS[kind], _leg_frame(), Vector2.ZERO, 1.0)
	_put_tail(_contour, Vector2.ZERO)
	RELIEF.stamp(_contour, PIC, BODY[kind], 0, Vector2.ZERO, 1.0)
