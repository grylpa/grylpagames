extends "res://scripts/menu_poster3d.gd"

# PINPOINT'S OPENING POSTER (main.gd menu_backdrop(); a real 3-D world, see scripts/menu_poster3d.gd): a STAKEOUT, seen
# from a high window at night -- the street below is REAL 3-D now (it was a drawn picture): an old brick building with a
# deep doorway and two upper windows (one lit, curtained), the HOTEL beside it -- its lobby lit behind tall glass (a warm
# back wall, a chandelier, the desk, a palm), a striped awning, the neon HOTEL sign -- stone pavement, the curb, the wet
# road, a lamp post pouring light. Live in it, in the same 3-D: PEOPLE UNDER UMBRELLAS going by (street_person.gd: sculpted bodies on planted feet;
# they were the game's own flat drawings, and walked "like egyptian glyphs", the author, 2026-12-27). In 2-D over it: the lamp and the sign mirrored
# in the wet road, fine rain falling, and through
# the glass streaming with rain (the window's dark frame round the view) -- every few seconds lightning, and in its flash
# the LOOKOUT in the doorway, the yellow raincoat under the clear umbrella, gone into the dark again a moment later. The
# street is baked, one picture per platform (`menu_street.webp`, `menu_street_d.webp`). Not the game's square (a picture,
# not the board). Made up, never the board.

const PERSON: GDScript = preload("res://didi/scripts/street_person.gd")
const SHADE: Shader = preload("res://didi/scripts/street_shade.gdshader")
# TWO LANES, one going right along the hotel, one going left along the curb, far enough apart that no umbrella goes through another; all of a lane
# at one pace, so nobody walks into the one ahead. The far lane is clear of the hotel's awning (its edge at z -96; under it, the people were drawn over
# it), and the lamp post, the only thing in front of them, stands in the live view too.
const LANES: Array = [-76.0, -4.0]
const SPAN: float = 1120.0                 # how far a lane runs before it begins again, out of sight at both ends
# A PACE that brings each lane's two to the same three places at every flash (a third of the way between two of them on), 187 units apart, and the
# START of each lane, which sets those places on either side of the doorway: in the lightning nobody stands before the lookout.
const PACE: float = SPAN / 3.0 / 6.0       # 62 units a second: just under a meter
const START: Array = [293.0, 355.0]
const HEAD_H: float = 15.4                 # a head, in units: a person is 117 tall
const WIDE: float = 2.28                   # an umbrella's radius, in heads: 35 units
const PAVED: float = 4.0                   # the pavement's height
# who goes by, the lanes in turn; the umbrella in the FAR hand (its shaft would cross the face)
const PEOPLE: Array = [
	{"coat": "coat_long_m", "cloth": Color(0.40, 0.35, 0.29), "pants": Color(0.17, 0.17, 0.21), "skin": Color(0.80, 0.60, 0.48), "hair": Color(0.20, 0.13, 0.09),
		"face": "head_a", "hair_part": "hair_under", "hat_part": "hat_fedora", "hat": Color(0.26, 0.22, 0.19), "tall": 1.0, "holds": 0,
		"canopy": Color(0.74, 0.10, 0.12), "second": Color(0.95, 0.90, 0.80), "print": 3},
	{"coat": "coat_long_f", "cloth": Color(0.56, 0.42, 0.28), "pants": Color(0.15, 0.15, 0.19), "skin": Color(0.62, 0.43, 0.32), "hair": Color(0.10, 0.07, 0.06),
		"face": "head_b", "hair_part": "hair_bun", "bag": Color(0.42, 0.16, 0.14), "scarf": Color(0.78, 0.72, 0.60), "tall": 0.94, "holds": 1, "stride": 4.4,
		"canopy": Color(0.10, 0.30, 0.78), "second": Color(0.92, 0.94, 1.0), "print": 2},
	{"coat": "coat_long_f", "cloth": Color(0.30, 0.36, 0.46), "pants": Color(0.13, 0.13, 0.17), "skin": Color(0.86, 0.68, 0.56), "hair": Color(0.52, 0.32, 0.16),
		"face": "head_d", "hair_part": "hair_long", "scarf": Color(0.66, 0.22, 0.22), "tall": 0.95, "holds": 0, "stride": 4.4,
		"canopy": Color(0.95, 0.93, 0.86), "second": Color(0.10, 0.16, 0.36), "print": 1},
	{"coat": "coat_short_m", "cloth": Color(0.30, 0.38, 0.30), "pants": Color(0.24, 0.23, 0.24), "skin": Color(0.84, 0.66, 0.54), "hair": Color(0.60, 0.58, 0.55),
		"face": "head_c", "hair_part": "hair_under", "hat_part": "hat_flat", "hat": Color(0.38, 0.33, 0.27), "beard": true, "tall": 1.0, "holds": 1,
		"canopy": Color(0.05, 0.52, 0.36), "second": Color(0.96, 0.80, 0.30), "print": 4},
]
const LOOKOUT: Dictionary = {"coat": "coat_long_m", "cloth": Color(0.98, 0.76, 0.08), "pants": Color(0.20, 0.20, 0.24), "skin": Color(0.84, 0.66, 0.54),
	"hair": Color(0.16, 0.11, 0.08), "face": "head_a", "hair_part": "hair_under", "hat_part": "hat_fedora", "hat": Color(0.95, 0.72, 0.07), "shoe": Color(0.10, 0.10, 0.11)}
const FLASH_EVERY: float = 6.0
const FACADE_Z: float = -160.0
const CURB_Z: float = 48.0
const DOOR: Vector3 = Vector3(-250.0, 0.0, -170.0)
const LAMP: Vector3 = Vector3(258.0, 230.0, 36.0)       # at the curb, in front of both lanes
const SIGN: Vector3 = Vector3(165.0, 215.0, -150.0)

var _walkers: Array = []
var _shades: Array = []                    # each one's shade on the ground
var _lookout: Node3D = null
var _bolt: DirectionalLight3D = null       # the lightning on whoever is in the street, and between flashes the sky's faint light
var _drops: Array = []
# THE GLASS, THE FRAME AND THE NAME DRAWN ONCE (2026-11-19: redrawn every frame they cost a phone ~15 ms): every color in
# them goes linearly with the flash, so they are drawn twice -- in the dark (_glass0) and at the flash's height
# (_glass1) -- and the second is laid over the first by the flash's strength, which is the same picture. Children of
# the top layer, so over its live parts (the rain outside, the street's glow, the beads that run).
var _pictures: Dictionary = {}
var _glass0: DrawnOnce = null
var _glass1: DrawnOnce = null
var _glass_for: Rect2 = Rect2()
# THE RAIN OUTSIDE and the running beads, over the street's glow and under the glass: the rain one batched draw falling
# on the GPU (RAIN: each streak's x, its start, speed and nearness, the same formula _street_fx used), the beads a small
# live layer over it
var _rain: MultiMeshInstance2D = null
var _runners: MultiMeshInstance2D = null
var _run_idx: PackedInt32Array = PackedInt32Array()     # which of _drops run (the rest are in the glass pictures)

