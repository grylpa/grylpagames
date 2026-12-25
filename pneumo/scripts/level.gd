extends CanvasLayer

enum Dirs {right=0,down=1,left=2,up=3}
enum DoorTypes {open=0, backslash=1, slash=2}

var rng = RandomNumberGenerator.new()		

var game: GenericGameUtil

class OneCell:
	var ispipe: bool = false
	var door_type: int = -1
	var istarget: bool = false
	
var start_dispatch: bool = false

# --- tutorial staging (all inert outside tutorial_mode) ---------------------
# Whether the board on screen was built FOR a tutorial. Captured at board-creation time: a win can
# be reported after the coach has finished, when tutorial_mode has already gone false.
var _tutorial_board: bool = false
# Holds the dispatcher, so a second capsule does not arrive behind a caption about the first — and
# cannot collide with it while the player is still being told what a collision costs.
var tutorial_hold_dispatch: bool = false
# Stops the capsules dead. The door steps are ACTION steps, so the game is unpaused and a capsule
# would glide on — off the very door the coach is pointing at — while the player looks for it.
var tutorial_hold_capsules: bool = false
var time_between_dispatches_ms = 5000
var board: Array
var agents = []
var targets = []
var target_positions = []
var target_lobbies = []
var pipes = []
var empties = []
var doors = []
# Transaction ids are handed out from a counter that only ever goes up, and is deliberately NOT
# reset between levels. They used to come from a shuffled pool of `ntargets` ids cycled by index,
# which meant an id could be live twice at once -- and `reset_sender_receiver(id)` clears EVERY
# target holding that id, two seconds after a delivery. A capsule still in flight could therefore
# have its receiver wiped by someone else's delivery, after which the freed target was picked up by
# the next transaction and changed color while the original capsule was still on the board.
var next_transaction_id: int = 1
var agent_start_positions = []
var agent_start_directions = []
var time_started_level_ms = 0
var time_increased_difficulty_ms = 0
var level: int = 0
var max_speed_scale = 1.0
@export var pipe_scene: PackedScene = load("res://pneumo/scenes/pipe.tscn")
@export var empty_scene: PackedScene = load("res://pneumo/scenes/empty_space.tscn")
@export var agent_scene: PackedScene = load("res://pneumo/scenes/agent.tscn")
@export var door_scene: PackedScene = load("res://pneumo/scenes/door.tscn")
@export var target_scene: PackedScene = load("res://pneumo/scenes/target.tscn")

# SOUNDS made for this game (devtools/make_pneumo_sounds.py), for a PNEUMATIC TUBE system -- the old
# set was a car engine, a car crash, a door creak, a bell and an arcade coin. Names in code are the
# old ones: `motor` the system running (a compressor hum, air in the pipes), `dispatch` a capsule
# loaded, `swoosh` a capsule setting off, `door` a junction valve turned (a short clack -- it is the
# player's every move), `delivery` a capsule arriving (whoosh, thud, ding), `explosion` two capsules
# colliding (a hollow metal clang).
var dispatch_audio = preload("res://art/sounds/pneumo_load.ogg")
var delivery_audio = preload("res://art/sounds/pneumo_arrive.ogg")
var door_audio = preload("res://art/sounds/pneumo_valve.ogg")
var motor_audio = preload("res://art/sounds/pneumo_ambient.ogg")
var explosion_audio = preload("res://art/sounds/pneumo_clang.ogg")
var swoosh_audio = preload("res://art/sounds/pneumo_launch.ogg")

signal started_playing
signal sig_level_is_done(didwin:bool)
signal delivered_one
signal collision
# Counted for the session record as well as for the pass test: deliveries per door-turn is the
# efficiency figure, and collisions are the cost of routing two capsules into each other.

func _ready() -> void:
	game = PneumoG.game
	game.sig_time_over.connect(on_time_over)
	level = PneumoG.starting_level
	increase_difficulty(false)

	game.add_sound(self, "door", door_audio, false)
	game.add_sound(self, "motor", motor_audio, true)

	game.add_sound(self, "dispatch", dispatch_audio, false)
	game.add_sound(self, "delivery", delivery_audio, false)
	game.add_sound(self, "explosion", explosion_audio, false)
	game.add_sound(self, "swoosh", swoosh_audio, false)
	for vol: Array in [["motor", -6.0], ["dispatch", -5.0], ["swoosh", -6.0], ["door", -4.0], ["delivery", -3.0]]:
		game.set_sound_volume(vol[0], vol[1])
	_fit_ground_to_board()

func new_game(from_scratch=true):
	_tutorial_board = game.tutorial_mode
	game.level_is_ready = false
	if from_scratch:
		level = PneumoG.starting_level
	increase_difficulty(game.need_to_increase_level)
	game.need_to_increase_level = false
	# The failed level's points go back HERE, on Continue, so the summary card was still read
	# against the score the player had while playing it.
	if _rollback_score_on_next_level:
		_rollback_score_on_next_level = false
		game.score = _score_at_level_start
	_score_at_level_start = game.score
	time_last_dispatch = -10000
	pos_last_dispatch = Vector2i(-1,-1)
	_deliveries = 0
	create_board()
	time_started_level_ms = MainGlobals.timems()
	time_increased_difficulty_ms = time_started_level_ms
	# $HUD.new_game()
	started_playing.emit()
	if not game.tutorial_mode:
		BE.upsert_game_state("Pneumo", 
			{"state":"new","starting_level": level, "num_packets": PneumoG.num_packets})
	if !game.is_sound_playing("motor"):
		game.play_sound("motor")

