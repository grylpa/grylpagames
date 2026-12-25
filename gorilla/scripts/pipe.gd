extends Area2D

signal pipe_pressed(_board_pos)

var board_pos := Vector2i.ZERO
var game: GenericGameUtil
var has_brick := -1
var has_coin := -1
var show_center_road_path := false
var warp_to_pos: Vector2i

var bricks: Array[Sprite2D] = []
var active_brick = null
var _coin_natural_scale: Vector2 = Vector2.ONE
var _coin_more_scale: float = 1.0

var fences := [false, false, false, false]		# right,bottom,left,top
var fence_objects := [null, null, null, null]	# right,bottom,left,top
var corner_patch: Sprite2D = null				# fills the top-left L-junction; see show_corner_patch()

var wall_texture = preload("res://art/fence_inner_wall.png")
var power_coin_texture = preload("res://art/coin-orange-w-power.png")
var regular_coin_texture = preload("res://art/coin.png")
var worm_hole_texture = preload("res://art/black_hole.png")
var worm_anim: PackedScene = load("res://scenes/worm.tscn")
var no_entry_texture = preload("res://art/red_x.png")
# var no_entry_texture = preload("res://art/blocked_black_hole.png")

var worm_anim_object = null

@onready var floor_sprite = $PipeFloor3
@onready var coin = $PipeCoin1

func _ready() -> void:
	game = GorillaG.game
	bricks = [$PipeBrick1, $PipeBrick2, $PipeBrick3]
	_coin_natural_scale = $PipeCoin1.scale
	# the wormhole is drawn (wormhole_art.gd), shown only while the coin sprite is the wormhole
	var hole: Node2D = preload("res://gorilla/scripts/wormhole_art.gd").new()
	hole.set("hole_texture", worm_hole_texture)
	$PipeCoin1.add_child(hole)
	# The floor one step down, so the level's edge shading (level._add_wall_shade) lies over the floor
	# and under the apple, bricks and fences.
	for fl: Sprite2D in [$PipeFloor1, $PipeFloor2, $PipeFloor3, $PipeImageNoDir, $PipeImageLR, $PipeImage4, $PipeImageURD, $PipeImageRD]:
		fl.z_index = -1
	# the temple's flagstone (temple_floor.gdshader): this tile's own material, told its cell in set_rot
	var fm: ShaderMaterial = ShaderMaterial.new()
	fm.shader = preload("res://gorilla/scripts/temple_floor.gdshader")
	$PipeFloor3.material = fm
	# for dir in 4:
	# 	show_fence(dir, true)
		
# The walls are DRAWN by the level (level._add_temple_walls: thick mossy stone walls on the cell edges,
# 2026-11-12); a cell only keeps which of its sides has one. The bar sprites are no longer made.
func show_fence(dir, _show:bool):
	fences[dir] = _show

# A wall bar is drawn INSIDE its owning cell, along one edge: a right fence covers the strip just
# left of the cell boundary, a bottom fence the strip just above it. So where a wall runs RIGHT
# from a corner and another runs DOWN from the same corner, the two bars only meet at a point and
# the little square of the corner itself is covered by neither — the top-left L is the one
# orientation that breaks. The other three are covered by one bar or the other:
#
#     top-left (broken)   top-right        bottom-left      bottom-right
#        ?----             ----+              +             +----
#        |                     |              |----      ----|
#
# `show_corner_patch()` fills that square with the matching corner of the wall texture itself, so
# whatever shading the wall art has carries through.
static var _wall_px: int = -1

# Thickness of the bar in texture pixels, measured once from the art rather than hardcoded, so it
# stays right if the wall graphic is ever redrawn.
static func _wall_thickness(tex: Texture2D) -> int:
	if _wall_px < 0:
		var img: Image = tex.get_image()
		var row: int = img.get_height() / 2
		var n: int = 0
		for i in range(img.get_width() - 1, -1, -1):
			if img.get_pixel(i, row).a < 0.5:
				break
			n += 1
		_wall_px = clampi(n, 1, img.get_width() / 4)
	return _wall_px

func show_corner_patch(_show: bool) -> void:
	_show = false       # the drawn walls close their own corners (level._add_temple_walls)
	if not _show:
		if corner_patch != null:
			corner_patch.hide()
		return
	if corner_patch == null:
		var w: int = _wall_thickness(wall_texture)
		var tex_size: Vector2 = wall_texture.get_size()
		corner_patch = Sprite2D.new()
		corner_patch.texture = wall_texture
		corner_patch.region_enabled = true
		# the bottom tip of the bar, which is exactly the piece the junction is missing
		corner_patch.region_rect = Rect2(tex_size.x - w, tex_size.y - w, w, w)
		# just outside this cell's top-left corner, where the two neighbours' bars fail to meet
		corner_patch.position = -(tex_size + Vector2(w, w)) * 0.5
		add_child(corner_patch)
	corner_patch.show()

