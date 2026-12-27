shader_type canvas_item;
render_mode blend_disabled, unshaded;
// THE GROUND OF THE ROAD GAMES IN ONE PICTURE (scripts/road_ground.gd, 2026-12-25; the author: "since we improved the look of the Lights Out
// board, maybe we can improve the look of all road-based games"). The roads used to be put together tile by tile, sprite by sprite,
// with a curb drawn as strips over a lawn of blades. Here one rectangle works out the whole board from a small map of its cells (`cells`):
// how far each point is from the road's edge, rounded corners and all, and from that what lies there, how high it is, how the light
// falls on it and what shadow it throws. It never changes while a board is played, so it is drawn once (StillGround).
// Three worlds:  0 a hotel's drive (Valet): brick pavers between stone bands, clipped hedges, mown lawns with flowers
//                1 a town (Dispatch): asphalt, granite curbs, paved sidewalks, garden lawns
//                3 an old courtyard (Detour): worn slabs, a cell each, within a low mossy wall; leaves on them, a garden round it
//                4 a dungeon (Detour): dark slabs between thick dressed walls cut in the rock, lit by braziers
//                2 a country road (Headlights): asphalt with white edge lines, gravel shoulders, meadow
uniform sampler2D cells : filter_nearest, repeat_disable;      // red: 1 road (or a dock, where the road runs on), 0 ground
uniform vec2 cells_at = vec2(0.0);      // the map's first corner, in the level's space
uniform vec2 cells_size = vec2(1.0);
uniform float tile = 40.0;
uniform vec4 area = vec4(0.0);          // this rectangle, in the level's space
uniform int world = 1;
uniform int look = 0;                   // 0 day, 1 night, 2 rain
uniform vec4 lamps[24];                 // the streetlights: where, how strong
uniform int lamp_count = 0;
uniform float R = 8.0;                  // the corners' radius
varying vec2 at;
uniform bool lighting = false;          // the first pass writes the heights, the second one lights the ground from them (road_ground.gd _paint)
uniform sampler2D heights : filter_nearest, repeat_disable;      // red, green: how high; blue, alpha: how high without its grain
uniform vec4 whole = vec4(0.0);         // the whole picture's rectangle, in the level's space
uniform float fine_ = 2.0;              // its pixels a board unit

// smoothstep that may run downhill too (a > b): the built-in one is undefined there
float ease_(float a, float b, float x) { float t = clamp((x - a) / (b - a), 0.0, 1.0); return t * t * (3.0 - 2.0 * t); }

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
vec2 h22(vec2 p) { return vec2(h21(p), h21(p + 17.3)); }
float vn(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y); }
float fbm(vec2 p) { float s = 0.0; float a = 0.5; for (int i = 0; i < 4; i++) { s += a * vn(p); p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p + 5.3; a *= 0.5; } return s; }

