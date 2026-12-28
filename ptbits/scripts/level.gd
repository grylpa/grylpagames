extends Node2D

# Nudge gameplay.
#
# Colored balls (RigidBody2D) fall slowly from the top. The player drags
# color-matching "tools" (AnimatableBody2D paddles) to physically push a ball
# up and over into the matching-color basket on the side. A tool only collides
# with balls of its own color — other colors pass straight through it.
#
# Color = physics layer. Bit 1 = OUTER (side walls / ceiling). Color i uses
# bit (2 + i), shared by that color's balls, tool and basket walls:
#   ball_i : layer bit(2+i); mask = OUTER | bit(2+i)
#   tool_i : layer bit(2+i); mask = 0   (detected/pushed by ball_i, ignores everything else)
#   basket_i walls / outer walls : layer only, mask = 0 (static)
# Result: ball_i collides with outer walls, its own tool and its own basket, and
# with same-color balls; it ignores every other color's tool and basket.

const COLORS: Array = [
	Color(0.93, 0.30, 0.32),  # 0 red
	Color(0.30, 0.55, 0.96),  # 1 blue
	Color(0.34, 0.79, 0.44),  # 2 green
	Color(0.97, 0.80, 0.26),  # 3 yellow
	Color(0.73, 0.44, 0.92),  # 4 purple
	Color(0.98, 0.58, 0.22),  # 5 orange
]

const LAYER_OUTER: int = 1

var game: GenericGameUtil

var current_level_id: int = 1
var num_colors: int = 2
var gravity_scale: float = 0.16
var spawn_interval: float = 3.4
var max_active: int = 1
var rounds: int = 6
var ball_radius: float = 27.0
var level_time_sec: int = 60

# play rectangle (global/screen coords; Node2D sits at origin)
var play_left: float = 0.0
var play_right: float = 680.0
var play_top: float = 60.0
var play_bottom: float = 748.0

var _walls: Array = []            # static bodies (outer + basket walls)
var _tools: Array = []            # AnimatableBody2D paddles, index == color id
var _tools_layer: Node2D = null   # holds the tools so the grabbed one can be raised above the others
var _balls: Array = []            # active RigidBody2D balls
var _basket_rects: Array = []     # index == color id -> global interior Rect2 (scoring)
var _basket_polys: Array = []     # index == color id -> PackedVector2Array [TL,TR,BR,BL] (draw)
var _bumpers: Array = []          # PackedVector2Array triangles: solid mid-side deflectors (draw)
var _spawn_min_x: float = 0.0     # ball spawn x band (between the bucket columns, so no ball
var _spawn_max_x: float = 0.0     # falls straight into a bucket)

var _dragging_tool: AnimatableBody2D = null
var _drag_target: Vector2 = Vector2.ZERO
var _drag_index: int = -1          # active touch index (-1 = mouse)
# Round tools; capped low so a contact nudges the ball gently instead of
# flinging it. Combined with high ball linear_damp -> soft, non-jumpy pushes.
const TOOL_MAX_SPEED: float = 1150.0
# Hard cap on ball speed. Enforced authoritatively inside the ball's own
# _integrate_forces (see ball.gd) — clamping in _physics_process runs before the
# solver and misses the pinch impulse. Normal fall is 80-140 px/s.
const MAX_BALL_SPEED: float = 420.0
const BALL_SCRIPT: GDScript = preload("res://ptbits/scripts/ball.gd")
# tool_radius doubles on mobile (set in _ready) so a fingertip doesn't hide it.
var tool_radius: float = 27.0
# The tool has a pusher disc on top and a stem + loop handle below. The player
# grabs the LOOP, so the disc (and the ball it pushes) sits above the finger and
# stays visible. grab_offset = distance from disc center down to the loop center.
var grab_offset: float = 44.0
var loop_radius: float = 14.0
var tool_bottom_gap: float = 24.0  # clearance kept between the tool loops and play_bottom
								   # (bigger on mobile so the loops clear the bottom button bar)

var _spawn_accum: float = 0.0
var spawned_count: int = 0
var resolved_count: int = 0

var total_rounds: int = 0
var total_corrects: int = 0
var times_to_answer: Array = []

var _phys_frozen: bool = false

# --- art state (see ptbits/scripts/arena_art.gd) --------------------------
# A free-running clock for the idle pulses, plus decaying levels for the one-shot flashes. All of
# it is drawn, none of it is physics, so it advances even while the arena is frozen for a caption.
var _art_t: float = 0.0
var _basket_flash: PackedFloat32Array = PackedFloat32Array()   # index == color id
var _basket_since: PackedFloat32Array = PackedFloat32Array()   # seconds since a ball came home, index == color id
var _bumper_glow: PackedFloat32Array = PackedFloat32Array()    # index == bumper
# The loop handle pulses until the player picks a tool up for the first time, then stops. A hint
# that stays forever is decoration; one that retires the moment it is understood is instruction.
var _grab_hint: float = 1.0
var _has_grabbed: bool = false
var _glow_tex: Texture2D = null
# The near half of every basket, drawn ABOVE the balls (see PtbitsArt.basket_back/basket_front).
var _basket_front: Node2D = null

# --- tutorial staging (all inert outside tutorial_mode) ---------------------
# The coach spawns every ball itself: a ball arriving on the spawn timer in the middle of a
# lesson is exactly the "game free-running when it matters" the tutorial must not do.
var tutorial_hold_spawn: bool = false

# Right / wrong made for this game (devtools/make_answer_sounds.py); they replaced an arcade coin and a swoosh.
var correct_audio = preload("res://art/sounds/ptbits_right.ogg")
var wrong_audio = preload("res://art/sounds/ptbits_wrong.ogg")

signal sig_level_is_done(didwin: bool)
signal started_playing