func can_fill():
	return has_brick < 0 and has_coin < 0

var _pulse_tween = null
var _deactivated_sprite = null

# The apples are DRAWN (apple_art.gd); the super-foods and the wormhole keep
# their textures, because one is a sparkling special and the other is not food at all.
const APPLE_ART: GDScript = preload("res://gorilla/scripts/apple_art.gd")
var _food: Node2D = null

func _food_bit() -> Node2D:
	if _food == null or not is_instance_valid(_food):
		_food = APPLE_ART.new()
		_food.z_index = coin.z_index
		_food.position = coin.position
		add_child(_food)
	return _food

func set_coin():	
	if has_coin < 0:
		coin.hide()
		if _food != null and is_instance_valid(_food):
			_food.hide()
	else:
		var coin_text = str(has_coin)
		if has_coin == 1000:
			# THE SUPER-FOODS keep their own texture, marked with the power bolt. It was never a
			# big coin and it must not become a big apple either: size says "more of the same",
			# and this one does something different. The tutorial carries the part size cannot
			# say — that it still has to be eaten before the room is clear.
			if _food != null and is_instance_valid(_food):
				_food.hide()
			coin.texture = power_coin_texture
			coin_text = ""
			_coin_more_scale = 1.5
			if _pulse_tween == null:
				var t := create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
				t.tween_property(coin, "scale", _coin_natural_scale * _coin_more_scale * Vector2(1.2, 1.2), 0.5)
				t.parallel().tween_property(coin, "modulate", Color(1.4, 1.4, 1.4), 0.5)
				t.tween_property(coin, "scale", _coin_natural_scale * _coin_more_scale * Vector2(1.0, 1.0), 0.5)
				t.parallel().tween_property(coin, "modulate", Color(1, 1, 1), 0.5)
				_pulse_tween = t
		elif has_coin >= 2000 and has_coin < 2010:
			if _food != null and is_instance_valid(_food):
				_food.hide()
			coin.texture = worm_hole_texture
			coin_text = ""
			_coin_more_scale = 2.3
			if worm_anim_object == null:
				var anim = worm_anim.instantiate()
				worm_anim_object = anim
				anim.z_index = 20
				var s:float = 16.0 / 248.0
				anim.scale = Vector2(s,s)
				anim.position = Vector2(0, -2)
				anim.modulate = Color("#ffbf66")
				anim.frame = has_coin % 2000
				anim.speed_scale = 1.2
				anim.play("r2l")
				add_child(anim)
			worm_anim_object.show()
			# if _pulse_tween == null:
			# 	var t := create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			# 	t.tween_property(coin, "scale", _coin_natural_scale * _coin_more_scale * Vector2(1.2, 1.2), 0.5)
			# 	t.parallel().tween_property(coin, "modulate", Color(1.4, 1.4, 1.4), 0.5)
			# 	t.tween_property(coin, "scale", _coin_natural_scale * _coin_more_scale * Vector2(1.0, 1.0), 0.5)
			# 	t.parallel().tween_property(coin, "modulate", Color(1, 1, 1), 0.5)
			# 	_pulse_tween = t
		else:
			# An ordinary piece of food: drawn, and the sprite stays hidden.
			coin.hide()
			var fbr: Node2D = _food_bit()
			fbr.scale = Vector2.ONE
			fbr.modulate = Color(1, 1, 1, 1)
			fbr.show()
			fbr.queue_redraw()
			_coin_more_scale = 1.0
			%CoinLabelShadow.text = ""
			%CoinLabelText.text = ""
			return
		coin.show()
		coin.scale = _coin_natural_scale * _coin_more_scale
		coin.modulate = Color(1,1,1,1)
		%CoinLabelShadow.text = coin_text
		%CoinLabelText.text = coin_text

var _wormhole_active := true
func deactivate_wormhole():
	_wormhole_active = false
	worm_anim_object.stop()
	
	if _deactivated_sprite == null:
		_deactivated_sprite = Sprite2D.new()
		_deactivated_sprite.texture = no_entry_texture
		# _deactivated_sprite.modulate = Color("#ffbf66")
		var s = 20.0 / 256.0
		_deactivated_sprite.scale = Vector2(s,s)
		add_child(_deactivated_sprite)
		_deactivated_sprite.z_index = 9
	_deactivated_sprite.show()
	coin.modulate = Color(1, 1, 1, 0.8)
	var t = MainGlobals.make_tween().bind_node(self)
	coin.modulate = Color(1,1,1,0.2)
	t.tween_property(coin, "modulate", Color(1, 1, 1, 1), 5)
	t.tween_callback(func(): 
		_wormhole_active = true
		_deactivated_sprite.hide()
		worm_anim_object.play()
	)

