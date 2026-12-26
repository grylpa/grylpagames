class_name PneumoCapsuleArt
extends Node2D
const UNSEEN: GDScript = preload("res://scripts/unseen.gd")

# The drawn look of pneumo's capsules: pneumatic-post canisters seen from above, facing +x. They
# were one 30x25 sprite sheet (art/tube_anim_frames.png) tinted per capsule, for the lead capsule
# and its packets alike.
#
#  - a cylinder in the capsule's color: shaded across its width with a highlight along its length,
#    toward the light (the screen's top left, whatever way it faces)
#  - steel end caps with dark seal rings, as the real ones have to seal against the tube
#  - a label band in a light shade of its color, that drifts slowly round the canister with the
#    distance it travels (rolling, without the strobing a pattern of stripes gives at phone size)
#  - the LEAD capsule: a domed nose with two small lamps instead of a front cap, so the front of
#    each train reads at a glance
#
# It follows a carrier the agent already moves, turns, squashes and tints (the Head sprite, or a
# packet's TubeAnimation node): a SIBLING that copies its transform, visibility, z and color every
# frame, after it has moved (raised process_priority). The carrier's own sprite is hidden with
# self_modulate. So the bounce squash, the arc turning and set_color() all still apply untouched.

const LEN: float = 15.0          # half length, along x
const RAD: float = 10.5          # half width
const SHADOW_OFS: Vector2 = Vector2(2.2, 3.3)
# sculpted since 2026-12-24 (devtools/make_doors.py, scripts/relief.gd): steel ends, rubber seal rings, two lamps in the nose
const RELIEF: GDScript = preload("res://scripts/relief.gd")
const PIC: Texture2D = preload("res://pneumo/art/capsule.png")
const CANISTER: Array = [Vector2(0, 0), 192.0, 1, 18]
const BAND: Array = [Vector2(192, 0), 80.0, 1, 8]
# THE ROLL DOES NOT SPEED UP WITH THE CAPSULE (2026-11-12): the band turned 0.035 per unit traveled, so a
# level-9 capsule at 4x spun nine turns a second and strobed. It now turns at ROLL_PER_S whenever the
# capsule is moving, at any speed, and at IDLE_ROLL_PER_S while it waits to be thrown.
const ROLL_PER_S: float = 1.6
const IDLE_ROLL_PER_S: float = 0.6

var carrier: Node2D = null
var sprite: CanvasItem = null       # the carrier's own picture, hidden
var lead: bool = false
var _roll: float = 0.0
var _last_pos: Vector2 = Vector2.INF
var _born: float = 0.0              # it lights up in its dispatcher in a moment, not in one frame
const BORN_S: float = 0.18


static func attach(_carrier: Node2D, _sprite: CanvasItem, _lead: bool) -> PneumoCapsuleArt:
	var art: PneumoCapsuleArt = PneumoCapsuleArt.new()
	art.carrier = _carrier
	art.sprite = _sprite
	art.lead = _lead
	art.process_priority = 100
	art._roll = randf()
	RELIEF.skin(art, true)
	_sprite.self_modulate = Color(1, 1, 1, 0)
	UNSEEN.mute(_sprite)
	var host: Node = _carrier.get_parent()
	host.add_child(art)
	host.move_child(art, _carrier.get_index() + 1)
	art._follow()
	art._follow.call_deferred()        # and once more when it has been put in its place: it lay the wrong way for its first frame
	return art


func _follow() -> void:
	visible = carrier.visible
	position = carrier.position
	rotation = carrier.rotation
	scale = carrier.scale
	# and its fade (a capsule going into its receiver fades part by part; _hue() keeps the color opaque)
	modulate.a = carrier.modulate.a * _born
	z_index = carrier.z_index
	z_as_relative = carrier.z_as_relative


func _process(delta: float) -> void:
	if not is_instance_valid(carrier):
		queue_free()
		return
	_born = minf(1.0, _born + delta / BORN_S)
	_follow()
	if not is_visible_in_tree():
		return
	var gp: Vector2 = global_position
	if _last_pos != Vector2.INF and gp.distance_to(_last_pos) > 0.05:
		_roll = fposmod(_roll + delta * ROLL_PER_S, 1.0)
	_last_pos = gp
	# WAITING TO BE THROWN, IT TURNS IN PLACE (2026-11-12): the band only turned with travel, so a capsule
	# waiting in its dispatcher's mouth for the start sat dead still. Not while the game is paused.
	var agent: Node = carrier.get_parent()
	if agent != null and agent.get("is_moving") == false and not PneumoG.game.paused():
		_roll = fposmod(_roll + delta * IDLE_ROLL_PER_S, 1.0)
	queue_redraw()


func _hue() -> Color:
	var c: Color = carrier.modulate
	return Color(c.r, c.g, c.b, 1.0)


func _draw() -> void:
	var hue: Color = _hue()
	# its shadow on the duct's floor, a little apart from the canister: it rides inside the tube
	RELIEF.cast(self, PIC, CANISTER, 0, get_global_transform().affine_inverse().basis_xform(SHADOW_OFS), 1.03, 0.34)
	RELIEF.stamp(self, PIC, CANISTER, 0, Vector2.ZERO, 1.0, hue)
	# the label rolling round the canister: it crosses the visible width as the capsule travels, narrowing toward the edges
	# where the cylinder turns away, hidden on the far side
	var up: float = cos(_roll * TAU)
	if up > 0.06:
		draw_set_transform(Vector2(0.0, sin(_roll * TAU) * RAD * 0.86), 0.0, Vector2(1.0, up))
		RELIEF.stamp(self, PIC, BAND, 0, Vector2.ZERO, 1.0, hue)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