float road_at(vec2 c) { return c.x < 0.0 || c.y < 0.0 || c.x >= cells_size.x || c.y >= cells_size.y ? 0.0 : step(0.5, texture(cells, (c + 0.5) / cells_size).r); }
float corner(vec2 v) { vec2 q = vec2(R) - v; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - R; }      // the road is where both are above 0
// how far from the road's edge: below 0 on the road (at most half a road each way)
float edge(vec2 p) {
	vec2 g = (p - cells_at) / tile; vec2 vi = floor(g + 0.5); vec2 v = (g - vi) * tile;
	float a = road_at(vi + vec2(-1.0, -1.0)); float b = road_at(vi + vec2(0.0, -1.0)); float c = road_at(vi + vec2(-1.0, 0.0)); float e = road_at(vi); float n = a + b + c + e; float far = tile * 0.5;
	if (n < 0.5) return far;
	if (n > 3.5) return -far;
	float d;
	if (n < 1.5) d = corner(v * vec2(b + e > 0.5 ? 1.0 : -1.0, c + e > 0.5 ? 1.0 : -1.0));
	else if (n > 2.5) d = -corner(v * vec2(b + e < 1.5 ? 1.0 : -1.0, c + e < 1.5 ? 1.0 : -1.0));
	else if (a + b > 1.5) d = v.y; else if (c + e > 1.5) d = -v.y; else if (a + c > 1.5) d = v.x; else if (b + e > 1.5) d = -v.x;
	else if (a + e > 1.5) d = min(corner(v), corner(-v)); else d = min(corner(v * vec2(1.0, -1.0)), corner(v * vec2(-1.0, 1.0)));
	return clamp(d, -far, far);
}
// the height of what stands there, without its grain
float form(float d) {
	if (world == 0) { float h = 1.3 * ease_(-1.7, -1.0, d) * ease_(2.4, 1.6, d); float t = (d - 7.3) / 4.0; return h + 8.5 * sqrt(max(1.0 - t * t * t * t, 0.0)) * step(abs(t), 1.0) + 0.5 * step(2.0, d); }
	if (world == 1) return 1.5 * ease_(-1.5, -0.7, d) + 0.5 * ease_(10.0, 11.0, d);
	if (world == 3) { float t = (d - 4.3) / 4.1; return 5.2 * sqrt(max(1.0 - t * t * t * t * t * t, 0.0)) * step(abs(t), 1.0) + 0.7 * ease_(6.0, 9.0, d); }
	if (world == 4) return 9.0 * ease_(0.0, 0.9, d) - 1.6 * ease_(9.0, 11.0, d);
	return 0.9 * ease_(2.0, 6.0, d);
}
// bricks w x h, laid half over each other: how far into its joint, and the brick's own number
vec3 bricks(vec2 p, vec2 b, float joint) { p /= b; float r = floor(p.y); p.x += 0.5 * mod(r, 2.0); vec2 id = vec2(floor(p.x), r); vec2 f = min(fract(p), 1.0 - fract(p)) * b; return vec3(ease_(joint * 0.4, joint * 1.5, min(f.x, f.y)), id); }
// the middle line of the road here: how far it is, and how far along (x < 0: none, a junction)
vec2 lane(vec2 p) {
	vec2 g = (p - cells_at) / tile; vec2 c = floor(g); vec2 l = (g - c - 0.5) * tile; float half_ = tile * 0.5;
	float r = road_at(c + vec2(1.0, 0.0)); float d = road_at(c + vec2(0.0, 1.0)); float w = road_at(c - vec2(1.0, 0.0)); float u = road_at(c - vec2(0.0, 1.0)); float n = r + d + w + u;
	if (road_at(c) < 0.5 || n > 2.5) return vec2(99.0, 0.0);
	if (r + w > 1.5 || (n < 1.5 && r + w > 0.5)) return vec2(abs(l.y), l.x + half_);
	if (u + d > 1.5 || (n < 1.5 && u + d > 0.5)) return vec2(abs(l.x), l.y + half_);
	vec2 q = l - vec2(r > 0.5 ? half_ : -half_, d > 0.5 ? half_ : -half_); return vec2(abs(length(q) - half_), atan(abs(q.y), abs(q.x)) * half_ * 1.2732);
}
struct Stuff { vec3 alb; float h; float gloss; float wet; };

