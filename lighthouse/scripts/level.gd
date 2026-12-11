extends CanvasLayer

# Lighthouse: a boat crosses a dark sea at night, from the bottom center to a pier at the top
# center. Nothing in the sea can be seen except where light falls on it: the lighthouse in the
# middle sweeps a beam round, widening as it goes out and lighting EVERYTHING in its way, and the
# boat carries a small light of its own that is bright at the bow and fades ahead. Rocks, wrecks and
# cliffs show only in slices as the light passes, so getting across is remembering where they were.
#
# HOW THE DARK IS MADE. The sea, the obstacles and the pier live in their own CanvasLayer under a
# near-black CanvasModulate, and two PointLight2Ds light them: the beam (a long wedge texture,
# rotated about the lamp) and the boat's light (a cone at the bow). Anything in that layer is visible
# exactly where, and as much as, a light falls on it -- "partially seen" is not computed, it is what
# lighting does. The beam's sides are soft in the texture and it turns smoothly, so a lit thing fades
# as the beam moves off it; there is no afterglow.
#
# What must ALWAYS be visible -- the boat, the lighthouse's head seen from above, the drawn route --
# is drawn in this layer, above the dark one, and is not touched by the CanvasModulate. So are two
# things that only add atmosphere: a faint moonlit sheen the same over the whole sea, and mist in the
# beam (night_air.gdshader). Neither knows where anything is, so neither gives anything away.
#
# MOVEMENT IS CONTINUOUS. The boat has a position and a heading, turns at a limited rate toward the
# next point of its route, and sails at the level's speed. A drawn route is kept as the points drawn
# (thinned), never snapped to cells. Arrow keys steer too: left/right turn, up sails ahead, down
# stops. A tap on the boat stops it; a tap elsewhere sends it straight there.
#
# Input is the mouse button and mouse motion only: touch is emulated as mouse.

var game: GenericGameUtil
var current_level_id: int = 1

# --- level params (LighthouseLevelConfig), in 680-wide units until scaled by _k ---
var n_obstacles: int = 6
var obstacle_size: float = 34.0
var beam_turn_deg: float = 50.0
var beam_width: float = 230.0
var boat_light: float = 150.0
var boat_speed: float = 105.0
var max_rounds: int = 3
var round_ms: float = 60000.0             # each round's time limit
var same_sea: bool = true
var max_crashes: int = 3                  # the first round's; see max_crashes_for()
var n_boats: int = 0                      # other boats crossing the sea

const REF_W: float = 680.0
var _k: float = 1.0                       # sea width / REF_W

# --- the sea ---
var _sea: Rect2 = Rect2()
var _world_layer: CanvasLayer = null
var _world: Node2D = null
var _dark: CanvasModulate = null
var _beam: PointLight2D = null

# A very small, very faint glow round each light source, on the water just around it -- the lantern,
# the boat's lamp, and the green harbor light. NOT lights: soft additive sprites (_glows, drawn above
# the dark layer). Only the beam and the boat's lamp are PointLight2Ds. Five moving lights was the
# likeliest cause of jitter on a phone: a 2D light costs per lit pixel per item it touches, the beam
# covers most of the screen, and every extra light multiplied that. These three only ever needed to
# LOOK like light on the water.
var _glows: Node2D = null
var _glow_tex: Texture2D = null
var _harbor_pos: Vector2 = Vector2.ZERO
const LANTERN_GLOW: Color = Color(0.30, 0.24, 0.14)
const BOAT_GLOW: Color = Color(0.22, 0.35, 0.44)
const HARBOR_GLOW: Color = Color(0.06, 0.30, 0.18)
var _boat_lamp: PointLight2D = null
var _overlay: Node2D = null
var _route_line: Line2D = null
# The sea is a shader (sea.gdshader) on _sea_bg, lit like everything in the dark layer. _waves_node
# draws the foam breaking on the rocks each frame, and is where the shaders get the game's clock.
var _sea_bg: Node2D = null
const SEA_SHADER: Shader = preload("res://lighthouse/scripts/sea.gdshader")
var _sea_mat: ShaderMaterial = null
# Seen WITHOUT the lights, above the dark (night_air.gdshader): a faint moonlit sheen over the whole
# sea, the same everywhere so it gives no rock away, and mist drifting in the beam. And a soft dark
# edge round the sea (_vignette) so it does not end in a hard box.
const AIR_SHADER: Shader = preload("res://lighthouse/scripts/night_air.gdshader")
var _shimmer: Node2D = null
var _shimmer_mat: ShaderMaterial = null
var _haze: Node2D = null
var _haze_mat: ShaderMaterial = null
var _vignette: Node2D = null
var _waves_node: Node2D = null

# One per obstacle: {kind: "rock"|"wreck"|"cliff", poly: PackedVector2Array (sea coords), center:
# Vector2, r: float, seen: bool, deck: Array (wreck planks)}. `seen` is set the first time any light
# falls on it, and kept for as long as the sea is (the whole level when same_sea).
var obstacles: Array = []
# OTHER BOATS, crossing the sea from one edge to the other, slowly: {path: PackedVector2Array, next:
# int, pos: Vector2, heading: float, speed: float, seen: bool}. Each has its OWN ROUTE, found once
# when the sea is built: a grid search (AStarGrid2D) from one edge to the other at its starting
# height, with a boat's width of clearance from every obstacle, the lighthouse and the pier -- so it
# runs straight where the sea is clear and curves round whatever is in the way, and a boat can never
# meet an obstacle. It follows the route turning smoothly, and starts again at its beginning off the
# far edge. In the dark layer like the rocks: seen only where light falls. Bumping into one is a crash
# (hit_at returns TRAFFIC + its index); one that would run into the player's boat waits, and so does
# the later of two boats about to touch. (Horizontal lanes reserved before the rocks were placed were
# tried and rejected: they bent the rock layout round them and capped the number of boats.)
var traffic: Array = []
const TRAFFIC: int = 1000
const TRAFFIC_LEN: float = 46.0           # 680-wide units
const TRAFFIC_WID: float = 16.0
var _traffic_node: Node2D = null
var _lh_pos: Vector2 = Vector2.ZERO      # the lighthouse: center of the sea
var _lh_r: float = 30.0                  # its rock island's radius (an obstacle too)
var _pier: Rect2 = Rect2()               # the whole pier's bounds (kept clear of obstacles)
var _pier_walk: Rect2 = Rect2()
var _pier_head: Rect2 = Rect2()
var _dock: Vector2 = Vector2.ZERO        # just below the landing: the approach kept clear and searched to
var _start: Vector2 = Vector2.ZERO

# --- the boat ---
var boat_pos: Vector2 = Vector2.ZERO
var boat_heading: float = -PI * 0.5      # radians; -PI/2 is straight up the screen
var boat_moving: bool = false
var route: Array = []                    # Array of Vector2, the points still to sail through
# The boat's length, 680-wide units: bigger on a PHONE, where a 680-wide canvas is a hand's width and
# the 30 it used to be everywhere was a speck. Its collision radius follows it.
const BOAT_LEN: float = 40.0
# EVERYTHING IN THE SEA IS BIGGER ON A PHONE by this much: the boat, the rocks and wrecks, the other
# boats, the pier, the lighthouse -- and every clearance measured from them, which follow because
# they are computed from these sizes. A 680-wide canvas is a hand's width on a phone, and sizes chosen
# on a desktop were specks. The phone's sea is also much taller (about 930 units against 560), so the
# bigger things still fit with room to spare.
const MOBILE_SCALE: float = 1.35
var _s: float = 1.0
var _traffic_len: float = 46.0
var _traffic_wid: float = 16.0
var _boat_len: float = 40.0
var _boat_r: float = 12.0
const TURN_RATE: float = 3.2             # radians a second
const LOOKAHEAD: float = 34.0            # 680-wide units: how far along its route the boat aims
const PACE_EASE: float = 3.0             # how fast the speed eases to what the course allows, a second
var _pace: float = 0.0                   # 0..1 of boat_speed, eased
var beam_angle: float = 0.0
var _invuln_until: float = 0.0
# What the boat last crashed into (an obstacle's index, -1 the lighthouse rock, NO_CRASH nothing).
# Touching it again does not count until the boat has been CRASH_CLEAR away from it -- a boat nosing
# along a rock it has just hit is one crash, not one every 0.7 s.
const NO_CRASH: int = -99
const CRASH_CLEAR: float = 22.0           # 680-wide units beyond the boat's own radius
var _last_crash: int = NO_CRASH
var _crash_t: float = -10000.0
var _crash_at: Vector2 = Vector2.ZERO

# --- phases ---
enum Phase { IDLE, PLAY, ROUND_OVER, ROUND_CARD, DONE }
var phase: int = Phase.IDLE
var _phase_start: float = 0.0
var _awaiting_round_card: bool = false
var _awaiting_summary: bool = false
var round_index: int = 0                 # 1-based once a round starts
var _round_t: float = 0.0                # ms sailed this round
var _round_won: bool = false
var _timed_out: bool = false             # this round's time ran out

# --- what is recorded, per level ---
var round_times_ms: Array = []           # every round's crossing time, won or not
var round_solved: Array = []             # whether each round reached the pier
var round_timed_out: Array = []          # whether each lost round lost to the clock
var round_collisions: Array = []         # collisions in each round
var collisions_total: int = 0
var collisions_seen: int = 0             # collisions with something the light had shown before
var rounds_won: int = 0
var lives: int = 3                       # lifebuoys left this round; the round is lost at 0

# --- input ---
const TAP_SLOP: float = 12.0
# HOW CLOSE A TAP HAS TO BE TO STOP THE BOAT. It was 0.9 of a boat length (about 27 units) from where
# the boat was at the RELEASE: on a phone a fingertip covers about 90 units, and the boat goes on
# sailing between touch and lift, so most taps meant as "stop" missed and sent the boat to the tap.
# Now a radius sized for a finger, measured to where the boat was at the touch OR at the lift,
# whichever is nearer.
const STOP_TAP_R_MOBILE: float = 52.0
const STOP_TAP_R_DESKTOP: float = 36.0
var _boat_at_press: Vector2 = Vector2.ZERO
const RESUME_MS: int = 300
const RESUME_PX: float = 70.0
var _released_ms: int = -100000
var _pressed: bool = false
var _press_at: Vector2 = Vector2.ZERO
var _drawing: bool = false
var _drawn: Array = []

# --- ui (built in code) ---
var _caption: Label = null
var _feedback: Label = null
var _bar_track: ColorRect = null
var _bar_fill: ColorRect = null
var _bar_full_w: float = 200.0
var _bar_h: float = 14.0

const BG: Color = Color(0.02, 0.03, 0.06)
# What the dark leaves of the sea. Nearly black ON PURPOSE: at a few percent, pale rock stayed a
# shade above the sea around it and every obstacle showed as a faint silhouette in the dark.
const NIGHT: Color = Color(0.010, 0.013, 0.025)
const FEEDBACK_SEC: float = 1.2
const CRASH_SEC: float = 0.5

# SOUNDS made for this game (devtools/make_lighthouse_sounds.py synthesizes all five): the night sea
# as a seamless loop, a wooden hull on rock, a knock on the pier with a ship's bell, a small outboard
# whose pitch and volume follow the boat's speed, and a distant foghorn now and then. They replaced a
# car crash, an arcade coin and a stock wave loop, none of which belonged at sea.
var crash_audio = preload("res://art/sounds/lighthouse_crash.ogg")
var dock_audio = preload("res://art/sounds/lighthouse_dock.ogg")
var waves_audio = preload("res://art/sounds/lighthouse_ambient.ogg")
# SOFT WAVES under the music (the user's call, 2026-11-09): the old sea loop, kept well below the tune
# so it is a texture and not the noise bed it was on its own.
var sea_audio = preload("res://art/sounds/lighthouse_sea.ogg")
const SEA_DB: float = -18.0
var motor_audio = preload("res://art/sounds/lighthouse_motor.wav")
var horn_audio = preload("res://art/sounds/lighthouse_foghorn.ogg")
const HORN_EVERY: Vector2 = Vector2(35.0, 70.0)    # seconds of sailing between foghorns, at random
const HORN_CLEAR: float = 200.0                     # 680-wide units from the pier inside which it never sounds
var _next_horn_ms: float = 0.0

signal sig_level_is_done(didwin: bool)
signal started_playing
signal lives_changed

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

func _ready() -> void:
	game = LighthouseG.game
	game.add_sound(self, "crash", crash_audio)
	game.add_sound(self, "dock", dock_audio)
	game.add_sound(self, "waves", waves_audio, true)
	game.add_sound(self, "motor", motor_audio, true)
	game.add_sound(self, "horn", horn_audio)
	game.set_sound_volume("waves", -6.0)
	game.add_sound(self, "sea", sea_audio, true)
	game.set_sound_volume("sea", SEA_DB)
	game.set_sound_volume("dock", -3.0)
	game.set_sound_volume("horn", -13.0)
	_rng.randomize()
	_build_ui()
	# The dark layer is a CanvasLayer of its own, so hiding this one does not reach it.
	visibility_changed.connect(func() -> void: _world_layer.visible = visible)

# --- UI ------------------------------------------------------------------------------------------

