shader_type canvas_item;
// THE SHOP'S COUNTER (2026-12-24; it was a green cloth): the poster's own polished wood seen from above -- four long boards of
// walnut, each its own grain and tone, fine joints, pores, a knot here and there, old scratches under the varnish, the shop
// lamp's warm pool upon it. Drawn once (StillGround).
uniform vec2 size = vec2(680.0, 788.0);
varying vec2 p;

float h1(vec2 q) { q = fract(q * vec2(123.34, 456.21)); q += dot(q, q + 45.32); return fract(q.x * q.y); }
float vn(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1.0, 0.0)), f.x), mix(h1(i + vec2(0.0, 1.0)), h1(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 q) { return 0.52 * vn(q) + 0.27 * vn(q * 2.1 + 7.0) + 0.14 * vn(q * 4.3 + 3.0) + 0.07 * vn(q * 8.9); }

void vertex() { p = VERTEX; }

void fragment() {
	float wide = size.y / max(3.0, floor(size.y / 190.0));
	float b = floor(p.y / wide);
	float in_b = p.y - b * wide;
	vec2 q = vec2(p.x + 700.0 * h1(vec2(b, 1.0)), in_b + 40.0 * h1(vec2(b, 2.0)));
	// the grain runs along the board, bending round a knot
	vec2 k = q - vec2(260.0 + 620.0 * h1(vec2(b, 3.0)), wide * (0.25 + 0.5 * h1(vec2(b, 4.0))) + 40.0 * h1(vec2(b, 2.0)));
	float kd = length(k * vec2(0.42, 1.0));
	float bend = 26.0 * exp(-kd / 24.0);
	float y = q.y + sign(k.y) * bend + 16.0 * (fbm(vec2(q.x * 0.0042, q.y * 0.012 + b * 9.0)) - 0.5);
	float rings = 0.5 + 0.5 * sin(y * 0.44 + 5.0 * fbm(vec2(q.x * 0.003, y * 0.03)));
	float fine = fbm(vec2(q.x * 0.018, y * 0.95));
	float pores = smoothstep(0.70, 0.86, vn(vec2(q.x * 0.055, y * 1.55))) * 0.6;
	float fig = fbm(vec2(q.x * 0.030, y * 0.018) + 30.0);                                      // a silky figure across the grain
	float t = clamp(0.24 + 0.34 * rings * (0.5 + 0.5 * fig) + 0.42 * (fine - 0.35) + 0.22 * (h1(vec2(b, 6.0)) - 0.5), 0.0, 1.0);
	vec3 c = mix(vec3(0.150, 0.068, 0.032), vec3(0.455, 0.245, 0.118), t);
	c *= 1.0 - 0.42 * pores;
	c = mix(c, vec3(0.085, 0.040, 0.022), smoothstep(15.0, 3.0, kd) * 0.75);
	c *= 0.90 + 0.22 * fig;
	// joints between the boards: a dark line, a lit edge under it
	float j = min(in_b, wide - in_b);
	c *= mix(0.30, 1.0, smoothstep(0.3, 1.9, j));
	c += vec3(0.16, 0.10, 0.06) * smoothstep(1.2, 0.0, abs(in_b - 2.6)) * step(0.5, b);
	// scratches in the varnish, paler, short
	float scr = 0.0;
	for (int i = 0; i < 16; i++) {
		float n = float(i);
		vec2 o = vec2(h1(vec2(n, 21.0)), h1(vec2(n, 22.0))) * size;
		float an = (h1(vec2(n, 23.0)) - 0.5) * 2.4;
		vec2 d = vec2(cos(an), sin(an));
		float al = dot(p - o, d);
		float ln = 14.0 + 38.0 * h1(vec2(n, 24.0));
		scr = max(scr, smoothstep(0.9, 0.1, abs(dot(p - o, vec2(-d.y, d.x)) + 3.0 * sin(al / 25.0 + n))) * smoothstep(ln, ln * 0.4, abs(al)));
	}
	c += scr * vec3(0.075, 0.055, 0.040);
	vec2 uv = p / size;
	float pool = exp(-dot((uv - vec2(0.46, 0.36)) * vec2(1.0, 1.05), (uv - vec2(0.46, 0.36)) * vec2(1.0, 1.05)) * 4.2);
	c *= 0.50 + 0.80 * pool;
	// the lamp itself in the varnish, soft, broken by the grain
	float gl = exp(-dot((uv - vec2(0.30, 0.20)) * vec2(1.5, 2.6), (uv - vec2(0.30, 0.20)) * vec2(1.5, 2.6)) * 5.0);
	c += vec3(1.0, 0.86, 0.64) * gl * (0.045 + 0.050 * fine);
	COLOR = vec4(c, 1.0);
}
