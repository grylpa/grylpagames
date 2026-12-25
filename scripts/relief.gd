extends RefCounted

# DRAWING SCULPTED THINGS FROM THEIR RELIEF PICTURES (2026-12-24; devtools/relief.py makes them, relief.gdshader lights them):
# any CanvasItem whose material is `skin()` stamps frames of a sheet in its _draw. Load by path.
#   a sheet: [its corner in the picture, a frame's side in pixels, frames in a row, half a frame's side in the thing's units]

const SHADER: Shader = preload("res://scripts/relief.gdshader")
static var _skin: ShaderMaterial = null


static func skin(ci: CanvasItem) -> void:
	if _skin == null:
		_skin = ShaderMaterial.new()
		_skin.shader = SHADER
	ci.material = _skin
	ci.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


# k: how many of the drawing's units one of the thing's is; col: the actor's own color, its alpha the whole's
static func stamp(ci: CanvasItem, pic: Texture2D, sheet: Array, frame: int, at: Vector2, k: float, col: Color = Color.WHITE) -> void:
	var side: float = sheet[1]
	var row: int = sheet[2]
	var half: float = float(sheet[3]) * k
	var src: Vector2 = Vector2(sheet[0]) + Vector2(float(frame % row), float(frame / row)) * side
	ci.draw_texture_rect_region(pic, Rect2(at - Vector2(half, half), Vector2(half, half) * 2.0), Rect2(src, Vector2(side, side)), col)


# its shadow: the same outline, blurred (the shader takes pure black for "a shadow")
static func cast(ci: CanvasItem, pic: Texture2D, sheet: Array, frame: int, at: Vector2, k: float, strength: float) -> void:
	stamp(ci, pic, sheet, frame, at, k, Color(0, 0, 0, strength))