# THE BEADS THAT RUN, on the GPU (they were five shapes each, every frame): one square per bead, its place set each frame;
# the shader lays the trail, the bead's shadow ring, its body, the dark rim below and the highlight over each other in
# that order and those colors, as the drawing did -- only their edges a touch softer. custom: (x, y0, r, dist), the bead
# at (x, y0 + dist), the trail from (x, y0); r 0 hides it. (The instance data is HALF precision: the moving part goes
# over as the run's small `dist`, not as the bead's y, which would step by up to a unit)
const BEADS: String = """shader_type canvas_item;
uniform float fl = 0.0;
uniform float px = 0.6;          // a screen pixel, in units
varying vec2 v_p;
varying vec4 v_c;
void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	c.w = c.y + c.w;            // the bead's y
	float r = c.z;
	float top = min(c.y, c.w) - r - 2.0;
	float bot = c.w + r + 2.0;
	vec2 lo = vec2(c.x - r - 4.0, top);
	vec2 hi = vec2(c.x + r + 4.0, bot);
	vec2 p = mix(lo, hi, VERTEX + 0.5);
	VERTEX = r > 0.0 ? p : vec2(0.0);
	v_p = p - vec2(c.x, c.w);
	v_c = c;
}
vec4 over(vec4 acc, vec3 col, float a) {
	return vec4(col * a + acc.rgb * (1.0 - a), a + acc.a * (1.0 - a));
}
float disc(vec2 p, vec2 c, float rad) {
	return clamp(0.5 - (length(p - c) - rad) / px, 0.0, 1.0);
}
void fragment() {
	float r = v_c.z;
	vec2 p = v_p;
	vec4 acc = vec4(0.0);
	{
		// the trail: a straight band from (0, y0 - y) to (wobble, -r), r * 0.7 wide
		vec2 a = vec2(0.0, v_c.y - v_c.w);
		vec2 b = vec2(sin(v_c.w * 0.05) * 1.5, -r);
		vec2 ab = b - a;
		float ln = length(ab);
		vec2 dir = ab / max(ln, 1e-4);
		float along = dot(p - a, dir);
		float across = abs(dot(p - a, vec2(-dir.y, dir.x)));
		float cov = clamp(0.5 - (across - r * 0.35) / px, 0.0, 1.0) * step(0.0, along) * step(along, ln);
		acc = over(acc, vec3(0.75, 0.82, 0.95), (0.07 + 0.15 * fl) * cov);
	}
	acc = over(acc, vec3(0.20, 0.24, 0.32), 0.18 * disc(p, vec2(0.0), r));
	acc = over(acc, vec3(0.62, 0.70, 0.86), (0.14 + 0.25 * fl) * disc(p, vec2(0.0, -r * 0.15), r * 0.82));
	float ang = atan(p.y, p.x);
	float w = max(0.8, r * 0.25);
	float ring = clamp(0.5 - (abs(length(p) - r * 0.92) - w * 0.5) / px, 0.0, 1.0) * step(PI * 0.15, ang) * step(ang, PI * 0.85);
	acc = over(acc, vec3(0.02, 0.02, 0.04), 0.35 * ring);
	acc = over(acc, vec3(1.0), (0.55 + 0.4 * fl) * disc(p, vec2(-r * 0.3, -r * 0.35), max(0.6, r * 0.22)));
	COLOR = acc.a > 0.0 ? vec4(acc.rgb / acc.a, acc.a) : vec4(0.0);
}
"""
const RAIN: String = """shader_type canvas_item;
uniform float t = 0.0;
uniform float fl = 0.0;
uniform float view_y = 0.0;
uniform float view_h = 100.0;
varying float v_a;
void vertex() {
	float near = INSTANCE_CUSTOM.w;
	float ry = view_y + mod(INSTANCE_CUSTOM.y + t * INSTANCE_CUSTOM.z, view_h);
	float ln = 8.0 + 18.0 * near;
	vec2 p0 = vec2(INSTANCE_CUSTOM.x, ry);
	vec2 dir = vec2(-ln * 0.22, ln);
	vec2 across = normalize(vec2(-dir.y, dir.x)) * (0.8 + 0.6 * near);
	VERTEX = p0 + dir * (VERTEX.y + 0.5) + across * VERTEX.x;
	v_a = (0.20 - 0.10 * near) + 0.3 * fl;
}
void fragment() {
	COLOR = vec4(0.70, 0.76, 0.90, v_a);
}
"""

func _baked_path() -> String:
	return "res://didi/art/menu_street.webp" if mobile else "res://didi/art/menu_street_d.webp"

func _eye() -> Vector3:
	return Vector3(0.0, 380.0, 600.0) if mobile else Vector3(0.0, 360.0, 700.0)

func _aim() -> Vector3:
	return Vector3(-20.0, 150.0, -120.0) if mobile else Vector3(-10.0, 150.0, -120.0)

func _fov() -> float:
	return 58.0

func _environment(env: Environment) -> void:
	env.background_color = Color(0.03, 0.03, 0.05)
	env.ambient_light_color = Color(0.45, 0.50, 0.65)
	env.ambient_light_energy = 0.32

func _setup() -> void:
	super._setup()
	if bake_mode:
		return
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 21
	for _i in 120:
		_drops.append([rng.randf(), rng.randf(), rng.randf_range(2.5, 6.0), pow(rng.randf(), 2.2) * 0.12])

# WHO IS IN THE STREET, live: the people, their shades, the lamp post they pass behind, the lookout in the doorway
func _build_live() -> void:
	for k in PEOPLE.size():
		var look: Dictionary = PEOPLE[k]
		var a: Node3D = PERSON.new()
		root.add_child(a)
		a.call("dress", look)
		a.call("give", look["canopy"], look["second"], int(look["print"]), false, WIDE)
		a.set("holds", int(look["holds"]))
		a.set("stride", float(look.get("stride", 4.8)))
		a.scale = Vector3.ONE * HEAD_H * float(look["tall"])
		_walkers.append(a)
		var sm: ShaderMaterial = ShaderMaterial.new()
		sm.shader = SHADE
		var quad: PlaneMesh = PlaneMesh.new()
		quad.size = Vector2(150.0, 62.0)
		quad.center_offset = Vector3(42.0, 0.0, 0.0)          # the feet a little in from its end
		_shades.append(put(quad, sm, Vector3.ZERO))
	_lookout = PERSON.new()
	root.add_child(_lookout)
	_lookout.call("dress", LOOKOUT)
	_lookout.call("give", Color(0.85, 0.92, 1.0), Color.WHITE, 0, true, 2.12)
	# INSIDE the doorway, behind its step: with the shoes on the step's lit stone they were still to be seen as the flash died (the author), and a
	# little smaller, so that the umbrella's tip stays under the lintel. All of them is before the dark
	_lookout.position = DOOR + Vector3(0.0, 8.0, -5.0)
	_lookout.scale = Vector3.ONE * HEAD_H * 0.93
	_lookout.call("stand", 0.22, 0.0)
	_lamp_post()
	_bolt = DirectionalLight3D.new()
	_bolt.light_color = Color(0.80, 0.87, 1.0)
	_bolt.light_energy = 0.0
	root.add_child(_bolt)
	_bolt.rotation_degrees = Vector3(-38.0, -22.0, 0.0)

# A lightning long enough to LOOK at (the author, 2026-12-27: over in a third of a second, the lookout was "almost impossible to see on the phone"): the
# strike, a short dip, the second strike, a glow that holds for about a second while the lookout stands there in full, and a soft end.
const FLASH_LONG: float = 1.75
# THE STREET IN THE LIGHTNING: the picture itself brighter and cooler, dark brick most, what is lit already little (a white veil over it was fog)
const STREET_LIT: String = """shader_type canvas_item;
uniform float fl = 0.0;
void fragment() {
	vec3 c = texture(TEXTURE, UV).rgb;
	float lit = clamp(max(c.r, max(c.g, c.b)), 0.0, 1.0);
	COLOR.rgb = 1.0 - pow(1.0 - clamp(c, 0.0, 0.999), 1.0 + 3.4 * (1.0 - 0.85 * lit) * fl * vec3(0.82, 1.0, 1.25));
}
"""
var _street_mat: ShaderMaterial = null