func _build_ui() -> void:
	_world_layer = CanvasLayer.new()
	_world_layer.layer = 0
	add_child(_world_layer)
	_dark = CanvasModulate.new()
	_dark.color = NIGHT
	_world_layer.add_child(_dark)
	_sea_bg = Node2D.new()
	_sea_mat = ShaderMaterial.new()
	_sea_mat.shader = SEA_SHADER
	_sea_bg.material = _sea_mat
	_sea_bg.draw.connect(func() -> void:
		if _sea.size.x > 0.0:
			_sea_bg.draw_rect(_sea, Color.WHITE))
	_world_layer.add_child(_sea_bg)
	_waves_node = Node2D.new()
	_waves_node.draw.connect(_draw_waves)
	_world_layer.add_child(_waves_node)
	_world = Node2D.new()
	_world.draw.connect(_draw_world)
	_world_layer.add_child(_world)
	_traffic_node = Node2D.new()
	_traffic_node.draw.connect(_draw_traffic)
	_world_layer.add_child(_traffic_node)
	_beam = PointLight2D.new()
	_beam.texture = _beam_texture()
	_beam.energy = 1.25
	_beam.height = 90.0
	_world_layer.add_child(_beam)
	_glow_tex = _glow_texture()
	_boat_lamp = PointLight2D.new()
	_boat_lamp.texture = _cone_texture()
	_boat_lamp.energy = 2.2
	_world_layer.add_child(_boat_lamp)

	_shimmer = Node2D.new()
	_shimmer_mat = ShaderMaterial.new()
	_shimmer_mat.shader = AIR_SHADER
	_shimmer_mat.set_shader_parameter("mode", 0)
	_shimmer.material = _shimmer_mat
	_shimmer.draw.connect(func() -> void:
		if _sea.size.x > 0.0:
			_shimmer.draw_rect(_sea, Color.WHITE))
	add_child(_shimmer)
	_haze = Node2D.new()
	_haze_mat = ShaderMaterial.new()
	_haze_mat.shader = AIR_SHADER
	_haze_mat.set_shader_parameter("mode", 1)
	_haze.material = _haze_mat
	_haze.draw.connect(_draw_haze)
	add_child(_haze)
	_vignette = Node2D.new()
	_vignette.draw.connect(_draw_vignette)
	add_child(_vignette)

	_route_line = Line2D.new()
	_route_line.width = 4.0
	_route_line.default_color = Color(1.0, 0.86, 0.45, 0.55)
	_route_line.joint_mode = Line2D.LINE_JOINT_ROUND
	_route_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_route_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	add_child(_route_line)
	_glows = Node2D.new()
	var add_mat: CanvasItemMaterial = CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glows.material = add_mat
	_glows.draw.connect(_draw_glows)
	add_child(_glows)
	_overlay = Node2D.new()
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)

	_bar_track = ColorRect.new()
	_bar_track.color = Color(1, 1, 1, 0.10)
	_bar_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar_track)
	_bar_fill = ColorRect.new()
	_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_fill.visible = false
	add_child(_bar_fill)
	_caption = _make_label(Color(1, 1, 1, 0.92))
	add_child(_caption)
	_feedback = _make_label(Color(0.3, 0.9, 0.45))
	_feedback.z_index = 40
	_feedback.hide()
	add_child(_feedback)

func _make_label(col: Color) -> Label:
	var lbl: Label = Label.new()
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	lbl.add_theme_constant_override("outline_size", 5)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl

func _place(c: Control, x: float, y: float, w: float, h: float) -> void:
	c.position = Vector2(x, y)
	c.size = Vector2(w, h)

# The sea is everything between the caption and the app's bottom bar, full width. Its geometry is
# fixed when a level loads; a resize only moves the labels.
func _layout_ui() -> Rect2:
	var sw: float = float(MainGlobals.screen_size.x)
	var sh: float = float(MainGlobals.screen_size.y)
	var mob: bool = MainGlobals.is_mobile()
	var hh: float = float(MainGlobals.header_height)
	MainGlobals.set_font_size(_caption, 20)
	MainGlobals.set_font_size(_feedback, 48)
	_bar_h = 22.0 if mob else 14.0
	var bar_x: float = 22.0
	var bar_y: float = hh + 4.0     # 4 up since the strip lost its 4-unit black line (2026-11-11)
	_bar_full_w = sw - bar_x * 2.0
	_place(_bar_track, bar_x, bar_y, _bar_full_w, _bar_h)
	_bar_fill.position = Vector2(bar_x, bar_y)
	var cap_h: float = 48.0 if mob else 36.0
	var cap_top: float = 136.0          # below the level number, which main.gd moves to y 88-128
	_place(_caption, 0.0, cap_top, sw, cap_h)
	var top: float = cap_top + cap_h + 6.0
	var bottom_bar: float = 70.0 if mob else 44.0
	# The sea stops ABOVE the app's bottom bar: it used to reach 7 units under the hamburger button.
	var bottom: float = sh - bottom_bar - 26.0
	var sea: Rect2 = Rect2(8.0, top, sw - 16.0, maxf(120.0, bottom - top))
	_place(_feedback, 0.0, sea.position.y + sea.size.y * 0.30 - 60.0, sw, 120.0)
	return sea

# --- light textures --------------------------------------------------------------------------------

# The beam, along +x from the texture's center: narrow at the lamp, `beam_width` wide at the far
# edge of the sea, with sides that fade over a third of its half-width so a lit thing fades in and
# out as the beam passes. Small (256 px) and scaled up with texture_scale.
const BEAM_TEX: int = 256
func _beam_texture() -> Texture2D:
	var img: Image = Image.create(BEAM_TEX, BEAM_TEX, false, Image.FORMAT_RGBA8)
	var c: float = float(BEAM_TEX) * 0.5
	# the width is set per level by rescaling the texture's y (see _apply_level_lights); here the
	# beam's half-width grows from 3% of the radius at the lamp to 50% at the edge
	for y in BEAM_TEX:
		for x in BEAM_TEX:
			var px: float = float(x) + 0.5 - c
			var py: float = float(y) + 0.5 - c
			var a: float = 0.0
			if px > 0.0:
				var t: float = px / c
				var half: float = c * (0.03 + 0.47 * t)
				var lat: float = absf(py) / half
				var side: float = 1.0 - smoothstep(0.62, 1.0, lat)
				var along: float = (1.0 - 0.45 * t) * (1.0 - smoothstep(0.92, 1.0, t))
				a = side * along
			img.set_pixel(x, y, Color(1.0, 0.95, 0.80, a))
	return ImageTexture.create_from_image(img)

# The boat's light: a cone along +x from the texture's center, bright at the bow and fading into the
# dark at its end.
const CONE_TEX: int = 128
func _cone_texture() -> Texture2D:
	var img: Image = Image.create(CONE_TEX, CONE_TEX, false, Image.FORMAT_RGBA8)
	var c: float = float(CONE_TEX) * 0.5
	for y in CONE_TEX:
		for x in CONE_TEX:
			var px: float = float(x) + 0.5 - c
			var py: float = float(y) + 0.5 - c
			var a: float = 0.0
			var d: float = Vector2(px, py).length()
			if px > -2.0 and d < c:
				var ang: float = absf(atan2(py, maxf(px, 0.001)))
				var cone: float = 1.0 - smoothstep(0.34, 0.55, ang)
				var fall: float = pow(1.0 - d / c, 1.1)
				a = cone * fall
			img.set_pixel(x, y, Color(1.0, 0.92, 0.70, a))
	return ImageTexture.create_from_image(img)

# A soft round glow: the lamp lighting its own rock.
func _glow_texture() -> Texture2D:
	var n: int = 64
	var img: Image = Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c: float = float(n) * 0.5
	for y in n:
		for x in n:
			var d: float = Vector2(float(x) + 0.5 - c, float(y) + 0.5 - c).length() / c
			img.set_pixel(x, y, Color(1.0, 0.9, 0.7, clampf(1.0 - d, 0.0, 1.0) ** 1.6))
	return ImageTexture.create_from_image(img)

func _apply_level_lights() -> void:
	# The beam reaches the farthest corner of the sea.
	var reach: float = 0.0
	for corner: Vector2 in [_sea.position, _sea.position + Vector2(_sea.size.x, 0.0),
			_sea.position + Vector2(0.0, _sea.size.y), _sea.end]:
		reach = maxf(reach, corner.distance_to(_lh_pos))
	_beam.position = _lh_pos
	_beam.texture_scale = reach / (float(BEAM_TEX) * 0.5)
	# The texture's edge half-width is 50% of the reach; scale y so it is beam_width / 2 instead.
	var want_half: float = beam_width * _k * 0.5
	_beam.scale = Vector2(1.0, clampf(want_half / (reach * 0.5), 0.15, 3.0))
	_boat_lamp.texture_scale = boat_light * _k / (float(CONE_TEX) * 0.5)

# --- level flow ----------------------------------------------------------------------------------

func new_game(from_scratch: bool = true) -> void:
	game.level_is_done = false
	game.level_is_ready = false
	if from_scratch:
		current_level_id = LighthouseG.starting_level_id
	elif game.need_to_increase_level:
		current_level_id = LighthouseLevelConfig.next_id(current_level_id)
	game.need_to_increase_level = false
	round_times_ms.clear()
	round_solved.clear()
	round_timed_out.clear()
	round_collisions.clear()
	collisions_total = 0
	collisions_seen = 0
	rounds_won = 0
	round_index = 0
	_timed_out = false
	_awaiting_round_card = false
	_forget_crash_times()
	_awaiting_summary = false
	phase = Phase.IDLE
	_feedback.hide()
	_caption.text = ""
	_bar_fill.visible = false
	route.clear()
	_reset_gesture()
	_route_line.points = PackedVector2Array()
	_load_level(current_level_id)
	_s = MOBILE_SCALE if MainGlobals.is_mobile() else 1.0
	_boat_len = BOAT_LEN * _s
	_traffic_len = TRAFFIC_LEN * _s
	_traffic_wid = TRAFFIC_WID * _s
	_boat_r = _boat_len * 0.30
	_sea = _layout_ui()
	_k = _sea.size.x / REF_W
	_lh_pos = _sea.get_center()
	_lh_r = 26.0 * _k * _s
	_build_fixtures()
	_build_sea()
	_build_traffic()
	_apply_level_lights()
	_reset_boat()
	_world.queue_redraw()
	_sea_bg.queue_redraw()
	_waves_node.queue_redraw()
	_shimmer.queue_redraw()
	_haze.queue_redraw()
	_vignette.queue_redraw()
	_overlay.queue_redraw()
	if game.tutorial_mode:
		game.level_is_ready = true
		started_playing.emit()
		return
	if not MainGlobals.sig_game_popup_closed.is_connected(_on_game_popup_closed):
		MainGlobals.sig_game_popup_closed.connect(_on_game_popup_closed)
	game.show_game_popup(self, round_title(1), briefing_text(1))

# TWO cards between rounds. First the SUMMARY of the round just played (summary_title/summary_text:
# "Round 1 complete" or "Round 1 failed" -- the title gives the card its gold or warm look and a
# Continue button), then the INTRO of the next (round_title/briefing_text: that round's facts, its own
# crash limit among them), the same card round 1 opens with. Facts only: how the game is played is
# the instructions screen's and the tutorial's.
func round_title(k: int) -> String:
	if k <= 1:
		return "Level %d \u00b7 Round 1 of %d" % [current_level_id, max_rounds]
	return "Round %d of %d" % [k, max_rounds]

func summary_title() -> String:
	var ok: bool = not round_solved.is_empty() and bool(round_solved.back())
	return "Round %d %s" % [round_solved.size(), "complete" if ok else "failed"]

func summary_text() -> String:
	var p: int = round_solved.size() - 1
	var ok: bool = bool(round_solved[p])
	var lines: Array = []
	lines.append("Result: " + ("Docked" if ok else ("Out of time" if bool(round_timed_out[p]) else "Too many crashes")))
	if ok:
		lines.append("Time: " + _fmt_secs(float(round_times_ms[p]) / 1000.0))
	lines.append("Crashes: %d" % int(round_collisions[p]))
	return "\n".join(lines)

func briefing_text(k: int = 1) -> String:
	var lines: Array = []
	# Short values: the table is as wide as its widest row, and a long one pushed the card off a
	# phone's screen.
	lines.append("Obstacles: %d" % n_obstacles)
	lines.append("Other boats: " + (str(n_boats) if n_boats > 0 else "None"))
	lines.append("Same sea: " + ("Yes" if same_sea else "No"))
	lines.append("Max crashes: %d" % max_crashes_for(k))
	lines.append("Max time: " + _fmt_secs(round_ms_for(k) / 1000.0))
	return "\n".join(lines)

func _on_game_popup_closed() -> void:
	if _awaiting_summary:
		# the summary closed: now the next round's own card
		_awaiting_summary = false
		_awaiting_round_card = true
		game.show_game_popup(self, round_title(round_index + 1), briefing_text(round_index + 1))
		return
	if _awaiting_round_card:
		_awaiting_round_card = false
		_next_round()
		return
	if not game.level_is_done and not game.level_is_ready:
		game.level_is_ready = true
		started_playing.emit()

func stop_level() -> void:
	_awaiting_round_card = false
	_awaiting_summary = false
	_reset_gesture()
	phase = Phase.IDLE
	_feedback.hide()
	_bar_fill.visible = false
	route.clear()
	_route_line.points = PackedVector2Array()
	game.stop_sound("waves")
	game.stop_sound("sea")
	game.stop_sound("motor")