vec3 meadow(vec2 p, out float h) {
	float big = fbm(p * 0.012 + 3.0); float mid = fbm(p * 0.06 + 9.0); vec2 q = p + 1.6 * vec2(vn(p * 0.35), vn(p * 0.35 + 7.0)); float bl = vn(q * vec2(1.15, 0.42)); float b2 = vn(q * vec2(0.80, 0.55) + 31.0); h = 0.9 * bl + 0.6 * b2 + 1.2 * mid;
	vec3 c = mix(vec3(0.034, 0.080, 0.022), vec3(0.082, 0.148, 0.036), ease_(0.25, 0.75, big)); c = mix(c, vec3(0.135, 0.175, 0.045), 0.55 * ease_(0.52, 0.80, mid)); return c * (0.55 + 0.75 * bl * (0.6 + 0.6 * b2));
}
// small flowers in drifts
void flowers(vec2 p, float drift, inout vec3 c, inout float h) {
	for (int k = 0; k < 2; k++) { float s = 3.4 + 1.3 * float(k); vec2 g = p / s + float(k) * 13.7; vec2 id = floor(g); vec2 o = fract(g) - 0.5 - 0.55 * (h22(id) - 0.5); float on = step(1.0 - drift, h21(id + 3.0)); float an = atan(o.y, o.x) + 6.28 * h21(id + 8.0); float r = length(o) * s; float pet = 1.05 * (0.78 + 0.22 * cos(an * 5.0)); float e = ease_(pet, pet - 0.45, r) * on; float hue = h21(floor(id / 6.0) + 5.0); vec3 fl = 0.72 * (hue < 0.30 ? vec3(0.85, 0.80, 0.74) : (hue < 0.55 ? vec3(0.80, 0.52, 0.06) : (hue < 0.78 ? vec3(0.62, 0.10, 0.16) : vec3(0.36, 0.17, 0.62)))); c = mix(c, mix(vec3(0.75, 0.45, 0.05), fl, ease_(0.25, 0.45, r)), e); h += 0.9 * e; }
}
vec3 asphalt(vec2 p, float d, out float h, out float gloss) {
	float g = vn(p * 1.9); float g2 = h21(floor(p * 1.35)); float w = fbm(p * 0.045 + 2.0); h = 0.35 * g + 0.22 * g2; gloss = 0.15; vec3 c = vec3(0.066, 0.068, 0.074) * (0.72 + 0.38 * g + 0.30 * g2) * (0.72 + 0.62 * w);
	c = mix(c, vec3(0.17, 0.165, 0.155), 0.30 * step(0.965, h21(floor(p * 0.9) + 4.0)) * ease_(0.2, 0.6, g));
	vec2 ln = lane(p); if (ln.x < 90.0) { float tr = exp(-pow((ln.x - 8.6) / 2.6, 2.0)); c *= 1.0 + 0.30 * tr; c *= 1.0 - 0.22 * exp(-ln.x * ln.x * 0.12); }
	float cr = abs(fbm(p * 0.055 + 40.0) - 0.5); float cm = ease_(0.55, 0.66, fbm(p * 0.018 + 70.0)); float ck = ease_(0.012, 0.003, cr) * cm; c = mix(c, vec3(0.018), ck * 0.85); h -= 0.8 * ck;
	vec2 pg = p / 96.0; vec2 pi_ = floor(pg); if (h21(pi_ + 61.0) > 0.60) { vec2 o = (fract(pg) - 0.3 - 0.4 * h22(pi_)) * 96.0; vec2 q = abs(o) - vec2(9.0, 6.0) - 7.0 * h22(pi_ + 5.0); float b = max(q.x, q.y); c = mix(c, c * 0.62, ease_(0.4, -0.4, b)); c = mix(c, vec3(0.016), ease_(0.9, 0.3, abs(b)) * 0.8); }
	float oil = ease_(0.68, 0.80, vn(p * 0.07 + 23.0)) * ease_(0.5, 0.7, vn(p * 0.013 + 3.0)); c *= 1.0 - 0.45 * oil; gloss += 0.4 * oil; c *= 0.72 + 0.28 * ease_(-0.5, -5.0, d); return c;
}
void paint(inout vec3 c, inout float h, vec3 col, float e, vec2 p) { e *= ease_(0.24, 0.46, vn(p * 0.9) * 0.6 + 0.4 * vn(p * 0.12 + 9.0) + 0.10); c = mix(c, col, e); h += 0.12 * e; }

