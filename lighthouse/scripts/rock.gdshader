shader_type canvas_item;
// A ROCK IN THE SEA (2026-12-24; it was flat triangles): its outline is the one the game made, and it rises from there to its top as broken,
// layered stone, lit by the beam from whichever side the beam comes. The corner colors carry its make: red = how far in from the
// waterline (0..1), green = which stone, blue = its own number, alpha = its radius / 200.
varying vec4 make;
varying vec2 p;

float h1(vec2 q) { q = fract(q * vec2(123.34, 456.21)); q += dot(q, q + 45.32); return fract(q.x * q.y); }
vec2 h2(vec2 q) { return vec2(h1(q), h1(q + 37.1)); }
float vn(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1.0, 0.0)), f.x), mix(h1(i + vec2(0.0, 1.0)), h1(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 q) { return 0.52 * vn(q) + 0.27 * vn(q * 2.1 + 7.0) + 0.14 * vn(q * 4.3 + 3.0) + 0.07 * vn(q * 8.7); }
// broken faces: every cell is a slab, tilted its own way
float slabs(vec2 q, out float crack) {
	vec2 c = floor(q);
	float best = 9.0;
	float second = 9.0;
	vec2 who = vec2(0.0);
	vec2 off = vec2(0.0);
	for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec2 k = c + vec2(float(i), float(j));
		vec2 d = q - k - 0.15 - 0.7 * h2(k);
		float l = dot(d, d);
		if (l < best) { second = best; best = l; who = k; off = d; } else if (l < second) { second = l; }
	}
	crack = sqrt(second) - sqrt(best);
	return 0.45 * h1(who + 5.0) + dot(off, (h2(who + 11.0) - 0.5) * 1.5);
}

void vertex() {
	make = COLOR;
	p = VERTEX;
}

float height(vec2 q, float r) {
	float c1;
	float c2;
	float s = slabs(q / (r * 0.42) + make.b * 17.0, c1);
	float t = slabs(q / (r * 0.17) + make.b * 31.0, c2);
	return r * (0.17 * s + 0.055 * t + 0.10 * fbm(q / (r * 0.30) + make.b * 9.0)) - r * 0.030 * smoothstep(0.10, 0.0, c1);
}

void fragment() {
	float r = make.a * 200.0;
	float u = clamp(make.r, 0.0, 1.0);
	float h = height(p, r);
	float e = max(0.8, r * 0.018);
	vec2 g = vec2(height(p + vec2(e, 0.0), r) - h, height(p + vec2(0.0, e), r) - h) / e;
	// the whole rock's own rise
	vec2 du = vec2(dFdx(u), dFdy(u));
	vec2 px = vec2(length(dFdx(p)), length(dFdy(p)));
	float steep = r * 0.95 * (1.25 - 0.95 * u);
	g += du / max(px, vec2(0.001)) * steep;
	NORMAL = normalize(vec3(-g, 1.0));
	NORMAL_MAP_DEPTH = 1.0;
	float f = fbm(p / (r * 0.16) + 3.0);
	vec3 a = make.g < 0.34 ? vec3(0.50, 0.47, 0.44) : (make.g < 0.67 ? vec3(0.41, 0.42, 0.46) : vec3(0.55, 0.45, 0.35));
	vec3 c = a * (0.55 + 0.80 * f);
	c *= 0.92 + 0.16 * sin((p.y + p.x * 0.35) / (r * 0.055) + 5.0 * vn(p / (r * 0.4)));           // its beds
	c = mix(c, vec3(0.80, 0.79, 0.74), smoothstep(0.62, 0.80, fbm(p / (r * 0.24) + 60.0)) * smoothstep(0.45, 0.8, u) * 0.75);     // gulls
	c = mix(c, vec3(0.20, 0.27, 0.12), smoothstep(0.50, 0.68, fbm(p / (r * 0.12) + 20.0)) * smoothstep(0.52, 0.22, u) * 0.75);      // weed
	c = mix(vec3(0.085, 0.085, 0.080), c, smoothstep(0.05, 0.27, u + 0.10 * (f - 0.5)));                                     // wet at the waterline
	COLOR = vec4(c, smoothstep(0.0, 0.035, u));
}

void light() {
	vec3 to_light = normalize(LIGHT_POSITION - LIGHT_VERTEX);
	float diff = 0.20 + 1.25 * max(dot(NORMAL, to_light), 0.0);
	float wet = smoothstep(0.42, 0.10, make.r);
	float spec = pow(max(dot(NORMAL, normalize(to_light + vec3(0.0, 0.0, 1.0))), 0.0), 30.0) * (0.06 + 0.55 * wet);
	vec3 lc = LIGHT_COLOR.rgb * LIGHT_ENERGY;
	LIGHT = vec4(COLOR.rgb * lc * diff + lc * spec, LIGHT_COLOR.a);
}