func _load_level(id: int) -> void:
	var def: Dictionary = game.endless_cfg(LighthouseLevelConfig.get_level(id), LighthouseLevelConfig.LEVELS, LighthouseLevelConfig.ENDLESS)
	n_obstacles = maxi(0, int(def.get("obstacles", 6)))
	obstacle_size = maxf(8.0, float(def.get("obstacle_size", 30)))
	beam_turn_deg = float(def.get("beam_turn_deg", 45))
	beam_width = maxf(20.0, float(def.get("beam_width", 200)))
	boat_light = maxf(20.0, float(def.get("boat_light", 130)))
	boat_speed = maxf(20.0, float(def.get("boat_speed", 110)))
	max_rounds = maxi(1, int(def.get("rounds", 3)))
	round_ms = maxf(10.0, float(def.get("round_sec", 60))) * 1000.0
	same_sea = bool(def.get("same_sea", true))
	n_boats = maxi(0, int(def.get("boats", 0)))
	max_crashes = maxi(0, int(def.get("max_crashes", 3)))
	on_route = maxi(0, int(def.get("on_route", 0)))
	time_shrink = clampf(float(def.get("time_shrink", 0.0)), 0.0, 0.5)
	game.level_label_changed("Level " + str(def.get("name", id)))
	game.set_task_signature({"obstacles": n_obstacles, "obstacle_size": int(obstacle_size),
		"beam_turn_deg": int(beam_turn_deg), "beam_width": int(beam_width), "boat_light": int(boat_light),
		"boat_speed": int(boat_speed), "rounds": max_rounds, "round_sec": int(round_ms / 1000.0),
		"same_sea": same_sea, "max_crashes": max_crashes, "boats": n_boats, "on_route": on_route,
		"time_shrink": time_shrink})

func _can_play() -> bool:
	return game.playing and not game.paused() and not game.level_is_done and game.level_is_ready

func _enter(ph: int) -> void:
	phase = ph
	_phase_start = game.game_time

# --- the sea: pier, start, lighthouse, obstacles -------------------------------------------------

func _build_fixtures() -> void:
	# A pier from the top edge: a narrow walkway, then a wider landing. Close to the top -- the
	# crossing is the whole sea, not most of it.
	var walk_w: float = 18.0 * _k * _s
	var walk_l: float = 20.0 * _k * _s
	var head_w: float = 76.0 * _k * _s
	var head_d: float = 16.0 * _k * _s
	_pier_walk = Rect2(_lh_pos.x - walk_w * 0.5, _sea.position.y, walk_w, walk_l)
	_pier_head = Rect2(_lh_pos.x - head_w * 0.5, _sea.position.y + walk_l, head_w, head_d)
	_pier = _pier_walk.merge(_pier_head)
	_dock = Vector2(_lh_pos.x, _pier_head.end.y + 10.0 * _k)
	_harbor_pos = Vector2(_pier_head.end.x - 6.0 * _k, _pier_head.get_center().y)
	_start = Vector2(_lh_pos.x, _sea.end.y - 34.0 * _k * _s)

# A fresh layout. Kept clear of the start, the pier and the lighthouse, apart from each other by
# more than a boat's width, and checked to leave a way through; a layout that blocks the way is
# drawn again (up to 40 times, then with one obstacle fewer).
# A REAL ROUTE TO LEARN (2026-12-09; the user: level 1 was too easy -- "the idea is to have the player, slowly, develop
# a mental map of the world until they can, from memory, draw a clean and fast path to the dock"). Scattered at random
# the rocks left wide open water: the shortest way was within a few percent of the straight run round the lighthouse,
# nothing to remember. So `on_route` of a sea's obstacles are PLACED ON THE WAY, one after another: each on the current
# shortest route (`route_path`), at a random point along it, kept only if a way through remains -- the way bends round
# every one of them, and each bend is something to learn. The rest are scattered as before.
var on_route: int = 0

func _build_sea() -> void:
	var want: int = n_obstacles
	for attempt in 120:
		obstacles = _try_layout(maxi(0, want - on_route))
		if obstacles.size() == maxi(0, want - on_route) and has_way_through():
			_place_on_route(mini(on_route, want))
			return
		if attempt % 40 == 39:
			want = maxi(0, want - 1)
	obstacles = []

func _place_on_route(count: int) -> void:
	var margin: float = 6.0 * _k
	# on the route the way-through check keeps a passage open, so the clearances are a boat's, not the scatter's
	var pass_gap: float = _boat_r * _k * 2.6
	for _n in count:
		var path: PackedVector2Array = route_path()
		if path.size() < 4:
			return
		for _try in 24:
			var kinds: Array = ["rock", "rock", "wreck", "cliff"]
			var kind: String = str(kinds[_rng.randi_range(0, kinds.size() - 1)])
			var r: float = obstacle_size * _k * _s * _rng.randf_range(0.9, 1.25) * (1.35 if kind == "cliff" else 1.0)
			var spots: Array = []
			for k in range(1, path.size() - 1):
				var q: Vector2 = path[k]
				if q.distance_to(_start) < r + 55.0 * _k or q.distance_to(_dock) < r + 55.0 * _k:
					continue
				if q.distance_to(_lh_pos) < r + _lh_r + pass_gap or _pier.grow(pass_gap).has_point(q):
					continue
				spots.append(k)
			if spots.is_empty():
				return
			var at: int = int(spots[_rng.randi_range(0, spots.size() - 1)])
			var along: Vector2 = (path[at + 1] - path[at - 1]).normalized()
			var c: Vector2 = path[at] + Vector2(-along.y, along.x) * r * _rng.randf_range(-0.3, 0.3)
			if c.x < _sea.position.x + r + margin or c.x > _sea.end.x - r - margin \
					or c.y < _sea.position.y + r + margin or c.y > _sea.end.y - r - margin:
				continue
			if c.distance_to(_lh_pos) < r + _lh_r + pass_gap:
				continue
			var clash: bool = false
			for o: Dictionary in obstacles:
				if c.distance_to(o["center"]) < r + float(o["r"]) + pass_gap:
					clash = true
					break
			if clash:
				continue
			obstacles.append(_make_obstacle(kind, c, r))
			if has_way_through():
				break
			obstacles.pop_back()

func _try_layout(want: int) -> Array:
	var out: Array = []
	var margin: float = 6.0 * _k
	var gap: float = _boat_r * _k * 4.0
	for _i in want * 30:
		if out.size() >= want:
			break
		var kinds: Array = ["rock", "rock", "wreck", "cliff"]
		var kind: String = str(kinds[_rng.randi_range(0, kinds.size() - 1)])
		var r: float = obstacle_size * _k * _s * _rng.randf_range(0.8, 1.2) * (1.35 if kind == "cliff" else 1.0)
		var c: Vector2 = Vector2(_rng.randf_range(_sea.position.x + r + margin, _sea.end.x - r - margin),
			_rng.randf_range(_sea.position.y + r + margin, _sea.end.y - r - margin))
		if c.distance_to(_start) < r + 70.0 * _k or c.distance_to(_dock) < r + 70.0 * _k:
			continue
		if c.distance_to(_lh_pos) < r + _lh_r + gap:
			continue
		if _pier.grow(gap).has_point(c):
			continue
		var clash: bool = false
		for o: Dictionary in out:
			if c.distance_to(o["center"]) < r + float(o["r"]) + gap:
				clash = true
				break
		if clash:
			continue
		out.append(_make_obstacle(kind, c, r))
	return out

func _make_obstacle(kind: String, c: Vector2, r: float) -> Dictionary:
	var poly: PackedVector2Array = PackedVector2Array()
	var deck: Array = []
	match kind:
		"wreck":
			# a sunken wooden boat, its stern under water: the hull's outline (the same curve as the
			# boats', so it reads as a boat), ribs across it, its mast fallen over the side
			var ang: float = _rng.randf_range(0.0, TAU)
			var L: float = r * 2.3
			poly = hull_at(c, ang, L, 0.22)
			var fwd: Vector2 = Vector2.from_angle(ang)
			var sd: Vector2 = fwd.orthogonal()
			for k in 6:
				var u: float = -0.34 + float(k) * 0.13
				var half: float = L * 0.17 * (1.0 - absf(u + 0.05) * 0.9)
				deck.append([c + fwd * L * u + sd * half, c + fwd * L * u - sd * half])
			var tip: float = 1.0 if _rng.randf() < 0.5 else -1.0
			deck.append([c + fwd * L * 0.12, c + fwd * L * 0.30 + sd * tip * L * 0.42])   # the fallen mast
		"cliff":
			# a long ragged ridge
			var ang2: float = _rng.randf_range(0.0, TAU)
			var n: int = 12
			for i in n:
				var a: float = TAU * float(i) / float(n)
				var rr: float = r * _rng.randf_range(0.75, 1.1)
				poly.append(c + Vector2(cos(a) * rr * 1.25, sin(a) * rr * 0.55).rotated(ang2))
		_:
			var n2: int = _rng.randi_range(7, 10)
			var a0: float = _rng.randf_range(0.0, TAU)
			for i in n2:
				var a2: float = a0 + TAU * float(i) / float(n2)
				poly.append(c + Vector2(cos(a2), sin(a2)) * r * _rng.randf_range(0.72, 1.1))
	var o: Dictionary = {"kind": kind, "poly": poly, "center": c, "r": r, "seen": false, "deck": deck,
		"phase": _rng.randf_range(0.0, TAU), "facets": []}
	if kind != "wreck":
		o["facets"] = _rock_facets(poly, c, r, kind)
	return o

# A rock as LOW-POLY STONE: its outline at the waterline, a ring part way up (shrunk, jittered, raised)
# and a peak, joined into triangles. Each face is shaded by how squarely it faces the lighthouse --
# the beam always comes from there, so the shading is baked once, and a rock lit by the beam is bright
# on the side toward the lamp and dark away from it. The boat's lamp only lights; it does not reshade.
func _rock_facets(poly: PackedVector2Array, c: Vector2, r: float, kind: String) -> Array:
	var hgt: float = r * (0.55 if kind == "cliff" else 0.8)
	var peak: Vector3 = Vector3(c.x + _rng.randf_range(-0.15, 0.15) * r, c.y + _rng.randf_range(-0.15, 0.15) * r, hgt)
	var low: Array = []
	var mid: Array = []
	for p: Vector2 in poly:
		low.append(Vector3(p.x, p.y, 0.0))
		var m: Vector2 = c + (p - c) * _rng.randf_range(0.48, 0.66)
		mid.append(Vector3(m.x, m.y, hgt * _rng.randf_range(0.55, 0.75)))
	var lamp: Vector3 = Vector3(_lh_pos.x, _lh_pos.y, r * 3.0 + 60.0 * _k)
	var stones: Array = [Color(0.50, 0.48, 0.46), Color(0.44, 0.43, 0.45), Color(0.52, 0.47, 0.40)]
	var stone: Color = Color(0.46, 0.42, 0.38) if kind == "cliff" else stones[_rng.randi_range(0, stones.size() - 1)]
	var out: Array = []
	var n: int = poly.size()
	for i in n:
		var j: int = (i + 1) % n
		for tri: Array in [[low[i], low[j], mid[j]], [low[i], mid[j], mid[i]], [mid[i], mid[j], peak]]:
			var a: Vector3 = tri[0]
			var b: Vector3 = tri[1]
			var d: Vector3 = tri[2]
			var nrm: Vector3 = (b - a).cross(d - a).normalized()
			if nrm.z < 0.0:
				nrm = -nrm
			var mid_pt: Vector3 = (a + b + d) / 3.0
			var to_lamp: Vector3 = (lamp - mid_pt).normalized()
			var lit: float = 0.22 + 1.0 * maxf(0.0, nrm.dot(to_lamp))
			var col: Color = Color(stone.r * lit, stone.g * lit, stone.b * lit * 1.04).lerp(
				Color(0.30, 0.34, 0.30), 0.12 * _rng.randf())
			out.append([PackedVector2Array([Vector2(a.x, a.y), Vector2(b.x, b.y), Vector2(d.x, d.y)]), col])
	return out

# Is there a way from the start to the pier for a boat? A grid search over the sea at a boat's
# width, a cell blocked where a boat there would touch something.
func has_way_through() -> bool:
	return way_through_steps() > 0

# The shortest way through for a boat, in sea positions, diagonals allowed (empty: none); and its length (-1: none).
# A square grid's step count was no measure: a detour round a rock often cost no extra steps.
func route_path() -> PackedVector2Array:
	var step: float = maxf(6.0, _boat_r * _k * 1.2)
	var cols: int = int(_sea.size.x / step)
	var rows: int = int(_sea.size.y / step)
	var astar: AStarGrid2D = AStarGrid2D.new()
	astar.region = Rect2i(0, 0, cols, rows)
	astar.cell_size = Vector2(step, step)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_EUCLIDEAN
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_EUCLIDEAN
	astar.update()
	for y in rows:
		for x in cols:
			var p: Vector2 = _sea.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * step
			if hit_at(p, _boat_r * _k * 1.1, false) != -2:
				astar.set_point_solid(Vector2i(x, y), true)
	var from: Vector2i = Vector2i(clampi(int((_start.x - _sea.position.x) / step), 0, cols - 1),
		clampi(int((_start.y - _sea.position.y) / step), 0, rows - 1))
	var to: Vector2i = Vector2i(clampi(int((_dock.x - _sea.position.x) / step), 0, cols - 1),
		clampi(int((_dock.y - _sea.position.y) / step), 0, rows - 1))
	astar.set_point_solid(from, false)
	astar.set_point_solid(to, false)
	var path: PackedVector2Array = astar.get_point_path(from, to)
	for k in path.size():
		path[k] += _sea.position + Vector2(step, step) * 0.5
	return path

func route_length() -> float:
	var path: PackedVector2Array = route_path()
	if path.size() < 2:
		return -1.0
	var total: float = 0.0
	for k in path.size() - 1:
		total += path[k].distance_to(path[k + 1])
	return total

