extends MeshInstance2D

# THE STARS OF THE CHOOSER'S LIST (2026-12-27), over a sky that is drawn once (chooser_table.gdshader, style 3). They were in that shader, which
# looked round every pixel for 27 stars that might reach it: 35 ms a frame on a mid-range phone, 30 frames a second with nothing else going on.
# Here each star is a small square of one mesh, moved by night_sky.gdshader: the same stars, as many and as bright.

const SKY: Shader = preload("res://scripts/night_sky.gdshader")
# a depth: the cell a star has to itself, the share of cells that have one, and how much larger than the least a star may be
const DEPTHS: Array[Vector3] = [Vector3(34.0, 0.55, 0.6), Vector3(70.0, 0.45, 1.0), Vector3(130.0, 0.40, 1.6)]
const LEAST: float = 0.6
const LARGEST: float = 2.6                             # (sizes go in a color, 0..1: the shader multiplies by this)

func _init() -> void:
	name = "NightSky"
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = SKY
	material = mat


func fit(area: Vector2) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	var at: PackedVector2Array = PackedVector2Array()
	var corners: PackedVector2Array = PackedVector2Array()
	var says: PackedColorArray = PackedColorArray()
	var order: PackedInt32Array = PackedInt32Array()
	var boxes: PackedVector2Array = PackedVector2Array()
	for depth: int in DEPTHS.size() + 1:
		var spots: Array[Vector2] = []
		if depth < DEPTHS.size():
			var cell: float = DEPTHS[depth].x
			var across: Vector2i = Vector2i(ceili((area.x + 20.0) / cell), ceili((area.y + 20.0) / cell))
			boxes.append(Vector2(across) * cell)
			for i: int in across.x * across.y:
				if rng.randf() < DEPTHS[depth].y:
					@warning_ignore("integer_division")
					spots.append(Vector2(float(i % across.x) + rng.randf(), float(i / across.x) + rng.randf()) * cell)
		else:
			spots.append(Vector2.ZERO)             # the shooting star
		for spot: Vector2 in spots:
			var wide: float = 0.0 if depth == DEPTHS.size() else LEAST + DEPTHS[depth].z * rng.randf()
			var say: Color = Color(wide / LARGEST, 0.5 + 0.5 * rng.randf(), rng.randf() * 0.55, depth / 3.0)
			var first: int = at.size()
			for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				at.append(spot)
				corners.append(c)
				says.append(say)
			order.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	var parts: Array = []
	parts.resize(Mesh.ARRAY_MAX)
	parts[Mesh.ARRAY_VERTEX] = at
	parts[Mesh.ARRAY_TEX_UV] = corners
	parts[Mesh.ARRAY_COLOR] = says
	parts[Mesh.ARRAY_INDEX] = order
	var sky: ArrayMesh = ArrayMesh.new()
	sky.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
	sky.custom_aabb = AABB(Vector3.ZERO, Vector3(area.x, area.y, 1.0))
	mesh = sky
	var mat: ShaderMaterial = material as ShaderMaterial
	mat.set_shader_parameter("px_size", area)
	mat.set_shader_parameter("box", boxes)
