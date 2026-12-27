class_name BlockArt
extends Node2D
const UNSEEN: GDScript = preload("res://scripts/unseen.gd")

# The drawn look of the BRICK blocks: any Sprite2D showing art/bricks1-3.png. It shows in Detour; Gorilla, Storm, Wolves and
# Mind Palace draw props of their own instead. A PIER OF BRICK SEEN FROM ABOVE (2026-12-24): its top -- a ring of
# bricks on edge round a mortar bed -- raised over the floor, its south face in courses below that, and its shadow on
# the floor, down and to the right. It was three courses of a wall's FACE lying flat on the floor.
# The three textures stay three distinct TYPES, as the old images were (the author, 2026-10-29): deep red
# long bricks; pale pink narrow bricks; red bricks with sandy ones mixed in (`STYLES`), all in one
# mortar.
#
# Hooked like DockArt: `MainGlobals` hands every Sprite2D entering the tree to `dress()`. The art is
# the sprite's CHILD, so it shows, hides, moves, scales and tints with it however a game drives it,
# and the sprite's own pixels are hidden with self_modulate.

const TEXTURES: Dictionary = {
	"res://art/bricks1.png": 0,
	"res://art/bricks2.png": 1,
	"res://art/bricks3.png": 2,
}
const HALF: float = 16.0
const KINDS: int = 3
# SCULPTED since 2026-12-24 (devtools/make_bricks.py, scripts/relief.gd): two of each kind in one picture, so every pier on a
# board is drawn in the one call (drawn brick by brick it was 54 each). All in one mortar: with a pale mortar on one and a dark
# one on another, the pale one read as a framed block and the others did not (the author, 2026-10-29).
const RELIEF: GDScript = preload("res://scripts/relief.gd")
const PIC: Texture2D = preload("res://art/actors/bricks.png")
const PIERS: Array = [Vector2(0, 0), 160.0, 3, 21]

var variant: int = 0
# Detour (parkem) has ONE brick sprite per cell, always bricks1.png: there the type is picked from
# the cell's place on the board instead, so its walls mix all three types like the other games.
var by_place: bool = false


static func dress(spr: Sprite2D) -> void:
	if spr.texture == null or spr.has_node("BlockArt"):
		return
	var v = TEXTURES.get(spr.texture.resource_path)
	if v == null:
		return
	var art: BlockArt = BlockArt.new()
	art.name = "BlockArt"
	art.variant = int(v)
	art.by_place = String(spr.name) == "Bricks"
	# drawn in the 32 px the images were made at, whatever size they were shown
	art.scale = Vector2(spr.texture.get_width(), spr.texture.get_height()) / (HALF * 2.0)
	spr.self_modulate = Color(1, 1, 1, 0)
	UNSEEN.mute(spr)
	spr.add_child(art)


func _ready() -> void:
	RELIEF.skin(self)


func _draw() -> void:
	var cell: Vector2i = Vector2i((global_position / 40.0).floor())
	if by_place:
		variant = posmod(cell.x * 7 + cell.y * 13 + (cell.x * cell.y) % 5, KINDS)
	# always upright on the screen, whichever way the sprite is turned
	draw_set_transform(Vector2.ZERO, -global_rotation, Vector2.ONE)
	var frame: int = variant % KINDS * 2 + posmod(cell.x + cell.y * 3, 2)
	# the shadow on the floor, down and to the right, softening as it goes
	for k in 3:
		RELIEF.cast(self, PIC, PIERS, frame, Vector2(2.2, 1.5) * float(k + 1), 1.0, 0.20)
	RELIEF.stamp(self, PIC, PIERS, frame, Vector2.ZERO, 1.0, Color.WHITE)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