# The length of the shortest way through, in grid steps (-1: none).
func way_through_steps() -> int:
	var step: float = maxf(6.0, _boat_r * _k * 1.2)
	var cols: int = int(_sea.size.x / step)
	var rows: int = int(_sea.size.y / step)
	var cell_of: Callable = func(p: Vector2) -> Vector2i:
		return Vector2i(clampi(int((p.x - _sea.position.x) / step), 0, cols - 1),
			clampi(int((p.y - _sea.position.y) / step), 0, rows - 1))
	var from: Vector2i = cell_of.call(_start)
	var to: Vector2i = cell_of.call(_dock)
	var seen_cells: Dictionary = {from: 0}
	var q: Array = [from]
	while not q.is_empty():
		var cur: Vector2i = q.pop_front()
		if cur.distance_to(to) <= 1.5:
			return maxi(1, int(seen_cells[cur]))
		for dv: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: Vector2i = cur + dv
			if nx.x < 0 or nx.y < 0 or nx.x >= cols or nx.y >= rows or seen_cells.has(nx):
				continue
			seen_cells[nx] = int(seen_cells[cur]) + 1
			var p: Vector2 = _sea.position + (Vector2(nx) + Vector2(0.5, 0.5)) * step
			if hit_at(p, _boat_r * _k * 1.1, false) != -2:
				continue
			q.append(nx)
	return -1

# What a boat of radius `rad` at `p` touches: an obstacle's index, -1 for the lighthouse rock,
# TRAFFIC + i for another boat, or -2 for nothing. `with_traffic` false leaves the moving boats out
# (the way-through search and the boats' own route search: they move, and route round the rest).
func hit_at(p: Vector2, rad: float, with_traffic: bool = true) -> int:
	if p.distance_to(_lh_pos) < _lh_r + rad:
		return -1
	if with_traffic:
		for t in traffic.size():
			if _touches_traffic(t, p, rad):
				return TRAFFIC + t
	for i in obstacles.size():
		var o: Dictionary = obstacles[i]
		if p.distance_to(o["center"]) > float(o["r"]) * 1.4 + rad:
			continue
		var poly: PackedVector2Array = o["poly"]
		if Geometry2D.is_point_in_polygon(p, poly):
			return i
		for j in poly.size():
			var a: Vector2 = poly[j]
			var b: Vector2 = poly[(j + 1) % poly.size()]
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < rad:
				return i
	return -2

# --- other boats ---------------------------------------------------------------------------------------

# One route per boat: a grid over the sea, a cell solid where a boat there would touch an obstacle,
# the lighthouse or the pier; each boat starts at a random height on one edge (left or right at
# random) and the grid search finds its way to the other edge. A height with no way across is tried
# again elsewhere; a boat that finds none is left out.
func _build_traffic() -> void:
	traffic.clear()
	if n_boats <= 0:
		return
	var step: float = 8.0 * _k
	var cols: int = int(_sea.size.x / step)
	var rows: int = int(_sea.size.y / step)
	var grid: AStarGrid2D = AStarGrid2D.new()
	grid.region = Rect2i(0, 0, cols, rows)
	grid.cell_size = Vector2(step, step)
	grid.offset = _sea.position + Vector2(step, step) * 0.5
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var clear: float = (_traffic_wid * 0.5 + 6.0) * _k
	var pier: Rect2 = _pier.grow(clear + 6.0 * _k)
	for cx in cols:
		for cy in rows:
			var at: Vector2 = grid.offset + Vector2(cx, cy) * step
			if pier.has_point(at) or hit_at(at, clear, false) != -2:
				grid.set_point_solid(Vector2i(cx, cy), true)
	var top: int = int((_pier.end.y + 30.0 * _k - _sea.position.y) / step)
	# never from the bottom third of the sea, where the player's boat sets off
	var bottom: int = int(float(rows) * 2.0 / 3.0)
	for _b in n_boats:
		for _try in 12:
			var row: int = _rng.randi_range(top, maxi(top, bottom))
			var from: Vector2i = Vector2i(0, row)
			var to: Vector2i = Vector2i(cols - 1, row)
			to = _free_near(grid, to, rows)
			from = _free_near(grid, from, rows)
			if from.x < 0 or to.x < 0:
				continue
			var pts: PackedVector2Array = grid.get_point_path(from, to)
			if pts.size() < 2:
				continue
			# off both edges, so a boat sails in and out of sight rather than appearing
			var path: PackedVector2Array = PackedVector2Array([pts[0] - Vector2(_traffic_len * _k, 0.0)])
			for q in range(0, pts.size(), 3):
				path.append(pts[q])
			path.append(pts[pts.size() - 1])
			path.append(pts[pts.size() - 1] + Vector2(_traffic_len * _k, 0.0))
			if _rng.randf() < 0.5:
				path.reverse()
			var start: int = _rng.randi_range(0, path.size() - 2)
			traffic.append({"path": path, "next": start + 1, "pos": path[start],
				"heading": (path[start + 1] - path[start]).angle(), "speed": _rng.randf_range(22.0, 34.0) * _k, "seen": false})
			break

# The nearest free cell in the same column, searching up and down; x = -1 if the column has none.
func _free_near(grid: AStarGrid2D, cell: Vector2i, rows: int) -> Vector2i:
	for d in rows:
		for sgn in [1, -1]:
			var c: Vector2i = Vector2i(cell.x, cell.y + d * sgn)
			if c.y >= 0 and c.y < rows and not grid.is_point_solid(c):
				return c
	return Vector2i(-1, -1)

# Along its route, turning smoothly toward the next point, and from the beginning again once off the
# far edge -- unless the player's boat, or another boat with a lower number, is just ahead of it:
# then it waits. The other boats never ram.
func _move_traffic(dt: float) -> void:
	for i in traffic.size():
		var t: Dictionary = traffic[i]
		var path: PackedVector2Array = t["path"]
		var pos: Vector2 = t["pos"]
		var nxt_i: int = int(t["next"])
		if nxt_i >= path.size():
			t["pos"] = path[0]
			t["next"] = 1
			t["heading"] = (path[1] - path[0]).angle()
			continue
		var target: Vector2 = path[nxt_i]
		var want: float = (target - pos).angle()
		var h: float = float(t["heading"])
		h += clampf(wrapf(want - h, -PI, PI), -1.6 * dt, 1.6 * dt)
		var fwd: Vector2 = Vector2.from_angle(h)
		var nose: Vector2 = pos + fwd * (_traffic_len * 0.5 + 6.0) * _k
		if nose.distance_to(boat_pos) < (_boat_r + 10.0) * _k or _touches_traffic(i, boat_pos, (_boat_r + 4.0) * _k):
			continue
		var blocked: bool = false
		for j in i:
			if (traffic[j]["pos"] as Vector2).distance_to(nose) < _traffic_len * 0.55 * _k:
				blocked = true
				break
		if blocked:
			continue
		t["heading"] = h
		t["pos"] = pos + fwd * float(t["speed"]) * dt
		if (t["pos"] as Vector2).distance_to(target) < 6.0 * _k:
			t["next"] = nxt_i + 1

func _touches_traffic(i: int, p: Vector2, rad: float) -> bool:
	if i < 0 or i >= traffic.size():
		return false
	var d: Vector2 = (p - (traffic[i]["pos"] as Vector2)).rotated(-float(traffic[i]["heading"]))
	return absf(d.x) < _traffic_len * 0.5 * _k + rad and absf(d.y) < _traffic_wid * 0.5 * _k + rad

# A small working boat seen from above: a pointed hull, a deck, a wheelhouse, and the white of its
# wake behind it. Lit only where the light falls, like everything in this layer.
# PAINTED HULLS in COOL colors -- teal, blue, violet, magenta, one per boat in turn -- so another boat
# is never taken for a rock or a wreck. The beam's light is warm, and in it yellow and orange went
# brown, like the wrecks; the first boats (dark red, buff deck) were the same. Drawn in 3-D like the
# player's boat: the same curved hull, a shadow on the water, the hull side away from the light
# darker, a rim, and a wheelhouse whose lit roof and dark side make it stand up off the deck. (Flat,
# they looked like paper boats.)
const TRAFFIC_HULLS: Array = [Color(0.10, 0.72, 0.74), Color(0.20, 0.46, 0.95), Color(0.60, 0.34, 0.92),
	Color(0.90, 0.28, 0.62)]

func _draw_traffic() -> void:
	for ti in traffic.size():
		var t: Dictionary = traffic[ti]
		var paint: Color = TRAFFIC_HULLS[ti % TRAFFIC_HULLS.size()]
		var p: Vector2 = t["pos"]
		var h: float = float(t["heading"])
		var f: Vector2 = Vector2.from_angle(h)
		var side: Vector2 = f.orthogonal()
		var L: float = _traffic_len * _k
		var Wd: float = _traffic_wid * _k
		# wake: two short arms of broken foam spreading behind it
		for k in 7:
			var u: float = float(k) / 6.0
			for sgn in [-1.0, 1.0]:
				var w: Vector2 = p - f * (L * 0.5 + u * L * 0.9) + side * sgn * Wd * (0.35 + 0.9 * u)
				_traffic_node.draw_circle(w, (1.0 + 1.2 * u) * _k, Color(0.85, 0.92, 1.0, 0.32 * (1.0 - u)))
		var hull: PackedVector2Array = hull_at(p, h, L, (Wd * 0.5) / L)
		# shadow on the water, down-right
		var shadow: PackedVector2Array = PackedVector2Array()
		for q: Vector2 in hull:
			shadow.append(q + Vector2(3.0, 4.5) * _k)
		_traffic_node.draw_colored_polygon(shadow, Color(0.0, 0.0, 0.0, 0.40))
		# the hull, its shaded side (the half facing down-right), a rim
		_traffic_node.draw_colored_polygon(hull, paint)
		var shade_side: float = 1.0 if side.dot(Vector2(0.6, 0.8)) > 0.0 else -1.0
		# a darker band along the shaded side, inside the hull
		var band: PackedVector2Array = PackedVector2Array()
		for k2 in 9:
			var u: float = 0.08 + 0.84 * float(k2) / 8.0
			var wq: float = Wd * 0.5 * pow(sin(minf(u / 0.62, 1.0) * PI * 0.5), 0.75) * 0.72
			band.append(p + f * L * (0.5 - u) + side * shade_side * wq)
		_traffic_node.draw_polyline(band, paint.darkened(0.35), maxf(1.5, Wd * 0.22), true)
		var deck: PackedVector2Array = PackedVector2Array()
		for q4: Vector2 in hull:
			deck.append(p + (q4 - p) * 0.72 - side * shade_side * Wd * 0.05)
		_traffic_node.draw_colored_polygon(deck, paint.lightened(0.22))
		_traffic_node.draw_line(p + f * L * 0.36, p - f * L * 0.40, Color(0.97, 0.97, 0.95, 0.85), maxf(1.2, Wd * 0.10), true)
		# the wheelhouse: a box with height -- its dark side, then its lit roof offset toward the light
		var cab_c: Vector2 = p - f * L * 0.10
		var cab: PackedVector2Array = PackedVector2Array([cab_c + f * L * 0.14 + side * Wd * 0.26,
			cab_c - f * L * 0.14 + side * Wd * 0.26, cab_c - f * L * 0.14 - side * Wd * 0.26,
			cab_c + f * L * 0.14 - side * Wd * 0.26])
		var cab_side: PackedVector2Array = PackedVector2Array()
		for q5: Vector2 in cab:
			cab_side.append(q5 + Vector2(1.5, 2.2) * _k)
		_traffic_node.draw_colored_polygon(cab_side, Color(0.45, 0.47, 0.52))
		_traffic_node.draw_colored_polygon(cab, Color(0.96, 0.96, 0.94))
		_traffic_node.draw_line(cab[0], cab[3], Color(0.45, 0.70, 0.88), maxf(1.2, Wd * 0.12), true)   # windows at the front
		_traffic_node.draw_polyline(hull + PackedVector2Array([hull[0]]), paint.darkened(0.55), 1.4 * _k, true)

# --- drawing ---------------------------------------------------------------------------------------

func _draw_world() -> void:
	if _sea.size.x <= 0.0:
		return
	_draw_pier()
	# The lighthouse's rock, with a SOFT edge that fades into the water. A hard disc with a foam ring
	# round it, lit evenly by the lantern's glow, read as a sharp constant ring rather than a glow.
	var rock: Color = Color(0.42, 0.40, 0.38)
	for k in 10:
		var t: float = float(k) / 9.0
		_world.draw_circle(_lh_pos, _lh_r * lerpf(1.3, 0.7, t), Color(rock, lerpf(0.10, 1.0, t * t)))
	for o: Dictionary in obstacles:
		_draw_obstacle(o)