func _input(event) -> void:
	if MainGlobals.ignore_keyboard_actions:
		return
	if event.is_action_pressed("mainmenu") and not MainGlobals.is_screen_visible("main_menu"):
		game.stop_sound("motor")

func _process(_delta: float) -> void:
	check_agent_collisions()

func add_pipe(p):
	# A dock's lobby cell is added by add_target() AND again by the grid loop when it lies on a
	# grid line; a second tube there drew its glass twice, so the lobbies came out lighter.
	if board[p.y][p.x].ispipe:
		return
	board[p.y][p.x].ispipe = true
	var pipe = pipe_scene.instantiate()
	pipe.board_pos = p
	pipe.position = game.board_to_px(p)
	add_child(pipe)
	pipes.append(pipe)

func add_empty(p):
	var e = empty_scene.instantiate()
	e.board_pos = p
	e.position = game.board_to_px(p)
	add_child(e)
	empties.append(e)
	
func add_target(p, id, show_id=false):
	board[p.y][p.x].istarget = true
	var target = target_scene.instantiate()
	target.position = game.board_to_px(p)
	target.board_pos = p
	target.set_id(id, show_id)
	target.z_index = 100
	add_child(target)
	target.target_pressed.connect(on_clicked_target)
	targets.append(target)
	target_positions.append(p)
	var q = p
	var dir: int = 0
	if p.x == 0: q.x += 1
	if p.x == game.board_size.x - 1: 
		q.x -= 1
		dir = 2
	if p.y == 0: 
		q.y += 1
		dir = 1
	if p.y == game.board_size.y - 1: 
		q.y -= 1
		dir = 3
	target_lobbies.append(q)
	# agent_start_positions.append(p)
	agent_start_positions.append(q)
	target.set_img_rot(dir * PI/2.0)
	agent_start_directions.append(dir)
	add_pipe(q)
	return q

func dist_from_array(p, arr):
	var mind = 1e6
	for a in arr:
		var d = (p - a).length()
		if d < mind:
			mind = d
	return mind
	
func show_hide_walls():
	for e in empties:
		e.show_hide_walls(board)
			
func create_board() -> void:
	_fit_ground_to_board()
	start_dispatch = false
	board.clear()
	for row_index in game.board_size.y:
		var row: Array[OneCell]
		row.resize(game.board_size.x)
		for col_index in game.board_size.x:
			row[col_index] = OneCell.new()
		board.append(row)
	for c in pipes:
		c.queue_free()
	for c in agents:
		c.queue_free()
	for c in doors:
		c.queue_free()
	for c in targets:
		c.queue_free()
	for c in empties:
		c.queue_free()
	pipes.clear()
	empties.clear()
	agents.clear()
	doors.clear()
	targets.clear()
	target_positions.clear()
	target_lobbies.clear()

	agent_start_positions = []
	agent_start_directions = []

	var target_rows = range(2,game.board_size.y-1,2)
	var target_cols = range(2,game.board_size.x-1,2)
	var ntargets = target_rows.size() * 2 + target_cols.size() * 2
	var targetids = range(1, ntargets+1)
	targetids.shuffle()
	var targetidx = 0
	var show_ids = false
	for row in target_rows:
		add_target(Vector2i(0,row), targetids[targetidx], show_ids)
		targetidx += 1
		add_target(Vector2i(game.board_size.x-1,row), targetids[targetidx], show_ids)
		targetidx += 1
	for col in target_cols:
		add_target(Vector2i(col,0), targetids[targetidx], show_ids)
		targetidx += 1
		add_target(Vector2i(col,game.board_size.y-1), targetids[targetidx], show_ids)
		targetidx += 1


	for row in range(1,game.board_size.y-1):
		for col in range(1,game.board_size.x-1):
			if row % 2 == 0 or col % 2 == 0:
				add_pipe(Vector2i(col,row))
	
	for row in game.board_size.y:
		for col in game.board_size.x:
			if !board[row][col].ispipe:
				add_empty(Vector2i(col,row))
	show_hide_walls()
	var floor_node: CanvasItem = get_node_or_null("GrassField") as CanvasItem
	if floor_node != null:
		floor_node.queue_redraw()        # the plain plates under the tubes follow the new board
				
	for pipe in pipes:
		pipe.set_rot(board)

	# add doors			
	var door
	for row in game.board_size.y:
		for col in game.board_size.x:
			var p = Vector2i(col,row)
			if board[p.y][p.x].ispipe:
				var nbranches = 0
				for d in game.DirArray:
					var q = p+d
					if game.in_board(q) and board[q.y][q.x].ispipe:
						nbranches += 1
				if nbranches > 2:
					var door_type
					if !game.in_board(p,2) or game.is_corner(p,3):
						door_type = 0
					else:
						door_type = 0#rng.randi_range(0,2)
						
					board[p.y][p.x].door_type = door_type
					door = door_scene.instantiate()
					door.position = game.board_to_px(p)
					door.set_board_pos(p)
					#door.rotate(door_type * PI/4.0)
					add_child(door)
					door.set_rot(door_type)
					door.door_pressed.connect(on_clicked_door)
					doors.append(door)					
					
	if game.tutorial_mode:
		_tutorial_setup()
	start_dispatch = true
	game.create_fill_screen_camera(self)
	_bake_ground.call_deferred()
	game.level_is_ready = true