func _ready() -> void:
	game = PtbitsG.game
	game.sig_time_over.connect(_on_time_over)
	game.add_sound(self, "correct", correct_audio)
	game.add_sound(self, "wrong", wrong_audio)
	# the physical sounds (devtools/make_action_sounds.py): a tool picked up, a tool pushing a ball, a
	# ball off a side bumper, a new ball -- the game had only a right and a wrong
	game.add_sound(self, "grab", preload("res://art/sounds/ptbits_grab.ogg"))
	game.add_sound(self, "nudge", preload("res://art/sounds/ptbits_nudge.ogg"))
	game.add_sound(self, "bump", preload("res://art/sounds/ptbits_bump.ogg"))
	game.add_sound(self, "spawn", preload("res://art/sounds/ptbits_spawn.ogg"))
	for vol: Array in [["grab", -6.0], ["nudge", -8.0], ["bump", -8.0], ["spawn", -10.0]]:
		game.set_sound_volume(vol[0], vol[1])
	if MainGlobals.is_mobile():
		tool_radius = 54.0  # twice as big so a fingertip doesn't hide it
		tool_bottom_gap = 90.0  # keep the loops clear of the (taller) mobile button bar
	grab_offset = tool_radius * 2.4
	loop_radius = tool_radius * 0.46
	# tools live in their own layer (added before any balls, so balls still draw on
	# top) so the grabbed tool can be raised above the OTHER tools and stay there.
	# WHAT LIES OVER WHAT (2026-12-28, PtbitsArt): the board (-5), its live light and shade (this node), the buckets (1), a ball going into its own bucket (18), the buckets'
	# near halves (19), the paddles (21), every other ball (22), the cornice, funnel and stage's front (24), stars and flashes (25)
	_board = Sprite2D.new()
	_board.centered = false
	_board.z_index = -5
	add_child(_board)
	_clock = CLOCK.new()
	_clock.z_index = -4
	add_child(_clock)
	_over = Sprite2D.new()
	_over.centered = false
	_over.z_index = 24
	add_child(_over)
	_shelves = Node2D.new()
	add_child(_shelves)
	_pails = Node2D.new()
	add_child(_pails)
	_tools_layer = Node2D.new()
	_tools_layer.z_index = 21
	add_child(_tools_layer)
	# z_index, not tree order: balls are added as children of the level as they spawn, so they
	# always come after this node in the tree and only a z_index puts the rims in front of them.
	_basket_front = Node2D.new()
	_basket_front.z_index = 25
	_basket_front.draw.connect(_draw_basket_fronts)
	add_child(_basket_front)
	_recompute_play_rect()
	set_process(true)
	set_physics_process(true)

func _recompute_play_rect() -> void:
	play_left = 0.0
	play_right = float(MainGlobals.full_screen_size.x)
	play_top = float(MainGlobals.header_height) + 6.0
	play_bottom = float(MainGlobals.screen_size.y) - 4.0
	if play_right < 100.0:
		play_right = 680.0
	if play_bottom < 200.0:
		play_bottom = 748.0

# --- Level flow -------------------------------------------------------------

func new_game(_from_scratch: bool = true) -> void:
	game.level_is_done = false
	game.level_is_ready = false  # play starts only when the pre-level popup is closed
	_recompute_play_rect()
	# monotonic level counter (didi pattern): start at the chosen level, then bump
	# by one each time a level is completed (capped at the last level).
	if _from_scratch:
		current_level_id = PtbitsG.starting_level_id
	elif game.need_to_increase_level:
		current_level_id = mini(current_level_id + 1, PtbitsLevelConfig.max_level())
	game.need_to_increase_level = false
	# per-level stats reset EVERY level (each level scores separately): the HUD
	# hits/misses and the level-done accuracy are for this level only. main.gd's
	# hud.update_all() after this refreshes the display.
	total_rounds = 0
	total_corrects = 0
	game.corrects = 0
	game.mistakes = 0
	times_to_answer.clear()
	_load_level(current_level_id)
	_build_world()
	spawned_count = 0
	resolved_count = 0
	_spawn_accum = spawn_interval * 0.4  # first ball drops fairly soon
	_phys_frozen = false
	queue_redraw()
	if game.tutorial_mode:
		# No "Level 1 — sort 6 balls" popup in front of the coach's first caption, and no waiting
		# on a button the tutorial never mentions: start play right away.
		_tutorial_setup()
		game.level_is_ready = true
		started_playing.emit()
		return
	# Pre-level popup: tell the player what to expect. Play (and the countdown) only
	# start once it's closed, via _on_game_popup_closed (didi/storm pattern).
	if not MainGlobals.sig_game_popup_closed.is_connected(_on_game_popup_closed):
		MainGlobals.sig_game_popup_closed.connect(_on_game_popup_closed)
	var t: int = level_time_sec
	var timestr: String = ("%d:%02d min" % [t / 60, t % 60]) if t >= 60 else ("%d sec" % t)
	game.show_game_popup(self, "Level %d" % current_level_id,
		"Balls: %d\nColors: %d\nTime: %s" % [rounds, num_colors, timestr])     # facts only (2026-11-12)

func _on_game_popup_closed() -> void:
	if not game.level_is_done and not game.level_is_ready:
		game.level_is_ready = true
		started_playing.emit()

func _load_level(id: int) -> void:
	var def: Dictionary = game.endless_cfg(PtbitsLevelConfig.get_level(id), PtbitsLevelConfig.LEVELS, PtbitsLevelConfig.ENDLESS)
	num_colors = int(def.get("num_colors", 2))
	gravity_scale = float(def.get("gravity_scale", 0.16))
	spawn_interval = float(def.get("spawn_interval", 3.0))
	max_active = int(def.get("max_active", 1))
	rounds = int(def.get("rounds", 6))
	ball_radius = float(def.get("ball_radius", 25))
	if MainGlobals.is_mobile():
		ball_radius += 6.0  # a bit bigger so it's visible under a fingertip
	# (re)set the clock to this level's own budget — each level gets fresh time sized
	# to bucket all its balls. Runs after game.reset(), so it takes precedence.
	level_time_sec = int(def.get("time_sec", 60))
	game.set_reset_time_left(level_time_sec)
	game.set_time_left(0, 0, level_time_sec)
	game.level_label_changed("Level " + str(def.get("name", id)))

func _color_bit(color_id: int) -> int:
	return 2 + color_id

func _set_layers(body: CollisionObject2D, layer_bits: Array, mask_bits: Array) -> void:
	body.collision_layer = 0
	body.collision_mask = 0
	for b in layer_bits:
		body.set_collision_layer_value(b, true)
	for b in mask_bits:
		body.set_collision_mask_value(b, true)

# --- World construction -----------------------------------------------------

func _clear_world() -> void:
	for b in _balls:
		if is_instance_valid(b):
			b.queue_free()
	_balls.clear()
	for t in _tools:
		if is_instance_valid(t):
			t.queue_free()
	_tools.clear()
	for w in _walls:
		if is_instance_valid(w):
			w.queue_free()
	_walls.clear()
	_dragging_tool = null
	_drag_index = -1

func _build_world() -> void:
	_clear_world()
	_build_outer_walls()
	_build_baskets()
	_build_tools()
	_dress_board()

func _add_static_box(rect: Rect2, layer_bit: int) -> void:
	var body: StaticBody2D = StaticBody2D.new()
	body.position = rect.position + rect.size * 0.5
	var shp: CollisionShape2D = CollisionShape2D.new()
	var rs: RectangleShape2D = RectangleShape2D.new()
	rs.size = rect.size
	shp.shape = rs
	body.add_child(shp)
	_set_layers(body, [layer_bit], [])
	add_child(body)
	_walls.append(body)