# The pier: a walkway of boards running out from the top edge and a wider landing across its end,
# its boards the other way. Every board its own shade of weathered wood with a dark gap between, a
# darker beam along each edge, round piles standing up at the corners and along the sides (their
# tops catching the light), two iron bollards and a coil of rope. Its shadow falls on the water away
# from the lighthouse.
func _draw_pier() -> void:
	var away: Vector2 = (_pier.get_center() - _lh_pos).normalized() * 5.0 * _k
	for rect: Rect2 in [_pier_walk, _pier_head]:
		_world.draw_rect(Rect2(rect.position + away + Vector2(2.0, 0.0) * _k, rect.size), Color(0.0, 0.02, 0.05, 0.55))
	var gap: Color = Color(0.13, 0.09, 0.06)
	var board_w: float = 4.2 * _k * _s
	# the walkway: boards across it
	_world.draw_rect(_pier_walk, gap)
	var y: float = _pier_walk.position.y
	var i: int = 0
	while y < _pier_walk.end.y:
		var hgt: float = minf(board_w - 0.8 * _k, _pier_walk.end.y - y)
		_world.draw_rect(Rect2(_pier_walk.position.x + 1.5 * _k, y, _pier_walk.size.x - 3.0 * _k, hgt), _board(i))
		y += board_w
		i += 1
	# the landing: boards along it
	_world.draw_rect(_pier_head, gap)
	var x: float = _pier_head.position.x
	while x < _pier_head.end.x:
		var wid: float = minf(board_w - 0.8 * _k, _pier_head.end.x - x)
		_world.draw_rect(Rect2(x, _pier_head.position.y + 1.5 * _k, wid, _pier_head.size.y - 3.0 * _k), _board(i))
		x += board_w
		i += 1
	# the edge beams
	var beam: Color = Color(0.30, 0.21, 0.13)
	for e: Array in [[_pier_walk.position, Vector2(_pier_walk.position.x, _pier_walk.end.y)],
			[Vector2(_pier_walk.end.x, _pier_walk.position.y), Vector2(_pier_walk.end.x, _pier_walk.end.y)]]:
		_world.draw_line(e[0], e[1], beam, 2.2 * _k)
	_world.draw_rect(_pier_head, beam, false, 2.2 * _k)
	# piles at the corners and along the landing's sides: round, standing up, lit on top
	var piles: Array = [Vector2(_pier_walk.position.x, _pier_walk.end.y - 1.0), Vector2(_pier_walk.end.x, _pier_walk.end.y - 1.0)]
	for k in 4:
		var px: float = lerpf(_pier_head.position.x, _pier_head.end.x, float(k) / 3.0)
		piles.append(Vector2(px, _pier_head.end.y))
	piles.append(_pier_head.position)
	piles.append(Vector2(_pier_head.end.x, _pier_head.position.y))
	for pl: Vector2 in piles:
		_world.draw_circle(pl + away * 0.5, 3.4 * _k * _s, Color(0.0, 0.0, 0.0, 0.4))
		_world.draw_circle(pl, 3.2 * _k * _s, Color(0.24, 0.17, 0.11))
		_world.draw_circle(pl + Vector2(-0.6, -0.7) * _k, 2.0 * _k * _s, Color(0.50, 0.38, 0.25))
	# two bollards on the landing, and a coil of rope by the left one
	var cy: float = _pier_head.get_center().y
	for bx: float in [_pier_head.position.x + 12.0 * _k * _s, _pier_head.end.x - 20.0 * _k * _s]:
		_world.draw_circle(Vector2(bx, cy), 3.6 * _k * _s, Color(0.10, 0.10, 0.12))
		_world.draw_circle(Vector2(bx - 0.8 * _k, cy - 0.9 * _k), 1.8 * _k * _s, Color(0.42, 0.43, 0.48))
	var coil: Vector2 = Vector2(_pier_head.position.x + 22.0 * _k * _s, cy)
	for ring in 3:
		_world.draw_arc(coil, (1.2 + 1.2 * float(ring)) * _k * _s, 0.0, TAU, 16, Color(0.72, 0.62, 0.42), 1.0 * _k, true)

# A weathered board's shade: each one a little different, fixed by its index.
func _board(i: int) -> Color:
	var h: float = fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0)
	return Color(0.50, 0.37, 0.24).lerp(Color(0.62, 0.50, 0.36), h).darkened(0.12 * fposmod(h * 7.0, 1.0))

# Every frame while playing: the game's clock to the three shaders (the sea, the moonlit sheen, the
# mist), so they stand still when the game does, and the foam.
func _draw_waves() -> void:
	if _sea.size.x <= 0.0:
		return
	var t: float = game.game_time / 1000.0
	for m: ShaderMaterial in [_sea_mat, _shimmer_mat, _haze_mat]:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("k", _k)
	_draw_foam(t)

# Water breaking on every rock, wreck and the lighthouse's own: FLECKS of foam a little way off the
# edge, in patches with gaps between, pushed outward and fading as each wave's wash runs back (two
# waves at a time, on each thing's own phase). In the dark layer, so seen only where lit. (A whole
# ring at the edge, drawn first, read as an outline round everything.)
const FOAM_STEP: float = 5.0              # 680-wide units between flecks along an edge
func _draw_foam(t: float) -> void:
	for o: Dictionary in obstacles:
		_foam_round(o["poly"], o["center"], float(o["phase"]), t)
	var ring: PackedVector2Array = PackedVector2Array()
	for i in 24:
		ring.append(_lh_pos + Vector2.from_angle(TAU * float(i) / 24.0) * _lh_r * 0.95)
	_foam_round(ring, _lh_pos, 1.3, t)

func _foam_round(poly: PackedVector2Array, c: Vector2, ph: float, t: float) -> void:
	var step: float = FOAM_STEP * _k
	for wave in 2:
		var cyc: float = fposmod(t * 0.45 + ph / TAU + float(wave) * 0.5, 1.0)
		var fade: float = (1.0 - cyc) * (1.0 - cyc)
		var along: float = 0.0
		for j in poly.size():
			var a: Vector2 = poly[j]
			var b: Vector2 = poly[(j + 1) % poly.size()]
			var seg: float = a.distance_to(b)
			var d: float = 0.0
			while d < seg:
				var p: Vector2 = a.lerp(b, d / seg)
				# patches: foam where this wave breaks, gaps where it does not
				var patch: float = sin(along * 0.11 / _k + ph * 3.0 + float(wave) * 2.1) * 0.6 \
					+ sin(along * 0.29 / _k + ph * 5.0 + t * 0.7) * 0.4
				if patch > 0.05:
					var out: Vector2 = (p - c).normalized()
					var off: float = (2.5 + 9.0 * cyc + 2.0 * sin(along * 0.7 / _k + ph)) * _k
					_waves_node.draw_circle(p + out * off, (0.9 + 0.8 * patch) * _k,
						Color(0.88, 0.94, 1.0, 0.50 * fade * minf(1.0, patch * 1.6)))
				d += step
				along += step

# A shadow on the water cast away from the lighthouse, SOFT: four faint copies stepping out and
# growing a little, so it darkens the water without a hard second edge. (One hard copy read as a
# double outline.)
func _draw_soft_shadow(poly: PackedVector2Array, c: Vector2, reach: float) -> void:
	var away: Vector2 = (c - _lh_pos).normalized()
	for k in 4:
		var f: float = float(k + 1) / 4.0
		var shade: PackedVector2Array = PackedVector2Array()
		for p: Vector2 in poly:
			shade.append(c + (p - c) * (1.0 + 0.08 * f) + away * reach * f)
		_world.draw_colored_polygon(shade, Color(0.0, 0.02, 0.05, 0.16))

func _draw_obstacle(o: Dictionary) -> void:
	var poly: PackedVector2Array = o["poly"]
	var c: Vector2 = o["center"]
	match str(o["kind"]):
		"wreck":
			_draw_soft_shadow(poly, c, float(o["r"]) * 0.28)
			# the planking, then the dark inside of the hull and its ribs
			_world.draw_colored_polygon(poly, Color(0.44, 0.31, 0.19))
			var inner: PackedVector2Array = PackedVector2Array()
			for p2: Vector2 in poly:
				inner.append(c + (p2 - c) * 0.80)
			_world.draw_colored_polygon(inner, Color(0.16, 0.10, 0.06))
			var segs: Array = o["deck"]
			for si in segs.size() - 1:
				_world.draw_line(segs[si][0], segs[si][1], Color(0.52, 0.38, 0.23), 1.8 * _k, true)
			# the stern under water: the sea laid over the hull's back third (poly[0] is the bow)
			var bow: Vector2 = poly[0] - c
			var sunk: PackedVector2Array = PackedVector2Array()
			for p3: Vector2 in poly:
				if (p3 - c).dot(bow) < -0.08 * bow.length_squared():
					sunk.append(p3)
			if sunk.size() >= 3:
				_world.draw_colored_polygon(sunk, Color(0.12, 0.26, 0.40, 0.75))
			_world.draw_polyline(poly + PackedVector2Array([poly[0]]), Color(0.20, 0.13, 0.07), 1.6 * _k, true)
			_world.draw_line(segs.back()[0], segs.back()[1], Color(0.30, 0.21, 0.13), 3.0 * _k, true)
		_:
			# its shadow on the water, cast away from the lighthouse, then a dark wet band at the
			# waterline, then the faces
			_draw_soft_shadow(poly, c, float(o["r"]) * 0.40)
			var wet: PackedVector2Array = PackedVector2Array()
			for p: Vector2 in poly:
				wet.append(p)
			_world.draw_colored_polygon(wet, Color(0.10, 0.11, 0.12))
			for f: Array in o["facets"]:
				_world.draw_colored_polygon(f[0], f[1])

# The beam's own texture, laid exactly over the light (same center, turn and scale), for the mist.
func _draw_haze() -> void:
	if _sea.size.x <= 0.0 or _beam.texture == null:
		return
	var ts: float = _beam.texture_scale
	_haze_mat.set_shader_parameter("clip", Vector4(_sea.position.x, _sea.position.y, _sea.end.x, _sea.end.y))
	_haze.draw_set_transform(_lh_pos, beam_angle, Vector2(ts, ts * _beam.scale.y))
	_haze.draw_texture(_beam.texture, -Vector2(BEAM_TEX, BEAM_TEX) * 0.5)

# A soft dark edge inside the sea, fading in over VIGNETTE units, so the water does not stop at a box.
const VIGNETTE: float = 46.0
func _draw_vignette() -> void:
	if _sea.size.x <= 0.0:
		return
	var d: float = VIGNETTE * _k
	var o: Rect2 = _sea
	var i: Rect2 = _sea.grow(-d)
	var dark: Color = Color(BG, 0.85)
	var clear: Color = Color(BG, 0.0)
	var cols: PackedColorArray = PackedColorArray([dark, dark, clear, clear])
	var oc: Array = [o.position, Vector2(o.end.x, o.position.y), o.end, Vector2(o.position.x, o.end.y)]
	var ic: Array = [i.position, Vector2(i.end.x, i.position.y), i.end, Vector2(i.position.x, i.end.y)]
	for e in 4:
		_vignette.draw_polygon(PackedVector2Array([oc[e], oc[(e + 1) % 4], ic[(e + 1) % 4], ic[e]]), cols)
	# and a band of the screen's own color round the outside: things in the dark layer drawn just past
	# the sea's edge (another boat sailing in, its shadow) showed as black shapes against it
	var m: float = 80.0 * _k
	for band: Rect2 in [Rect2(o.position.x - m, o.position.y - m, o.size.x + m * 2.0, m),
			Rect2(o.position.x - m, o.end.y, o.size.x + m * 2.0, m),
			Rect2(o.position.x - m, o.position.y, m, o.size.y), Rect2(o.end.x, o.position.y, m, o.size.y)]:
		_vignette.draw_rect(band, BG)

func _draw_glows() -> void:
	if _sea.size.x <= 0.0 or _glow_tex == null:
		return
	var lamp: Vector2 = boat_pos + Vector2.from_angle(boat_heading) * _boat_len * _k * 0.42
	var flare: Vector2 = _lh_pos + Vector2.from_angle(beam_angle) * _lh_r * 0.62
	# the lantern's own glow is small and pushed toward the beam: lit evenly round the tower at 2.8x
	# its radius, it made the whole lighthouse glow in every direction
	var lantern: Vector2 = _lh_pos + Vector2.from_angle(beam_angle) * _lh_r * 0.5
	for g: Array in [[lantern, _lh_r * 1.6, LANTERN_GLOW], [flare, _lh_r * 1.1, Color(0.55, 0.50, 0.40)],
			[lamp, _boat_len * _k * 1.1, BOAT_GLOW], [_harbor_pos, 70.0 * _k, HARBOR_GLOW * harbor_flash()]]:
		var r: float = float(g[1])
		_glows.draw_texture_rect(_glow_tex, Rect2((g[0] as Vector2) - Vector2(r, r), Vector2(r, r) * 2.0), false, g[2])

# Always visible: the lighthouse's head seen from above, the boat, a crash flash.
func _draw_overlay() -> void:
	if _sea.size.x <= 0.0:
		return
	_draw_lantern()
	# the harbor light at the pier's end: always visible, the one thing that says where to go. It
	# flashes like a real one (see harbor_flash), and never goes fully dark.
	var hl: Vector2 = _harbor_pos
	var fl: float = harbor_flash()
	_overlay.draw_circle(hl, (4.5 + 2.0 * fl) * _k, Color(0.4, 1.0, 0.5, 0.18 * fl))
	_overlay.draw_circle(hl, 3.0 * _k, Color(0.50, 0.95, 0.58).darkened(0.78 * (1.0 - fl)))
	_draw_boat()
	var since: float = game.game_time - _crash_t
	if since >= 0.0 and since < CRASH_SEC * 1000.0:
		var t: float = since / (CRASH_SEC * 1000.0)
		_overlay.draw_arc(_crash_at, (8.0 + 30.0 * t) * _k, 0.0, TAU, 32, Color(1.0, 0.35, 0.25, 1.0 - t), 4.0 * _k, true)

