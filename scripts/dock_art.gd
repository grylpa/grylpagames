class_name DockArt
extends Node2D

# ONE look for every dock in every route game -- the senders, receivers, numbered docks and depots
# of taxi, Detour (parkem), Valet (guidem), pneumo, Lights Out, Storm, Wolves, Mind Palace,
# Headlights (delemfp) and Dispatch (deliverem). They used six trapezoid images, each with its own
# colors, so an arrow could be dark brown on one dock, gray on another and white on a third.
#
# A dock is a BEACON PAD: a lit pill lying ACROSS the end of the road, wider than the road, joined
# to it by a short neck. What it carries says what it is:
#   - a sender, receiver or plain dock: three chevrons in a row, pointing the way things flow (into
#     the board for a sender, out of it for a receiver -- its node is turned half round). On an
#     ACTIVE dock (a tinted sender/receiver) they light up one after another, running the way
#     things flow, like runway lights -- a step brighter, never glaring; on an idle dock they stand still, so a board full of idle
#     docks stays calm and the live ones are the ones that move.
#   - a numbered dock: the game's own number Label straight on the pad, in a deep shade of the
#     dock's hue (a dark display panel behind it was dropped: the number alone reads better).
#   - the depot: a roll-up door, three slats.
# It is NOT the trapezoid with a round badge and a chevron any more, nor a bay with a badge: both
# read as the old art redrawn (user, 2026-10-28: "be more original").
#
# THE COLOR: one hue per dock -- the sprite's tint for a tinted image, the color the image had
# baked in otherwise (`TEXTURES`) -- in real colors, not grays multiplied by a tint, so the pad can
# carry a white rim light and lit chevrons can glow past the body's color. Body, neck, chevrons, number
# and glow are all shades of that one hue.
#
# HOW IT GETS THERE: nothing in the games calls this. `MainGlobals` watches nodes entering the tree
# and hands every Sprite2D whose texture is one of `TEXTURES` to `dress()`, which hides the
# sprite's pixels (self_modulate) and adds this as its SIBLING, which then copies the sprite's
# visibility, position, rotation, z and tint every frame. So each game's code still drives its
# docks exactly as before, and a game added later with the same art is dressed too. A sibling, not
# a child: a child would inherit the sprite's tint (no white rim light possible) and its scale (taxi
# draws its docks at 0.8, which made them no wider than its road).
#
# A FADED DOCK (some games show one half see-through): every layer would show through the one
# above, so the glow -- the one layer not covered edge to edge -- is left out.

# SCULPTED AND LIT since 2026-12-24 (devtools/make_docks.py, scripts/relief.gd): an enameled pad in a raised, studded rim, one
# picture taking each dock's own hue. It was a flat pill of ~23 polygons, redrawn every frame on a live dock; now every dock on
# a board shares one picture and one material and they are drawn together.
const RELIEF: GDScript = preload("res://scripts/relief.gd")
const PIC: Texture2D = preload("res://art/actors/docks.png")
const PAD: Array = [Vector2(0, 0), 224.0, 1, 30]
const CHEVRON: Array = [Vector2(224, 0), 80.0, 1, 10]
const DOOR: Array = [Vector2(304, 0), 144.0, 1, 19]
const GLOW: Array = [Vector2(448, 0), 224.0, 1, 42]

enum Kind { FLOW, NUMBER, DEPOT }

# texture -> [kind, baked hue (white = take the sprite's tint), animated when shown]
const TEXTURES: Dictionary = {
	"res://art/target-4x.png": [Kind.FLOW, Color(1.0, 0.58, 0.10), false],
	"res://art/target-no-arrow-4x.png": [Kind.NUMBER, Color(1.0, 0.58, 0.10), false],
	"res://art/receiver-w-circle-4x.png": [Kind.FLOW, Color.WHITE, true],
	"res://art/receiver-w-grad-4x.png": [Kind.FLOW, Color.WHITE, true],
	"res://art/receiver_torquise-4x.png": [Kind.FLOW, Color(0.13, 0.66, 0.60), true],
	"res://art/receiver_torquise-no-arrow-4x.png": [Kind.DEPOT, Color(0.13, 0.66, 0.60), false],
}

# Nodes their game turns half round (rot + PI): +x points OUT of the board for them, so the neck
# goes on -x while the chevrons still point +x (out: a receiver takes things in from the board).
const REVERSED_NAMES: Array = ["ReceiverImage", "DestinationImage"]

# What a game can show inside a dock: while any of it (or the number) is shown, the dock carries
# no chevrons -- an arrow under a bomb, say, was clutter (Lights Out; user, 2026-10-28).
const CONTENT_NAMES: Array = ["TargetBomb", "TargetIcon", "GasStation"]

# The pad sits this far toward the board from the dock's node: centered on it, its outer half ran
# off the screen where a game puts its docks at the very edge (taxi).
const PAD_SHIFT: float = 6.0
const CHEVRONS: Array = [-8.5, 0.0, 8.5]
const RUN_HZ: float = 1.6               # running-light sweeps per second
const SHADOW_OFS: Vector2 = Vector2(1.8, 2.6)
const LABEL_SIZE: int = 23

var kind: int = Kind.FLOW
var base_hue: Color = Color.WHITE
var animated: bool = false
var reversed: bool = false
var sprite: Sprite2D = null
var _label: Label = null
var _contents: Array = []      # things a game shows INSIDE the dock (a bomb, an icon, a gas station)
var _last_key: String = ""


static func dress(spr: Sprite2D) -> void:
	if spr.texture == null or spr.has_meta("dock_art"):
		return
	var spec: Array = TEXTURES.get(spr.texture.resource_path, [])
	if spec.is_empty():
		return
	spr.set_meta("dock_art", true)
	_attach.call_deferred(spr, spec)


