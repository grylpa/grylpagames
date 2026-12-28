shader_type canvas_item;
render_mode unshaded, blend_disabled;
// MIND PALACE'S POSTER, THE SKY'S CLOUDS (menu_world.gd): the night's deep blue, two slow nebulas and a drift of mist. All of it is soft (its finest grain is 16
// units), so it is worked out on a small canvas, a pixel for every three units, and laid under the stars (poster_sky.gdshader): at every pixel of a phone it took
// 12 ms of each frame. The canvas holds SQUARE ROOTS of light, or eight bits of so dark a sky would show in bands.
uniform vec2 full = vec2(680.0, 1200.0);

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.03 + 17.1;
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 world = UV * full;
	float t = TIME;
	vec3 col = vec3(0.030, 0.034, 0.075);
	float n1 = fbm(world / 300.0 + vec2(t * 0.006, 0.0));
	float n2 = fbm(world / 220.0 + vec2(5.2, t * 0.004));
	col += vec3(0.13, 0.06, 0.18) * smoothstep(0.45, 0.80, n1);
	col += vec3(0.03, 0.10, 0.13) * smoothstep(0.50, 0.82, n2);
	float m = fbm(world / 130.0 + vec2(t * 0.020, t * 0.007));
	col += vec3(0.09, 0.10, 0.15) * smoothstep(0.55, 0.85, m) * 0.6;
	COLOR = vec4(sqrt(col), 1.0);
}
