shader_type canvas_item;
// A SOLID, GLAZED PIECE ON A SLATE CARD (2026-12-25): the shapes of Dino N-Back, which were flat outlines on black. The shape is a
// distance field; its height -- a rounded edge up to a gently domed top -- is lit from the upper left. The COLOR IS THE QUESTION
// at half the levels, so the top keeps it plain and only the edge and a small highlight depart from it.
uniform int form = 0;                         // 0 circle, 1 square, 2 triangle, 3 star, 4 plus, 5 hexagon, 6 pentagon, -1 none
uniform vec4 tone : source_color = vec4(1.0);
uniform vec2 full = vec2(100.0);
varying vec2 at;

float h2(vec2 p) { p = fract(p * vec2(123.34, 345.45)); p += dot(p, p + 34.345); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y); }
float ngon(vec2 p, float r, float n) {        // r: to its corners, one of them up
	float a = atan(p.x, -p.y); float s = TAU / n; float b = a - s * floor(a / s) - s * 0.5;
	vec2 q = length(p) * vec2(cos(b), abs(sin(b))); float ap = r * cos(s * 0.5); float hs = r * sin(s * 0.5);
	return q.x < ap || q.y < hs ? (q.y < hs ? q.x - ap : length(q - vec2(ap, hs)) * (q.x > ap ? 1.0 : -1.0)) : length(q - vec2(ap, hs));
}
float star(vec2 p, float r, float rf) {
	p.y = -p.y; vec2 k1 = vec2(0.809016994, -0.587785252); vec2 k2 = vec2(-k1.x, k1.y); p.x = abs(p.x);
	p -= 2.0 * max(dot(k1, p), 0.0) * k1; p -= 2.0 * max(dot(k2, p), 0.0) * k2; p.x = abs(p.x); p.y -= r;
	vec2 ba = rf * vec2(-k1.y, k1.x) - vec2(0.0, 1.0); float h = clamp(dot(p, ba) / dot(ba, ba), 0.0, r);
	return length(p - ba * h) * sign(p.y * ba.x - p.x * ba.y);
}
float rect(vec2 p, vec2 b) { vec2 d = abs(p) - b; return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0); }
// p in shares of the card, 0 its center; every shape a rounded one, sized to LOOK as large as the others
float shape(vec2 p) {
	if (form == 0) { return length(p) - 0.375; }
	if (form == 1) { return rect(p, vec2(0.295)) - 0.030; }
	if (form == 2) { return ngon(p - vec2(0.0, 0.105), 0.420, 3.0) - 0.030; }
	if (form == 3) { return star(p - vec2(0.0, 0.030), 0.405, 0.50) - 0.026; }
	if (form == 4) { return min(rect(p, vec2(0.375, 0.115)), rect(p, vec2(0.115, 0.375))) - 0.024; }
	if (form == 5) { return ngon(p, 0.375, 6.0) - 0.028; }
	return ngon(p - vec2(0.0, 0.030), 0.390, 5.0) - 0.028;
}
float height(vec2 p) { float e = clamp(-shape(p) / 0.055, 0.0, 1.0); return 0.040 * sqrt(1.0 - (1.0 - e) * (1.0 - e)) - 0.10 * dot(p, p) * e; }

void vertex() { at = VERTEX; }

void fragment() {
	vec2 p = (at - full * 0.5) / full.y; vec3 l = normalize(vec3(-0.48, -0.62, 0.62));
	float grain = vn(p * 210.0); float cloud = vn(p * 5.0 + 9.0) * 0.6 + vn(p * 13.0) * 0.4;
	vec3 c = vec3(0.105, 0.125, 0.165) * (0.74 + 0.36 * cloud + 0.16 * grain);
	c *= 1.24 - 0.95 * dot(p, p) - 0.35 * (p.x + p.y);
	vec2 rim = full * 0.5 / full.y - abs(p); c *= 0.55 + 0.45 * smoothstep(0.0, 0.05, min(rim.x, rim.y));
	if (form >= 0) {
		float drop = shape(p - vec2(0.022, 0.034)); c *= 1.0 - 0.62 * smoothstep(0.050, -0.030, drop);
		float d = shape(p); float px = 0.75 / full.y; float e = 0.004;
		vec2 g = vec2(height(p + vec2(e, 0.0)) - height(p - vec2(e, 0.0)), height(p + vec2(0.0, e)) - height(p - vec2(0.0, e))) / (2.0 * e);
		vec3 n = normalize(vec3(-g, 1.0)); float lit = max(dot(n, l), 0.0); vec3 hv = normalize(l + vec3(0.0, 0.0, 1.0));
		vec3 b = tone.rgb * (0.34 + 1.02 * lit) + tone.rgb * 0.16 * max(dot(n, vec3(0.5, 0.7, 0.3)), 0.0);
		b += vec3(1.0, 0.97, 0.90) * (0.55 * pow(max(dot(n, hv), 0.0), 90.0) * smoothstep(0.02, 0.10, length(g)) + 0.05 * (0.4 - p.y));
		c = mix(c, b, smoothstep(px, -px, d));
	}
	COLOR = vec4(c, COLOR.a);
}
