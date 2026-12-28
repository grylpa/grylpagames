shader_type spatial;
render_mode unshaded, cull_back;
// A parcel of the opening poster (menu_world.gd): a cardboard box with tape, a label and the game's two cards on its lid, as the hall's picture paints
// the ones standing about (devtools/scenes/sortingrobots.glsl). `half_size`: half its size; `signs`: which letter, number or shape each card shows.
#include "res://scripts/scene_body.gdshaderinc"
#include "res://sortingrobots/scripts/menu_hall.gdshaderinc"
uniform sampler2D grain : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform vec3 half_size = vec3(0.86, 0.36, 0.52);
uniform ivec2 signs = ivec2(0, 1);
uniform float id = 0.0;
uniform vec2 scan = vec2(0.0);              // the scanner's line, over its lid and down its front: how far along (0 .. 1), how bright
varying vec3 own;
varying vec3 own_n;
varying vec3 wpos;
varying vec3 wn;

void vertex() {
	own = VERTEX;
	own_n = NORMAL;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}

float slab(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

float star(vec2 p, float r, float rf) {
	vec2 k1 = vec2(0.809016994, -0.587785252);
	vec2 k2 = vec2(-k1.x, k1.y);
	p.x = abs(p.x);
	p -= 2.0 * max(dot(k1, p), 0.0) * k1;
	p -= 2.0 * max(dot(k2, p), 0.0) * k2;
	p.x = abs(p.x);
	p.y -= r;
	vec2 ba = rf * vec2(-k1.y, k1.x) - vec2(0.0, 1.0);
	float h = clamp(dot(p, ba) / dot(ba, ba), 0.0, r);
	return length(p - ba * h) * sign(p.y * ba.x - p.x * ba.y);
}

// 0 A, 1 a star, 2 7, 3 a disc, 4 a square, 5 E, 6 a triangle, 7 4
float glyph(vec2 u, int g) {
	float w = 0.030;
	if (g == 0) {
		return min(min(seg(u, vec2(-0.13, -0.17), vec2(0.0, 0.18)), seg(u, vec2(0.13, -0.17), vec2(0.0, 0.18))), seg(u, vec2(-0.08, -0.05), vec2(0.08, -0.05))) - w;
	}
	if (g == 1) {
		return star(u, 0.215, 0.45);
	}
	if (g == 2) {
		return min(seg(u, vec2(-0.12, 0.17), vec2(0.12, 0.17)), seg(u, vec2(0.12, 0.17), vec2(-0.04, -0.18))) - w;
	}
	if (g == 3) {
		return length(u) - 0.185;
	}
	if (g == 4) {
		return abs(slab(u, vec2(0.17), 0.02)) - w * 0.9;
	}
	if (g == 5) {
		return min(min(seg(u, vec2(-0.10, -0.17), vec2(-0.10, 0.17)), min(seg(u, vec2(-0.10, 0.17), vec2(0.11, 0.17)), seg(u, vec2(-0.10, -0.17), vec2(0.11, -0.17)))), seg(u, vec2(-0.10, 0.0), vec2(0.07, 0.0))) - w;
	}
	if (g == 6) {
		vec2 v = u + vec2(0.0, 0.03);
		return max(abs(v.x) * 0.866 + v.y * 0.5, -v.y) - 0.115;
	}
	return min(min(seg(u, vec2(0.06, -0.18), vec2(0.06, 0.18)), seg(u, vec2(0.06, 0.18), vec2(-0.13, -0.06))), seg(u, vec2(-0.13, -0.06), vec2(0.14, -0.06))) - w;
}

vec3 ink_of(int g) {
	return g == 1 ? vec3(0.95, 0.66, 0.05) : (g == 3 ? vec3(0.10, 0.46, 0.95) : (g == 6 ? vec3(0.16, 0.72, 0.22) : (g == 4 ? vec3(0.92, 0.16, 0.10) : vec3(0.92, 0.91, 0.86))));
}

float h11(float x) {
	return fract(sin(x * 91.17 + 3.1) * 4373.57);
}

void fragment() {
	if (hidden(SCREEN_UV, -VERTEX.z)) {
		discard;
	}
	vec3 n = normalize(wn);
	vec3 m = normalize(own_n);
	vec3 b = half_size;
	vec3 l = own;
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - wpos);
	vec2 u = abs(m.y) > 0.6 ? l.xz : (abs(m.x) > 0.6 ? l.zy : l.xy);
	float soft_px = max(fwidth(u.x), fwidth(u.y)) * 0.8;
	float big = texture(grain, u * 0.45 + id * 0.17).r;
	float fine = texture(grain, u * vec2(2.4, 0.5) + id * 0.31).r;
	vec3 alb = mix(vec3(0.42, 0.235, 0.105), vec3(0.54, 0.335, 0.165), h11(id + 0.3)) * (0.72 + 0.34 * big + 0.16 * fine);
	alb *= 1.0 + 0.05 * sin(u.x * 150.0) * smoothstep(0.03, 0.008, soft_px);                                      // the corrugation showing through
	float gloss = 0.06;
	float tape = abs(m.x) > 0.6 ? 0.0 : smoothstep(0.075 + soft_px, 0.075 - soft_px, abs(l.x));
	if (abs(m.y) < 0.6) {
		tape *= step(b.y * 0.30, l.y);
	}
	alb = mix(alb, vec3(0.62, 0.46, 0.25), tape * 0.75);
	gloss += 0.25 * tape;
	vec3 ed = b - abs(l);
	float e2 = min(max(ed.x, ed.y), min(max(ed.y, ed.z), max(ed.x, ed.z)));
	alb = mix(alb, vec3(0.66, 0.49, 0.31), 0.6 * smoothstep(0.035, 0.0, e2) * (0.4 + 0.6 * fine));
	if (m.z > 0.6) {
		vec2 c = l.xy - vec2(b.x * 0.52, -b.y * 0.12);
		vec2 e = abs(c) - vec2(0.17, 0.125);
		if (max(e.x, e.y) < 0.0) {
			alb = vec3(0.74, 0.73, 0.69);
			if (c.y < 0.03 && c.y > -0.09 && abs(c.x) < 0.13) {
				alb *= mix(step(0.45, h11(floor(c.x * 90.0) + id)) * 0.9 + 0.1, 0.55, smoothstep(0.006, 0.014, soft_px));
			} else if (abs(c.x) < 0.12 && fract(c.y * 26.0) < 0.4) {
				alb *= 0.45;
			}
		}
	}
	if (m.y > 0.6) {
		int g = l.x < 0.0 ? signs.x : signs.y;
		vec2 q = vec2(abs(l.x) - 0.43, -l.z);
		if (l.x < 0.0) {
			q.x = -q.x;
		}
		float c = slab(q, vec2(0.335, 0.40), 0.05);
		float on = smoothstep(soft_px, -soft_px, c);
		vec3 card = mix(vec3(0.022, 0.026, 0.040), vec3(0.80, 0.77, 0.68), smoothstep(0.026 + soft_px, 0.026 - soft_px, abs(c + 0.045)));
		float s = glyph(q / vec2(1.12, 1.25), g) * 1.15;
		card = mix(card, ink_of(g), smoothstep(soft_px, -soft_px, s));
		alb = mix(alb, card, on);
		gloss = mix(gloss, 0.35, on);
	}
	float ds = max(dot(n, sun), 0.0);
	vec3 falls;
	vec3 back;
	hall_light(wpos, n, to_eye, 24.0, falls, back);
	falls *= smoothstep(-5.2, -3.7, wpos.z) + smoothstep(1.6, 2.2, abs(wpos.x));                // (dark in the tunnel)
	float low = 0.62 + 0.38 * smoothstep(-b.y, -b.y + 0.35, l.y);
	vec3 li = sun_light * ds * sun_least + sky_light * (1.0 + 0.50 * n.y) * low + falls * low
		+ fill * (0.45 + 0.75 * max(dot(n, normalize(to_eye + vec3(-0.45, 0.55, 0.0))), 0.0)) * low;
	vec3 c = alb * li;
	c += gloss * back;
	c = c * (2.51 * c + 0.03) / (c * (2.43 * c + 0.59) + 0.14);
	c = sqrt(clamp(c, 0.0, 1.0));
	if (scan.y > 0.0 && max(m.y, m.z) > 0.6) {
		float off = abs((m.y > 0.6 ? l.z + b.z : 2.0 * b.z + b.y - l.y) - scan.x * 2.0 * (b.z + b.y));
		c = mix(c, vec3(1.0, 0.20, 0.10), scan.y * 0.55 * exp(-off * 9.0));
		c = mix(c, vec3(1.0, 0.66, 0.52), scan.y * (1.0 - smoothstep(0.012, 0.030, off)));
	}
	ALBEDO = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));       // (the engine turns it back)
}