func _flash() -> float:
	var u: float = fmod(t + 4.6, FLASH_EVERY)      # the first flash 1.4 s in (at 4 s a player could miss it)
	if u > FLASH_LONG:
		return 0.0
	var strike: float = exp(-u * 11.0)
	var again: float = smoothstep(0.10, 0.20, u) * (0.66 + 0.24 * exp(-maxf(u - 0.20, 0.0) * 5.0))
	return maxf(strike, again) * (1.0 - smoothstep(1.15, FLASH_LONG, u))

func _geom() -> Dictionary:
	var full: Vector2 = Vector2(MainGlobals.full_screen_size)
	var bottom: float = scene_bottom if scene_bottom > 0.0 else full.y * 0.62
	var top: float = (230.0 if mobile else 150.0) + 38.0
	var view: Rect2 = Rect2(60.0, top, full.x - 120.0, bottom - top - 52.0)
	return {"full": full, "bottom": bottom, "view": view}

func _build_lights() -> void:
	# the night's cool fill, the street lamp, the hotel lobby's warm light out through its glass, the lit window
	var night: DirectionalLight3D = DirectionalLight3D.new()
	night.light_color = Color(0.55, 0.62, 0.85)
	night.light_energy = 0.35
	root.add_child(night)
	night.rotation_degrees = Vector3(-60.0, 20.0, 0.0)
	light(LAMP + Vector3(0.0, -10.0, 0.0), Color(1.0, 0.84, 0.55), 2.6, 440.0, bake_mode)        # (its shadows are in the picture; the live view has no need of a shadow map)
	light(Vector3(165.0, 80.0, -120.0), Color(1.0, 0.76, 0.45), 1.6, 300.0)
	light(SIGN + Vector3(0.0, 0.0, 30.0), Color(1.0, 0.35, 0.50), 0.8, 200.0)

# --- the street: baked --------------------------------------------------------------------------------------------

