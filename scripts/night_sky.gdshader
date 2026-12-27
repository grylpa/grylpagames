// The list's stars (scripts/night_sky.gd), every one a small square of the same mesh: where it is, how it twinkles and its color are worked out
// here, so a whole sky moves as one draw and only the pixels under a star cost anything. They pass at three depths and three speeds; the last
// square is the shooting star.
// A star's place is VERTEX, its corner UV (-1..1), and COLOR says the rest: r its size, g its brightness, b its own number, a its depth.
shader_type canvas_item;
render_mode blend_add;

uniform vec2 px_size = vec2(680.0, 788.0);
uniform vec2 box[3];                                  // the field a depth's stars go round in: a little larger than the screen
uniform vec3 warm = vec3(0.976, 0.792, 0.353);        // the app's gold

varying vec3 v_col;
varying vec2 v_at;                                    // a star: 0 at its center, 1 at its edge; the shooting star: along and across its way
varying float v_shoot;

const float MARGIN = 10.0;
const vec2 DIR = vec2(0.94386, -0.33035);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	vec2 corner = UV;
	int depth = int(COLOR.a * 3.0 + 0.5);
	vec2 at;
	if (depth < 3) {
		v_shoot = 0.0;
		float speed = depth == 0 ? 3.0 : (depth == 1 ? 8.0 : 16.0);
		at = mod(VERTEX - DIR * TIME * speed + MARGIN, box[depth]) - MARGIN;
		v_col = depth == 0 ? vec3(0.70, 0.75, 0.95) * 0.45 : (depth == 1 ? vec3(0.85, 0.88, 1.0) * 0.75 : mix(vec3(1.0), warm, 0.35));
		v_col *= COLOR.g * (0.65 + 0.35 * sin(TIME * (1.0 + COLOR.b * 3.0) + COLOR.b * 50.0));
		v_at = corner;
		VERTEX = at + corner * COLOR.r * 3.0 * 2.6;
	} else {
		// one in a slot of 7 seconds, in some slots only, for under a second
		v_shoot = 1.0;
		float slot = floor(TIME / 7.0);
		float ts = fract(TIME / 7.0) * 7.0;
		float life = hash(vec2(slot, 3.0)) < 0.7 ? smoothstep(0.0, 0.15, ts) * (1.0 - smoothstep(0.6, 0.9, ts)) : 0.0;
		vec2 way = normalize(vec2(1.0, 0.45));
		at = vec2(0.1 + 0.6 * hash(vec2(slot, 1.0)), 0.05 + 0.35 * hash(vec2(slot, 2.0))) * px_size + way * px_size.x * 0.55 * ts;
		v_at = vec2(corner.x > 0.0 ? 2.5 : -140.0, corner.y * 4.0);
		VERTEX = life > 0.0 ? at + way * v_at.x + vec2(-way.y, way.x) * v_at.y : vec2(-100.0);
		v_col = vec3(1.0, 0.95, 0.85) * life * 0.9;
	}
	// (the sky is darker toward its edges, its stars with it)
	v_col *= 1.0 - 0.35 * smoothstep(0.30, 0.80, length((at / px_size - 0.5) * vec2(1.1, 0.9)));
}

void fragment() {
	float light = v_shoot > 0.5
		? smoothstep(-140.0, 0.0, v_at.x) * step(v_at.x, 1.5) * exp(-v_at.y * v_at.y / 1.6)
		: exp(-9.0 * dot(v_at, v_at));
	COLOR = vec4(v_col * light, 1.0);
}