# The lighthouse's head seen from straight above, built as a real one is: the gallery (a walkway with
# a railing of posts) round the lantern, the lantern's glass lit from inside and divided by mullions,
# the lens's hot spot turning with the beam, and a dark metal cap with ribs and a vent ball. Lit from
# within, so the cap's rim catches the glow and its top stays dark.
func _draw_lantern() -> void:
	var r: float = _lh_r
	var c: Vector2 = _lh_pos
	var _hot: Vector2 = Vector2.from_angle(beam_angle)
	# the tower's shadow, the gallery deck (lit a little from the glass), the railing
	_overlay.draw_circle(c + Vector2(2.0, 3.0) * _k, r * 0.86, Color(0, 0, 0, 0.45))
	_overlay.draw_circle(c, r * 0.84, Color(0.14, 0.15, 0.18))
	for k in 4:
		var f: float = float(k) / 3.0
		_overlay.draw_circle(c, r * lerpf(0.80, 0.64, f), Color(0.20, 0.20, 0.23).lerp(Color(0.28, 0.25, 0.22), f))
	_overlay.draw_arc(c, r * 0.81, 0.0, TAU, 48, Color(0.55, 0.57, 0.61), 1.2 * _k, true)
	for i in 16:
		_overlay.draw_circle(c + Vector2.from_angle(TAU * float(i) / 16.0) * r * 0.81, 1.0 * _k, Color(0.75, 0.77, 0.80))
	# the glass: dark amber all round, and lit only where the lens is pointing -- a hot white arc
	# toward the beam, fading to the dark glass within about a quarter turn either side. (It was lit
	# evenly all round, which made the whole tower glow in every direction but the beam's.)
	var seg: int = 48
	for i in seg:
		var a0: float = TAU * float(i) / float(seg)
		var a1: float = TAU * float(i + 1) / float(seg)
		var q: PackedVector2Array = PackedVector2Array([c + Vector2.from_angle(a0) * r * 0.44,
			c + Vector2.from_angle(a0) * r * 0.62, c + Vector2.from_angle(a1) * r * 0.62, c + Vector2.from_angle(a1) * r * 0.44])
		var k0: float = _glass_lit(a0)
		var k1: float = _glass_lit(a1)
		_overlay.draw_polygon(q, PackedColorArray([GLASS_DARK.lerp(GLASS_HOT, k0), GLASS_DARK.lerp(GLASS_RIM, k0),
			GLASS_DARK.lerp(GLASS_RIM, k1), GLASS_DARK.lerp(GLASS_HOT, k1)]))
	for i in 10:
		var a: Vector2 = Vector2.from_angle(TAU * float(i) / 10.0 + 0.3)
		_overlay.draw_line(c + a * r * 0.44, c + a * r * 0.62, Color(0.25, 0.17, 0.08, 0.55), 1.1 * _k, true)
	# the cap: a red dome, a warm rim where the glass lights it, a highlight, the vent knob
	_overlay.draw_circle(c, r * 0.45, Color(0.20, 0.12, 0.08))
	_overlay.draw_arc(c, r * 0.435, beam_angle - 0.9, beam_angle + 0.9, 16, Color(1.0, 0.80, 0.45, 0.85), r * 0.04, true)
	_overlay.draw_circle(c, r * 0.42, Color(0.55, 0.13, 0.11))
	for k in 6:
		var f2: float = float(k) / 5.0
		_overlay.draw_circle(c + Vector2(-0.07, -0.09) * r * f2, r * lerpf(0.40, 0.08, f2),
			Color(0.50, 0.12, 0.10).lerp(Color(0.86, 0.36, 0.30), f2 * f2))
	_overlay.draw_circle(c + Vector2(-0.03, -0.035) * r, r * 0.07, Color(0.92, 0.80, 0.70))

const GLASS_DARK: Color = Color(0.30, 0.19, 0.10)
const GLASS_RIM: Color = Color(1.0, 0.86, 0.52)
const GLASS_HOT: Color = Color(1.0, 0.99, 0.92)

# How lit the lantern glass is at angle `a`: 1 facing the beam, 0 from about 80 degrees off it.
func _glass_lit(a: float) -> float:
	var off: float = absf(wrapf(a - beam_angle, -PI, PI))
	return clampf(1.0 - off / 1.4, 0.0, 1.0) ** 1.6

# The harbor light's rhythm: OCCULTING, the "Oc G 4s" of a real harbor light -- lit most of the
# time, with a short dark break every HARBOR_PERIOD seconds (HARBOR_DARK of it). The break dips to a
# faint glow (HARBOR_DIM) rather than to black, so the goal is never lost. 1 = lit, HARBOR_DIM = the
# bottom of the break. (A short flash with long dark gaps, tried first, left it dark most of the time.)
const HARBOR_PERIOD: float = 4.0
const HARBOR_DARK: float = 1.5
const HARBOR_DIM: float = 0.06

func harbor_flash() -> float:
	var t: float = fposmod(game.game_time / 1000.0, HARBOR_PERIOD)
	var lit: float = HARBOR_PERIOD - HARBOR_DARK
	if t < lit:
		return 1.0
	var dip: float = sin(PI * (t - lit) / HARBOR_DARK)
	return 1.0 - (1.0 - HARBOR_DIM) * dip

# A small motorboat seen from ABOVE: a hull whose sides curve out from a pointed bow to its widest
# point and run back to a flat stern (transom), a white rim round a wooden deck with planks along it,
# an open cockpit aft, the outboard motor hanging off the transom, and a faint V of wake while it
# moves. (Drawn first as a straight-sided body with a short neck and a block in it: from above that
# is a bottle.)
func _hull_outline(scale_k: float) -> PackedVector2Array:
	return hull_at(boat_pos, boat_heading, _boat_len * _k * scale_k, 0.21)

# Any boat's hull, seen from above: sides curving out from a pointed bow to the widest point, then back
# to a flat transom. `beam_k` is the half-width as a share of the length.
func hull_at(at: Vector2, heading: float, L: float, beam_k: float) -> PackedVector2Array:
	var half_w: float = L * beam_k
	var boat_pos_h: Vector2 = at
	var fwd: Vector2 = Vector2.from_angle(heading)
	var side: Vector2 = fwd.orthogonal()
	var pts: PackedVector2Array = PackedVector2Array()
	var n: int = 14
	for k in n + 1:                        # one side, bow to stern
		var u: float = float(k) / float(n)
		var w: float = half_w * pow(sin(minf(u / 0.62, 1.0) * PI * 0.5), 0.75) * (1.0 - 0.10 * maxf(0.0, u - 0.62) / 0.38)
		pts.append(boat_pos_h + fwd * L * (0.5 - u) + side * w)
	for k in range(n, -1, -1):              # back up the other side
		var u2: float = float(k) / float(n)
		var w2: float = half_w * pow(sin(minf(u2 / 0.62, 1.0) * PI * 0.5), 0.75) * (1.0 - 0.10 * maxf(0.0, u2 - 0.62) / 0.38)
		pts.append(boat_pos_h + fwd * L * (0.5 - u2) - side * w2)
	return pts

func _draw_boat() -> void:
	var L: float = _boat_len * _k
	var fwd: Vector2 = Vector2.from_angle(boat_heading)
	var side: Vector2 = fwd.orthogonal()
	var p: Vector2 = boat_pos
	var stern: Vector2 = p - fwd * L * 0.5
	# wake: a faint V of foam spreading behind the stern, only while under way
	# short and soft, fading out along its length: drawn as long even lines it read as two poles
	_draw_wake(stern, side, L)
	var hull: PackedVector2Array = _hull_outline(1.0)
	var shadow: PackedVector2Array = PackedVector2Array()
	for q: Vector2 in hull:
		shadow.append(q + Vector2(2.5, 3.5) * _k)
	_overlay.draw_colored_polygon(shadow, Color(0, 0, 0, 0.45))
	# the outboard motor, hanging off the transom
	var mot: Vector2 = stern - fwd * L * 0.05
	_overlay.draw_colored_polygon(PackedVector2Array([mot + side * L * 0.05, mot - fwd * L * 0.09 + side * L * 0.04,
		mot - fwd * L * 0.09 - side * L * 0.04, mot - side * L * 0.05]), Color(0.18, 0.18, 0.20))
	# hull (white rim), then the wooden deck inside it, with planks along it
	_overlay.draw_colored_polygon(hull, Color(0.95, 0.94, 0.90))
	var deck: PackedVector2Array = PackedVector2Array()
	for q2: Vector2 in hull:
		deck.append(p + (q2 - p) * 0.80 - fwd * L * 0.02)
	_overlay.draw_colored_polygon(deck, Color(0.66, 0.47, 0.29))
	for lane in [-0.5, 0.0, 0.5]:
		_overlay.draw_line(p + fwd * L * 0.30 + side * L * 0.06 * lane, p - fwd * L * 0.40 + side * L * 0.11 * lane,
			Color(0.46, 0.31, 0.18, 0.7), 1.0 * _k, true)
	# the open cockpit aft, and a windscreen in front of it
	var ck: Vector2 = p - fwd * L * 0.16
	_overlay.draw_colored_polygon(PackedVector2Array([ck + fwd * L * 0.10 + side * L * 0.11, ck - fwd * L * 0.20 + side * L * 0.12,
		ck - fwd * L * 0.20 - side * L * 0.12, ck + fwd * L * 0.10 - side * L * 0.11]), Color(0.28, 0.20, 0.14))
	_overlay.draw_line(ck + fwd * L * 0.12 + side * L * 0.12, ck + fwd * L * 0.12 - side * L * 0.12, Color(0.55, 0.78, 0.92), 2.4 * _k, true)
	_overlay.draw_polyline(hull + PackedVector2Array([hull[0]]), Color(0.32, 0.30, 0.28), 1.2 * _k, true)
	# the lamp at the bow
	_overlay.draw_circle(p + fwd * L * 0.40, 2.6 * _k, Color(1.0, 0.95, 0.70))

# THE WAKE is the boat's real track: the stern's positions over the last WAKE_SEC (_wake), drawn as
# two arms of foam that spread out and fade as they age, and a churned line between them. It follows
# every turn the boat made, so a curve leaves a curved wake. (A fixed V behind the stern, drawn first,
# read as two poles.)
const WAKE_SEC: float = 1.3
const WAKE_STEP_MS: float = 50.0
var _wake: Array = []                     # [Vector2 stern, Vector2 side, float game_time ms, float pace]

func _track_wake() -> void:
	var now: float = game.game_time
	while not _wake.is_empty() and now - float(_wake[0][2]) > WAKE_SEC * 1000.0:
		_wake.pop_front()
	if not boat_moving or _pace < 0.05:
		return
	if not _wake.is_empty() and now - float(_wake.back()[2]) < WAKE_STEP_MS:
		return
	var fwd: Vector2 = Vector2.from_angle(boat_heading)
	_wake.append([boat_pos - fwd * _boat_len * _k * 0.5, fwd.orthogonal(), now, _pace])

func _draw_wake(stern: Vector2, side: Vector2, L: float) -> void:
	var now: float = game.game_time
	var pts: Array = _wake.duplicate()
	if boat_moving and _pace > 0.05:
		pts.append([stern, side, now, _pace])
	if pts.size() < 2:
		return
	# the arms: broken foam, one fleck per tracked point a side, spreading and fading as it ages
	for w: Array in pts:
		var age: float = clampf((now - float(w[2])) / (WAKE_SEC * 1000.0), 0.0, 1.0)
		var fade: float = float(w[3]) * (1.0 - age) * (1.0 - age)
		var flick: float = 0.6 + 0.4 * sin(float(w[2]) * 0.37)
		for sgn in [-1.0, 1.0]:
			var at: Vector2 = (w[0] as Vector2) + (w[1] as Vector2) * sgn * L * (0.12 + 0.42 * age)
			_overlay.draw_circle(at, (1.0 + 1.6 * age) * _k, Color(0.90, 0.95, 1.0, 0.30 * fade * flick))
	# the churned water straight behind the motor
	var mid: PackedVector2Array = PackedVector2Array()
	var mid_cols: PackedColorArray = PackedColorArray()
	for w2: Array in pts:
		var age2: float = clampf((now - float(w2[2])) / (WAKE_SEC * 1000.0), 0.0, 1.0)
		mid.append(w2[0])
		mid_cols.append(Color(0.80, 0.90, 1.0, 0.10 * float(w2[3]) * (1.0 - age2)))
	_overlay.draw_polyline_colors(mid, mid_cols, L * 0.16, true)

# --- the boat ----------------------------------------------------------------------------------------

func _reset_boat() -> void:
	boat_pos = _start
	_wake.clear()
	boat_heading = -PI * 0.5
	boat_moving = false
	route.clear()
	_route_line.points = PackedVector2Array()
	_place_boat_lamp()

func _place_boat_lamp() -> void:
	var fwd: Vector2 = Vector2.from_angle(boat_heading)
	_boat_lamp.position = boat_pos + fwd * _boat_len * _k * 0.42
	_boat_lamp.rotation = boat_heading

func stop_boat() -> void:
	boat_moving = false
	_pace = 0.0
	route.clear()
	_route_line.points = PackedVector2Array()

