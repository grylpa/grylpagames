@tool
extends Control

signal button_pressed

@export var close_icon: Texture2D:
	set(value):
		close_icon = value
		if is_inside_tree():
			_update_theme()

@export var icon_color: Color = Color.WHITE:
	set(value):
		icon_color = value
		if is_inside_tree():
			_update_theme()

@export var disabled_icon_color: Color = Color.GRAY:
	set(value):
		disabled_icon_color = value
		if is_inside_tree():
			_update_theme()
						
@export var text_color: Color = Color.WHITE:
	set(value):
		text_color = value
		if is_inside_tree():
			_update_theme()

@export var font_size: int = 32:
	set(value):
		font_size = value
		if is_inside_tree():
			_update_theme()

@onready var button_node: Button = %ButtonX

func _ready():
	_update_theme()

func _update_theme():
	if !is_instance_valid(button_node):
		return

	button_node.add_theme_color_override("font_color", text_color)
	# The X is the other end of the screen's header, and the title beside it is scaled on mobile.
	# Left at its desktop size it shrinks against everything around it — and this runs from _ready(),
	# AFTER the app's automatic type pass, so a plain override here would undo that pass as well.
	if Engine.is_editor_hint():
		button_node.add_theme_font_size_override("font_size", font_size)
	else:
		MainGlobals.set_font_size(button_node, font_size)
		# The X the player sees is an ICON (art/x32.png, 32x32 native), which no type scale reaches,
		# and it sat in a 48x48 button looking small beside a title that had grown.
		#
		# `expand_icon` fills the box it already has — 32 to 48, half again as big — WITHOUT changing
		# any geometry. Growing custom_minimum_size alone put the button past its anchored 56-unit
		# slot and off the right edge of the screen: _fit_phone moves the slot with it.
		button_node.expand_icon = MainGlobals.is_mobile()
		if MainGlobals.is_mobile():
			_fit_phone()

	if close_icon:
		button_node.icon = close_icon
	if not Engine.is_editor_hint():
		_use_drawn_glyph()
	button_node.add_theme_color_override("icon_normal_color", icon_color)
	button_node.add_theme_color_override("icon_hover_color", icon_color)
	button_node.add_theme_color_override("icon_pressed_color", icon_color)
	button_node.add_theme_color_override("icon_disabled_color", disabled_icon_color)


# ON A PHONE the X is a disc of 68 (it was 42, 4 mm) in a tap area of 88 reaching into the corner (2026-12-27, the
# author: "all X buttons" too small). The headers beside it are about 88 tall there.
const PHONE_TAP: float = 88.0
const PHONE_DISC: float = 68.0

func set_tap_height(h: float) -> void:
	$MarginContainer.offset_bottom = maxf(h, PHONE_TAP) if MainGlobals.is_mobile() else h

func _fit_phone() -> void:
	var mc: MarginContainer = $MarginContainer
	for side: String in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		mc.add_theme_constant_override(side, 0)
	button_node.custom_minimum_size = Vector2(PHONE_TAP, PHONE_TAP)
	mc.offset_left = -PHONE_TAP
	mc.offset_bottom = PHONE_TAP

func _on_button_x_pressed() -> void:
	button_pressed.emit()


func _on_margin_container_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		button_node.pressed.emit()


# THE X IS DRAWN, not the 32-px icon (2026-12-04, the author: "not very nice" -- a blocky bitmap X, a little soft
# when scaled up): a round button, a faint disc with a hairline ring in the accent, and two strokes with round
# ends, crisp at any size. It brightens under the pointer and sinks a little while pressed.
var _glyph: Control = null

func _use_drawn_glyph() -> void:
	button_node.icon = null
	button_node.text = ""
	if _glyph == null:
		_glyph = XGlyph.new()
		_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_glyph.set_anchors_preset(Control.PRESET_FULL_RECT)
		button_node.add_child(_glyph)
		_glyph.btn = button_node
		button_node.mouse_entered.connect(_glyph.queue_redraw)
		button_node.mouse_exited.connect(_glyph.queue_redraw)
		button_node.button_down.connect(_glyph.queue_redraw)
		button_node.button_up.connect(_glyph.queue_redraw)
	(_glyph as XGlyph).ink = icon_color
	_glyph.queue_redraw()


class XGlyph extends Control:
	var ink: Color = Color.WHITE
	var btn: Button = null

	func _draw() -> void:
		var hot: bool = btn != null and btn.is_hovered()
		var down: bool = btn != null and btn.is_pressed()
		var c: Vector2 = size * 0.5 + (Vector2(0, 1) if down else Vector2.ZERO)
		var r: float = (PHONE_DISC if MainGlobals.is_mobile() else minf(size.x, size.y) - 6.0) * 0.5
		if r <= 4.0:
			return
		# a soft shadow, the disc, a lighter top half, the ring
		draw_circle(c + Vector2(0, 1.5), r + 1.0, Color(0, 0, 0, 0.28), true, -1.0, true)
		var disc: Color = Color(0.10, 0.12, 0.17, 0.82) if not hot else Color(0.16, 0.18, 0.24, 0.92)
		draw_circle(c, r, disc, true, -1.0, true)
		draw_arc(c, r - 1.5, PI * 1.08, PI * 1.92, 24, Color(1, 1, 1, 0.07), 2.0, true)
		draw_arc(c, r, 0.0, TAU, 48, Color(ink.r, ink.g, ink.b, 0.75 if hot else 0.45), 1.5, true)
		# the X
		var arm: float = r * 0.38
		var w: float = maxf(2.0, r * 0.14)
		var col: Color = ink if not down else ink.darkened(0.25)
		for d: Vector2 in [Vector2(1, 1), Vector2(1, -1)]:
			var a: Vector2 = c - d * arm
			var b: Vector2 = c + d * arm
			draw_line(a, b, col, w, true)
			draw_circle(a, w * 0.5, col, true, -1.0, true)
			draw_circle(b, w * 0.5, col, true, -1.0, true)