# THE BOARD IS ONE PICTURE (2026-12-06; the user: "all games need to be fast on phones, too, and certainly on intels").
# The lawn, the glass tubes and the empty cells never change while a board is played, but were drawn again every frame:
# with the doors, ~14,000 draws a frame at level 6, the game at ~32 fps on a laptop's Intel graphics, and a capsule's
# bounce (a few frames of squash) fell between frames. scripts/still_ground.gd draws them once per board and shows the
# picture; the doors (each a single quad now, scripts/door_art.gd), gates and capsules stay live above. Baked with the
# board, every door tap rebuilt the picture: two slow frames a tap.
var _still: StillGround = null
var _tube_net: ColorRect = null
var _tube_top: DrawnOnce = null
const TUBE_TOP_Z: int = 150        # over the capsules (110), the gates (100) and the doors (10)
const TUBE_NET_SHADER: Shader = preload("res://pneumo/scripts/tube_net.gdshader")

# THE TUBES, ALL AT ONCE (2026-12-07), as worn clear plastic by tube_net.gdshader -- see its header. Each cell's outline
# goes to it as one texel (pipe.gd net_bits; a gate is 2, empty floor 0). TWO LAYERS, so the capsules ride INSIDE: the
# tube's bottom is a rect just above the floor, baked with it (_bake_ground); its top -- body, walls, scratches, shine --
# is drawn once into a picture (DrawnOnce) shown OVER the capsules and doors, one quad a frame. A new board gets new
# scratches.
func _build_tube_net() -> void:
	var bs: Vector2i = game.board_size
	var img: Image = Image.create(bs.x, bs.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for by in mini(bs.y, board.size()):
		for bx in mini(bs.x, board[by].size()):
			if board[by][bx].istarget:
				img.set_pixel(bx, by, Color8(2, 0, 0, 0))
	for pipe in pipes:
		if is_instance_valid(pipe):
			img.set_pixel(pipe.board_pos.x, pipe.board_pos.y, pipe.net_bits())
	if _tube_net == null or not is_instance_valid(_tube_net):
		_tube_net = ColorRect.new()
		_tube_net.name = "TubeNet"
		_tube_net.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = TUBE_NET_SHADER
		_tube_net.material = mat
		add_child(_tube_net)
	var ground: Node = get_node_or_null("GrassField")
	move_child(_tube_net, ground.get_index() + 1 if ground != null else 0)
	var tsz: float = float(game.tile_size)
	_tube_net.position = game.board_to_px(Vector2i.ZERO) - Vector2(tsz, tsz) * 0.5
	_tube_net.size = Vector2(bs) * tsz
	var m: ShaderMaterial = _tube_net.material as ShaderMaterial
	m.set_shader_parameter("cells", ImageTexture.create_from_image(img))
	m.set_shader_parameter("board_cells", bs)
	m.set_shader_parameter("tile", tsz)
	m.set_shader_parameter("fillet_r", PneumoPipe.FILLET_R)
	m.set_shader_parameter("seed", float(randi() % 1000))
	m.set_shader_parameter("origin", Vector2.ZERO)
	m.set_shader_parameter("layer", 0)
	var top_mat: ShaderMaterial = m.duplicate() as ShaderMaterial
	var area: Rect2 = Rect2(_tube_net.position, _tube_net.size)
	top_mat.set_shader_parameter("origin", area.position)
	top_mat.set_shader_parameter("layer", 1)
	if _tube_top != null and is_instance_valid(_tube_top):
		_tube_top.queue_free()
	_tube_top = DrawnOnce.make(func(d: Control) -> void: d.draw_rect(area, Color.WHITE))
	_tube_top.name = "TubeTop"
	_tube_top.inner_material = top_mat
	_tube_top.area = area
	_tube_top.z_index = TUBE_TOP_Z
	_tube_top.set_anchors_preset(Control.PRESET_TOP_LEFT)    # under a Node2D: sized by hand
	add_child(_tube_top)
	_tube_top.position = Vector2.ZERO
	_tube_top.size = area.end


func _bake_ground() -> void:
	if not is_inside_tree():
		return
	if _still == null or not is_instance_valid(_still):
		_still = StillGround.attach(self)
	_build_tube_net()
	ROAD_GROUND.lay(_field, board, game, ROAD_GROUND.PLANT, 0, 17)
	var nodes: Array = []
	for n in [get_node_or_null("GrassField"), _tube_net] + pipes + empties:
		if n != null and is_instance_valid(n):
			nodes.append(n)
	_still.bake(nodes)
		
# The closest target to `p`. With only_free the search skips targets that are already the sender
# or receiver of a live transaction.
#
# Dispatch MUST use only_free. It used to take simply the closest target as the new sender, which
# could be the live RECEIVER of a capsule still in flight: set_sender() then overwrote that
# target's transaction id and marking, so the capsule's id matched no receiver any more and it
# could never be delivered, and the gate fell back to plain unassigned once the new transaction
# ended. That is a blue capsule watching its receiver go orange while it is still on the board.
func find_closest_target(p, only_free: bool = false):
	var d = 100
	var target
	for t in targets:
		if only_free and (t.is_sender or t.is_receiver):
			continue
		var this_d = t.board_pos.distance_to(p)
		if this_d < d:
			d = this_d
			target = t
	return target

var next_agent_id: int = 1
func add_agent_at(p: Vector2i, direction: int, agent_type: int = 1):
	var agent = agent_scene.instantiate()
	agent.body_ids = []       # one capsule, no chain of tubes behind it (level_config.gd)
	agent.direction = direction
	agent.board_pos = p
	# var rng = RandomNumberGenerator.new()
	agent.speed_scale = rng.randf_range(0.8, max_speed_scale)
	add_child(agent)
	agent.set_type(agent_type)
	agent.set_id(next_agent_id)
	next_agent_id += 1
	agent.agent_pressed.connect(on_agent_pressed)
	agent.sig_agent_started_moving.connect(on_agent_started_moving)
	agent.remove_agent.connect(on_agent_remove_agent)
	agents.append(agent)
	var sender = find_closest_target(p, true)
	var receiver = null
	var taridxs = range(0, targets.size())
	taridxs.shuffle()
	for i in taridxs:
		var t = targets[i]
		if t.board_pos != sender.board_pos and !t.is_receiver and !t.is_sender:
			receiver = t
	if receiver != null and sender != null:
		var color = game.next_color()
		var transaction_id = next_transaction_id
		next_transaction_id += 1
		receiver.set_receiver(true, color, transaction_id)
		sender.set_sender(true, color, transaction_id)
		sender.modulate = Color(1,1,1,1)
		receiver.modulate = Color(1,1,1,1)
		agent.transaction_id = transaction_id
		agent.set_color(color)
	# At the lobby's center, on the board -- mostly OUT of the gate, its tubes coiled back inside it (agent.start_at). It
	# draws itself behind the gates until it is clear (agent Z_IN_GATE).
	agent.start_at(p, direction)
	if !game.is_sound_playing("dispatch"):
		game.play_sound("dispatch")
			
	game.tutorial_notify("capsule_sent")   # no-op outside tutorial mode

func reset_sender_receiver(transaction_id):
	for t in targets:
		if t.transaction_id == transaction_id:
			t.reset_sender_receiver()

func on_clicked_door(pos: Vector2i):
	# A DOOR TURNS WHENEVER IT IS TAPPED (2026-11-12, as in Valet). It used to refuse while anything
	# was in or entering its cell (scripts/door_guard.gd), and a steady stream could keep the one door
	# that mattered locked, leaving a round unsolvable. A capsule decides a cell as its leading end reaches
	# the cell before it, and takes a door turned after that only while it can still go the new way smoothly
	# (agent._replan_lead).
	# Door turns per capsule is the look-ahead measure: it climbs when planning turns into
	# firefighting, well before the delivery count itself suffers.
	game.record_count("door_actions")
	for i in doors.size():
		var door = doors[i]
		if door.board_pos == pos:
			_set_door(door, (door.rot_idx + 1) % 3)
			game.stop_sound("door")
			game.play_sound("door")
			game.tutorial_notify("door_turned")   # no-op outside tutorial mode
			break

# Sets a door (a tap, or a door that opens again after use) and tells the capsules: each one's leading end takes the new
# setting if it still can (agent.door_changed).
func _set_door(door, newdir: int) -> void:
	var pos: Vector2i = door.board_pos
	door.set_rot(newdir)
	board[pos.y][pos.x].door_type = newdir
	for agent in agents:
		if is_instance_valid(agent):
			agent.door_changed(pos)

# THE ONE RULE FOR WHERE A CAPSULE GOES (2026-12-07), asked by its LEADING end -- the head going forward, the last tube
# backing up -- for each cell as it comes to it (agent._lay): `din` is the way it enters `c`. A turned door turns it
# (1: right/left -> down/up ..., 2 the other way), anything else lets it carry straight on. Then: a pipe ahead -> it
# goes on (KIND_GO); its own receiver ahead (and, for a chain, its head leading) -> it is delivered (KIND_DELIVER); anything else -- a
# wall, a gate that is not its receiver, its own dispatcher -> it bounces in this cell (KIND_BOUNCE). A door is mirror-
# symmetric, so a capsule backing through a door nobody has touched leaves it the way it came in.
func decide(c: Vector2i, din: int, by_head: bool, agent) -> Dictionary:
	var ex: int = din
	var dtype: int = -1
	if game.in_board(c):
		var cell = board[c.y][c.x]
		if cell.door_type >= 0:
			dtype = cell.door_type
			ex = _door_turn(din, dtype)
		elif not can_go_to(c + Vector2i(game.DirArray[din])):
			for diradd in [1, 3]:
				var side: int = (din + diradd) % 4
				if can_go_to(c + Vector2i(game.DirArray[side])):
					ex = side
					break
	var q: Vector2i = c + Vector2i(game.DirArray[ex])
	if can_go_to(q):
		return {"exit": ex, "kind": agent.KIND_GO, "dtype": dtype}
	# A SINGLE capsule goes in whichever end leads (2026-12-08, the user: a red capsule backing up after a bounce "refused
	# to enter its red target" -- only the head could deliver, so its own receiver was a wall to it). A chain still needs
	# its head first.
	if (by_head or agent.bodies.is_empty()) and ex == din and _is_receiver_of(q, agent):
		return {"exit": ex, "kind": agent.KIND_DELIVER, "dtype": dtype}
	return {"exit": ex, "kind": agent.KIND_BOUNCE, "dtype": dtype}

static func _door_turn(din: int, dtype: int) -> int:
	if dtype == 1:
		return (din + 1) % 4 if (din == 0 or din == 2) else (din + 3) % 4
	if dtype == 2:
		return (din + 3) % 4 if (din == 0 or din == 2) else (din + 1) % 4
	return din

func _is_receiver_of(q: Vector2i, agent) -> bool:
	for i in target_positions.size():
		if target_positions[i] == q:
			var t = targets[i]
			return t.is_receiver and t.transaction_id >= 0 and t.transaction_id == agent.transaction_id
	return false

# A capsule's head has reached its receiver's lobby and is driving in (agent._arrive). A delivery is what the player is
# HERE for, and it pays (delivered_one), but it does not touch the crash allowance and does not end the level.
func on_capsule_delivered(agent, _gate: Vector2i) -> void:
	_deliveries += 1
	game.record_count("deliveries")
	delivered_transaction(agent.transaction_id)
	var aid: int = agent.transaction_id
	MainGlobals.do_after(2, func(): reset_sender_receiver(aid))
	if !game.is_sound_playing("delivery"):
		game.play_sound("delivery")
	game.tutorial_notify("delivered")
	delivered_one.emit()

# DOORS THAT OPEN AFTER USE (2026-12-07, the user's idea; a level's `doors_reset` in level_config.gd). A door that has
# turned a capsule's LEADING part -- its head, or its last tube when it backs up after a bounce (with no tubes, they are
# one) -- opens again as soon as that part has left its cell (agent._check_door_use); the rest of the capsule follows the
# track the leading part laid, so it still goes round the turn. Only a turn counts: straight through an open door uses
# nothing. Not if the player has turned the door again meanwhile (it is opened only while it still shows the setting
# that turned the capsule).
var doors_reset: bool = false

func door_used(c: Vector2i, dtype: int) -> void:
	if not doors_reset or not game.in_board(c) or board[c.y][c.x].door_type != dtype:
		return
	for door in doors:
		if door.board_pos == c:
			_set_door(door, 0)
			break

func can_go_to(p):
	if !game.in_board(p):
		return false
	var cond = board[p.y][p.x].ispipe
	cond = cond and !board[p.y][p.x].istarget
	return cond
	
func all_agents_done():
	if agents.size() == 0:
		return false
	for agent in agents:
		if !agent.arrived:
			return false
	return true
	
func delivered_transaction(transaction_id):
	for t in targets:
		if t.transaction_id == transaction_id:
			if t.is_receiver:
				t.set_receiver(false, Color.WHITE, transaction_id)
			elif t.is_sender:
				t.set_sender(false, Color.WHITE, transaction_id)
				
func _on_level_done_popup_closed():
	sig_level_is_done.emit(true)

func level_is_done(didwin: bool):
	game.level_is_done = true
	game.stop_sound("motor")	
	if game.tutorial_mode or _tutorial_board:
		# A level-done popup landing on (or just after) the coach's closing caption is the failure
		# mmm taught us to guard against; _tutorial_board is what makes it hold once the coach has
		# finished and tutorial_mode has gone false.
		return
	BE.send_event("level_done", "Pneumo", {
		"level": level,
		"didwin": int(didwin),
	})
	start_dispatch = false
	if didwin:
		var cfg: Dictionary = game.endless_cfg(PneumoLevelConfig.get_level(level), PneumoLevelConfig.LEVELS, PneumoLevelConfig.ENDLESS)
		var allowed: int = int(cfg["allowed_collisions"])
		var need: int = int(cfg["min_deliveries"])
		# Lasting the level is not the same as PASSING it. Reaching the end of the clock is what ends
		# the level; landing `min_deliveries` capsules is what earns the next one. Without the second
		# half, standing back and touching nothing crashed nothing and promoted the player — the
		# level advanced without a single capsule delivered.
		var passed: bool = _deliveries >= need
		game.need_to_increase_level = passed
		_rollback_score_on_next_level = not passed
		# No fanfare over a level that was not passed.
		MainGlobals.global_level_is_done(passed)
		game.emit_sig_level_is_done(passed, -1 if passed else _score_at_level_start)      # its record
		if not MainGlobals.sig_level_done_popup_closed.is_connected(_on_level_done_popup_closed):
			MainGlobals.sig_level_done_popup_closed.connect(_on_level_done_popup_closed)
		# The two numbers the level was played against. The crash row is the count ALONE — the
		# allowance is not a bar the player has to reach, it is one they have to stay under, and it
		# is already on screen the whole level.
		# A count and, in brackets, its bar: "Delivered: 16 (3 required)", "Crashes: 2 (5 allowed)" (2026-12-08, the user:
		# "Delivered: 16 of 3" read as a fraction, and the two rows must say it the same way)
		var textadd: String = "\n\nDelivered: %d (%d required)\nCrashes: %d (%d allowed)\n\n%s" % [
			_deliveries, need, allowed - game.packets_left, allowed, _progress_line(passed, need)]
		game.show_level_done_popup(self, "", "", level, textadd, passed)
	else:
		# MainGlobals.sleep(1.0)
		sig_level_is_done.emit(didwin)

# What the player gets next, in words. A count of deliveries alone does not say whether they are
# moving on, which is the only thing they want to know at that moment.
func _progress_line(passed: bool, need: int) -> String:
	if not passed:
		return "You need to deliver at least %d capsules to pass to the next level." % need
	if level >= PneumoLevelConfig.LEVELS.size():
		return "This is the top level: the next one is a step harder."
	return "Level passed. On to level %d." % (level + 1)

func increase_difficulty(increase=true):
	if game == null:
		return
	if increase:
		level += 1
		# MainGlobals.global_level_is_done(true)
		game.add_life()
	var s = 9 + level * 2
	game.max_board_size = Vector2i(s,s)
	var cfg: Dictionary = game.endless_cfg(PneumoLevelConfig.get_level(level), PneumoLevelConfig.LEVELS, PneumoLevelConfig.ENDLESS)
	time_between_dispatches_ms = int(cfg["time_between_dispatches_ms"])
	max_speed_scale = float(cfg["max_speed_scale"])
	doors_reset = bool(cfg.get("doors_reset", false))
	# The counter at the top of the screen is an ALLOWANCE of crashes, not a delivery quota. It
	# ticks DOWN with every collision, and the session is over when it runs out.
	game.set_num_packets(int(cfg["allowed_collisions"]))
	# The clock is per LEVEL, not per session: surviving it is what passing this level means.
	game.set_reset_time_left(int(cfg["level_time"]))
	game.reset_time_left()
	if MainGlobals.is_mobile():
		var bsh = 2
		var bsv = 2
		game.max_board_size -= Vector2i(bsh,bsv)
	# MainGlobals.screen_size already stops above the app's button bar; GenericGameUtil's own
	# buttons_height (40) took it off a second time, costing the board rows it had room for
	game.buttons_height = 0
	game.init_sizes_odd()     # odd sides: every edge ends in dock bays

# How many capsules the player has landed in this level. It does not END the level — the clock does
# that — but it is what PASSES it: see level_is_done().
var _deliveries: int = 0
# What the score was when this level began; a level that misses min_deliveries goes back to it.
var _score_at_level_start: int = 0
var _rollback_score_on_next_level: bool = false

var time_last_dispatch = -10000
var pos_last_dispatch = Vector2i(-1,-1)
func _on_agent_dispatch_timer_timeout() -> void:
	if tutorial_hold_dispatch:
		return
	if PneumoLevelConfig.ONE_CAPSULE_AT_A_TIME and not agents.is_empty():
		return
	if start_dispatch and !game.paused():
		var tm = MainGlobals.timems()
		if tm - time_last_dispatch >= time_between_dispatches_ms:
			time_last_dispatch = tm
			var p
			var dir
			var got_p = false
			var shuffled_idx = range(0, agent_start_positions.size())
			shuffled_idx.shuffle()
			for idx in shuffled_idx:
				# var idx = rng.randi_range(0,agent_start_positions.size()-1)
				p = agent_start_positions[idx]
				dir = agent_start_directions[idx]
				if not _lobby_clear(p):
					continue
				if (pos_last_dispatch - p).length() > 4:
					var t = find_closest_target(p)
					if t.is_receiver or t.is_sender:
						continue
					got_p = true
					break
			if got_p:
				pos_last_dispatch = p
				add_agent_at(p, dir, 1)
		
# NO CAPSULE IS SENT INTO A LOBBY ANYTHING IS IN (2026-12-07): every part of every capsule still on the board must be more
# than a cell and a bit from the lobby's center (the cells used to be flagged by where each HEAD was going, and a
# capsule's tubes, or one backing in tail first, could lie in a lobby flagged free).
func _lobby_clear(p: Vector2i) -> bool:
	var cp: Vector2 = game.board_to_px(p)
	var reach: float = float(game.tile_size) * 1.25
	for agent in agents:
		if not is_instance_valid(agent) or agent.arrived:
			continue
		if agent.position.distance_to(cp) < reach:
			return false
		for b in agent.bodies:
			if is_instance_valid(b) and (agent.position + (b as Node2D).position).distance_to(cp) < reach:
				return false
	return true

func on_agent_remove_agent(agent_id):
	for i in agents.size():
		if agents[i].agent_id == agent_id:
			agents[i].queue_free()
			agents.remove_at(i)
			break

# func on_agent_hit(agent_id):
# 	var ref_agent
# 	var ref_pos
# 	for agent in agents:
# 		if agent.agent_id == agent_id:
# 			ref_agent = agent
# 			ref_pos = ref_agent.board_pos
# 			break	
# 	for agent in agents:
# 		if agent.agent_id != agent_id:
# 			var d = (ref_pos - agent.board_pos).length()
# 			if d < 1e-3:
# 				print("agent %d hit %d" % [agent_id, agent.agent_id])
# 				agent.mark_hit()
# 				ref_agent.mark_hit()
# 				break
	
func _overlap_frac(a1, a2) -> float:
	var o1: PackedVector2Array = a1.outline()
	var o2: PackedVector2Array = a2.outline()
	var common: float = 0.0
	for poly in Geometry2D.intersect_polygons(o1, o2):
		common += a1.polygon_area(poly)
	return common / maxf(1.0, minf(a1.polygon_area(o1), a2.polygon_area(o2)))

func check_agent_collisions():
	for i in agents.size():
		var a1 = agents[i]
		if !a1.was_hit and !a1.arrived:
			for j in agents.size():
				if i != j:
					var a2 = agents[j]
					if !a2.was_hit and !a2.arrived:
						# A CRASH IS AN OVERLAP OF MORE THAN HALF A CAPSULE (2026-12-07, the user): the two outlines'
						# common area against the smaller one's. (It was the centers within a quarter tile: capsules could
						# lie half over each other and pass.)
						if a1.position.distance_to(a2.position) < game.tile_size and _overlap_frac(a1, a2) > 0.5:
							# print("agent %d hit %d" % [a1.agent_id, a2.agent_id])
							var tid1 = a1.transaction_id
							var tid2 = a2.transaction_id
							a1.mark_hit()
							a2.mark_hit()
							if !game.is_sound_playing("explosion"):
								game.play_sound("explosion")
							game.tutorial_notify("capsules_collided")
							game.record_count("collisions")
							collision.emit()
							# One of the allowance is spent. dec_packet() emits sig_no_more_packets when it
							# reaches zero, which is where main.gd ends the session — so a crash under the
							# coach's supervision must not cost anything, or a fumbled lesson ends the game
							# mid-caption. (It does: the tutorial's own text names a collision as a thing
							# that happens here.)
							if not (game.tutorial_mode or _tutorial_board):
								game.dec_packet()
							MainGlobals.do_after(2, func(): 
								reset_sender_receiver(tid1)
								reset_sender_receiver(tid2)
							)

func on_agent_started_moving(transaction_id):	
	activate_transaction(transaction_id)
	
func activate_transaction(transaction_id):
	game.play_sound("swoosh")
	var receiver = null
	var sender = null
	for t in targets:
		if t.transaction_id == transaction_id:
			if t.is_receiver:
				receiver = t
			if t.is_sender:
				sender = t
	if receiver:
		receiver.flash()
	if sender:
		sender.flash()
		# DIMMED, NOT SEE-THROUGH (2026-11-12): faded to 40% alpha, the gate's drawing (scripts/dock_art.gd,
		# overlapping shapes) showed its inner parts through itself -- a block at the mouth that sat there
		# long after the capsule had gone. A darker, opaque gate says "spent" just as well. The gate runs it, and
		# stops it when it takes a new role (target.gd dim_spent).
		sender.dim_spent(1.7)
		# tween_color.tween_callback(func(): sender.hide())
	for agent in agents:
		if agent.transaction_id == transaction_id:
			agent.is_moving = true
			break

func on_agent_pressed(transaction_id, _agent_board_pos):
	activate_transaction(transaction_id)

func on_clicked_target(target_id, _target_board_pos):
	var target = null
	for t in targets:
		if t.id == target_id:
			target = t
			break
	if target:
		activate_transaction(target.transaction_id)

# Running the clock out is how this level is WON: there is no quota to finish, only capsules to
# keep from crashing for as long as the level lasts. The guards matter because the HUD re-emits
# sig_time_over on every tick while the clock sits at zero (main.gd turns off
# game_over_on_time_out), and because a tutorial can easily outlast a level's time.
func on_time_over():
	if game.level_is_done or game.tutorial_mode or _tutorial_board:
		return
	game.stop_sound("motor")
	level_is_done(true)

# --- tutorial staging -------------------------------------------------------

func _tutorial_setup() -> void:
	tutorial_hold_dispatch = false

# Freeze every capsule where it is, including any dispatched later.
func tutorial_freeze_capsules(hold: bool) -> void:
	tutorial_hold_capsules = hold
	for a in agents:
		if is_instance_valid(a):
			a.tutorial_hold = hold

# Stop new capsules arriving while the coach is talking about the one already in the tubes.
func tutorial_hold_new_capsules(hold: bool) -> void:
	tutorial_hold_dispatch = hold

# --- things for the coach to point at (all in SCREEN coordinates) -----------

func _screen_of(n) -> Vector2:
	if n == null or not is_instance_valid(n):
		return Vector2.ZERO
	return (n as Node2D).get_global_transform_with_canvas().origin

func tutorial_capsule():
	for a in agents:
		if is_instance_valid(a) and not a.arrived and not a.was_hit:
			return a
	return null

func tutorial_capsule_pos() -> Vector2:
	return _screen_of(tutorial_capsule())

func tutorial_has_capsule() -> bool:
	return tutorial_capsule() != null

# The receiver this capsule is FOR — matched by transaction_id, read off the board so the caption
# cannot disagree with where it actually has to go.
func tutorial_receiver():
	var a = tutorial_capsule()
	if a == null:
		return null
	for t in targets:
		if is_instance_valid(t) and t.is_receiver and t.transaction_id == a.transaction_id:
			return t
	return null

func tutorial_receiver_pos() -> Vector2:
	return _screen_of(tutorial_receiver())

# The next door along the capsule's current heading — the one worth turning. Falls back to the
# nearest, so the coach always has something real to point at.
func tutorial_next_door_pos() -> Vector2:
	var a = tutorial_capsule()
	if a == null or doors.is_empty():
		return Vector2.ZERO
	var p: Vector2i = a.board_pos
	var step: Vector2i = Vector2i(game.DirArray[int(a.direction)])
	for _i in 40:
		p += step
		if not game.in_board(p):
			break
		for d in doors:
			if is_instance_valid(d) and d.board_pos == p:
				return _screen_of(d)
	var best = null
	var best_d: float = 1e9
	for d2 in doors:
		if not is_instance_valid(d2):
			continue
		var dist: float = Vector2(d2.board_pos - a.board_pos).length()
		if dist < best_d:
			best_d = dist
			best = d2
	return _screen_of(best)

# The first door on the tutorial capsule's way to its receiver that is set WRONG (ZERO: none, the way is set). The way is
# found by the rules `decide` applies -- a door can send it on or either way round, any other cell takes it where the
# tube goes, and it is delivered only running straight from the lobby into its own gate. The probe taps this one.
func tutorial_route_door_pos() -> Vector2:
	var a = tutorial_capsule()
	if a == null:
		return Vector2.ZERO
	var din0: int = int(a.direction)
	var start: Vector2i = a.board_pos + Vector2i(game.DirArray[din0])
	if not can_go_to(start):
		return Vector2.ZERO
	var key0: Vector3i = Vector3i(start.x, start.y, din0)
	var came: Dictionary = {key0: null}
	var queue: Array = [key0]
	var goal = null
	while not queue.is_empty() and goal == null:
		var k: Vector3i = queue.pop_front()
		var c: Vector2i = Vector2i(k.x, k.y)
		var din: int = k.z
		var exits: Array = []
		if board[c.y][c.x].door_type >= 0:
			for dt in [0, 1, 2]:
				exits.append([_door_turn(din, dt), dt])
		else:
			exits.append([int(decide(c, din, true, a)["exit"]), -1])
		for e in exits:
			var ex: int = e[0]
			var q: Vector2i = c + Vector2i(game.DirArray[ex])
			if ex == din and _is_receiver_of(q, a):
				goal = [k, e[1]]
				break
			var nk: Vector3i = Vector3i(q.x, q.y, ex)
			if can_go_to(q) and not came.has(nk):
				came[nk] = [k, e[1]]
				queue.append(nk)
	if goal == null:
		return Vector2.ZERO
	# walk back from the goal, keeping each door's needed setting; the first wrong one from the capsule's end wins
	var need: Array = []
	var step = goal
	while step != null:
		var sk: Vector3i = step[0]
		if int(step[1]) >= 0:
			need.push_front([Vector2i(sk.x, sk.y), int(step[1])])
		step = came[sk]
	for n in need:
		var cell_p: Vector2i = n[0]
		if board[cell_p.y][cell_p.x].door_type != int(n[1]):
			for d in doors:
				if is_instance_valid(d) and d.board_pos == cell_p:
					return _screen_of(d)
	return Vector2.ZERO

func tutorial_has_door() -> bool:
	return tutorial_next_door_pos() != Vector2.ZERO

# The lawn: ONE continuous field over the whole board (scripts/grass_field.gd), with the per-cell
# grass sprites hidden. Tiling — plain, rotated or drawn — is a mosaic of one image however it is
# arranged, and this game's cells were half of it.
#
# Called from _ready() once the board's geometry exists, and again at the START of create_board()
# so a level that changes the board size has its lawn before the cells go down. GrassField.fit()
# only re-sows when that size actually changed.
# The ground node is looked up with get_node_or_null because this script is not only on the
# level scene: storm's blackout.tscn carries a copy of it too, and a hard $ path there throws.
func _fit_ground_to_board() -> void:
	var f: Control = GrassField.fit(self, get_node_or_null("TextureRect") as CanvasItem, game, 17, null, true)
	if f == null:
		return
	# NOT A LAWN: the field is the shared ground node (so its sizing, its place behind the board and
	# probe_lawn all hold), but it draws a PLANT-ROOM FLOOR -- dark steel plates with seams and corner
	# rivets, a faint brushed sheen -- the ground a pneumatic system is bolted to. A lawn under glass
	# tubes was "not the most appropriate background for a pneumatic system" (user, 2026-10-25).
	for c in f.draw.get_connections():
		f.draw.disconnect(c["callable"])
	var blades: Node = f.get_node_or_null("Blades")      # the grass blades, a MultiMesh child
	if blades != null:
		(blades as CanvasItem).hide()
	f.draw.connect(func() -> void: _draw_plant_floor(f))
	f.queue_redraw()
	_field = f

# the tanks, drums, crates and valves that stand about the plant, on the floor round the board
const ROAD_GROUND: GDScript = preload("res://scripts/road_ground.gd")
var _field: Control = null

const PLANT_FLOOR_SHADER: Shader = preload("res://pneumo/scripts/plant_floor.gdshader")

# THE FLOOR IS ONE SHADER (2026-12-07, plant_floor.gdshader: brushed, bevelled steel plates, domed rivets, scuffs and
# stains, a soft warm light from the top left), after the chooser tile's floor, which the user liked. It runs UNDER THE
# TUBES too, which are see-through: their plates and seams show through the plastic (tube_net.gdshader). Until then the
# floor was drawn shape by shape, with one plain plate under every tube and gate cell -- seams through the clear glass
# read as cross-sections inside it (2026-10-25); in the darker, tinted plastic ducts they read as the floor below.
func _draw_plant_floor(f: Control) -> void:
	var mat: ShaderMaterial = f.material as ShaderMaterial
	if mat == null or mat.shader != PLANT_FLOOR_SHADER:
		mat = ShaderMaterial.new()
		mat.shader = PLANT_FLOOR_SHADER
		mat.set_shader_parameter("seed", float(randi() % 1000))
		f.material = mat
	mat.set_shader_parameter("area", f.size)
	f.draw_rect(Rect2(Vector2.ZERO, f.size), Color.WHITE, true)