// a slab a cell, so a creature's way can be read from the floor: each a little tilted, worn round at its edges
Stuff slab(vec2 p, float d) {
	Stuff s; vec2 g = (p - cells_at) / tile; vec2 id = floor(g); vec2 l = (g - id - 0.5) * tile; float half_ = tile * 0.5; float t = h21(id + 3.0); float wob = 1.3 * (vn(p * 0.22) - 0.5) + 0.8 * (vn(p * 0.7 + 9.0) - 0.5); vec2 q = half_ - abs(l); float e = min(q.x, q.y) - 0.75 + wob * 0.6; float cn = length(max(3.2 - q, 0.0)); e = min(e, 3.2 - cn - 0.6 + wob * 0.5);
	float top = ease_(0.0, 1.9, e); float big = fbm(p * 0.030 + id * 5.0); float fine = fbm(p * 0.30); float grit = vn(p * 2.2); s.wet = 1.0; s.gloss = 0.22 + 0.25 * ease_(3.0, 12.0, e);
	s.h = 1.5 * top + dot(l, h22(id + 11.0) - 0.5) * 0.028 + 0.60 * fine + 0.14 * grit - 0.4 * ease_(3.0, 15.0, e) * big;
	float cr = abs(fbm(p * 0.050 + id * 3.7) - 0.5); float ck = ease_(0.011, 0.002, cr) * step(0.72, h21(id + 6.0)) * top * ease_(0.50, 0.62, vn(p * 0.045 + 90.0)); s.h -= 0.9 * ck; float pit = ease_(0.80, 0.90, vn(p * 0.55 + 31.0)); s.h -= 0.45 * pit;
	if (world == 3) { vec3 c = mix(vec3(0.225, 0.205, 0.165), vec3(0.320, 0.292, 0.240), t); c = mix(c, vec3(0.265, 0.215, 0.165), 0.6 * step(0.78, h21(id + 21.0))); c *= 0.62 + 0.50 * fine + 0.22 * grit; c *= 0.76 + 0.44 * big; s.alb = mix(vec3(0.050, 0.044, 0.032), c, top * 0.92 + 0.08); s.alb *= 1.0 - 0.5 * ck - 0.22 * pit;
		float ms = ease_(0.46, 0.66, fbm(p * 0.016 + 7.0)); float ne = ease_(3.2 + 4.0 * vn(p * 0.21), 0.0, e); float mo = clamp(ms * ne * 1.5 + 0.85 * ease_(-5.5, -0.5, d + 3.0 * (vn(p * 0.25) - 0.5)) * ease_(0.35, 0.6, vn(p * 0.045 + 50.0)), 0.0, 1.0) * (0.55 + 0.45 * vn(p * 1.3)); s.alb = mix(s.alb, mix(vec3(0.040, 0.085, 0.018), vec3(0.120, 0.180, 0.035), vn(p * 0.9 + 3.0)), mo); s.h += 0.9 * mo * vn(p * 1.6); s.gloss *= 1.0 - mo;
		vec2 lg = p / 23.0; vec2 li = floor(lg); if (h21(li + 71.0) > 0.70) { vec2 o = (fract(lg) - 0.3 - 0.4 * h22(li + 3.0)) * 23.0; float an = 6.28 * h21(li + 5.0); o = mat2(vec2(cos(an), sin(an)), vec2(-sin(an), cos(an))) * o; float ln = 3.4 + 1.2 * h21(li + 8.0); float w = 1.75 * (1.0 - pow(abs(o.x) / ln, 1.7)) * (0.86 + 0.14 * cos(o.x * 4.0)); float in_ = ease_(0.0, 0.35, w - abs(o.y)) * step(abs(o.x), ln); float hu = h21(li + 13.0); vec3 lc = hu < 0.4 ? vec3(0.42, 0.155, 0.030) : (hu < 0.75 ? vec3(0.52, 0.300, 0.050) : vec3(0.27, 0.085, 0.028)); lc *= 1.0 - 0.45 * ease_(0.28, 0.08, abs(o.y)); s.alb = mix(s.alb, lc * (0.8 + 0.4 * grit), in_); s.h += in_ * (1.0 + 0.22 * abs(o.y)); }
	} else { vec3 c = mix(vec3(0.105, 0.112, 0.135), vec3(0.165, 0.172, 0.195), t); c = mix(c, vec3(0.150, 0.130, 0.122), 0.6 * step(0.76, h21(id + 21.0))); c *= 0.60 + 0.52 * fine + 0.20 * grit; c *= 0.72 + 0.50 * big; s.alb = mix(vec3(0.014, 0.014, 0.018), c, top * 0.94 + 0.06); s.alb *= 1.0 - 0.6 * ck - 0.25 * pit; s.gloss += 0.35 * ease_(0.52, 0.68, fbm(p * 0.03 + 80.0)); }
	return s;
}
// the walls round them: blocks laid along the edge
Stuff walls(vec2 p, float d) {
	Stuff s; s.wet = 0.0; s.gloss = 0.15; s.h = form(d); vec2 e = vec2(edge(p + vec2(0.7, 0.0)) - edge(p - vec2(0.7, 0.0)), edge(p + vec2(0.0, 0.7)) - edge(p - vec2(0.0, 0.7))); float al = abs(e.x) > abs(e.y) ? p.y : p.x; float gr = fbm(p * 0.35); float grit = vn(p * 2.0);
	if (world == 3) {
		if (d < 8.5) { float ln = 10.0; float row = floor(al / ln); float f = min(fract(al / ln), 1.0 - fract(al / ln)) * ln + 0.5 * (vn(p * 0.6) - 0.5); float j = ease_(0.1, 0.9, f); s.alb = mix(vec3(0.255, 0.235, 0.195), vec3(0.365, 0.340, 0.285), h21(vec2(row, abs(e.x) > abs(e.y) ? 3.0 : 7.0))) * (0.55 + 0.65 * gr + 0.18 * grit) * (0.35 + 0.65 * j); s.h += (0.7 * j - 0.7 + 0.8 * (gr - 0.5) + 0.12 * grit) * ease_(0.0, 1.0, d); float mo = ease_(0.50, 0.66, fbm(p * 0.040 + 60.0) + 0.05 * (d - 4.0) * 0.5) * (0.6 + 0.4 * grit); s.alb = mix(s.alb, mix(vec3(0.038, 0.085, 0.016), vec3(0.115, 0.175, 0.034), vn(p * 0.8)), mo); s.h += 1.0 * mo * vn(p * 1.3); return s; }
		float g; s.alb = meadow(p, g); s.alb = mix(s.alb, vec3(0.036, 0.090, 0.022) * (0.6 + 0.6 * g), 0.4); s.h += 0.9 * g; flowers(p, 0.46 * ease_(0.58, 0.74, fbm(p * 0.035 + 50.0)), s.alb, s.h); return s;
	}
	float rock = fbm(p * 0.045 + 3.0); float in_ = ease_(9.0, 10.4, d + 1.4 * (vn(p * 0.4) - 0.5));
	float ln = 13.0; float row = floor(d / 4.8); float a2 = al / ln + 0.5 * row; float f = min(min(fract(a2), 1.0 - fract(a2)) * ln, min(fract(d / 4.8), 1.0 - fract(d / 4.8)) * 4.8) + 0.4 * (vn(p * 0.6) - 0.5); float j = ease_(0.1, 0.8, f);
	vec3 bl = mix(vec3(0.085, 0.088, 0.102), vec3(0.135, 0.138, 0.155), h21(vec2(floor(a2), row + (abs(e.x) > abs(e.y) ? 9.0 : 0.0)))) * (0.55 + 0.65 * gr + 0.15 * grit) * (0.35 + 0.65 * j); float rid = 1.0 - abs(2.0 * fbm(p * 0.06 + 40.0) - 1.0);
	vec3 rk = mix(vec3(0.028, 0.029, 0.036), vec3(0.075, 0.073, 0.080), rock) * (0.55 + 0.6 * gr); s.alb = mix(bl, rk, in_); s.h += mix(0.7 * j + 0.7 * gr + 0.1 * grit, 5.5 * rid * rock + 1.8 * gr, in_) * ease_(0.0, 1.0, d); return s;
}