func _build_outer_walls() -> void:
	var t: float = 24.0
	# left, right, ceiling. No floor -> balls that miss fall out the bottom.
	_add_static_box(Rect2(play_left - t, play_top - t, t, (play_bottom - play_top) + t * 2.0), LAYER_OUTER)
	_add_static_box(Rect2(play_right, play_top - t, t, (play_bottom - play_top) + t * 2.0), LAYER_OUTER)
	_add_static_box(Rect2(play_left - t, play_top - t, (play_right - play_left) + t * 2.0, t), LAYER_OUTER)
	# Solid triangular bumpers, high up (25% from the top): long (vertical) side on
	# the screen wall, a 45° face top and bottom meeting at an inward apex. A ball
	# falling from above slides down-and-inward off the top face; a ball pushed up
	# from below slides up-and-inward off the bottom face — either way toward center.
	# Being a solid rigid shape the whole ball radius is handled (no squeeze) and it
	# can't be forced through. These are now the main way to work a ball inward.
	_bumpers.clear()
	_bumper_glow.clear()
	var cy: float = play_top + (play_bottom - play_top) * 0.25
	_add_side_bumper(true, cy, 52.0)
	_add_side_bumper(false, cy, 52.0)
	_bumper_glow.resize(_bumpers.size())

func _add_side_bumper(on_left: bool, cy: float, sz: float) -> void:
	var wall_x: float = play_left if on_left else play_right
	var apex_x: float = (play_left + sz) if on_left else (play_right - sz)
	var tri: PackedVector2Array = PackedVector2Array([
		Vector2(wall_x, cy - sz),   # top, on the wall
		Vector2(apex_x, cy),          # inward apex
		Vector2(wall_x, cy + sz),   # bottom, on the wall
	])
	var body: StaticBody2D = StaticBody2D.new()
	_set_layers(body, [LAYER_OUTER], [])
	var shp: CollisionShape2D = CollisionShape2D.new()
	var poly: ConvexPolygonShape2D = ConvexPolygonShape2D.new()
	poly.points = tri
	shp.shape = poly
	body.add_child(shp)
	add_child(body)
	_walls.append(body)
	_bumpers.append(tri)

func _build_baskets() -> void:
	_basket_rects.clear()
	_basket_polys.clear()
	_basket_rects.resize(num_colors)
	_basket_polys.resize(num_colors)
	_basket_flash.clear()
	_basket_flash.resize(num_colors)
	_basket_since.resize(num_colors)
	_basket_since.fill(9.0)
	for pic: Node in _pails.get_children() + _shelves.get_children():
		pic.queue_free()

	# free-standing trapezoidal buckets: wide open top, narrower bottom. Sized so the
	# interior still fits a ball AFTER the thick (24px) walls (which stop the tool
	# from force-pushing a ball through the wall into the bucket).
	var top_w: float = 134.0
	var bot_w: float = 104.0
	var height: float = 96.0

	# distribute colors: even ids on left, odd ids on right, stacked downward
	var left_count: int = 0
	var right_count: int = 0
	var play_h: float = play_bottom - play_top
	var base_y: float = play_top + play_h * 0.36
	# gap between stacked buckets: account for the 24px bottom wall (the visible bucket
	# is height + 24 tall) plus a clear gap, so top/bottom buckets never touch.
	var step: float = height + 24.0 + (92.0 if MainGlobals.is_mobile() else 44.0)
	# Buckets are free-standing ISLANDS held well off the walls: the outer clearance
	# is wider than a ball, so there is no wall-adjacent ledge to trap/jitter a ball
	# pushed up along the wall (it rides the ceiling deflector back to open space
	# instead), and the tool can approach the bucket from any side.
	var clearance: float = ball_radius * 2.0 + 26.0
	var cx_left: float = play_left + clearance + top_w * 0.5
	var cx_right: float = play_right - clearance - top_w * 0.5
	# spawn balls only in the central band between the bucket columns, so a ball
	# never falls straight into (its own or any) bucket without being maneuvered.
	_spawn_min_x = cx_left + top_w * 0.5 + ball_radius + 14.0
	_spawn_max_x = cx_right - top_w * 0.5 - ball_radius - 14.0

	for i in num_colors:
		var on_left: bool = (i % 2) == 0
		var k: int = 0
		if on_left:
			k = left_count
			left_count += 1
		else:
			k = right_count
			right_count += 1
		var cx: float = cx_left if on_left else cx_right
		var top_y: float = base_y + float(k) * step
		var bottom_margin: float = 190.0 if MainGlobals.is_mobile() else 90.0
		top_y = minf(top_y, play_bottom - height - bottom_margin)
		_add_bucket(i, cx, top_y, top_w, bot_w, height)

# Symmetric free-standing trapezoid: wide open mouth on top, narrower bottom,
# two slanted sides + a bottom. Sits as an island away from the screen walls.
func _add_bucket(color_id: int, cx: float, top_y: float, top_w: float, bot_w: float, height: float) -> void:
	var color_bit: int = _color_bit(color_id)
	var wall_t: float = 24.0
	var _tl: Vector2 = Vector2(cx - top_w * 0.5, top_y)
	var _tr: Vector2 = Vector2(cx + top_w * 0.5, top_y)
	var _bl: Vector2 = Vector2(cx - bot_w * 0.5, top_y + height)
	var _br: Vector2 = Vector2(cx + bot_w * 0.5, top_y + height)

	var body: StaticBody2D = StaticBody2D.new()
	_set_layers(body, [color_bit], [])
	# bottom wall
	_add_wall_shape(body, (_bl + _br) * 0.5 + Vector2(0.0, wall_t * 0.5), Vector2(bot_w + wall_t, wall_t), 0.0)
	# left slanted wall
	var lseg: Vector2 = _bl - _tl
	_add_wall_shape(body, (_tl + _bl) * 0.5, Vector2(lseg.length(), wall_t), lseg.angle())
	# right slanted wall
	var rseg: Vector2 = _br - _tr
	_add_wall_shape(body, (_tr + _br) * 0.5, Vector2(rseg.length(), wall_t), rseg.angle())
	add_child(body)
	_walls.append(body)

	# Scoring zone: lower-CENTER of the bucket, inset from every wall. Combined with
	# the drop-in arming + settle checks in _process, only a ball actually dropped in
	# and resting scores.
	var iw: float = bot_w * 0.60
	_basket_rects[color_id] = Rect2(cx - iw * 0.5, top_y + height * 0.50, iw, height * 0.44)
	_basket_polys[color_id] = PackedVector2Array([_tl, _tr, _br, _bl])
	# its shelf, which stays where it is, and the two short springs between them (the author, 2026-12-28: the shelf went up and down with its bucket)
	var shelf: Sprite2D = PtbitsArt.sprite(load("res://ptbits/art/shelf.webp"), Vector2(84.0, 22.0))
	shelf.position = Vector2(cx, top_y + SHELF)
	shelf.z_index = 1
	_shelves.add_child(shelf)
	for side: float in [-36.0, 36.0]:
		var spring: Sprite2D = PtbitsArt.sprite(load("res://ptbits/art/spring.webp"), Vector2(20.0, 35.0))
		spring.position = shelf.position + Vector2(side, -4.0)
		spring.z_index = 1
		spring.set_meta("color_id", color_id)
		_shelves.add_child(spring)
	for near: bool in [false, true]:
		var pic: Sprite2D = PtbitsArt.sprite(PtbitsArt.piece("front" if near else "pail", color_id), PtbitsArt.PAIL_AT)
		pic.position = Vector2(cx, top_y)
		pic.z_index = 19 if near else 1
		pic.set_meta("at_y", top_y)
		pic.set_meta("color_id", color_id)
		_pails.add_child(pic)