func _brick(n: int) -> ImageTexture:
	var img: Image = Image.create(n, n, false, Image.FORMAT_RGB8)
	img.fill(Color(0.20, 0.16, 0.15))
	var bh: int = n / 16
	var bw: int = n / 8
	for row in 16:
		var off: int = (bw / 2) if row % 2 == 1 else 0
		for col in 9:
			var x0: int = col * bw - off
			var c: Color = Color(0.42, 0.22, 0.17).lerp(Color(0.52, 0.28, 0.20), h01(row * 31 + col))
			img.fill_rect(Rect2i(maxi(0, x0 + 1), row * bh + 1, mini(bw - 2, n - maxi(0, x0 + 1)), bh - 2), c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _awning(n: int) -> ImageTexture:
	var img: Image = Image.create(n, 4, false, Image.FORMAT_RGB8)
	for x in n:
		img.fill_rect(Rect2i(x, 0, 1, 4), Color(0.10, 0.32, 0.22) if (x * 12 / n) % 2 == 0 else Color(0.82, 0.78, 0.64))
	return ImageTexture.create_from_image(img)

func _build_still() -> void:
	var brick: StandardMaterial3D = mat(Color.WHITE, 0.85, 0.0, _brick(256), Vector3(4, 3, 1))
	var stone: StandardMaterial3D = mat(Color.WHITE, 0.8, 0.0, tex_speckle(128, Color(0.48, 0.44, 0.40), 0.08, 3, 4, Color(0.30, 0.28, 0.26)), Vector3(5, 3, 1))
	var dressed: StandardMaterial3D = mat(Color(0.55, 0.52, 0.48), 0.7)
	var dark: StandardMaterial3D = mat(Color(0.03, 0.03, 0.04), 1.0)
	var iron: StandardMaterial3D = mat(Color(0.10, 0.10, 0.12), 0.4, 0.6)
	# THE GROUND: pavement slabs, the curb, the wet road (dark and glossy)
	box(Vector3(1600.0, 4.0, FACADE_Z * -1.0 + CURB_Z), mat(Color.WHITE, 0.45, 0.0, tex_speckle(128, Color(0.30, 0.30, 0.33), 0.06, 5, 4, Color(0.18, 0.18, 0.20)), Vector3(14, 3, 1)), Vector3(0.0, 2.0, (FACADE_Z + CURB_Z) * 0.5))
	box(Vector3(1600.0, 8.0, 10.0), dressed, Vector3(0.0, 2.0, CURB_Z + 5.0))
	box(Vector3(1600.0, 2.0, 900.0), mat(Color(0.07, 0.08, 0.10), 0.15, 0.25), Vector3(0.0, -1.0, CURB_Z + 455.0))
	for k in 12:
		box(Vector3(36.0, 0.4, 6.0), mat(Color(0.60, 0.58, 0.50), 0.5), Vector3(-560.0 + float(k) * 100.0, 0.4, 180.0))
	# THE OLD BUILDING at the left: brick, a deep doorway with a stone surround and an open door, two upper windows
	_wall_with_holes(brick, -420.0, -20.0, 0.0, 330.0, 205.0, 295.0, [-330.0, -180.0], 70.0)
	box(Vector3(84.0, 160.0, 4.0), dark, Vector3(DOOR.x, 80.0, FACADE_Z - 40.0))
	box(Vector3(70.0, 152.0, 22.0), dark, Vector3(DOOR.x, 76.0, FACADE_Z - 10.0))
	for jx in [-1.0, 1.0]:
		box(Vector3(12.0, 166.0, 26.0), dressed, Vector3(DOOR.x + jx * 41.0, 83.0, FACADE_Z - 8.0))
	box(Vector3(100.0, 14.0, 28.0), dressed, Vector3(DOOR.x, 172.0, FACADE_Z - 7.0))
	box(Vector3(96.0, 8.0, 24.0), dressed, Vector3(DOOR.x, 4.0, FACADE_Z + 8.0))
	box(Vector3(28.0, 140.0, 4.0), mat(Color(0.26, 0.16, 0.10), 0.7), Vector3(DOOR.x + 30.0, 72.0, FACADE_Z - 28.0), Vector3(0.0, -70.0, 0.0))
	for w in 2:
		_window3(Vector3(-330.0 + float(w) * 150.0, 250.0, FACADE_Z), 70.0, 90.0, w == 1, Color(0.50, 0.08, 0.09))
	# a floor more over it, its windows, a cornice, chimney stacks with their pots
	_wall_with_holes(brick, -420.0, -20.0, 330.0, 480.0, 365.0, 455.0, [-330.0, -180.0], 70.0)
	_window3(Vector3(-330.0, 410.0, FACADE_Z), 70.0, 90.0, true, Color(0.78, 0.66, 0.36))
	_window3(Vector3(-180.0, 410.0, FACADE_Z), 70.0, 90.0, false, Color.BLACK)
	box(Vector3(412.0, 12.0, 30.0), dressed, Vector3(-220.0, 486.0, FACADE_Z - 5.0))
	box(Vector3(404.0, 8.0, 24.0), dressed, Vector3(-220.0, 476.0, FACADE_Z - 8.0))
	for cx2 in [-370.0, -90.0]:
		box(Vector3(46.0, 60.0, 30.0), brick, Vector3(cx2, 522.0, FACADE_Z - 40.0))
		box(Vector3(52.0, 6.0, 36.0), dressed, Vector3(cx2, 554.0, FACADE_Z - 40.0))
		for pt in [-12.0, 12.0]:
			cyl(5.0, 6.0, 16.0, mat(Color(0.45, 0.28, 0.20), 0.8), Vector3(cx2 + pt, 565.0, FACADE_Z - 40.0))
	cyl(4.0, 4.0, 480.0, iron, Vector3(-28.0, 240.0, FACADE_Z + 6.0))
	# THE HOTEL: a stone front, its LOBBY behind tall glass (a warm back wall, a chandelier, the desk, a palm), the
	# awning, the sign's board, the windows above
	_wall_with_holes(stone, -20.0, 400.0, 0.0, 340.0, 255.0, 325.0, [50.0, 170.0, 290.0], 70.0)
	var lobby_x: float = 165.0
	box(Vector3(290.0, 160.0, 4.0), dark, Vector3(lobby_x, 80.0, FACADE_Z - 11.0))
	box(Vector3(280.0, 150.0, 2.0), glow(Color(0.78, 0.50, 0.26)), Vector3(lobby_x, 78.0, FACADE_Z - 110.0))
	box(Vector3(280.0, 2.0, 100.0), mat(Color(0.40, 0.30, 0.20), 0.4), Vector3(lobby_x, 1.0, FACADE_Z - 60.0))
	for sx2 in [-1.0, 1.0]:
		box(Vector3(2.0, 150.0, 100.0), glow(Color(0.62, 0.38, 0.18)), Vector3(lobby_x + sx2 * 140.0, 78.0, FACADE_Z - 60.0))
	box(Vector3(280.0, 2.0, 100.0), glow(Color(0.55, 0.36, 0.20)), Vector3(lobby_x, 155.0, FACADE_Z - 60.0))
	sphere(12.0, glow(Color(1.0, 0.92, 0.70)), Vector3(lobby_x, 132.0, FACADE_Z - 60.0))
	box(Vector3(90.0, 40.0, 24.0), mat(Color(0.32, 0.16, 0.08), 0.5), Vector3(lobby_x - 80.0, 20.0, FACADE_Z - 80.0))
	cyl(10.0, 12.0, 26.0, mat(Color(0.45, 0.22, 0.12), 0.6), Vector3(lobby_x + 110.0, 13.0, FACADE_Z - 40.0))
	for f in 6:
		var fa: float = TAU * float(f) / 6.0
		var leaf: MeshInstance3D = sphere(14.0, mat(Color(0.16, 0.34, 0.14), 0.7), Vector3(lobby_x + 110.0 + cos(fa) * 14.0, 46.0, FACADE_Z - 40.0 + sin(fa) * 14.0))
		leaf.scale = Vector3(1.4, 0.4, 0.6)
	# the glass: ONE PLATE in its outer frame, faintly reflecting, a pair of brass push bars where the doors are (it had
	# glazing bars across it, and the people walking in front of the lobby -- drawn over it, rightly, as they are
	# nearer -- read as umbrellas passing IN FRONT OF THE WINDOW BARS, a draw-order error: the author, three times)
	var glass_m: StandardMaterial3D = mat(Color(0.55, 0.60, 0.75, 0.14), 0.05, 0.3)
	box(Vector3(290.0, 160.0, 1.0), glass_m, Vector3(lobby_x, 80.0, FACADE_Z + 0.5))
	for mx in [-145.0, 145.0]:
		box(Vector3(6.0, 160.0, 6.0), mat(Color(0.30, 0.24, 0.16), 0.4, 0.6), Vector3(lobby_x + mx, 80.0, FACADE_Z + 1.0))
	for hx in [-8.0, 8.0]:
		box(Vector3(3.0, 30.0, 3.0), mat(Color(0.92, 0.74, 0.36), 0.3, 0.8), Vector3(lobby_x + hx, 60.0, FACADE_Z + 4.0))
	# the awning: striped, sloping out over the pavement
	box(Vector3(320.0, 3.0, 70.0), mat(Color.WHITE, 0.6, 0.0, _awning(64)), Vector3(lobby_x, 178.0, FACADE_Z + 32.0), Vector3(-22.0, 0.0, 0.0))
	for sc in 13:
		var sc_m: MeshInstance3D = sphere(12.5, mat(Color(0.10, 0.32, 0.22) if sc % 2 == 0 else Color(0.82, 0.78, 0.64), 0.6), Vector3(lobby_x - 150.0 + float(sc) * 25.0, 162.0, FACADE_Z + 64.0))
		sc_m.scale = Vector3(1.0, 1.0, 0.35)
	# the sign: a dark board, the neon letters (lit)
	box(Vector3(180.0, 46.0, 6.0), mat(Color(0.08, 0.06, 0.08), 0.6), SIGN + Vector3(0.0, 0.0, -2.0))
	var neon: Label3D = label("HOTEL", 38.0, Color(1.0, 0.55, 0.70), SIGN + Vector3(0.0, 0.0, 2.0))
	neon.outline_size = 10
	neon.outline_modulate = Color(1.0, 0.25, 0.45, 0.8)
	for w2 in 3:
		_window3(Vector3(50.0 + float(w2) * 120.0, 290.0, FACADE_Z), 70.0, 70.0, w2 == 2, Color(0.82, 0.70, 0.42))
	# its upper floor, a cornice, and a water tank on the roof
	_wall_with_holes(stone, -20.0, 400.0, 340.0, 510.0, 385.0, 455.0, [50.0, 170.0, 290.0], 70.0)
	for w3 in 3:
		_window3(Vector3(50.0 + float(w3) * 120.0, 420.0, FACADE_Z), 70.0, 70.0, w3 == 0, Color(0.30, 0.42, 0.62))
	box(Vector3(432.0, 14.0, 32.0), dressed, Vector3(190.0, 516.0, FACADE_Z - 4.0))
	for dn in 30:
		box(Vector3(6.0, 6.0, 6.0), dressed, Vector3(-10.0 + float(dn) * 14.0, 505.0, FACADE_Z + 2.0))
	var tank_c: Vector3 = Vector3(300.0, 523.0, FACADE_Z - 80.0)
	for lg in 4:
		var la: float = TAU * float(lg) / 4.0 + 0.6
		cyl(2.5, 2.5, 50.0, iron, tank_c + Vector3(cos(la) * 30.0, 25.0, sin(la) * 30.0))
	cyl(38.0, 38.0, 60.0, mat(Color.WHITE, 0.9, 0.0, tex_wood(64, Color(0.30, 0.22, 0.16), 7), Vector3(3, 1, 1)), tank_c + Vector3(0.0, 80.0, 0.0), Vector3.ZERO, null, 24)
	cyl(4.0, 42.0, 26.0, mat(Color(0.18, 0.16, 0.16), 0.7), tank_c + Vector3(0.0, 123.0, 0.0), Vector3.ZERO, null, 24)
	for hb in 3:
		cyl(38.6, 38.6, 2.0, iron, tank_c + Vector3(0.0, 60.0 + float(hb) * 20.0, 0.0), Vector3.ZERO, null, 24)
	# THE CITY BEHIND: a hazy night sky glowing low over the town, and a far skyline with a few lit windows
	var sky_sh: ShaderMaterial = ShaderMaterial.new()
	var ssh: Shader = Shader.new()
	ssh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
void fragment() {
	float v = UV.y;
	vec3 top = vec3(0.015, 0.02, 0.05);
	vec3 low = vec3(0.20, 0.13, 0.14);
	vec3 c = mix(top, low, smoothstep(0.25, 1.0, v));
	float cloud = 0.5 + 0.5 * sin(UV.x * 18.0 + sin(UV.y * 9.0) * 2.0) * sin(UV.x * 7.0 - UV.y * 5.0);
	c += vec3(0.05, 0.045, 0.06) * cloud * smoothstep(0.2, 0.7, v);
	ALBEDO = c;
}"""
	sky_sh.shader = ssh
	box(Vector3(4000.0, 1400.0, 2.0), sky_sh, Vector3(0.0, 500.0, -1400.0))
	for sk in 16:
		var sx: float = -1300.0 + float(sk) * 170.0 + 60.0 * h01(sk + 300)
		var sh2: float = 300.0 + 420.0 * h01(sk + 310)
		box(Vector3(150.0, sh2, 60.0), mat(Color(0.05, 0.05, 0.08), 0.9), Vector3(sx, sh2 * 0.5, -1000.0))
		for lw in 8:
			if h01(sk * 20 + lw) > 0.55:
				box(Vector3(10.0, 12.0, 1.0), glow(Color(1.0, 0.78, 0.45).darkened(0.4 * h01(sk * 20 + lw + 7))), Vector3(sx - 50.0 + 100.0 * h01(sk * 20 + lw + 3), sh2 * (0.3 + 0.6 * h01(sk * 20 + lw + 5)), -969.0))
	_lamp_post()

# THE LAMP POST at the curb: a fluted post, a lantern head, its glass lit. In the picture and live too: the people pass behind it.
func _lamp_post() -> void:
	# (painted a deep green with a gilt band, so it never reads as one of the window's dark bars -- the author)
	var lamp_paint: StandardMaterial3D = mat(Color(0.14, 0.42, 0.30), 0.35, 0.5)
	lamp_paint.clearcoat_enabled = true
	cyl(5.0, 8.0, LAMP.y, lamp_paint, Vector3(LAMP.x, LAMP.y * 0.5, LAMP.z))
	cyl(12.0, 14.0, 12.0, lamp_paint, Vector3(LAMP.x, 6.0, LAMP.z))
	cyl(9.0, 9.0, 4.0, mat(Color(0.86, 0.68, 0.30), 0.3, 0.8), Vector3(LAMP.x, 30.0, LAMP.z))
	cyl(6.5, 6.5, 3.0, mat(Color(0.86, 0.68, 0.30), 0.3, 0.8), Vector3(LAMP.x, LAMP.y - 30.0, LAMP.z))
	cyl(6.0, 14.0, 26.0, glow(Color(1.0, 0.92, 0.70)), LAMP + Vector3(0.0, -6.0, 0.0))
	cyl(0.0, 18.0, 14.0, lamp_paint, LAMP + Vector3(0.0, 14.0, 0.0))

# a wall FACE with window openings cut in one band (the windows are set INTO the wall, and a solid box hid them)
func _wall_with_holes(m: Material, x0: float, x1: float, y0: float, y1: float, hy0: float, hy1: float, xs: Array, w: float) -> void:
	box(Vector3(x1 - x0, hy0 - y0, 20.0), m, Vector3((x0 + x1) * 0.5, (y0 + hy0) * 0.5, FACADE_Z - 10.0))
	box(Vector3(x1 - x0, y1 - hy1, 20.0), m, Vector3((x0 + x1) * 0.5, (hy1 + y1) * 0.5, FACADE_Z - 10.0))
	var edges: Array = [x0]
	for cx in xs:
		edges.append(float(cx) - w * 0.5)
		edges.append(float(cx) + w * 0.5)
	edges.append(x1)
	for k in range(0, edges.size(), 2):
		var a: float = edges[k]
		var b: float = edges[k + 1]
		if b > a:
			box(Vector3(b - a, hy1 - hy0, 20.0), m, Vector3((a + b) * 0.5, (hy0 + hy1) * 0.5, FACADE_Z - 10.0))

# A WINDOW IN 3-D (the lit one was a flat yellow box between two red ones -- the author: it "needs some lighting and
# texture improvement"): a reveal cut into the wall, a stone sill and lintel, a painted sash with its glazing bars,
# and behind the glass either the dark (a faint sky caught on it) or a LIT ROOM: a warm back wall and ceiling falling
# off from a lamp inside, curtains of heavy cloth hung in folds (a run of rounded pleats) drawn back to the sides,
# glowing where the light comes through them, a pelmet over them -- and the light spilling out onto the brick round
# it and the sill (a real light just outside the glass)
func _window3(c: Vector3, w: float, h: float, lit: bool, curtain: Color) -> void:
	var dressed: StandardMaterial3D = mat(Color(0.58, 0.55, 0.50), 0.75, 0.0, tex_speckle(64, Color(0.62, 0.58, 0.52), 0.10, 11), Vector3(1, 1, 1))
	var reveal: StandardMaterial3D = mat(Color(0.30, 0.20, 0.16), 0.9)
	var sash: StandardMaterial3D = mat(Color(0.86, 0.84, 0.78), 0.45)
	var depth: float = 20.0
	var z: float = c.z
	# the reveal: the opening's sides, head and floor, set back into the wall
	for e in [-1.0, 1.0]:
		box(Vector3(3.0, h, depth), reveal, Vector3(c.x + e * (w * 0.5 + 1.5), c.y, z - depth * 0.5 + 1.0))
	box(Vector3(w + 6.0, 3.0, depth), reveal, Vector3(c.x, c.y + h * 0.5 + 1.5, z - depth * 0.5 + 1.0))
	# the room behind (or the dark)
	var back_z: float = z - depth - 40.0
	if lit:
		var wall_sh: ShaderMaterial = ShaderMaterial.new()
		var sh: Shader = Shader.new()
		sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 hot = vec3(1.0, 0.82, 0.52);
uniform vec3 cool = vec3(0.55, 0.30, 0.14);
void fragment() {
	vec2 q = UV - vec2(0.62, 0.30);
	float k = exp(-dot(q, q) * 4.0);
	ALBEDO = mix(cool, hot, k);
}"""
		wall_sh.shader = sh
		box(Vector3(w + 30.0, h + 30.0, 2.0), wall_sh, Vector3(c.x, c.y, back_z))
		box(Vector3(w + 30.0, 2.0, 44.0), mat(Color(0.62, 0.42, 0.24), 0.8), Vector3(c.x, c.y + h * 0.5 + 6.0, back_z + 22.0))
		# a picture frame on the back wall, a lampshade glowing at the side
		box(Vector3(22.0, 16.0, 1.5), mat(Color(0.30, 0.18, 0.08), 0.5), Vector3(c.x - w * 0.18, c.y + h * 0.12, back_z + 1.5))
		box(Vector3(17.0, 11.0, 1.0), mat(Color(0.40, 0.48, 0.42), 0.6), Vector3(c.x - w * 0.18, c.y + h * 0.12, back_z + 2.4))
		cyl(7.0, 11.0, 12.0, glow(Color(1.0, 0.86, 0.58)), Vector3(c.x + w * 0.22, c.y - h * 0.18, back_z + 14.0), Vector3.ZERO, null, 20)
		# THE CURTAINS: pleats (half-round folds side by side), drawn back to each side, the light through them
		var cloth: StandardMaterial3D = mat(curtain, 0.85)
		cloth.emission_enabled = true
		cloth.emission = curtain.lightened(0.25)
		cloth.emission_energy_multiplier = 0.55
		for e2 in [-1.0, 1.0]:
			var pleats: int = 5
			var span: float = w * 0.26
			for k in pleats:
				var px: float = c.x + e2 * (w * 0.5 - span * (float(k) + 0.5) / float(pleats))
				var pl: MeshInstance3D = cyl(span / float(pleats) * 0.62, span / float(pleats) * 0.50, h - 6.0, cloth, Vector3(px, c.y - 2.0, z - depth + 4.0), Vector3.ZERO, null, 10)
				pl.scale = Vector3(1.0, 1.0, 0.55)
		# the pelmet over them
		box(Vector3(w + 2.0, 9.0, 6.0), mat(curtain.darkened(0.3), 0.7), Vector3(c.x, c.y + h * 0.5 - 5.0, z - depth + 6.0))
		light(Vector3(c.x, c.y, z + 14.0), Color(1.0, 0.76, 0.46), 0.7, 130.0)
	else:
		box(Vector3(w + 30.0, h + 30.0, 2.0), mat(Color(0.04, 0.04, 0.06), 1.0), Vector3(c.x, c.y, back_z))
	# the glass: a faint sheen of the sky on it
	var glass: StandardMaterial3D = mat(Color(0.45, 0.52, 0.68, 0.10 if lit else 0.30), 0.06, 0.5)
	box(Vector3(w, h, 0.6), glass, Vector3(c.x, c.y, z - depth + 12.0))
	# the sash: a frame and glazing bars (two by two), painted
	var fz: float = z - depth + 13.0
	for e3 in [-1.0, 1.0]:
		box(Vector3(5.0, h, 4.0), sash, Vector3(c.x + e3 * (w * 0.5 - 2.5), c.y, fz))
		box(Vector3(w, 5.0, 4.0), sash, Vector3(c.x, c.y + e3 * (h * 0.5 - 2.5), fz))
	box(Vector3(3.0, h, 3.0), sash, Vector3(c.x, c.y, fz + 0.5))
	box(Vector3(w, 6.0, 4.0), sash, Vector3(c.x, c.y, fz + 0.5))
	# the stone sill, lintel with a keystone
	box(Vector3(w + 22.0, 7.0, 16.0), dressed, Vector3(c.x, c.y - h * 0.5 - 4.0, z + 6.0))
	box(Vector3(w + 18.0, 10.0, 6.0), dressed, Vector3(c.x, c.y + h * 0.5 + 6.0, z + 3.0))
	box(Vector3(12.0, 14.0, 8.0), dressed, Vector3(c.x, c.y + h * 0.5 + 7.0, z + 4.0))

# --- the street, live ------------------------------------------------------------------------------------------------

func _tick(delta: float) -> void:
	super._tick(delta)
	if bake_mode or _bolt == null:
		return
	var g: Dictionary = _geom()
	var view: Rect2 = g["view"]
	var fl: float = _flash()
	if _glass0 == null and _top != null:
		_glass0 = DrawnOnce.make(func(d: Control) -> void: _glass(d, 0.0))
		_glass1 = DrawnOnce.make(func(d: Control) -> void: _glass(d, 1.0))
		_rain = MultiMeshInstance2D.new()
		var rm: ShaderMaterial = ShaderMaterial.new()
		var rsh: Shader = Shader.new()
		rsh.code = RAIN
		rm.shader = rsh
		_rain.material = rm
		_top.add_child(_rain)
		_runners = MultiMeshInstance2D.new()
		var bm: ShaderMaterial = ShaderMaterial.new()
		var bsh: Shader = Shader.new()
		bsh.code = BEADS
		bm.shader = bsh
		_runners.material = bm
		_top.add_child(_runners)
		_top.add_child(_glass0)
		_top.add_child(_glass1)
	if _glass0 != null:
		if view != _glass_for:
			_glass_for = view
			_glass0.queue_redraw()
			_glass1.queue_redraw()
			_build_rain(view)
			_build_runners(view)
		var rmat: ShaderMaterial = _rain.material
		rmat.set_shader_parameter("t", t)
		rmat.set_shader_parameter("fl", fl)
		_place_runners(view, fl)
		_glass1.visible = fl > 0.002
		_glass1.modulate = Color(fl, fl, fl, fl)        # (premultiplied: all four)
	for k in _walkers.size():
		var a: Node3D = _walkers[k]
		var lane: int = k % 2
		var d: float = 1.0 if lane == 0 else -1.0
		# an easy pace, a little faster and slower by turns, the same for all of a lane
		var walked: float = PACE * (t + 0.14 * sin(t * TAU / FLASH_EVERY + float(lane))) + float(START[lane]) + SPAN * 0.5 * float(floori(k * 0.5))
		a.position = Vector3((fmod(walked, SPAN) - SPAN * 0.5) * d, PAVED, float(LANES[lane]))
		a.call("walk", walked / a.scale.x, d, 0.035 * sin(t * 0.7 + float(k) * 1.9))
		var from_lamp: Vector2 = Vector2(a.position.x - LAMP.x, a.position.z - LAMP.z)
		var shade: MeshInstance3D = _shades[k]
		shade.position = a.position + Vector3(0.0, 0.4, 0.0)
		shade.rotation.y = -from_lamp.angle()
	_bolt.light_energy = 0.42 + 2.2 * fl
	if _street_mat == null and _bg_layer != null:
		_street_mat = ShaderMaterial.new()
		_street_mat.shader = Shader.new()
		_street_mat.shader.code = STREET_LIT
		_bg_layer.material = _street_mat
	if _street_mat != null:
		_street_mat.set_shader_parameter("fl", fl)
	# the lookout: seen ONLY in the flash (between flashes, faint, a phantom umbrella)
	_lookout.call("show_by", clampf(fl * 1.6, 0.0, 1.0))

# the lamp and the sign mirrored in the wet road, broken by the rain; and the rain falling outside
func _paint(_full: Vector2, _bottom: float) -> void:
	if bake_mode:
		return
	cv.draw_rect(Rect2(Vector2.ZERO, _full), Color(0.03, 0.03, 0.05))

func _street_fx(_view: Rect2, _fl: float) -> void:
	if _cam3 == null:
		return
	var breathe: float = 0.85 + 0.15 * sin(t * 0.9)
	for k in 7:
		var z: float = CURB_Z + 20.0 + float(k) * 26.0
		var wob: float = sin(t * 3.0 + float(k) * 1.7) * 4.0
		var lp: Vector2 = screen_of(Vector3(LAMP.x, 0.0, z)) + Vector2(wob, 0.0)
		ellipse(lp, 12.0, 3.0, Color(1.0, 0.85, 0.55, 0.16 - 0.018 * float(k)))
		var sp: Vector2 = screen_of(Vector3(SIGN.x, 0.0, z + 8.0)) - Vector2(wob, 0.0)
		ellipse(sp, 30.0, 2.5, Color(1.0, 0.30, 0.45, (0.12 - 0.014 * float(k)) * breathe))
	# (THE RAIN OUTSIDE: _rain, over this; _build_rain)

func _paint_top(_full: Vector2, _bottom: float) -> void:
	var g: Dictionary = _geom()
	var view: Rect2 = g["view"]
	var fl: float = _flash()
	_street_fx(view, fl)
	if _runners == null:
		_beads(view, fl, true)      # (until the layers are made: the beads that run; then _runners draws them)

# THE RAIN OUTSIDE, falling past between the window and the street: fine streaks, the near ones longer, faster and
# fainter (out of focus), under the beads on the glass and the frame -- 90 of them, each a quad the RAIN shader moves
func _build_rain(view: Rect2) -> void:
	var q: QuadMesh = QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = 90
	for k2 in 90:
		var near: float = h01(k2 * 3 + 2)
		mm.set_instance_transform_2d(k2, Transform2D.IDENTITY)
		mm.set_instance_custom_data(k2, Color(view.position.x + h01(k2 * 3) * view.size.x, h01(k2 * 3 + 1) * view.size.y, 380.0 + 420.0 * near, near))
	mm.custom_aabb = AABB(Vector3(view.position.x - 40.0, view.position.y - 40.0, -1.0), Vector3(view.size.x + 80.0, view.size.y + 80.0, 2.0))
	_rain.multimesh = mm
	var rmat: ShaderMaterial = _rain.material
	rmat.set_shader_parameter("view_y", view.position.y)
	rmat.set_shader_parameter("view_h", view.size.y)

# the still part of the glass at a flash `fl`: the beads that do not run, the flash's whitening of the street, the room
# and the window frame, and the name -- drawn once for the dark and once for the flash (_glass0, _glass1)
func _glass(d: Control, fl: float) -> void:
	if bake_mode:
		return
	cv = d
	var g: Dictionary = _geom()
	var view: Rect2 = g["view"]
	var full: Vector2 = g["full"]
	_beads(view, fl, false)
	# the flash on the wet glass itself, faint (the street is lit by STREET_LIT)
	if fl > 0.02:
		cv.draw_rect(view, Color(0.80, 0.86, 1.0, 0.07 * fl))
	_frame_fx(full, view, fl)
	title("Pinpoint", "Catch the courier and the lookout in a flash of lightning", Color(0.86, 0.92, 1.0),
		Color(0.02, 0.03, 0.06), Color(0.5, 0.6, 1.0, 0.15))

# RAIN ON THE GLASS (2026-11-18; the author: the drops "keep falling inside our apartment" -- they fell down the view
# like snow): BEADS clinging to the pane, each a little lens -- darker rim at its foot, a bright point of light at
# its top -- most of them still; now and then one grows too heavy and RUNS, in short jerks, leaving a wet trail.
# `running`: only the ones that run (live), or only the still ones (drawn once)
func _build_runners(view: Rect2) -> void:
	_run_idx.clear()
	for i in _drops.size():
		if float(_drops[i][2]) > 4.9:
			_run_idx.append(i)
	var q: QuadMesh = QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = _run_idx.size()
	for k in _run_idx.size():
		mm.set_instance_transform_2d(k, Transform2D.IDENTITY)
	mm.custom_aabb = AABB(Vector3(view.position.x - 40.0, view.position.y - 40.0, -1.0), Vector3(view.size.x + 80.0, view.size.y + 80.0, 2.0))
	_runners.multimesh = mm
	var bm: ShaderMaterial = _runners.material
	# a screen pixel in units, for the edges (the canvas is 680 wide)
	var w_px: float = float(get_window().size.x) if get_window() != null else 680.0
	bm.set_shader_parameter("px", clampf(get_viewport().get_visible_rect().size.x / maxf(1.0, w_px), 0.2, 1.0))

# each running bead's place this frame (as _beads works it out)
func _place_runners(view: Rect2, fl: float) -> void:
	var mm: MultiMesh = _runners.multimesh
	if mm == null:
		return
	for k in _run_idx.size():
		var d: Array = _drops[_run_idx[k]]
		var r: float = 1.4 + float(d[3]) * 26.0
		var x: float = view.position.x + float(d[0]) * view.size.x
		var y0: float = view.position.y + float(d[1]) * view.size.y
		var cyc: float = 9.0 + float(d[2]) * 2.0
		var u: float = fmod(t + float(d[0]) * 30.0, cyc) / cyc
		var dist: float = 0.0
		for j in 6:
			dist += smoothstep(float(j) / 6.0, float(j) / 6.0 + 0.05, u) * (18.0 + 10.0 * h01(int(d[2] * 100.0) + j))
		var y: float = y0 + dist
		mm.set_instance_custom_data(k, Color(x, y0, r if y <= view.end.y - r else 0.0, dist))
	var bm: ShaderMaterial = _runners.material
	bm.set_shader_parameter("fl", fl)

func _beads(view: Rect2, fl: float, running: bool) -> void:
	for d in _drops:
		var r: float = 1.4 + float(d[3]) * 26.0
		var x: float = view.position.x + float(d[0]) * view.size.x
		var y0: float = view.position.y + float(d[1]) * view.size.y
		var y: float = y0
		var runs: bool = float(d[2]) > 4.9
		if runs != running:
			continue
		if runs:
			var cyc: float = 9.0 + float(d[2]) * 2.0
			var u: float = fmod(t + float(d[0]) * 30.0, cyc) / cyc
			var dist: float = 0.0
			for j in 6:
				dist += smoothstep(float(j) / 6.0, float(j) / 6.0 + 0.05, u) * (18.0 + 10.0 * h01(int(d[2] * 100.0) + j))
			y = y0 + dist
			if y > view.end.y - r:
				continue
			cv.draw_line(Vector2(x, y0), Vector2(x + sin(y * 0.05) * 1.5, y - r), Color(0.75, 0.82, 0.95, 0.07 + 0.15 * fl), r * 0.7)
		cv.draw_circle(Vector2(x, y), r, Color(0.20, 0.24, 0.32, 0.18))
		cv.draw_circle(Vector2(x, y - r * 0.15), r * 0.82, Color(0.62, 0.70, 0.86, 0.14 + 0.25 * fl))
		cv.draw_arc(Vector2(x, y), r * 0.92, PI * 0.15, PI * 0.85, 8, Color(0.02, 0.02, 0.04, 0.35), maxf(0.8, r * 0.25), true)
		cv.draw_circle(Vector2(x - r * 0.3, y - r * 0.35), maxf(0.6, r * 0.22), Color(1, 1, 1, 0.55 + 0.4 * fl))

# THE ROOM AND THE WINDOW FRAME, in the dark (they were flat black bands): the wall's plaster round the opening, the
# opening's REVEAL showing the wall's thickness (its faces lit faintly by the street, brighter in the flash), and the
# (THE LIGHTNING IS OUTSIDE: the author, 2026-12-27, saw it light our room as much as the street. The wall and the wood's faces look into the room, away
# from it, and hardly change; only what the light falls on through the glass does: the sill most, the sides less, the top least, all fading into the room.)
# frame and its cross bars of old painted wood -- grain, a bevel catching the light on the upper and outer edges, a
# shadow under -- and at the foot a deep SILL coming toward us
func _wood(r: Rect2, vertical: bool, fl: float, seed_i: int) -> void:
	# OLD CREAM PAINT on the wood, dimmed by the night (dark, it read as the same thing as the dark lamp post -- the author)
	var base: Color = Color(0.50, 0.47, 0.41).lerp(Color(0.80, 0.82, 0.90), 0.05 * fl)
	cv.draw_rect(r, base)
	var n: int = int((r.size.x if vertical else r.size.y) / 2.5)
	for k in n:
		var f: float = (float(k) + 0.5) / float(n)
		var c: Color = base.lerp(Color(0.0, 0.0, 0.0), 0.12 * h01(seed_i * 37 + k)).lerp(Color(0.36, 0.28, 0.20), (0.30 if h01(seed_i * 41 + k * 3) > 0.93 else 0.0))
		if vertical:
			var x: float = r.position.x + f * r.size.x
			cv.draw_line(Vector2(x + sin(float(k)) * 0.6, r.position.y), Vector2(x, r.end.y), c, 1.0)
		else:
			var y: float = r.position.y + f * r.size.y
			cv.draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y + sin(float(k)) * 0.6), c, 1.0)
	# the bevels
	var hi: Color = Color(0.72, 0.68, 0.60, 0.65).lerp(Color(0.95, 0.97, 1.0, 0.85), 0.35 * fl)
	var lo: Color = Color(0.0, 0.0, 0.0, 0.55)
	cv.draw_line(r.position, Vector2(r.end.x, r.position.y), hi, 1.5)
	cv.draw_line(r.position, Vector2(r.position.x, r.end.y), hi.darkened(0.2), 1.5)
	cv.draw_line(Vector2(r.position.x, r.end.y), r.end, lo, 2.0)
	cv.draw_line(Vector2(r.end.x, r.position.y), r.end, lo, 2.0)