Stuff stuff(vec2 p) {
	Stuff s; float d = edge(p); if (world > 2) { if (d < 0.0) return slab(p, d); return walls(p, d); } s.h = form(d); s.gloss = 0.1; s.wet = 0.0; float g = 0.0; float gr = fbm(p * 0.35);
	if (d < (world == 2 ? 1.2 + 1.6 * (vn(p * 0.5) - 0.5) : -1.3)) {
		s.wet = 1.0;
		if (world == 0) {
			vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * p; vec3 b = bricks(q, vec2(6.6, 3.3), 0.34); float band = 0.0; float tone = h21(b.yz);
			if (d > -5.4) { vec2 e = vec2(edge(p + vec2(0.7, 0.0)) - edge(p - vec2(0.7, 0.0)), edge(p + vec2(0.0, 0.7)) - edge(p - vec2(0.0, 0.7))); float al = abs(e.x) > abs(e.y) ? p.y : p.x; b = bricks(vec2(al, 100.0 + d + 5.4), vec2(5.0, 8.2), 0.34); b.x = min(b.x, ease_(0.1, 0.5, abs(d + 5.4))); band = 1.0; tone = h21(vec2(floor(al / 5.0), 7.0)); }
			vec3 c = band > 0.5 ? mix(vec3(0.27, 0.245, 0.205), vec3(0.37, 0.34, 0.29), tone) : mix(mix(vec3(0.150, 0.083, 0.055), vec3(0.235, 0.140, 0.092), tone), vec3(0.20, 0.155, 0.125), step(0.80, h21(b.yz + 9.0)));
			c *= 0.72 + 0.55 * gr; c *= 0.80 + 0.40 * fbm(p * 0.02 + 4.0); s.alb = mix(vec3(0.050, 0.042, 0.034), c, b.x); s.h += 0.55 * b.x + 0.25 * vn(p * 1.4); s.gloss = 0.25;
			vec2 ln = lane(p); if (ln.x < 90.0) { float ds = abs(fract(ln.y / 20.0 + 0.25) - 0.5) * 20.0 - 4.2; float e = max(ln.x - 0.95, ds); s.alb = mix(s.alb, vec3(0.62, 0.55, 0.42), ease_(0.35, -0.15, e)); s.h += 0.35 * ease_(0.35, -0.15, e); }
		} else {
			s.alb = asphalt(p, d, s.h, s.gloss); vec2 ln = lane(p); vec3 yel = vec3(0.62, 0.40, 0.045); vec3 whi = vec3(0.52, 0.52, 0.48);
			if (ln.x < 90.0) { float ds = abs(fract(ln.y / 20.0 + 0.25) - 0.5) * 20.0 - 4.8; paint(s.alb, s.h, yel, ease_(0.35, -0.2, max(ln.x - 0.85, ds)), p); }
			if (world == 2) paint(s.alb, s.h, whi, ease_(0.30, -0.15, abs(d + 2.6) - 0.55), p);
			else { vec2 mg = (p - cells_at) / tile; vec2 mi = floor(mg); if (road_at(mi) > 0.5 && h21(mi + 91.0) > 0.955) { vec2 o = (mg - mi - 0.5) * tile - vec2(0.0, 0.0); float r = length(o); float an = atan(o.y, o.x); vec3 iron = vec3(0.085, 0.082, 0.080) * (0.8 + 0.5 * gr); float pat = step(0.5, fract(r * 0.45)) * step(0.3, fract(an * 1.9)); float e = ease_(6.2, 5.8, r); s.alb = mix(s.alb, iron * (0.7 + 0.7 * pat), e); s.alb = mix(s.alb, vec3(0.015), ease_(0.7, 0.2, abs(r - 6.1))); s.h += e * 0.4 * pat; s.gloss = mix(s.gloss, 0.9, e); } }
			s.h += form(d);
		}
	} else if (world == 0) {
		if (d < 2.0) { float al = abs(edge(p + vec2(0.7, 0.0)) - edge(p - vec2(0.7, 0.0))) > abs(edge(p + vec2(0.0, 0.7)) - edge(p - vec2(0.0, 0.7))) ? p.y : p.x; float j = ease_(0.1, 0.5, abs(fract(al / 13.33) - 0.5) * 13.33 - 0.0); s.alb = vec3(0.42, 0.395, 0.345) * (0.72 + 0.5 * gr) * (0.55 + 0.45 * j); s.h -= 0.5 * (1.0 - j); s.gloss = 0.3; }
		else if (d < 11.5) { float lf = vn(p * 1.05); float l2 = vn(p * 2.1 + 5.0); float cl = fbm(p * 0.16 + 2.0); s.alb = mix(vec3(0.014, 0.052, 0.014), vec3(0.070, 0.165, 0.030), lf * 0.7 + 0.3 * l2) * (0.6 + 0.8 * cl); s.h += (1.7 * lf + 1.1 * l2 + 1.6 * cl) * ease_(2.6, 4.4, d); s.gloss = 0.3; if (d < 3.1) s.alb = vec3(0.055, 0.040, 0.026) * (0.6 + 0.8 * gr); }
		else { s.alb = meadow(p, g); s.alb = mix(s.alb, vec3(0.050, 0.130, 0.024) * (0.6 + 0.6 * g), 0.55); s.alb *= 0.90 + 0.22 * ease_(-0.06, 0.06, abs(fract((p.x + p.y) / 88.0) - 0.5) - 0.25); s.h += 0.8 * g; flowers(p, 0.50 * ease_(0.58, 0.74, fbm(p * 0.03 + 50.0)), s.alb, s.h); }
	} else if (world == 1) {
		if (d < 1.4) { vec2 e = vec2(edge(p + vec2(0.7, 0.0)) - edge(p - vec2(0.7, 0.0)), edge(p + vec2(0.0, 0.7)) - edge(p - vec2(0.0, 0.7))); float al = abs(e.x) > abs(e.y) ? p.y : p.x; float j = ease_(0.1, 0.45, abs(fract(al / 20.0) - 0.5) * 20.0); s.alb = vec3(0.36, 0.355, 0.34) * (0.70 + 0.55 * gr + 0.15 * step(0.8, h21(floor(p * 1.6)))) * (0.6 + 0.4 * j); s.h -= 0.4 * (1.0 - j); s.gloss = 0.3; }
		else if (d < 10.4) { vec2 q = mod(p - cells_at, 10.0); vec2 id = floor((p - cells_at) / 10.0); float j = min(min(q.x, 10.0 - q.x), min(q.y, 10.0 - q.y)); j = ease_(0.12, 0.50, j); float t = h21(id); s.alb = mix(vec3(0.215, 0.205, 0.188), vec3(0.285, 0.272, 0.250), t) * (0.72 + 0.50 * gr) * (0.42 + 0.58 * j); s.h += 0.35 * j + 0.12 * vn(p * 1.8) + 0.12 * t; s.alb = mix(s.alb, vec3(0.055, 0.105, 0.030), (1.0 - j) * ease_(0.45, 0.65, vn(p * 0.10))); }
		else { s.alb = meadow(p, g); s.h += 0.9 * g; flowers(p, 0.42 * ease_(0.60, 0.76, fbm(p * 0.035 + 50.0)), s.alb, s.h); s.alb = mix(s.alb, vec3(0.075, 0.055, 0.035) * (0.6 + 0.8 * gr), 0.8 * ease_(12.0, 10.6, d + 1.2 * (gr - 0.5))); }
	} else {
		float gv = d + 3.0 * (fbm(p * 0.12) - 0.5) + 1.4 * (vn(p * 0.8) - 0.5); s.alb = meadow(p, g); s.alb = mix(s.alb, s.alb * vec3(1.5, 1.15, 0.8) + vec3(0.02, 0.012, 0.0), ease_(0.45, 0.7, fbm(p * 0.02 + 20.0))); s.h += 1.5 * g; flowers(p, 0.38 * ease_(0.62, 0.76, fbm(p * 0.03 + 50.0)), s.alb, s.h);
		vec2 q = p / 1.9; vec2 id = floor(q); vec2 o = fract(q) - 0.5 - 0.4 * (h22(id) - 0.5); float peb = ease_(0.50, 0.25, length(o)); vec3 gc = mix(vec3(0.10, 0.085, 0.065), vec3(0.30, 0.27, 0.225), h21(id + 2.0)) * (0.35 + 0.75 * peb); float e = ease_(6.4, 5.2, gv); s.alb = mix(s.alb, gc, e); s.h = mix(s.h, form(d) + 0.7 * peb, e);
	}
	return s;
}