func _add_wall_shape(body: StaticBody2D, center: Vector2, sz: Vector2, rot: float) -> void:
	var shp: CollisionShape2D = CollisionShape2D.new()
	var rs: RectangleShape2D = RectangleShape2D.new()
	rs.size = sz
	shp.shape = rs
	shp.position = center
	shp.rotation = rot
	body.add_child(shp)

func _build_tools() -> void:
	_tools.resize(num_colors)
	# rest the discs high enough that the loop below them clears the bottom bar
	var tray_y: float = play_bottom - grab_offset - loop_radius - tool_bottom_gap
	var span_left: float = play_right * 0.24
	var span_right: float = play_right * 0.76
	for i in num_colors:
		var frac: float = 0.5
		if num_colors > 1:
			frac = float(i) / float(num_colors - 1)
		var tx: float = lerpf(span_left, span_right, frac)
		var tool: AnimatableBody2D = _make_tool(i)
		tool.global_position = Vector2(tx, tray_y)
		_tools_layer.add_child(tool)
		_tools[i] = tool

func _make_tool(color_id: int) -> AnimatableBody2D:
	var tool: AnimatableBody2D = AnimatableBody2D.new()
	tool.sync_to_physics = true
	_set_layers(tool, [_color_bit(color_id)], [])
	tool.set_meta("color_id", color_id)

	# Collision is ONLY the disc (origin) — the stem/loop are a visual grab handle
	# and don't push balls. The disc is round so a ball can't rest on it.
	var shp: CollisionShape2D = CollisionShape2D.new()
	var cs: CircleShape2D = CircleShape2D.new()
	cs.radius = tool_radius
	shp.shape = cs
	tool.add_child(shp)

	# under its picture the ring to take it by, until one was taken; over it THE HIT: the disc lights up where the ball met it (2026-12-28; a ring stood round
	# whichever paddle was held, and a ball knocked by it changed nothing in it: "the glow is not part of that", the author)
	var art: Node2D = Node2D.new()
	art.draw.connect(func() -> void:
		PtbitsArt.hints(art, loop_radius, grab_offset, _grab_hint, 0.5 + 0.5 * sin(_art_t * 3.0))
		PtbitsArt.hit(art, tool_radius, tool.get_meta("hit_way", Vector2.UP), float(tool.get_meta("hit_since", 9.0)), COLORS[color_id], _glow_tex))
	var face: Sprite2D = PtbitsArt.sprite(PtbitsArt.piece("paddle", color_id), PtbitsArt.PADDLE_AT, tool_radius / PtbitsArt.PADDLE_R)
	tool.add_child(face)
	tool.add_child(art)
	tool.set_meta("face", face)
	tool.set_meta("art", art)
	return tool


# --- Balls ------------------------------------------------------------------

func _spawn_ball(force_color: int = -1, at_x: float = -1.0) -> void:
	var color_id: int = force_color if force_color >= 0 and force_color < num_colors else randi() % num_colors
	var ball: RigidBody2D = BALL_SCRIPT.new()
	ball.set("max_speed", MAX_BALL_SPEED)
	ball.gravity_scale = gravity_scale
	# High linear damping + zero bounce = a push nudges the ball a little and it
	# settles quickly instead of being flung. Mass up a touch so it feels weighty.
	ball.linear_damp = 3.2
	ball.angular_damp = 4.0
	ball.mass = 2.0
	ball.can_sleep = false
	# cast_shape sweeps the whole circle (not just the center ray), so a fast ball
	# can't clip through a wall corner during a pinch.
	ball.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	ball.set_meta("color_id", color_id)
	ball.set_meta("spawn_ms", game.game_time)

	var pmat: PhysicsMaterial = PhysicsMaterial.new()
	pmat.bounce = 0.4  # rebounds off walls when thrown at them (speed is capped)
	pmat.friction = 0.9
	ball.physics_material_override = pmat

	var shp: CollisionShape2D = CollisionShape2D.new()
	var cs: CircleShape2D = CircleShape2D.new()
	cs.radius = ball_radius
	shp.shape = cs
	ball.add_child(shp)

	# Its halo first, which lifts it off the dark board, then its picture; both on a node that never turns with it (the light stays where it is) and that slides out of the
	# funnel as the ball sets off, from behind the funnel's lip
	var art: Node2D = Node2D.new()
	art.name = "Art"
	var halo: Sprite2D = Sprite2D.new()
	halo.texture = PtbitsG.glow_texture()
	var halo_scl: float = (ball_radius * 5.2) / float(PtbitsG.glow_texture().get_width())
	halo.scale = Vector2(halo_scl, halo_scl)
	halo.modulate = Color(COLORS[color_id], 0.34)
	art.add_child(halo)
	art.add_child(PtbitsArt.sprite(PtbitsArt.piece("ball", color_id), Vector2(30.0, 30.0), ball_radius / PtbitsArt.BALL_R))
	art.position = Vector2(0.0, -SLIDE)
	ball.add_child(art)
	ball.z_index = 22
	ball.set_meta("out", 0.0)

	_set_layers(ball, [_color_bit(color_id)], [LAYER_OUTER, _color_bit(color_id)])

	var min_x: float = _spawn_min_x
	var max_x: float = _spawn_max_x
	if max_x - min_x < 50.0:
		min_x = play_left + 130.0
		max_x = play_right - 130.0
	var sx: float = randf_range(min_x, max_x)
	if at_x >= 0.0:
		sx = clampf(at_x, min_x, max_x)
	ball.global_position = Vector2(sx, play_top + ball_radius + 4.0)

	# report contacts so a tool pushing the ball can be heard (_on_ball_touched)
	ball.contact_monitor = true
	ball.max_contacts_reported = 2
	ball.body_entered.connect(_on_ball_touched.bind(ball))
	add_child(ball)
	_balls.append(ball)
	spawned_count += 1
	game.play_sound("spawn")
	game.tutorial_notify("ball_spawned")   # no-op outside tutorial mode

