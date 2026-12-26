shader_type canvas_item;
// THE COIN TRAY (2026-12-24): a turned wooden frame, rounded over, mitred at its corners, round a sunk bed of dark leather,
// tooled with one thin gold line -- worn, creased a little, in the frame's shade at the upper left. A height lit from the upper
// left, like the coins. Drawn once (StillGround).
uniform vec2 size = vec2(648.0, 176.0);
uniform float frame = 15.0;
uniform float margin = 14.0;          // room round it for its shadow
varying vec2 p;

float h1(vec2 q) { q = fract(q * vec2(123.34, 456.21)); q += dot(q, q + 45.32); return fract(q.x * q.y); }
float vn(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1.0, 0.0)), f.x), mix(h1(i + vec2(0.0, 1.0)), h1(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 q) { return 0.52 * vn(q) + 0.27 * vn(q * 2.1 + 7.0) + 0.14 * vn(q * 4.3 + 3.0) + 0.07 * vn(q * 8.9); }
float box(vec2 q, vec2 h, float r) { vec2 d = abs(q) - h + r; return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r; }

float cells(vec2 q) {                 // leather's grain: how near the crease between two cells
	vec2 i = floor(q);
	vec2 f = fract(q);
	float a = 9.0;
	float b = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = g + vec2(h1(i + g), h1(i + g + 31.0)) - f;
			float d = dot(o, o);
			if (d < a) { b = a; a = d; } else if (d < b) { b = d; }
		}
	}
	return sqrt(b) - sqrt(a);
}

// THE SEAM: a waxed thread, a stitch every 9 units round the bed, each a little rounded bar lying in the groove (2026-12-26; it was a thin gold line)
float stitch(vec2 q, float d) {
	vec2 far = size * 0.5 - abs(q);
	float along = (far.x < far.y ? q.y : q.x) + 500.0;
	float u = abs(fract(along / 9.0) - 0.5) * 9.0;
	return (1.0 - smoothstep(0.55, 1.35, abs(d - frame - 9.0))) * (1.0 - smoothstep(2.6, 3.5, u));
}

float height(vec2 q) {
	float d = -box(q, size * 0.5, 17.0);                                                          // how far in from the outer edge
	float u = clamp(d / frame, 0.0, 1.0);
	float h = 7.0 * pow(max(0.0, sin(3.14159 * clamp(u * 0.92 + 0.06, 0.0, 1.0))), 0.55) * step(d, frame);
	h -= 1.3 * (1.0 - smoothstep(0.3, 1.5, abs(d - frame * 0.70))) * step(d, frame);                       // a bead cut along it
	if (d >= frame) {
		h = 0.9 * smoothstep(0.0, 0.30, cells(q / 3.3)) + 1.6 * (fbm(q / 42.0) - 0.5) - 1.5 * (1.0 - smoothstep(0.4, 2.6, abs(d - frame - 9.0))) + 1.5 * stitch(q, d);
	}
	return h;
}

void vertex() { p = VERTEX - size * 0.5 - margin; }

void fragment() {
	float d = -box(p, size * 0.5, 17.0);
	vec2 e = vec2(0.55, 0.0);
	vec2 grad = vec2(height(p + e.xy) - height(p - e.xy), height(p + e.yx) - height(p - e.yx)) / 1.1;
	const vec3 L = vec3(-0.4208, -0.6211, 0.6612);
	const vec3 H = vec3(-0.2309, -0.3408, 0.9113);
	bool wood = d < frame;
	vec3 n = normalize(vec3(-grad * (wood ? 0.62 : 0.50), 1.0));
	vec2 far = size * 0.5 - abs(p);
	bool side = far.x < far.y;
	vec2 g = side ? p.yx : p;
	float fine = fbm(vec2(g.x * 0.020 + (side ? 50.0 : 0.0), g.y * 1.05));
	float bands = 0.5 + 0.5 * sin(g.y * 0.8 + 6.0 * fbm(vec2(g.x * 0.006, g.y * 0.05)));
	vec3 c;
	float gloss;
	if (wood) {
		c = mix(vec3(0.300, 0.135, 0.055), vec3(0.740, 0.430, 0.205), clamp(0.18 + 0.36 * bands + 0.70 * (fine - 0.22), 0.0, 1.0));
		c *= mix(0.45, 1.0, smoothstep(0.0, 1.3, abs(far.x - far.y)) + step(17.0, max(far.x, far.y) + 3.0) * 0.0);      // the mitre's joint
		gloss = pow(max(dot(n, H), 0.0), 34.0) * 0.42;
	} else {
		// one even hide, burnished: paler where hands and coins have rubbed its middle, deeper toward the frame (big blotches of wear
		// made it a stained cloth)
		float rub = (1.0 - smoothstep(0.10, 1.10, length(p / (size * 0.5 - frame))));
		float tone = 0.20 + 0.52 * rub + 0.30 * (fbm(p / 7.0) - 0.45) + 0.16 * (fbm(p / 90.0 + 11.0) - 0.45);
		c = mix(vec3(0.175, 0.032, 0.040), vec3(0.420, 0.105, 0.085), clamp(tone, 0.0, 1.0));
		float line = stitch(p, d);
		c *= 1.0 - 0.45 * (1.0 - smoothstep(1.2, 3.4, abs(d - frame - 9.0))) * (1.0 - line);
		c = mix(c, vec3(0.86, 0.69, 0.40), line * 0.92);
		gloss = pow(max(dot(n, H), 0.0), 18.0) * (0.045 + 0.075 * rub);
		// the frame's shade across the bed, from the upper left, softening as it goes
		float in_sh = -box(p - vec2(3.5, 5.5), size * 0.5 - frame, 8.0);
		c *= mix(0.30, 1.0, smoothstep(-3.0, 15.0, in_sh));
		c *= mix(0.62, 1.0, smoothstep(0.0, 6.0, d - frame));
	}
	c = c * (0.34 + 0.92 * max(dot(n, L), 0.0)) + vec3(1.0, 0.93, 0.82) * gloss;
	float a = smoothstep(0.0, 1.1, d);
	float sh = 0.60 * (1.0 - smoothstep(-7.0, 9.0, box(p - vec2(3.5, 6.0), size * 0.5, 17.0)));
	float al = a + sh * (1.0 - a);
	COLOR = vec4(c * a / max(al, 0.001), al);
}