vec2 packed(float h) { float v = clamp((h + 6.0) / 32.0, 0.0, 1.0) * 255.0; return vec2(floor(v) / 255.0, fract(v)); }
float unpacked(vec2 v) { return (floor(v.x * 255.0 + 0.5) + v.y) / 255.0 * 32.0 - 6.0; }
float high(vec2 p) { return unpacked(texture(heights, (p - whole.xy) / whole.zw).rg); }
float form_at(vec2 p) { return unpacked(texture(heights, (p - whole.xy) / whole.zw).ba); }

void vertex() {
	at = area.xy + UV * area.zw;
}

void fragment() {
	vec2 p = at; Stuff s = stuff(p); float d = edge(p);
	if (!lighting) { COLOR = vec4(packed(s.h), packed(form(d))); }
	else {
	float e = max(1.0, floor(0.45 * fine_ + 0.5)) / fine_; vec3 n = normalize(vec3(s.h - high(p + vec2(e, 0.0)), s.h - high(p + vec2(0.0, e)), e * 1.25));
	vec3 sun = normalize(vec3(-0.60, -0.42, 0.72)); float sh = 1.0; if (look == 0 || look == 1) { for (int i = 1; i < 9; i++) { float t = float(i) * 1.6; vec2 q = p + sun.xy / sun.z * t; sh = min(sh, 1.0 - ease_(0.0, 1.6, form_at(q) - s.h * 0.92 - t)); } }
	float ao = 1.0; { float o = 0.0; for (int i = 0; i < 6; i++) { float a = float(i) * 1.0472; o += max(form_at(p + 3.4 * vec2(cos(a), sin(a))) - s.h, 0.0); } ao = 1.0 / (1.0 + 0.055 * o); }
	vec3 key = look == 0 ? vec3(1.62, 1.44, 1.18) : (look == 1 ? vec3(0.12, 0.17, 0.30) : vec3(0.16, 0.18, 0.20)); vec3 amb = look == 0 ? vec3(0.36, 0.44, 0.58) : (look == 1 ? vec3(0.050, 0.068, 0.120) : vec3(0.40, 0.45, 0.52));
	if (world == 4) { key = vec3(0.34, 0.38, 0.50) * (0.35 + 0.65 * ease_(17.0, 6.0, d)); amb = vec3(0.150, 0.170, 0.230) * (0.45 + 0.55 * ease_(17.0, 6.0, d)); }
	vec3 lit = key * max(dot(n, sun), 0.0) * sh + amb * ao * (0.55 + 0.45 * n.z); vec3 hv = normalize(sun + vec3(0.0, 0.0, 1.0)); vec3 shine = key * pow(max(dot(n, hv), 0.0), 24.0) * sh * s.gloss * 0.30; float wetness = 0.0;
	if (look == 2) { float pu = ease_(0.60, 0.70, fbm(p * 0.026 + 12.0) + 0.06 * (0.5 - s.h * 0.3)) * s.wet * ease_(-0.5, -4.0, d); s.alb *= mix(1.0, 0.62, s.wet); wetness = 0.25 * s.wet + 0.75 * pu; n = normalize(mix(n, vec3(0.0, 0.0, 1.0), pu * 0.92)); s.alb *= 1.0 - 0.45 * pu; float cl = fbm(p * vec2(0.008, 0.02) + 5.0); shine += wetness * mix(vec3(0.016, 0.020, 0.027), vec3(0.070, 0.084, 0.102), ease_(0.3, 0.7, cl)) * (0.7 + 0.3 * pu); }
	for (int i = 0; i < lamp_count; i++) { vec3 l = vec3(lamps[i].xy - p, 34.0); float r2 = dot(l, l); if (r2 > 26000.0) continue; l /= sqrt(r2); float f = lamps[i].z * 3400.0 / (r2 + 900.0) * ease_(26000.0, 9000.0, r2); float sd = 1.0; if (world == 0 || world > 2) { for (int k = 1; k < 6; k++) { float t = float(k) * 1.8; vec2 q = p + l.xy / max(l.z, 0.15) * t; sd = min(sd, 1.0 - 0.8 * ease_(0.0, 1.8, form_at(q) - s.h * 0.92 - t)); } } lit += vec3(1.0, 0.66, 0.30) * f * max(dot(n, l), 0.0) * sd; shine += vec3(1.0, 0.66, 0.30) * f * pow(max(dot(n, normalize(l + vec3(0.0, 0.0, 1.0))), 0.0), 30.0) * (s.gloss * 0.4 + wetness); }
	vec3 c = s.alb * lit + shine; c *= 0.86 + 0.28 * fbm(p * 0.006 + 8.0); c = c * (2.51 * c + 0.03) / (c * (2.43 * c + 0.59) + 0.14); COLOR = vec4(sqrt(clamp(c, 0.0, 1.0)), 1.0);
	}
}