func _resolve_ball(ball: RigidBody2D, scored: bool) -> void:
	if not is_instance_valid(ball):
		return
	_balls.erase(ball)
	resolved_count += 1
	total_rounds += 1
	# Each ball, kept (2026-12-03): lost balls by color say whether one tool is the trouble.
	game.record_count("balls_scored" if scored else "balls_lost")
	game.record_trial({"color": int(ball.get_meta("color_id", 0)), "scored": scored,
		"ms": int(maxf(0.0, float(game.game_time) - float(ball.get_meta("spawn_ms", game.game_time))))})
	if scored:
		total_corrects += 1
		var elapsed: float = float(game.game_time) - float(ball.get_meta("spawn_ms", game.game_time))
		times_to_answer.append(maxf(elapsed, 0.0))
		while times_to_answer.size() > GenericGameUtil.MAX_TRIALS_PER_SESSION:
			times_to_answer.remove_at(0)
		var speed_bonus: int = maxi(0, 10 - int(elapsed / 1000.0))
		game.add_score_and_time(15 + speed_bonus, 0)
		game.add_correct_or_mistake(1, 0)
		game.play_sound("correct")
		var cid: int = int(ball.get_meta("color_id", 0))
		if cid < _basket_flash.size():
			_basket_flash[cid] = 1.0
			_basket_since[cid] = 0.0
			_clock.call("race", COLORS[cid])
		# (over the bucket's mouth: on the bucket itself, in its own color, it could not be read)
		var mouth: PackedVector2Array = _basket_polys[cid]
		_pop_at((mouth[0] + mouth[1]) * 0.5 - Vector2(0.0, 18.0), 15 + speed_bonus, COLORS[cid].lightened(0.55))
		game.tutorial_notify("ball_scored")
	else:
		var penalty: int = mini(5, game.score)
		game.add_score_and_time(-penalty, 0)
		game.add_correct_or_mistake(0, 1)
		game.play_sound("wrong")
		game.tutorial_notify("ball_missed")
		_flash_miss(ball.global_position)
		if penalty > 0:
			_pop_at(ball.global_position + Vector2(0.0, -34.0), -penalty, PtbitsArt.HAZARD)
	MainGlobals.global_update_hud()
	ball.queue_free()

	# check level completion immediately on every resolve (hit OR miss)
	if resolved_count >= rounds and not game.level_is_done:
		_level_done(true)

# The score change, said where it happened. The HUD number ticking is not feedback a player can
# connect to the ball they just lost.
func _pop_at(pos: Vector2, amount: int, col: Color) -> void:
	var pop: Node2D = Node2D.new()
	pop.z_index = 62
	pop.position = Vector2(
		clampf(pos.x, play_left + 40.0, play_right - 40.0),
		clampf(pos.y, play_top + 40.0, play_bottom - 60.0))
	var label: String = ("+%d" % amount) if amount >= 0 else ("\u2212%d" % -amount)
	var font: Font = MainGlobals.get_text_font()
	var fsize: int = 34 if MainGlobals.is_mobile() else 26
	pop.draw.connect(func() -> void:
		var w: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsize).x
		var at: Vector2 = Vector2(-w * 0.5, 0.0)
		pop.draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsize, 6,
			Color(0.0, 0.0, 0.0, 0.75))
		pop.draw_string(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsize, col))
	add_child(pop)
	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(pop, "position:y", pop.position.y - 52.0, 0.85).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(pop, "modulate:a", 0.0, 0.85).set_delay(0.25)
	tw.chain().tween_callback(pop.queue_free)

func _flash_miss(pos: Vector2) -> void:
	# A DRAWN cross, not the "✗" character. The UI font is Open Sans (MainGlobals
	# .get_system_sans_font), which has no U+2717, so whether anything appeared came down to
	# whether the device happened to have a symbol font to fall back on — on one that does not,
	# a lost ball flashed an empty box. Two strokes cost nothing and always look the same.
	var mark: Node2D = Node2D.new()
	mark.z_index = 60
	var fx: float = clampf(pos.x, play_left + 24.0, play_right - 24.0)
	var fy: float = clampf(pos.y, play_top + 24.0, play_bottom - 44.0)
	mark.position = Vector2(fx, fy)
	mark.modulate = Color(1.0, 0.35, 0.35)
	mark.draw.connect(func() -> void:
		var r: float = 17.0
		var w: float = 6.0
		mark.draw_line(Vector2(-r, -r), Vector2(r, r), Color.WHITE, w, true)
		mark.draw_line(Vector2(-r, r), Vector2(r, -r), Color.WHITE, w, true))
	add_child(mark)
	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(mark, "modulate:a", 0.0, 0.75)
	tw.tween_property(mark, "position:y", mark.position.y - 44.0, 0.75)
	tw.chain().tween_callback(mark.queue_free)

# --- Frame updates ----------------------------------------------------------

func _physics_process(delta: float) -> void:
	_update_pause_freeze()
	if game.playing and not game.paused() and not game.level_is_done:
		_corral_balls()
	if _dragging_tool == null or not is_instance_valid(_dragging_tool):
		return
	if game.paused() or not game.playing:
		return
	# the finger holds the loop; the disc (tool origin) sits grab_offset above it
	var target: Vector2 = _clamp_tool_pos(_drag_target - Vector2(0.0, grab_offset))
	var to_target: Vector2 = target - _dragging_tool.global_position
	var maxstep: float = TOOL_MAX_SPEED * delta
	if to_target.length() <= maxstep:
		_dragging_tool.global_position = target
	else:
		_dragging_tool.global_position += to_target.normalized() * maxstep

func _corral_balls() -> void:
	# Hard guarantee that a ball can never leave the field sideways or through the
	# ceiling — a deep tool-vs-wall pinch can positionally teleport a ball past a
	# wall (a jump velocity clamping can't stop), so we snap it back in and kill the
	# outward velocity. The bottom is left open so a genuine miss still falls through.
	var min_x: float = play_left + ball_radius
	var max_x: float = play_right - ball_radius
	var min_y: float = play_top + ball_radius
	for b in _balls:
		if not is_instance_valid(b):
			continue
		var v: Vector2 = b.linear_velocity
		var sp: float = v.length()
		if sp > MAX_BALL_SPEED:
			v = v * (MAX_BALL_SPEED / sp)
			b.linear_velocity = v
		var p: Vector2 = b.global_position
		var nx: float = clampf(p.x, min_x, max_x)
		var ny: float = maxf(p.y, min_y)
		if nx != p.x or ny != p.y:
			b.global_position = Vector2(nx, ny)
			var vv: Vector2 = b.linear_velocity
			if nx != p.x:
				vv.x = 0.0
			if ny != p.y and vv.y < 0.0:
				vv.y = 0.0
			b.linear_velocity = vv

