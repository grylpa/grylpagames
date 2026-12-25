shader_type canvas_item;
// THE SEA BREAKING ROUND A ROCK (2026-12-24; it was hundreds of small discs worked out every frame): a strip laid once round the outline,
// UV = (how far along it, how far out from it) in the board's units, red = the rock's own number. Two washes run out one after the
// other, broken into patches, each fading as it goes.
uniform float t = 0.0;
varying vec2 q;
varying float own;

float h1(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1.0, 0.0)), f.x), mix(h1(i + vec2(0.0, 1.0)), h1(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	q = UV;
	own = COLOR.r;
}

void fragment() {
	float lace = vn(q * vec2(0.55, 0.75) + own * 40.0 + vec2(0.0, -t * 0.7)) * 0.6 + vn(q * vec2(1.25, 1.6) + own * 90.0) * 0.4;
	float a = smoothstep(2.6, 0.0, abs(q.y - 1.0)) * smoothstep(0.30, 0.62, lace) * 0.38;             // what always clings to the stone
	for (int w = 0; w < 2; w++) {
		float cyc = fract(t * 0.45 + own + float(w) * 0.5);
		float at = 2.0 + 9.5 * cyc + 1.8 * (vn(vec2(q.x * 0.16 + own * 20.0, float(w) * 7.0)) - 0.5) * 2.0;
		float d = q.y - at;
		float line_ = smoothstep(1.7, 0.0, d) * smoothstep(-5.5, 0.0, d);
		float patchy = smoothstep(0.40, 0.68, vn(vec2(q.x * 0.10 + own * 30.0, floor(t * 0.45 + own + float(w) * 0.5) * 3.7 + float(w) * 9.0)));
		a += line_ * patchy * smoothstep(0.30, 0.60, lace) * (1.0 - cyc) * (1.0 - cyc) * 1.1;
	}
	COLOR = vec4(0.88, 0.94, 1.0, min(a, 0.85));
}