# one side of the opening: its two corners at the glass in `near`, its two at the room in `far`
func _reveal(corners: Array, near: Color, far: Color) -> void:
	cv.draw_polygon(PackedVector2Array(corners), PackedColorArray([near, near, far, far]))

# (held here: a picture drawn once into a layer must live as long as the layer)
func _picture(called: String) -> Texture2D:
	if not _pictures.has(called):
		_pictures[called] = load("res://didi/art/%s.webp" % called)
	return _pictures[called]

func _frame_fx(full: Vector2, view: Rect2, fl: float) -> void:
	var plaster: Color = Color(0.045, 0.042, 0.050).lerp(Color(0.30, 0.32, 0.40), 0.03 * fl)
	var fw: float = 16.0
	var outer: Rect2 = view.abs().grow(fw)        # (abs: on the first frames, before the layout settles, it can be negative)
	var rv: float = 22.0
	var opening: Rect2 = outer.grow(rv)
	# THE WALL OF OUR ROOM (2026-12-28, a ray-marched picture, devtools/make_card_walls.py; it was plain near-black): dark figured paper,
	# the window's painted casing, its sill, boards below, all in the low light of a lamp somewhere behind us. The flash barely reaches it
	var room: Texture2D = _picture("room_%s" % ("m" if mobile else "d"))
	var tall: float = full.x * float(room.get_height()) / float(room.get_width())
	var tone: Color = Color(1.0, 1.0, 1.0).lerp(Color(1.18, 1.22, 1.34), fl * 0.5)
	# (the picture's own window is where this layout's is; should another layout differ, the parts over and under it slide to fit)
	var had: Vector2 = Vector2(230.0, 880.0) if mobile else Vector2(150.0, 537.0)
	var k: float = float(room.get_width()) / full.x
	cv.draw_rect(Rect2(0.0, opening.end.y, full.x, full.y - opening.end.y), plaster)
	for part in [[0.0, had.x, opening.position.y - had.x, 0.0, full.x], [had.y, tall, opening.end.y - had.y, 0.0, full.x], [had.x, had.y, -1.0, 0.0, opening.position.x], [had.x, had.y, -1.0, opening.end.x, full.x]]:
		var y0: float = part[0]
		var y1: float = part[1]
		var x0: float = part[3]
		var wide: float = float(part[4]) - x0
		var to: Rect2 = Rect2(x0, y0 + float(part[2]), wide, y1 - y0)
		if float(part[2]) == -1.0:
			to = Rect2(x0, opening.position.y, wide, opening.size.y)
		cv.draw_texture_rect_region(room, to, Rect2(x0 * k, y0 * k, wide * k, (y1 - y0) * k), tone)
	# THE REVEAL: four trapezoids from the wall's face in to the frame, the upper and the sides lit by the street
	var night: Color = Color(0.10, 0.10, 0.13)
	var bolt: Color = Color(0.55, 0.60, 0.75)
	var o: Rect2 = opening
	var i: Rect2 = outer
	_reveal([i.position, Vector2(i.end.x, i.position.y), Vector2(o.end.x, o.position.y), o.position], night.lerp(bolt, 0.22 * fl).darkened(0.45), night.lerp(bolt, 0.03 * fl).darkened(0.45))
	_reveal([i.position, Vector2(i.position.x, i.end.y), Vector2(o.position.x, o.end.y), o.position], night.lerp(bolt, 0.55 * fl).darkened(0.25), night.lerp(bolt, 0.07 * fl).darkened(0.25))
	_reveal([Vector2(i.end.x, i.position.y), i.end, o.end, Vector2(o.end.x, o.position.y)], night.lerp(bolt, 0.55 * fl).darkened(0.30), night.lerp(bolt, 0.07 * fl).darkened(0.30))
	# the sill: the reveal's floor, deep, catching the most light, a lip at its front
	var sill: Color = Color(0.16, 0.12, 0.10)
	var sill_lit: Color = Color(0.62, 0.66, 0.80)
	_reveal([Vector2(i.position.x, i.end.y), i.end, Vector2(o.end.x + 10.0, o.end.y + 8.0), Vector2(o.position.x - 10.0, o.end.y + 8.0)],
		sill.lerp(sill_lit, 0.70 * fl).lightened(0.15), sill.lerp(sill_lit, 0.16 * fl).darkened(0.2))
	cv.draw_rect(Rect2(o.position.x - 10.0, o.end.y + 8.0, o.size.x + 20.0, 7.0), sill.lerp(sill_lit, 0.05 * fl).darkened(0.45))
	# the frame round the glass, and the cross bars, wooden
	_wood(Rect2(i.position.x, i.position.y, i.size.x, fw), false, fl, 1)
	_wood(Rect2(i.position.x, view.end.y, i.size.x, fw), false, fl, 2)
	_wood(Rect2(i.position.x, view.position.y, fw, view.size.y), true, fl, 3)
	_wood(Rect2(view.end.x, view.position.y, fw, view.size.y), true, fl, 4)
	_wood(Rect2(view.position.x, view.position.y + view.size.y * 0.42 - 5.0, view.size.x, 11.0), false, fl, 5)
	_wood(Rect2(view.get_center().x - 5.5, view.position.y, 11.0, view.size.y), true, fl, 6)
	# a soft shadow the bars cast on the glass's lower edge (inside), and a faint sheen across the panes
	cv.draw_colored_polygon(PackedVector2Array([view.position + Vector2(view.size.x * 0.55, 0.0), view.position + Vector2(view.size.x * 0.75, 0.0), view.position + Vector2(view.size.x * 0.35, view.size.y), view.position + Vector2(view.size.x * 0.15, view.size.y)]), Color(0.75, 0.82, 1.0, 0.025))
	# on the sill, before the window: what one who watches a street has by them
	var stand: float = o.end.y + 7.0
	for thing in [["sill_mug", 118.0, 80.0], ["sill_glasses", full.x - 142.0, 92.0]]:
		var pic_of: Texture2D = _picture(String(thing[0]))
		var size_of: Vector2 = Vector2(float(thing[2]) * float(pic_of.get_width()) / float(pic_of.get_height()), float(thing[2])) * (1.0 if mobile else 0.8)
		var where_at: Vector2 = Vector2(float(thing[1]) - size_of.x * 0.5, stand - size_of.y)
		for s_k in 6:
			cv.draw_set_transform(Vector2(float(thing[1]) - 6.0, stand - 3.0), 0.0, Vector2(1.0, 0.16))
			cv.draw_circle(Vector2.ZERO, size_of.x * (0.40 + 0.05 * float(s_k)), Color(0.0, 0.0, 0.0, 0.11))
		cv.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		cv.draw_texture_rect(pic_of, Rect2(where_at, size_of), false, Color(0.86, 0.86, 0.90).lerp(Color(1.0, 1.02, 1.1), fl * 0.6))