# Sail toward the next point of the route, turning at most TURN_RATE; or, under the keys, as they say.
func _sail(dt: float) -> void:
	var keys_turn: float = 0.0
	var pace: float = 1.0
	if bool(_keys.get("left", false)):
		keys_turn -= 1.0
	if bool(_keys.get("right", false)):
		keys_turn += 1.0
	if bool(_keys.get("up", false)):
		if not route.is_empty():
			stop_boat()
		boat_moving = true
	if keys_turn != 0.0:
		if not route.is_empty():
			route.clear()
			_route_line.points = PackedVector2Array()
		boat_heading += keys_turn * TURN_RATE * dt
	elif not route.is_empty():
		# PURE PURSUIT: aim at the point that lies LOOKAHEAD further along the line, measured from the
		# boat -- a point that SLIDES along the line as the boat goes. Aiming at the drawn points one
		# after another (they are 8 px apart) made the wanted heading jump at every switch, and a
		# hand-drawn line always wobbles: the boat's heading and speed twitched at every point.
		var look: float = LOOKAHEAD * _k
		while route.size() > 1 and boat_pos.distance_to(route[0]) < look * 0.5:
			route.pop_front()
		var carrot: Vector2 = _along_route(look)
		var want: float = (carrot - boat_pos).angle()
		var diff: float = wrapf(want - boat_heading, -PI, PI)
		boat_heading += clampf(diff, -TURN_RATE * dt, TURN_RATE * dt)
		# Slow for a turn, and turn in place when the line is more than 60 degrees off the bow -- a boat
		# that kept going while it turned sailed off the line and looped back to it.
		pace = clampf((cos(diff) - 0.5) * 2.0, 0.0, 1.0)
		boat_moving = true
		if route.size() == 1 and boat_pos.distance_to(route[0]) < 8.0 * _k:
			route.clear()
			boat_moving = false
	# The speed EASES toward what the course allows instead of jumping to it: it used to be set
	# outright every frame, so each little change of course was a little lurch.
	_pace = move_toward(_pace, pace if boat_moving else 0.0, PACE_EASE * dt)
	if not boat_moving:
		_place_boat_lamp()
		return
	var prev: Vector2 = boat_pos
	var next: Vector2 = boat_pos + Vector2.from_angle(boat_heading) * boat_speed * _k * _pace * dt
	# the sea's edges are walls you slide along, not obstacles
	var lim: Rect2 = _sea.grow(-_boat_r * _k)
	next = Vector2(clampf(next.x, lim.position.x, lim.end.x), clampf(next.y, lim.position.y, lim.end.y))
	boat_pos = next
	var hit: int = hit_at(boat_pos, _boat_r * _k)
	if hit != -2:
		boat_pos = prev
		if hit == _last_crash:
			# Still beside the thing it last crashed into: it cannot sail through, but touching it
			# again is not another crash.
			stop_boat()
		else:
			_collide(hit)
	elif _last_crash != NO_CRASH and not _touches(_last_crash, boat_pos, (_boat_r + CRASH_CLEAR) * _k):
		_last_crash = NO_CRASH        # clear of it: the next contact with it is a crash again
	_place_boat_lamp()
	_update_route_line()

# Does a boat of radius `rad` at `p` touch obstacle `which` (-1: the lighthouse rock)?
func _touches(which: int, p: Vector2, rad: float) -> bool:
	if which == -1:
		return p.distance_to(_lh_pos) < _lh_r + rad
	if which >= TRAFFIC:
		return _touches_traffic(which - TRAFFIC, p, rad)
	if which < 0 or which >= obstacles.size():
		return false
	var o: Dictionary = obstacles[which]
	var poly: PackedVector2Array = o["poly"]
	if Geometry2D.is_point_in_polygon(p, poly):
		return true
	for j in poly.size():
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[j], poly[(j + 1) % poly.size()])) < rad:
			return true
	return false

func _collide(which: int) -> void:
	var now: float = game.game_time
	stop_boat()
	if now < _invuln_until:
		return
	_last_crash = which
	_invuln_until = now + 700.0
	_crash_t = now
	_crash_at = boat_pos
	game.play_sound("crash")
	collisions_total += 1
	round_collisions[round_collisions.size() - 1] = int(round_collisions.back()) + 1
	if which >= TRAFFIC and which - TRAFFIC < traffic.size():
		if bool(traffic[which - TRAFFIC]["seen"]):
			collisions_seen += 1
	elif which >= 0 and bool(obstacles[which]["seen"]):
		collisions_seen += 1
	game.tutorial_notify("collided")
	# Each crash costs a lifebuoy; the round is lost with the LAST one -- the crash that reaches this
	# round's maximum (max_crashes_for). The HUD reaching 0 means the round is over.
	lives = maxi(0, lives - 1)
	game.lives_left = lives
	lives_changed.emit()
	if lives <= 0:
		_round_ended(false)

# The point `dist` along the line from the boat: from the boat to the next route point, then on
# along the route. The end of the route if the line is shorter than that.
func _along_route(dist: float) -> Vector2:
	var at: Vector2 = boat_pos
	var left: float = dist
	for p: Vector2 in route:
		var seg: float = at.distance_to(p)
		if seg >= left:
			return at + (p - at) * (left / maxf(seg, 0.001))
		left -= seg
		at = p
	return at

func _update_route_line() -> void:
	if route.is_empty():
		_route_line.points = PackedVector2Array()
		return
	var pts: PackedVector2Array = PackedVector2Array([boat_pos])
	for p: Vector2 in route:
		pts.append(p)
	_route_line.points = pts

# Which obstacles the light is on now: the beam (the angle to it within the beam's half-width at
# that distance) or the boat's light (close enough, and within its cone).
func _mark_seen() -> void:
	_mark_traffic_seen()
	_mark_obstacles_seen()

# A boat is seen the moment the beam or the boat's light is on it, the same test as a rock's.
func _mark_traffic_seen() -> void:
	for t: Dictionary in traffic:
		if bool(t["seen"]):
			continue
		if _lit_at(t["pos"], _traffic_len * 0.5 * _k):
			t["seen"] = true

func _lit_at(c: Vector2, r: float) -> bool:
	var v: Vector2 = c - _lh_pos
	var d: float = v.length()
	var reach: float = _beam.texture_scale * float(BEAM_TEX) * 0.5
	var half: float = (0.03 + 0.47 * d / maxf(reach, 1.0)) * reach * _beam.scale.y
	var off: float = wrapf(v.angle() - beam_angle, -PI, PI)
	if absf(off) < PI * 0.5 and absf(sin(off)) * d < half * 0.8 + r:
		return true
	var vb: Vector2 = c - boat_pos
	return vb.length() < boat_light * _k * 0.85 + r \
		and absf(wrapf(vb.angle() - boat_heading, -PI, PI)) < 0.45 + atan2(r, maxf(vb.length(), 1.0))

func _mark_obstacles_seen() -> void:
	var beam_dir: float = beam_angle
	var reach_half_at: Callable = func(d: float) -> float:
		var reach: float = _beam.texture_scale * float(BEAM_TEX) * 0.5
		return (0.03 + 0.47 * d / maxf(reach, 1.0)) * reach * _beam.scale.y
	for o: Dictionary in obstacles:
		if bool(o["seen"]):
			continue
		var v: Vector2 = (o["center"] as Vector2) - _lh_pos
		var d: float = v.length()
		var lat: float = absf(sin(wrapf(v.angle() - beam_dir, -PI, PI))) * d
		var ahead: bool = absf(wrapf(v.angle() - beam_dir, -PI, PI)) < PI * 0.5
		if ahead and lat < reach_half_at.call(d) * 0.8 + float(o["r"]):
			o["seen"] = true
			continue
		var vb: Vector2 = (o["center"] as Vector2) - boat_pos
		if vb.length() < boat_light * _k * 0.85 + float(o["r"]) \
				and absf(wrapf(vb.angle() - boat_heading, -PI, PI)) < 0.45 + atan2(float(o["r"]), maxf(vb.length(), 1.0)):
			o["seen"] = true

# --- rounds --------------------------------------------------------------------------------------------

func _start_round() -> void:
	_reset_gesture()
	round_index += 1
	if round_index > 1 and not same_sea:
		_build_sea()
		_build_traffic()
		_world.queue_redraw()
	_reset_boat()
	lives = max_crashes_for(round_index)
	game.lives_left = lives
	lives_changed.emit()
	_round_t = 0.0
	_round_won = false
	_timed_out = false
	_last_crash = NO_CRASH
	_forget_crash_times()
	round_collisions.append(0)
	_caption.text = "Round %d of %d" % [round_index, max_rounds]
	_enter(Phase.PLAY)
	game.play_sound("waves", false)
	game.play_sound("sea", false)
	if _next_horn_ms <= 0.0 or _next_horn_ms > game.game_time + HORN_EVERY.y * 1000.0:
		_next_horn_ms = game.game_time + _rng.randf_range(12.0, 20.0) * 1000.0

# Docked: the boat actually TOUCHES the pier -- its bow inside it, or its hull's circle over an
# edge. A distance to a point below the landing said "docked" a boat-length short of the planks.
func touches_pier() -> bool:
	var bow: Vector2 = boat_pos + Vector2.from_angle(boat_heading) * _boat_len * _k * 0.55
	var reach: float = 1.5 * _k
	for rect: Rect2 in [_pier_walk, _pier_head]:
		if rect.grow(reach).has_point(bow):
			return true
		var nearest: Vector2 = Vector2(clampf(boat_pos.x, rect.position.x, rect.end.x), clampf(boat_pos.y, rect.position.y, rect.end.y))
		if nearest.distance_to(boat_pos) < _boat_r * _k + reach:
			return true
	return false

# The crash grace (_invuln_until) and the crash ring (_crash_t) are stamped on game.game_time, and
# that clock STARTS AGAIN at every new level and new game. Stamps kept across a restart lay in the
# clock's future: the grace then ran on for as long as the last level had been played -- no crash
# counted at all -- and the ring, drawn from a negative age, was a big red circle shrinking to a dot.
# Forgotten at the start of every round, and the ring is never drawn for a time not yet reached.
func _forget_crash_times() -> void:
	_invuln_until = 0.0
	_crash_t = -1000000.0

func _round_ended(won: bool) -> void:
	if phase != Phase.PLAY:
		return
	stop_boat()
	_round_won = won
	_reset_gesture()
	round_times_ms.append(int(_round_t))
	round_solved.append(won)
	round_timed_out.append(_timed_out)
	if won:
		rounds_won += 1
		game.play_sound("dock")
		var bonus: int = maxi(0, 20 - 5 * int(round_collisions.back()))
		game.add_score_and_time(30 + bonus, 0)
		_feedback.add_theme_color_override("font_color", Color(0.3, 0.9, 0.45))
		_feedback.text = "Docked!"
	else:
		game.add_score_and_time(0, 0)
		_feedback.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35))
		_feedback.text = "Time's up" if _timed_out else "Too many crashes"
	_feedback.show()
	game.tutorial_notify("round_won" if won else "round_lost")
	_enter(Phase.ROUND_OVER)

func _next_round() -> void:
	_start_round()


# Passed: every round reached the pier. How much faster the crossings got is measured and charted,
# not required.
func passed() -> bool:
	if round_solved.size() < max_rounds:
		return false
	for ok in round_solved:
		if not bool(ok):
			return false
	return true

# The crashes round `k` (1-based) can take. On a same-sea level each round after the first allows
# one fewer, never below 1: the sea has been seen. It drops after a FAILED round too -- a round lost
# to crashes showed exactly where the rocks are, and a limit tied to success would make a failure
# the way to an easier round. On a new-sea level every round is unseen water,
# so every round allows the same.
# A SAME SEA IS CROSSED FASTER EACH TIME (2026-12-09; the user: the idea is to build a map of the sea in your head
# "until they can, from memory, draw a clean and fast path to the dock"). As the crash allowance shrinks round by round,
# so does the time: `time_shrink` of the first round's time off each later round, never under TIME_FLOOR of it.
const TIME_FLOOR: float = 0.4
var time_shrink: float = 0.0

func round_ms_for(k: int) -> float:
	if not same_sea or time_shrink <= 0.0:
		return round_ms
	return round_ms * maxf(TIME_FLOOR, 1.0 - time_shrink * float(maxi(1, k) - 1))

func max_crashes_for(k: int) -> int:
	if not same_sea:
		return max_crashes
	return maxi(mini(1, max_crashes), max_crashes - (maxi(1, k) - 1))

func _show_bar(frac: float, col: Color) -> void:
	_bar_fill.visible = true
	_bar_fill.size = Vector2(_bar_full_w * clampf(frac, 0.0, 1.0), _bar_h)
	_bar_fill.color = col

func _process(dt: float) -> void:
	if not _can_play():
		game.stop_sound("motor")
		return
	beam_angle = wrapf(beam_angle + deg_to_rad(beam_turn_deg) * dt, -PI, PI)
	_beam.rotation = beam_angle
	match phase:
		Phase.IDLE:
			_start_round()
		Phase.PLAY:
			_round_t += dt * 1000.0
			# the round's time limit; in a tutorial it does not run
			var frac: float = 1.0 if game.tutorial_mode else 1.0 - _round_t / round_ms_for(round_index)
			_show_bar(frac, Color(0.9, 0.3, 0.25).lerp(Color(0.3, 0.8, 0.4), clampf(frac, 0.0, 1.0)))
			_move_traffic(dt)
			_sail(dt)
			_track_wake()
			_engine_sound()
			_mark_seen()
			if phase == Phase.PLAY and touches_pier():
				_round_ended(true)
			elif phase == Phase.PLAY and not game.tutorial_mode and _round_t >= round_ms_for(round_index):
				_timed_out = true
				_round_ended(false)
		Phase.ROUND_OVER:
			if game.game_time - _phase_start >= FEEDBACK_SEC * 1000.0:
				_feedback.hide()
				if round_index >= max_rounds:
					_level_done(passed())
				elif game.tutorial_mode:
					_next_round()
				else:
					_awaiting_summary = true
					_enter(Phase.ROUND_CARD)
					game.show_game_popup(self, summary_title(), summary_text())
	_glows.queue_redraw()
	_overlay.queue_redraw()
	_waves_node.queue_redraw()
	_traffic_node.queue_redraw()
	_haze.queue_redraw()