func _update_pause_freeze() -> void:
	var want_frozen: bool = game.paused() or not game.playing or game.level_is_done
	if want_frozen == _phys_frozen:
		return
	_phys_frozen = want_frozen
	for b in _balls:
		if is_instance_valid(b):
			b.freeze = want_frozen

func _process(delta: float) -> void:
	# Deliberately BEFORE the playing/paused guard: the arena keeps breathing while a tutorial
	# caption holds the balls still, which is the difference between paused and switched off.
	_update_art(delta)
	if not game.playing or game.level_is_done or game.paused():
		return

	# spawn
	if not tutorial_hold_spawn and spawned_count < rounds and _balls.size() < max_active:
		_spawn_accum += delta
		if _spawn_accum >= spawn_interval:
			_spawn_accum = 0.0
			_spawn_ball()

	# scoring + miss detection
	var to_score: Array = []
	var to_miss: Array = []
	for ball in _balls:
		if not is_instance_valid(ball):
			continue
		var cid: int = int(ball.get_meta("color_id", 0))
		var pos: Vector2 = ball.global_position
		if pos.y > play_bottom + ball_radius * 2.0:
			to_miss.append(ball)
			continue
		var in_basket: bool = cid < _basket_rects.size() and (_basket_rects[cid] is Rect2) \
			and (_basket_rects[cid] as Rect2).has_point(pos)
		# A ball only resolves by being bucketed or by falling out the bottom — there is
		# NO rest timeout. A ball left stuck on a dropped tool is intentional: the player
		# must move the tool to free it (dropped tools are part of the game).
		if cid >= _basket_polys.size() or not (_basket_polys[cid] is PackedVector2Array):
			continue
		var poly: PackedVector2Array = _basket_polys[cid]
		if poly.size() < 4:
			continue
		# "armed" = the ball has been above the bucket MOUTH, i.e. it came over the
		# rim from above. Only then can it score — being pushed up through the zone
		# from below never arms it.
		if pos.y <= poly[0].y and pos.x >= poly[0].x and pos.x <= poly[1].x:
			ball.set_meta("armed", true)
		if not bool(ball.get_meta("armed", false)):
			continue
		if not in_basket:
			continue
		# this deep it is out of sight behind the bucket's near half and cannot come out again: home (until 2026-12-28 it had to come to rest first,
		# which could be seen through the glass and now would be half a second of nothing)
		to_score.append(ball)
	for ball in to_score:
		_resolve_ball(ball, true)
	for ball in to_miss:
		_resolve_ball(ball, false)

func _clamp_tool_pos(p: Vector2) -> Vector2:
	# p is the disc center: keep the disc top and the loop bottom inside the field
	var m: float = tool_radius + 4.0
	return Vector2(
		clampf(p.x, play_left + m, play_right - m),
		clampf(p.y, play_top + tool_radius + 4.0, play_bottom - grab_offset - loop_radius - tool_bottom_gap)
	)

# --- Input (drag a tool) ----------------------------------------------------

func _grab_at(pos: Vector2) -> AnimatableBody2D:
	var best: AnimatableBody2D = null
	var best_d: float = 1e9
	for t in _tools:
		if not is_instance_valid(t):
			continue
		# grab by the loop handle below the disc (so the finger stays off the disc/ball)
		var loop_c: Vector2 = t.global_position + Vector2(0.0, grab_offset)
		var dist: float = (pos - loop_c).length()
		if dist <= loop_radius + 34.0 and dist < best_d:
			best_d = dist
			best = t
	return best

# Single entry point for picking a tool up, so the tutorial notify covers touch and mouse alike.
# A tool meeting a ball: a soft bonk, at most once every 150 ms per ball, so a ball resting against
# a tool that is being dragged does not buzz.
func _on_ball_touched(body: Node, ball: RigidBody2D) -> void:
	if not (body is AnimatableBody2D) or not is_instance_valid(ball):
		return
	var last: int = int(ball.get_meta("touch_ms", -1000))
	if game.game_time - last < 150:
		return
	ball.set_meta("touch_ms", game.game_time)
	body.set_meta("hit_since", 0.0)
	body.set_meta("hit_way", ((ball.global_position - (body as Node2D).global_position).normalized()))
	game.play_sound("nudge")

func _begin_drag(t: AnimatableBody2D, idx: int, pos: Vector2) -> void:
	game.play_sound("grab")
	_dragging_tool = t
	_drag_index = idx
	_drag_target = pos
	_bring_tool_to_front(t)
	_has_grabbed = true
	game.tutorial_notify("tool_grabbed")

func _bring_tool_to_front(t: AnimatableBody2D) -> void:
	# raise the grabbed tool above the other tools; it stays there after it's dropped
	if _tools_layer != null and is_instance_valid(t) and t.get_parent() == _tools_layer:
		_tools_layer.move_child(t, _tools_layer.get_child_count() - 1)

func _input(event: InputEvent) -> void:
	if not game.playing or game.level_is_done or game.paused():
		return

	if event is InputEventScreenTouch:
		if event.pressed:
			if _dragging_tool == null:
				var t: AnimatableBody2D = _grab_at(event.position)
				if t != null:
					_begin_drag(t, event.index, event.position)
		elif event.index == _drag_index:
			_dragging_tool = null
			_drag_index = -1
	elif event is InputEventScreenDrag and event.index == _drag_index and _dragging_tool != null:
		_drag_target = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var tm: AnimatableBody2D = _grab_at(event.position)
			if tm != null:
				_begin_drag(tm, -1, event.position)
		else:
			if _drag_index == -1:
				_dragging_tool = null
	elif event is InputEventMouseMotion and _dragging_tool != null and _drag_index == -1:
		_drag_target = event.position

# --- Art -------------------------------------------------------------------

