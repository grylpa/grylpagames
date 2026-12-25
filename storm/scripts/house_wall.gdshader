shader_type canvas_item;
// THE TOPS OF THE HOUSE'S WALLS (2026-12-24): plaster with worn, rounded edges, lit from the upper left like everything in the house.
// UV.y runs across the wall (0 its room side, 1 outside), red and green say which way "outside" is; its ends are cut on the
// slant (level.gd), so two walls meet in a mitered corner.
varying vec2 world;
varying vec4 way;

float h1(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1.0, 0.0)), f.x), mix(h1(i + vec2(0.0, 1.0)), h1(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world = VERTEX;
	way = COLOR;
}

void fragment() {
	vec2 out_ = way.rg * 2.0 - 1.0;
	float v = UV.y;
	float s = smoothstep(0.66, 1.0, v) - smoothstep(0.34, 0.0, v);
	vec2 rough = vec2(vn(world / 2.6), vn(world / 2.6 + 50.0)) - 0.5;
	vec3 n = normalize(vec3(out_ * s * 0.95 + rough * 0.22, 1.0));
	float lit = 0.36 + 0.64 * max(dot(n, vec3(-0.4208, -0.6211, 0.6612)), 0.0) / 0.6612;
	vec3 c = vec3(0.86, 0.84, 0.79) * (0.93 + 0.10 * vn(world / 14.0)) * lit;
	c *= mix(0.45, 1.0, smoothstep(0.0, 0.10, v) * smoothstep(1.0, 0.90, v));
	COLOR = vec4(c, 1.0);
}
