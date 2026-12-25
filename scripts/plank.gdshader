shader_type canvas_item;
// A PLANK OF OILED WALNUT (2026-12-25): the card games' hanging sign and the rail their cards stand on (scripts/card_parts.gd).
// Lit from the upper left like everything on the boards; drawn over one plain rectangle.
uniform vec2 full = vec2(400.0, 90.0);        // its size in units
uniform float corner = 14.0;
uniform float edge = 7.0;                     // the width of its rounded-over edge
uniform float seed = 0.0;
uniform vec3 dark : source_color = vec3(0.17, 0.085, 0.045);
uniform vec3 pale : source_color = vec3(0.42, 0.235, 0.125);
varying vec2 at;

float h2(vec2 p) { p = fract(p * vec2(123.34, 345.45)); p += dot(p, p + 34.345); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y); }
float box(vec2 p) { vec2 q = abs(p - full * 0.5) - full * 0.5 + corner; return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - corner; }

void vertex() { at = VERTEX; }

void fragment() {
	float d = box(at);
	vec2 g = vec2(box(at + vec2(0.7, 0.0)) - box(at - vec2(0.7, 0.0)), box(at + vec2(0.0, 0.7)) - box(at - vec2(0.0, 0.7))) / 1.4;
	vec2 w = vec2(at.x * 0.006, at.y * 0.055) + seed;
	float bend = vn(w * vec2(1.0, 0.5) + 3.0) * 3.4 + vn(vec2(at.x * 0.018, at.y * 0.02) + seed) * 1.2;
	float ring = 0.5 + 0.5 * sin((w.y + bend) * 9.0);
	float fibre = vn(vec2(at.x * 0.05, at.y * 1.5) + seed * 7.0);
	float pore = smoothstep(0.70, 0.95, vn(vec2(at.x * 0.09, at.y * 2.2) + 40.0));
	vec3 c = mix(dark, pale, clamp(0.16 + 0.62 * ring * (0.55 + 0.45 * fibre) + 0.18 * fibre, 0.0, 1.0)) * (1.0 - 0.30 * pore);
	float r = clamp(1.0 + d / edge, 0.0, 1.0);                // 0 on the flat, 1 at the very edge
	vec3 n = normalize(vec3(g * r * 1.5 + vec2(0.0, (fibre - 0.5) * 0.10), 1.0));
	vec3 l = normalize(vec3(-0.42, -0.62, 0.66));
	float lit = max(dot(n, l), 0.0);
	float shine = pow(max(dot(n, normalize(l + vec3(0.0, 0.0, 1.0))), 0.0), 42.0);
	c = c * (0.34 + 1.02 * lit) + vec3(1.0, 0.84, 0.60) * shine * 0.20;
	c *= 1.08 - 0.22 * at.y / full.y;
	COLOR = vec4(c, clamp(0.5 - d, 0.0, 1.0) * COLOR.a);
}