func _update_art(delta: float) -> void:
	_art_t += delta
	if _has_grabbed:
		_grab_hint = maxf(0.0, _grab_hint - delta * 2.2)
	for i in _basket_flash.size():
		_basket_flash[i] = maxf(0.0, _basket_flash[i] - delta * 1.7)
	for i in _basket_since.size():
		_basket_since[i] += delta
	_clock.call("run", delta)
	# a bucket dips on its springs as a ball drops into it, and comes up again
	for pic: Node in _pails.get_children():
		(pic as Node2D).position.y = float(pic.get_meta("at_y")) + _dip(int(pic.get_meta("color_id", 0)))
	for spring: Node in _shelves.get_children():
		if spring.has_meta("color_id"):
			(spring as Node2D).scale.y = (spring as Node2D).scale.x * (1.0 - _dip(int(spring.get_meta("color_id"))) / 26.0)
	for b: Variant in _balls:
		if is_instance_valid(b):
			_pose_ball(b, delta)
	for i in _bumper_glow.size():
		_bumper_glow[i] = maxf(0.0, _bumper_glow[i] - delta * 2.6)
	_sense_bumper_hits()
	for t in _tools:
		if is_instance_valid(t) and t.has_meta("art"):
			var art: Node2D = t.get_meta("art")
			# it gives a little under the ball, and springs back
			var since: float = float(t.get_meta("hit_since", 9.0)) + delta
			t.set_meta("hit_since", since)
			var give: Vector2 = (t.get_meta("hit_way", Vector2.UP) as Vector2) * -6.0 * exp(-since * 9.0) * cos(minf(since * 26.0, PI * 4.5))
			(t.get_meta("face") as Node2D).position = give if since < 0.6 else Vector2.ZERO
			if is_instance_valid(art):
				art.queue_redraw()
	queue_redraw()
	if _basket_front != null and is_instance_valid(_basket_front):
		_basket_front.queue_redraw()

# how far a bucket is down on its springs now
func _dip(color_id: int) -> float:
	var since: float = _basket_since[color_id]
	return 12.0 * exp(-since * 4.2) * sin(since * 17.0) if since < 2.0 else 0.0

# A ball's picture: upright however the ball rolls, out of the funnel's mouth in its first moments; and over or under its bucket's near half
func _pose_ball(ball: RigidBody2D, delta: float) -> void:
	var art: Node2D = ball.get_node("Art")
	var out: float = minf(1.0, float(ball.get_meta("out")) + delta / 0.5)
	ball.set_meta("out", out)
	art.global_rotation = 0.0
	art.global_position = ball.global_position - Vector2(0.0, SLIDE * (1.0 - out) * (1.0 - out))
	var cid: int = int(ball.get_meta("color_id", 0))
	var home: PackedVector2Array = _basket_polys[cid]
	# (18: between the two halves of its own bucket)
	ball.z_index = 18 if Rect2(home[0], Vector2(home[1].x - home[0].x, home[2].y - home[0].y)).grow(ball_radius).has_point(ball.global_position) else 22

# A ball touching a bumper is worth a glint, and asking the physics server for contacts would mean
# turning on contact monitoring for every ball. Proximity to the apex face is enough for a flash
# and costs one length() per ball per bumper.
func _sense_bumper_hits() -> void:
	if _bumpers.is_empty() or _balls.is_empty():
		return
	for i in _bumpers.size():
		var tri: PackedVector2Array = _bumpers[i]
		if tri.size() < 3:
			continue
		for b in _balls:
			if not is_instance_valid(b):
				continue
			var d: float = _dist_to_segment(b.global_position, tri[0], tri[1])
			d = minf(d, _dist_to_segment(b.global_position, tri[1], tri[2]))
			if d <= ball_radius + 3.0:
				if _bumper_glow[i] < 0.5:
					game.play_sound("bump")
				_bumper_glow[i] = 1.0
				break

static func _dist_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var len_sq: float = ab.length_squared()
	if len_sq < 0.001:
		return (p - a).length()
	var t: float = clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return (p - (a + ab * t)).length()

# --- Draw (background + baskets) -------------------------------------------

const CLOCK: GDScript = preload("res://ptbits/scripts/great_clock.gd")
var _clock: Node2D = null                  # the works that turn in the wall's window
var _board: Sprite2D = null
var _over: Sprite2D = null
var _pails: Node2D = null
var _shelves: Node2D = null               # under them: a shelf and two springs each
const SHELF: float = 138.0                # how far under a bucket's mouth its shelf is
const SLIDE: float = 84.0                 # how far up in the funnel a ball's picture starts

# the board's two pictures, for this screen's shape
func _dress_board() -> void:
	var phone: bool = MainGlobals.is_mobile()
	var full: Vector2 = Vector2(MainGlobals.full_screen_size)
	for pic: Sprite2D in [_board, _over]:
		pic.texture = PtbitsArt.board(phone) if pic == _board else PtbitsArt.over(phone)
		pic.scale = full / pic.texture.get_size()
	if _glow_tex == null:
		_glow_tex = PtbitsG.glow_texture()
	_clock.set("glow", _glow_tex)
	_clock.set("middle", Vector2(full.x * 0.5, (play_top + play_bottom) * 0.5 - 18.0))        # (it lies deep in the wall, seen from a little above)

func _art_area() -> Rect2:
	# the board runs to the screen's foot (behind the button bar)
	var bg_bottom: float = maxf(play_bottom, float(MainGlobals.full_screen_size.y))
	return Rect2(play_left, play_top, play_right - play_left, bg_bottom - play_top)

# the LIVE part of the board, under the pieces: the chevrons' chase, the buckets' own light, everyone's shade on the wall, dust, the trails behind fast balls
func _draw() -> void:
	var area: Rect2 = _art_area()
	if _glow_tex == null:
		_glow_tex = PtbitsG.glow_texture()
	PtbitsArt.lane_guides(self, area, _basket_polys.slice(0, num_colors), COLORS, _art_t)
	var pulse: float = 0.5 + 0.5 * sin(_art_t * 1.3)
	for i in num_colors:
		if i < _basket_polys.size() and _basket_polys[i] is PackedVector2Array and (_basket_polys[i] as PackedVector2Array).size() >= 4:
			var p: PackedVector2Array = _basket_polys[i]
			PtbitsArt.bucket_light(self, p, COLORS[i], pulse, _basket_flash[i] if i < _basket_flash.size() else 0.0, _glow_tex)
			PtbitsArt.shade(self, (p[0] + p[2]) * 0.5 + Vector2(8.0, 14.0), Vector2(84.0, 66.0), 0.62, _glow_tex)
	for tool: Variant in _tools:
		if is_instance_valid(tool):
			PtbitsArt.shade(self, (tool as Node2D).position, Vector2(tool_radius, tool_radius), 0.55, _glow_tex)
	PtbitsArt.motes(self, area, _art_t)
	for b in _balls:
		if is_instance_valid(b):
			PtbitsArt.shade(self, b.global_position, Vector2(ball_radius, ball_radius), 0.50 * float(b.get_meta("out", 1.0)), _glow_tex)
			PtbitsArt.ball_trail(self, b.global_position, b.linear_velocity, ball_radius, COLORS[int(b.get_meta("color_id", 0))])