var warping := false
var warping_tween = null
func set_warping(activate:bool, start_small:bool = false):
	if activate and warping_tween == null and !warping:
		warping = true
		var scales:Array = [1.2, 0.8]
		var i:int = 1 if start_small else 0
		var t := create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		t.tween_property(coin, "scale", _coin_natural_scale * _coin_more_scale * scales[i]  , 0.5)
		t.tween_property(coin, "scale", _coin_natural_scale * _coin_more_scale * scales[1-i], 0.5)
		warping_tween = t
	elif !activate:
		if warping_tween != null:
			warping_tween.kill()
			warping_tween = null
		coin.scale = _coin_natural_scale * _coin_more_scale
		warping = false
	
func is_wormhole_active() -> bool:
	return _wormhole_active

func is_wormhole():
	return has_coin >= 2000 and has_coin < 2010

func is_power_coin():
	return has_coin == 1000

func remove_coin():
	has_coin = -1
	coin.hide()
	coin.scale = _coin_natural_scale * _coin_more_scale
	coin.modulate = Color(1,1,1,1)
	if _pulse_tween != null:
		_pulse_tween.kill()
		_pulse_tween = null

func set_coin_age(ratio: float):
	if has_coin < 0:
		return
	var remaining: float = clamp(1.0 - ratio, 0.0, 1.0)
	coin.modulate.a = lerpf(0.15, 1.0, remaining)
	var s: float = lerpf(0.4, 1.0, remaining)
	$PipeCoin1.scale = _coin_natural_scale * s * _coin_more_scale

func show_dir_floor(board):
	var p = board_pos
	var r = p.x+1 < game.board_size.x and board[p.y][p.x+1].ispipe
	var d = p.y+1 < game.board_size.y and board[p.y+1][p.x].ispipe
	var l = p.x > 0 and board[p.y][p.x-1].ispipe
	var u = p.y > 0 and board[p.y-1][p.x].ispipe
	$PipeImageLR.hide()
	$PipeImage4.hide()
	$PipeImageURD.hide()
	$PipeImageRD.hide()
	if !show_center_road_path:
		return

	$PipeImageLR.z_index = 1
	$PipeImage4.z_index = 1
	$PipeImageURD.z_index = 1
	$PipeImageRD.z_index = 1

	if d and u and r and l:
		$PipeImage4.show()
	elif d and r and l:
		$PipeImageURD.show()
		$PipeImageURD.rotation = PI/2.0
	elif d and r and u:
		$PipeImageURD.show()
		$PipeImageURD.rotation = 0
	elif u and r and l:
		$PipeImageURD.show()
		$PipeImageURD.rotation = -PI/2.0
	elif d and l and u:
		$PipeImageURD.show()
		$PipeImageURD.rotation = PI		
	elif d and u:
		$PipeImageLR.show()
		$PipeImageLR.rotation = PI/2.0
	elif r and l:
		$PipeImageLR.show()
		$PipeImageLR.rotation = 0
	elif d and r:
		$PipeImageRD.show()
		$PipeImageRD.rotation = 0
	elif d and l:
		$PipeImageRD.show()
		$PipeImageRD.rotation = PI/2.0
	elif u and l:
		$PipeImageRD.show()
		$PipeImageRD.rotation = PI
	elif u and r:
		$PipeImageRD.show()
		$PipeImageRD.rotation = -PI/2.0
	elif d or u:
		$PipeImageLR.show()
		$PipeImageLR.rotation = PI/2.0
	elif r or l:
		$PipeImageLR.show()
		$PipeImageLR.rotation = 0
	# floor_sprite.hide()

func set_rot(board):
	var p = board_pos
	if $PipeFloor3.material is ShaderMaterial:
		($PipeFloor3.material as ShaderMaterial).set_shader_parameter("cell", Vector2(p))
	set_coin()
	if board[p.y][p.x].room_id >= 0:
		if game != null and game.zoomed_in:
			floor_sprite.modulate = game.color_by_index(board[p.y][p.x].room_id).darkened(0.3)
			if has_brick >= 0 and not bricks.is_empty():
				if active_brick == null:
					seed(MainGlobals.timeus())
					active_brick = bricks[has_brick % bricks.size()]
				active_brick.show()
				active_brick.z_index = 2
		else:
			if board[p.y][p.x].color_idx >= 0:
				floor_sprite.modulate = game.color_by_index(board[p.y][p.x].color_idx)
			else:
				floor_sprite.modulate = Color.from_rgba8(65, 65, 65, 255)
			if active_brick != null:
				active_brick.hide()
		show_dir_floor(board)
		return
	else:
		$PipeFloor1.hide()
		$PipeFloor2.hide()
		$PipeFloor3.hide()
		$PipeImageNoDir.show()
		show_dir_floor(board)

	if has_brick >= 0 and !bricks.is_empty():
		if active_brick == null:
			seed(MainGlobals.timeus())
			active_brick = bricks[has_brick % bricks.size()]
			active_brick.show()
			active_brick.z_index = 2

func _on_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if event.is_action_pressed("lclick"):
		pipe_pressed.emit(board_pos)
