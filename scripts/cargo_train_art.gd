class_name CargoTrainArt
extends Node2D
const UNSEEN: GDScript = preload("res://scripts/unseen.gd")

# The drawn look of the route games' vehicles (Headlights `delemfp`, Dispatch `deliverem`,
# Guidem): an engine at the front, a flatbed cart per packet with its load on it, and a
# closed van at the back. Drawn top-down, facing +x, sized for the 40 px tile.
#
# It replaces the old sprites (a face for the head, flat tinted shapes for the packets and a wheel
# sprite for the tail) WITHOUT touching how the agent moves them: the agent still positions and
# turns its `Head`, its bodies and its `Tail`, and a part with `follow` set copies that node every
# frame (at a raised process_priority, so after the agent has moved it -- the same trick as
# `line_backing.gd`). The followed sprite is made invisible with its self_modulate, so its own
# show()/hide() still decides whether the part is drawn.
#
# SCULPTED since 2026-12-24 (devtools/make_trucks.py, scripts/relief.gd): one picture of six vehicles, lit from the SCREEN's
# top left whatever the heading, taking the train's own color; two quads a part (it was ~17 polygons).

enum Kind { ENGINE, WAGON, VAN }

const CARGO_KINDS: int = 4    # parcel, crate, drums, sack

const RELIEF: GDScript = preload("res://scripts/relief.gd")
const PIC: Texture2D = preload("res://art/actors/trucks.png")
const TRUCKS: Array = [Vector2(0, 0), 176.0, 3, 18]
const SHADOW_OFS: Vector2 = Vector2(2.2, 3.2)       # screen space

var kind: int = Kind.WAGON
var color: Color = Color.WHITE:
	set(value):
		color = value
		queue_redraw()
var cargo: int = 0
# When set, this part sits exactly where `follow` is (see the header). `follow_scale` maps the
# followed sprite's scale onto ours: the old sprites were drawn at 0.25.
var follow: Node2D = null
var follow_scale: float = 4.0
var follow_pose: bool = true

var _last_rot: float = INF


# The drawbar between the parts: the train's own color, so it reads on the dark road (a steel
# gray link was all but invisible), over a dark backing.
static func link_color(c: Color) -> Color:
	return paint(c).lightened(0.12)

# The color a part is painted in: the train's own, but never darker than reads on a dark road (a deep green truck all but sank
# into it). It is made stronger first, and only then paler, so a green stays green.
const DARKEST: float = 0.38
const STRONGEST: float = 0.8

static func paint(c: Color) -> Color:
	var lum: float = c.get_luminance()
	if lum >= DARKEST or lum <= 0.0 or maxf(c.r, maxf(c.g, c.b)) > 0.5:      # (a red or a purple is dark in number only)
		return c
	var k: float = maxf(1.0, minf(DARKEST / lum, STRONGEST / maxf(c.r, maxf(c.g, c.b))))
	var out: Color = Color(c.r * k, c.g * k, c.b * k, c.a)
	lum = out.get_luminance()
	return out if lum >= DARKEST else out.lerp(Color(1.0, 1.0, 1.0, c.a), (DARKEST - lum) / (1.0 - lum))



func _init(_kind: int = Kind.WAGON, _color: Color = Color.WHITE, _cargo: int = 0) -> void:
	kind = _kind
	color = _color
	cargo = _cargo
	process_priority = 100
	RELIEF.skin(self, true)


# `pose` false: copy only visibility, scale and z, and leave position and rotation to the owner
# (the route games pose their parts on a smoothed trail).
func set_follow(node: Node2D, pose: bool = true) -> void:
	follow = node
	follow_pose = pose
	z_index = node.z_index
	node.self_modulate = Color(1.0, 1.0, 1.0, 0.0)
	UNSEEN.mute(node)


func _process(_delta: float) -> void:
	if follow != null and is_instance_valid(follow):
		visible = follow.visible
		if follow_pose:
			global_position = follow.global_position
			rotation = follow.rotation
		scale = follow.scale * follow_scale
		z_index = follow.z_index
	if not is_visible_in_tree():
		return
	# only its shadow depends on where the part points, so redraw on a turn alone
	var gr: float = global_rotation
	if gr == _last_rot:
		return
	_last_rot = gr
	queue_redraw()


# Not a real vehicle: the shape only has to say "this pulls", "this carries", "this closes the train". NO white or cream areas
# anywhere on it: at phone size they outweighed the color, and a cart stopped reading as part of its train.
func _draw() -> void:
	# the shadow falls the same way on SCREEN whatever the heading
	var ofs: Vector2 = get_global_transform().affine_inverse().basis_xform(SHADOW_OFS)
	var frame: int = 0
	match kind:
		Kind.WAGON:
			frame = 1 + cargo % CARGO_KINDS
		Kind.VAN:
			frame = 5
	RELIEF.cast(self, PIC, TRUCKS, frame, ofs, 1.0, 0.42)
	RELIEF.stamp(self, PIC, TRUCKS, frame, Vector2.ZERO, 1.0, paint(color))