static func _attach(spr: Sprite2D, spec: Array) -> void:
	if not is_instance_valid(spr) or spr.get_parent() == null:
		return
	var art: DockArt = DockArt.new()
	art.name = String(spr.name) + "Art"
	art.kind = spec[0]
	art.base_hue = spec[1]
	art.animated = spec[2]
	art.sprite = spr
	art.reversed = String(spr.name) in REVERSED_NAMES
	spr.self_modulate = Color(1, 1, 1, 0)
	var parent: Node = spr.get_parent()
	parent.add_child(art)
	parent.move_child(art, spr.get_index() + 1)
	# every dock with a number Label gets it fitted (Lights Out shows one on its live docks), and
	# notes what else the game can show inside it
	art._label = parent.get_node_or_null("TargetText") as Label
	if art._label != null:
		art._fit_label()
	for n: String in CONTENT_NAMES:
		var cn: CanvasItem = parent.get_node_or_null(n) as CanvasItem
		if cn != null:
			art._contents.append(cn)
	RELIEF.skin(art)
	art._follow()


# The number is the game's own Label, a sibling: it sat at the node's corner at font size 30 and
# spilled off its dock. Center it on the pad, size it to fit, ink it in a deep shade of the dock's hue.
func _fit_label() -> void:
	# taller than the digit: a box shorter than the font's line height pushes the digit down
	var box: Vector2 = Vector2(30.0, 34.0)
	_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_label.size = box
	_label.position = -box * 0.5
	_label.pivot_offset = box * 0.5
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", LABEL_SIZE)
	_label.add_theme_constant_override("outline_size", 0)


func _hue() -> Color:
	var t: Color = sprite.modulate
	return Color(base_hue.r * t.r, base_hue.g * t.g, base_hue.b * t.b, t.a)


func _follow() -> void:
	visible = sprite.visible
	position = sprite.position
	rotation = sprite.rotation
	z_index = sprite.z_index
	z_as_relative = sprite.z_as_relative
	modulate = Color(1, 1, 1, sprite.modulate.a)
	# what the game shows inside the dock goes to the PAD's center (the pad sits toward the board)
	if visible:
		var pad_c: Vector2 = position + Vector2(PAD_SHIFT * (-1.0 if reversed else 1.0), 0.0).rotated(rotation)
		for cn: CanvasItem in _contents:
			if is_instance_valid(cn) and cn is Node2D:
				(cn as Node2D).position = pad_c
	if visible and _label != null and is_instance_valid(_label):
		_label.add_theme_color_override("font_color", _hue().darkened(0.72))
		var side: float = -1.0 if reversed else 1.0
		_label.position = position + Vector2(PAD_SHIFT * side, 0.0).rotated(rotation) - _label.size * 0.5


func _process(_delta: float) -> void:
	if not is_instance_valid(sprite):
		queue_free()
		return
	_follow()
	if not is_visible_in_tree():
		return
	var key: String = "%s|%.3f|%s|%s" % [str(_hue()), global_rotation, str(_faded()),
		str(_has_content())]
	if animated or key != _last_key:
		_last_key = key
		queue_redraw()


func _has_content() -> bool:
	# a number counts only when there is one: Lights Out shows its live docks' label with no text
	if _label != null and is_instance_valid(_label) and _label.visible and not _label.text.strip_edges().is_empty():
		return true
	for cn: CanvasItem in _contents:
		if is_instance_valid(cn) and cn.visible:
			return true
	return false


func _faded() -> bool:
	var a: float = 1.0
	var n: Node = self
	while n is CanvasItem:
		a *= (n as CanvasItem).modulate.a
		n = n.get_parent()
	return a < 0.99


func _draw() -> void:
	var hue: Color = _hue()
	hue.a = 1.0
	var faded: bool = _faded()
	var side: float = -1.0 if reversed else 1.0
	var pc: Vector2 = Vector2(PAD_SHIFT * side, 0.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(side, 1.0))            # (a receiver's neck is on its other side)
	if animated and not faded:
		RELIEF.stamp(self, PIC, GLOW, 0, Vector2.ZERO, 1.0, hue)            # a live dock glows
	if not faded:
		var ofs: Vector2 = get_global_transform().affine_inverse().basis_xform(SHADOW_OFS)
		RELIEF.cast(self, PIC, PAD, 0, Vector2(ofs.x * side, ofs.y), 1.0, 0.45)
	RELIEF.stamp(self, PIC, PAD, 0, Vector2.ZERO, 1.0, hue)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	match kind:
		Kind.NUMBER:
			if not _has_content():          # else the number itself is the dock's mark
				_draw_chevrons(hue, false, pc.x)
		Kind.DEPOT:
			RELIEF.stamp(self, PIC, DOOR, 0, pc, 1.0, hue)
		_:
			if not _has_content():
				_draw_chevrons(hue, animated and visible, pc.x)


# Three raised chevrons along the road, pointing +x (the way things flow; a receiver's node is turned half
# round). Running: each lights in turn, so the light sweeps the way things flow.
func _draw_chevrons(hue: Color, running: bool, cx: float) -> void:
	var phase: float = fposmod(float(Time.get_ticks_msec()) * 0.001 * RUN_HZ, 1.0) * 3.6
	var ink: Color = hue.darkened(0.62)
	for k in CHEVRONS.size():
		var lit: float = 0.0
		if running:
			lit = clampf(1.0 - absf(phase - float(k) - 0.5) * 1.4, 0.0, 1.0)
		# the lit one only a step brighter than the others: near-white was too distracting
		RELIEF.stamp(self, PIC, CHEVRON, 0, Vector2(cx + float(CHEVRONS[k]), 0.0), 0.95, ink.lerp(hue, 0.45 * lit))
