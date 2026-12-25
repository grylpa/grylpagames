shader_type canvas_item;

// The night sea. Lit only by the game's two lights (the beam and the boat's lamp), so the dark hides
// it exactly as it hides the rocks. What the light finds is WATER: the slopes come from a patch of real
// wind sea (art/waves.png, worked out from its spectrum by devtools/make_lighthouse_things.py; it tiles),
// read at three sizes that drift with the wind at their own speeds (longer waves run faster), so no two
// moments and no two places look the same. A dozen noise sums a pixel did this before: three reads are
// both the better sea and the cheaper one.
//
// `t` is the game's own clock (seconds), not TIME: the sea stands still while the game is paused or a
// tutorial caption is up, like everything else in it.

uniform float t = 0.0;
uniform float k = 1.0;                       // sea width / 680: wave sizes follow the sea
uniform sampler2D waves : filter_linear_mipmap, repeat_enable;
uniform vec3 deep : source_color = vec3(0.045, 0.165, 0.290);
uniform vec3 shallow : source_color = vec3(0.150, 0.400, 0.520);

varying vec2 world;
varying float rough;

void vertex() {
	world = VERTEX;
}

void fragment() {
	vec2 q = world / k;
	vec4 a = texture(waves, q / 640.0 - vec2(t * 0.050, t * 0.004));
	vec4 b = texture(waves, mat2(vec2(0.93, 0.37), vec2(-0.37, 0.93)) * q / 300.0 - vec2(t * 0.082, -t * 0.012));
	vec4 c = texture(waves, mat2(vec2(0.95, -0.31), vec2(0.31, 0.95)) * q / 150.0 - vec2(t * 0.120, t * 0.020));
	vec2 s = (a.xy - 0.5) * 1.5 + (b.xy - 0.5) * 1.35 + (c.xy - 0.5) * 0.95;
	NORMAL = normalize(vec3(-s * 0.95, 1.0));
	NORMAL_MAP_DEPTH = 1.0;
	float h = (a.z - 0.5) * 1.1 + (b.z - 0.5) * 0.7 + (c.z - 0.5) * 0.3;
	vec3 col = mix(deep, shallow, clamp(0.34 + 0.95 * h, 0.0, 1.0));
	float foam = smoothstep(0.55, 1.15, a.w * 0.75 + b.w * 0.55 + c.w * 0.25 + h * 0.35);
	COLOR = vec4(mix(col, vec3(0.80, 0.90, 0.95), foam * 0.40), 1.0);
}

void light() {
	vec3 to_light = normalize(LIGHT_POSITION - LIGHT_VERTEX);
	float diff = 0.42 + 0.95 * max(dot(NORMAL, to_light), 0.0);
	vec3 half_v = normalize(to_light + vec3(0.0, 0.0, 1.0));
	float d = max(dot(NORMAL, half_v), 0.0);
	float spec = pow(d, 40.0) * 0.30 + pow(d, 300.0) * 0.85;
	vec3 lc = LIGHT_COLOR.rgb * LIGHT_ENERGY;
	LIGHT = vec4(COLOR.rgb * lc * diff + lc * spec, LIGHT_COLOR.a);
}