# The outboard runs while the boat is under way, louder and higher as it speeds up; it stops at a
# standstill and whenever play stops (a card, a pause -- see the top of _process). The foghorn sounds
# every HORN_EVERY seconds of sailing.
func _engine_sound() -> void:
	if boat_moving and _pace > 0.03:
		game.play_sound("motor", false)
		game.set_sound_volume("motor", lerpf(-30.0, -13.0, _pace))
		var player: Node = game.sounds.get("motor", null)
		if player != null:
			player.pitch_scale = 0.80 + 0.35 * _pace
	else:
		game.stop_sound("motor")
	# Never near the pier: arriving is the dock's sound, and a horn on top of it read as the boat
	# hooting as it docked. It waits until the boat is out on the water again.
	if game.game_time >= _next_horn_ms and boat_pos.distance_to(_dock) > HORN_CLEAR * _k:
		game.play_sound("horn")
		_next_horn_ms = game.game_time + _rng.randf_range(HORN_EVERY.x, HORN_EVERY.y) * 1000.0

# --- input: draw a route, tap to go, tap the boat to stop ------------------------------------------

# THE ARROW KEYS ARE READ FROM REAL KEY PRESSES ONLY. The app turns every drag into swipe steering
# -- simulated left/right/up/stop ACTIONS (scripts/main.gd, MainGlobals.sim_action) -- unless a game
# switches on its shared path mode, as wolves and storm do. Lighthouse draws its own free route with
# that mode off, so reading the actions (Input.is_action_pressed) obeyed the steering fired by the
# very drag that was drawing the route: "up" dropped the route and sailed ahead, "left"/"right"
# wiped the line off the screen and turned the boat. Simulated actions are InputEventAction; a key
# is an InputEventKey, and only those are taken.
var _keys: Dictionary = {}

func _take_key(event: InputEventKey) -> void:
	for act in ["left", "right", "up"]:
		if event.is_action(act):
			_keys[act] = event.pressed
	if event.pressed and not event.echo and (event.is_action("down") or event.is_action("stop")):
		stop_boat()

# UNHANDLED input, not _input: a touch any button, card or screen claims never reaches the sea. With
# _input the sea saw every touch FIRST -- a tap on the hamburger or on a card's button was also a tap
# on the sea, which sends the boat there.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		if phase == Phase.PLAY and _can_play():
			_take_key(event)
		else:
			_keys.clear()
		return
	# A release is ALWAYS taken, whatever the phase: one that lands during a card would otherwise be
	# lost, and the next round would think the finger was still down -- drawing a route from plain
	# mouse motion, with the old line still showing.
	if event is InputEventMouseButton and not (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT \
			and (phase != Phase.PLAY or not _can_play()):
		_reset_gesture()
		return
	if phase != Phase.PLAY or not _can_play():
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb: InputEventMouseButton = event
		if mb.pressed:
			if _pressed:
				return            # a second press inside a gesture (another finger): the first one owns it
			if not _sea.has_point(mb.position):
				return
			# A phone sometimes reports a finger as lifted and pressed again in the middle of a drag (a
			# shaky finger, a brush of the palm). A press that comes RESUME_MS after a drawn line ended,
			# near where it ended, carries the line on instead of starting a new one.
			if not _drawn.is_empty() and Time.get_ticks_msec() - _released_ms < RESUME_MS \
					and mb.position.distance_to(_drawn.back()) < RESUME_PX * _k:
				_pressed = true
				_drawing = true
				return
			_pressed = true
			_drawing = false
			_press_at = mb.position
			_boat_at_press = boat_pos
			_drawn = [mb.position]
		elif _pressed:
			_pressed = false
			_released_ms = Time.get_ticks_msec() if _drawing else -100000
			if _drawing:
				_take_route(smooth_line(_drawn))
			elif on_boat(_press_at):
				stop_boat()
				game.tutorial_notify("stopped")
			else:
				_take_route([_press_at])
			_drawing = false
	elif event is InputEventMouseMotion and _pressed:
		var mm: InputEventMouseMotion = event
		if not _drawing and mm.position.distance_to(_press_at) > TAP_SLOP:
			_drawing = true
		if _drawing and mm.position.distance_to(_drawn.back()) >= 8.0:
			_drawn.append(mm.position)
			var pts: PackedVector2Array = PackedVector2Array([boat_pos])
			for p: Vector2 in smooth_line(_drawn):
				pts.append(p)
			_route_line.points = pts

# A drawn line as a SMOOTH CURVE. The screen reports the finger only so often, so a quick circle
# arrives as a handful of points, and joined by straight lines it was a polygon the boat turned
# sharply at every corner of. A centripetal Catmull-Rom spline passes through every reported point and
# rounds the corners between them (centripetal: no loops or overshoot where the points bunch up);
# it is resampled every SMOOTH_STEP units, for the line on screen and for the route alike.
const SMOOTH_STEP: float = 4.0

func smooth_line(pts: Array) -> Array:
	if pts.size() < 3:
		return pts.duplicate()
	var out: Array = [pts[0]]
	var n: int = pts.size()
	for i in n - 1:
		var p0: Vector2 = pts[maxi(i - 1, 0)]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[i + 1]
		var p3: Vector2 = pts[mini(i + 2, n - 1)]
		var steps: int = maxi(1, int(ceil(p1.distance_to(p2) / (SMOOTH_STEP * _k))))
		for k in range(1, steps + 1):
			out.append(_catmull_rom(p0, p1, p2, p3, float(k) / float(steps)))
	return out

# One point of a centripetal Catmull-Rom segment between p1 and p2 (Barry-Goldman form).
static func _catmull_rom(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t0: float = 0.0
	var t1: float = t0 + maxf(sqrt(p0.distance_to(p1)), 0.001)
	var t2: float = t1 + maxf(sqrt(p1.distance_to(p2)), 0.001)
	var t3: float = t2 + maxf(sqrt(p2.distance_to(p3)), 0.001)
	var tt: float = lerpf(t1, t2, t)
	var a1: Vector2 = p0 * ((t1 - tt) / (t1 - t0)) + p1 * ((tt - t0) / (t1 - t0))
	var a2: Vector2 = p1 * ((t2 - tt) / (t2 - t1)) + p2 * ((tt - t1) / (t2 - t1))
	var a3: Vector2 = p2 * ((t3 - tt) / (t3 - t2)) + p3 * ((tt - t2) / (t3 - t2))
	var b1: Vector2 = a1 * ((t2 - tt) / (t2 - t0)) + a2 * ((tt - t0) / (t2 - t0))
	var b2: Vector2 = a2 * ((t3 - tt) / (t3 - t1)) + a3 * ((tt - t1) / (t3 - t1))
	return b1 * ((t2 - tt) / (t2 - t1)) + b2 * ((tt - t1) / (t2 - t1))

# The tutorial's demonstration of drawing a route: from the boat, curving up and round to the
# left of the lighthouse, in screen points.
func tutorial_demo_route() -> Array:
	var b: Vector2 = boat_pos
	var pts: Array = []
	for i in 9:
		var t: float = float(i) / 8.0
		var p: Vector2 = b + Vector2(-110.0 * _k * sin(t * PI * 0.8), -210.0 * _k * t)
		pts.append(Vector2(clampf(p.x, _sea.position.x + 10.0, _sea.end.x - 10.0), clampf(p.y, _sea.position.y + 10.0, _sea.end.y - 10.0)))
	return pts

# What a tutorial caption must not cover while it teaches the route: the demo route, the boat, and
# the stretch of sea its light falls on ahead of it.
func tutorial_demo_rect() -> Rect2:
	var r: Rect2 = tutorial_boat_rect()
	for p: Vector2 in tutorial_demo_route():
		r = r.expand(p)
	return r.grow(24.0 * _k)

func tutorial_boat_rect() -> Rect2:
	var ahead: Vector2 = boat_pos + Vector2.from_angle(boat_heading) * boat_light * _k
	return Rect2(boat_pos, Vector2.ZERO).expand(ahead).grow(_boat_len * _k * 1.2)

# Forget any gesture in progress and the line it drew.
func _reset_gesture() -> void:
	_keys.clear()
	_pressed = false
	_drawing = false
	_drawn = []
	_released_ms = -100000
	if route.is_empty():
		_route_line.points = PackedVector2Array()

func on_boat(at: Vector2) -> bool:
	var r: float = (STOP_TAP_R_MOBILE if MainGlobals.is_mobile() else STOP_TAP_R_DESKTOP) * _k
	return minf(at.distance_to(boat_pos), at.distance_to(_boat_at_press)) < r

# A drawn route is sailed as drawn. Points inside the boat's own length are dropped, so a route
# started on the boat does not make it turn round to its own start.
func _take_route(pts: Array) -> void:
	var r: Array = []
	# A drawn line starts wherever the finger went down, often a little beside or behind the boat.
	# Sail from the point of it NEAREST the boat, never back to its first point.
	var from: int = 0
	if pts.size() > 1:
		var best: float = INF
		for i in pts.size():
			var dd: float = (pts[i] as Vector2).distance_to(boat_pos)
			if dd < best:
				best = dd
				from = i
	for i in range(from, pts.size()):
		var p: Vector2 = pts[i]
		var q: Vector2 = Vector2(clampf(p.x, _sea.position.x, _sea.end.x), clampf(p.y, _sea.position.y, _sea.end.y))
		if r.is_empty() and q.distance_to(boat_pos) < _boat_len * _k * 0.6 and i < pts.size() - 1:
			continue
		r.append(q)
	if r.is_empty():
		return
	route = r
	boat_moving = true
	_update_route_line()
	game.tutorial_notify("route")

# --- the end of a level -------------------------------------------------------------------------------

func _level_done(didwin: bool) -> void:
	if game.level_is_done:
		return
	_enter(Phase.DONE)
	game.stop_sound("waves")
	game.stop_sound("sea")
	game.stop_sound("motor")
	if game.tutorial_mode:
		return
	game.level_is_done = true
	_bar_fill.visible = false
	_feedback.hide()
	game.sig_level_is_done.emit(didwin)
	MainGlobals.global_level_is_done(didwin)
	game.need_to_increase_level = didwin and current_level_id < LighthouseLevelConfig.max_level()
	if not MainGlobals.sig_level_done_popup_closed.is_connected(_on_level_done_popup_closed):
		MainGlobals.sig_level_done_popup_closed.connect(_on_level_done_popup_closed)
	game.show_level_done_popup(self, "", "", current_level_id, result_text(didwin), didwin)

const ROUNDS_AS_ROWS: int = 6
const ROUNDS_PER_ROW: int = 5

func result_text(didwin: bool) -> String:
	var lines: Array = ["", ""]
	# One row per round while they fit on the card (it does not scroll); past ROUNDS_AS_ROWS, five to
	# a row, a dash for a round that did not reach the pier.
	if round_times_ms.size() <= ROUNDS_AS_ROWS:
		for k in round_times_ms.size():
			# SHORT: the card's table is as wide as its widest row, and "too many crashes, 3 crashes"
			# pushed the card off a phone's screen. "34 s, 1 crash" / "3 crashes, lost" / "out of time".
			var hits: int = int(round_collisions[k])
			var crash_words: String = "%d crash%s" % [hits, "" if hits == 1 else "es"]
			var how: String
			if bool(round_solved[k]):
				how = _fmt_secs(float(round_times_ms[k]) / 1000.0) + (", " + crash_words if hits > 0 else "")
			elif bool(round_timed_out[k]):
				how = "out of time"
			else:
				how = crash_words + ", lost"
			lines.append("Round %d: %s" % [k + 1, how])
	else:
		var n: int = round_times_ms.size()
		for start in range(0, n, ROUNDS_PER_ROW):
			var parts: Array = []
			for k in range(start, mini(start + ROUNDS_PER_ROW, n)):
				parts.append(str(int(round(float(round_times_ms[k]) / 1000.0))) if bool(round_solved[k]) else "-")
			var span: String = str(start + 1) if parts.size() == 1 else "%d-%d" % [start + 1, start + parts.size()]
			lines.append("Rounds %s (sec): %s" % [span, ", ".join(parts)])
	lines.append("Reached the pier: %d of %d" % [rounds_won, max_rounds])
	lines.append("Total crashes: %d" % collisions_total)
	lines.append("")
	if didwin:
		if current_level_id >= LighthouseLevelConfig.max_level():
			lines.append("Level passed. This is the top level: the next one is a step harder.")
		else:
			lines.append("Level passed. On to level %d." % LighthouseLevelConfig.next_id(current_level_id))
	else:
		lines.append("To pass, reach the pier in every round. Play this level again.")
	return "\n".join(lines)

func _on_level_done_popup_closed() -> void:
	sig_level_is_done.emit(true)

# The last round's crossing time, only when it reached the pier (0 otherwise).
func last_round_ms() -> int:
	if round_solved.is_empty() or not bool(round_solved.back()):
		return 0
	return int(round_times_ms.back())

func first_round_ms() -> int:
	for k in round_times_ms.size():
		if bool(round_solved[k]):
			return int(round_times_ms[k])
	return 0

func _fmt_secs(s: float) -> String:
	var t: int = int(round(s))
	if t >= 60:
		return "%d:%02d min" % [floori(t / 60.0), t % 60]
	return "%d s" % t
