shader_type canvas_item;
// A SQUARE OF WOVEN COTTON laid over a panel's own fill as LIGHT AND SHADE ONLY (white or black, thin): the panel's color is the
// level's and part of the stimulus, and on the whole it stays what it was. Threads over and under, a turned hem with a row of
// stitches, soft folds near the edges, a little dip where a pin holds it.
uniform vec2 size = vec2(300.0, 400.0);
uniform float inset = 8.0;
uniform float pinned = 0.0;
uniform float seed = 0.0;
varying vec2 p;

float h1(vec2 q) { q = fract(q * vec2(123.34, 456.21)); q += dot(q, q + 45.32); return fract(q.x * q.y); }
float vn(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1.0, 0.0)), f.x), mix(h1(i + vec2(0.0, 1.0)), h1(i + vec2(1.0, 1.0)), f.x), f.y);
}
float edge(vec2 q) { vec2 d = abs(q - size * 0.5) - size * 0.5 + 5.0; return -(length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - 5.0); }

float height(vec2 q) {
	float e = edge(q);
	float hem = inset * 1.75;
	float h = 1.5 * smoothstep(0.0, 2.6, e) - 0.9 * smoothstep(hem - 0.8, hem + 1.2, e);       // the hem, folded under: one layer more
	h -= 0.75 * exp(-pow((e - inset) / 1.3, 2.0));                                              // drawn in along its stitches
	float along = abs(q.x - size.x * 0.5) / size.x > abs(q.y - size.y * 0.5) / size.y ? q.y : q.x;
	h += 0.22 * sin(along * 0.62 + 4.0 * vn(vec2(along * 0.05, seed))) * exp(-abs(e - inset) / 5.0);  // and puckered by them
	h += 3.4 * vn(q * vec2(0.013, 0.018) + seed * 3.0) + 1.5 * vn(vec2(q.x * 0.045 + q.y * 0.022, q.y * 0.010) + seed);
	if (pinned > 0.5) {
		vec2 c = min(q, size - q) - vec2(inset * 1.4 + 9.0);
		h -= 1.3 * exp(-dot(c, c) / 130.0);
	}
	return h;
}

void vertex() { p = VERTEX; }

void fragment() {
	const vec3 L = vec3(-0.4208, -0.6211, 0.6612);
	float h = height(p);
	vec3 n = normalize(vec3(h - height(p + vec2(1.0, 0.0)), h - height(p + vec2(0.0, 1.0)), 1.5));
	float l = (dot(n, L) - 0.6612) * 0.95;
	// the threads
	vec2 g = p / 2.4;
	vec2 f = fract(g) * 2.0 - 1.0;
	vec2 c = floor(g);
	bool over = mod(c.x + c.y, 2.0) > 0.5;
	float t = over ? 1.0 - f.x * f.x * 0.9 - f.y * f.y * 0.35 : 1.0 - f.y * f.y * 0.9 - f.x * f.x * 0.35;
	l += (t - 0.62) * 0.085 + (h1(over ? vec2(c.x, 3.0 + floor(c.y / 9.0)) : vec2(floor(c.x / 9.0), c.y + 90.0)) - 0.5) * 0.055;
	// the stitches along the hem
	float e = edge(p);
	vec2 q = p - size * 0.5;
	bool upright = abs(q.x) - size.x * 0.5 > abs(q.y) - size.y * 0.5;
	float along = upright ? p.y : p.x;
	float s = fract(along / 9.0);
	float on = smoothstep(0.02, 0.10, s) * smoothstep(0.72, 0.64, s);
	float thread = on * smoothstep(1.25, 0.75, abs(e - inset));
	float under = on * smoothstep(2.4, 1.0, abs(e - inset - (upright == (q.x < 0.0) ? 0.9 : 0.6)));
	float hole = (smoothstep(0.05, 0.0, abs(s - 0.02)) + smoothstep(0.05, 0.0, abs(s - 0.74))) * smoothstep(1.1, 0.5, abs(e - inset));
	l = mix(l, -0.26, under * 0.8);
	l = mix(l, -0.42, min(hole, 1.0));
	l = mix(l, 0.34 - 0.20 * abs(e - inset), thread);
	l *= smoothstep(0.0, 1.0, e);
	COLOR = vec4(vec3(step(0.0, l)), clamp(abs(l), 0.0, 0.9) * (l > 0.0 ? 0.75 : 1.0));
}