# over the balls: a struck bumper's light, the stars out of a bucket (live)
func _draw_basket_fronts() -> void:
	for i in _bumpers.size():
		PtbitsArt.bumper_glow(_basket_front, _bumpers[i], _bumper_glow[i] if i < _bumper_glow.size() else 0.0, _glow_tex)
	for i in num_colors:
		if i < _basket_polys.size() and i < _basket_since.size() and _basket_polys[i] is PackedVector2Array:
			PtbitsArt.stars(_basket_front, _basket_polys[i], _basket_since[i], _glow_tex)

func _level_done(didwin: bool) -> void:
	game.level_is_done = true
	game.sig_level_is_done.emit(didwin)  # save the level score with the win flag
	if not didwin:
		sig_level_is_done.emit(false)
		return
	var pct: int = pct_correct()
	var need: int = int(PtbitsLevelConfig.get_level(current_level_id).get("pass_pct", 70))
	# Passing is a RESULT, not a formality: below the level's own accuracy the SAME level comes
	# round again instead of the next one.
	var passed: bool = pct >= need
	MainGlobals.global_level_is_done(passed)
	if current_level_id >= PtbitsLevelConfig.max_level():
		# already at the top level — loop it (no increase, no popup)
		sig_level_is_done.emit(true)
		return
	game.need_to_increase_level = passed   # a failed level is played again
	if not MainGlobals.sig_level_done_popup_closed.is_connected(_on_level_done_popup_closed):
		MainGlobals.sig_level_done_popup_closed.connect(_on_level_done_popup_closed)
	var extra: String = "\n\nAccuracy: %d%%\nMean time: %s\n\n%s" % [
		pct,
		GenericGameUtil.secs(mean_response_time_ms()) if not times_to_answer.is_empty() else "N/A",
		_progress_line(passed, need)
	]
	game.show_level_done_popup(self, "", "", current_level_id, extra, passed)

# What the player gets next, in words. "Accuracy: 40%" alone does not say whether they are moving
# on, which is the only thing they want to know at that moment.
func _progress_line(passed: bool, need: int) -> String:
	if not passed:
		return "You need at least %d%% accuracy to pass to the next level." % need
	return "Level passed. On to level %d." % (current_level_id + 1)

func _on_level_done_popup_closed() -> void:
	sig_level_is_done.emit(true)

func _on_time_over() -> void:
	pass

func mean_response_time_ms() -> int:
	if times_to_answer.is_empty():
		return 9999
	var s: float = 0.0
	for t in times_to_answer:
		s += t
	return roundi(s / times_to_answer.size())

func pct_correct() -> int:
	if total_rounds == 0:
		return 0
	return roundi(100.0 * float(total_corrects) / float(total_rounds))

func tick() -> void:
	pass

# --- tutorial staging -------------------------------------------------------

func _tutorial_setup() -> void:
	# Every ball comes from the coach (tutorial_ensure_ball), never from the spawn timer.
	tutorial_hold_spawn = true
	# The tutorial must never trip level completion: _resolve_ball ends the level as soon as
	# `rounds` balls have resolved, which would drop a "Level 1 completed" popup on top of the
	# coach. The player buckets two balls here and may miss a few more retrying.
	rounds = 1000000

# Let go of whatever the player was holding. While the coach talks the game is paused, so _input
# never sees the finger lift — without this the tool would lurch to the last touch point the moment
# play resumes.
func tutorial_release_drag() -> void:
	_dragging_tool = null
	_drag_index = -1

# Spawn one ball of a named color, dead center of the spawn band so it is reachable and is not
# already above a bucket. Called from a step's setup or its per-frame tick.
func tutorial_spawn_ball(color_id: int) -> void:
	var cx: float = (_spawn_min_x + _spawn_max_x) * 0.5
	_spawn_ball(color_id, cx)

# Keep exactly one ball of this color in play: used as a step `tick`, so a ball that is missed or
# wedged while the player is still learning is quietly replaced instead of stalling the step.
func tutorial_ensure_ball(color_id: int) -> void:
	for b in _balls:
		if is_instance_valid(b):
			return
	tutorial_spawn_ball(color_id)

# --- things for the coach to point at (all in SCREEN coordinates) -----------

func _tool_of(color_id: int) -> AnimatableBody2D:
	if color_id < 0 or color_id >= _tools.size():
		return null
	var t = _tools[color_id]
	return t if t is AnimatableBody2D and is_instance_valid(t) else null

# The whole tool: disc at the top, loop handle at the bottom.
func tutorial_tool_rect(color_id: int) -> Rect2:
	var t: AnimatableBody2D = _tool_of(color_id)
	if t == null:
		return Rect2()
	var c: Vector2 = t.get_global_transform_with_canvas().origin
	var half_w: float = tool_radius + 8.0
	var top: float = c.y - tool_radius - 8.0
	var bot: float = c.y + grab_offset + loop_radius + 8.0
	return Rect2(c.x - half_w, top, half_w * 2.0, bot - top)

# Just the ring the player must actually take hold of — the disc is not a grab point, and framing
# the whole tool while saying "grab it here" would point at the wrong half of it.
func tutorial_tool_loop(color_id: int) -> Vector2:
	var t: AnimatableBody2D = _tool_of(color_id)
	if t == null:
		return Vector2.ZERO
	return t.get_global_transform_with_canvas() * Vector2(0.0, grab_offset)

func tutorial_basket_rect(color_id: int) -> Rect2:
	if color_id < 0 or color_id >= _basket_polys.size():
		return Rect2()
	var poly = _basket_polys[color_id]
	if not (poly is PackedVector2Array) or (poly as PackedVector2Array).size() < 4:
		return Rect2()
	var lo: Vector2 = Vector2(1e9, 1e9)
	var hi: Vector2 = Vector2(-1e9, -1e9)
	for pt in (poly as PackedVector2Array):
		lo = lo.min(pt)
		hi = hi.max(pt)
	return Rect2(lo, hi - lo)

# All the baskets at once, for "these are the baskets".
func tutorial_all_baskets_rect() -> Rect2:
	var res: Rect2 = Rect2()
	for i in num_colors:
		var r: Rect2 = tutorial_basket_rect(i)
		if r.size.x <= 0.0:
			continue
		res = r if res.size.x <= 0.0 else res.merge(r)
	return res

func tutorial_ball_pos() -> Vector2:
	for b in _balls:
		if is_instance_valid(b):
			return (b as Node2D).get_global_transform_with_canvas().origin
	return Vector2.ZERO

func tutorial_has_ball() -> bool:
	for b in _balls:
		if is_instance_valid(b):
			return true
	return false
