shader_type canvas_item;

// ENAMELWARE (2026-12-25): Polka Dots' board is a big enameled tray, its letters stand on saucers of the same set (enamel_dish.gd). A dish is one
// rounded shape: a rolled white rim, a wall going down, an all but level floor in the level's color -- its height gives the light, the gloss and the
// shadow it throws on the cloth. The floor is where the dots are read: nothing on it but a sheen of a few percent. Drawn once (DrawnOnce).

uniform vec2 size = vec2(600.0, 600.0);      // the dish
uniform float margin_ = 40.0;                // the cloth round it that takes its shadow
uniform float round_ = 60.0;                 // its corners' radius (half its side: a round one)
uniform float rim = 13.0;                    // the rolled rim's width, and the wall's inside it
uniform float wall = 20.0;
uniform vec3 hue = vec3(0.7, 0.05, 0.04);
uniform float seed = 0.0;

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y); }
float edge(vec2 p) { vec2 q = abs(p) - size * 0.5 + round_; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round_; }
// how high the dish is `d` in from its edge (d negative inside), in board units
float high(float d) {
	float t = clamp((-d - rim * 0.5) / (rim * 0.5), -1.0, 1.0); float roll = 6.0 + rim * 0.42 * sqrt(max(1.0 - t * t, 0.0));
	float w = clamp((-d - rim * 0.86) / wall, 0.0, 1.0); float slope = 7.4 * (1.0 - w * w * (3.0 - 2.0 * w));
	return max(-d < rim ? roll : 0.0, slope);
}
// what the glaze reflects: a tall window up on the left, four panes, and the pale room round it
vec3 room(vec3 r) {
	vec2 q = r.xy / max(r.z, 0.15); vec2 w = q - vec2(-0.62, -0.72); w = mat2(vec2(0.93, 0.36), vec2(-0.36, 0.93)) * w;
	vec2 a = abs(w) - vec2(0.24, 0.36); float pane = smoothstep(0.05, -0.02, max(a.x, a.y)) * smoothstep(0.012, 0.035, abs(w.x)) * smoothstep(0.012, 0.035, abs(w.y + 0.04));
	return vec3(1.0, 0.96, 0.88) * pane * 2.6 + mix(vec3(0.10, 0.09, 0.085), vec3(0.30, 0.31, 0.33), clamp(0.5 - 0.6 * q.y - 0.3 * q.x, 0.0, 1.0));
}

void fragment() {
	vec2 full = size + 2.0 * margin_; vec2 p = UV * full - full * 0.5; float d = edge(p); float px = max(fwidth(p.x), 0.001);
	vec2 e = vec2(0.6, 0.0); vec2 g = vec2(edge(p + e.xy) - edge(p - e.xy), edge(p + e.yx) - edge(p - e.yx)) / 1.2;
	float slope = (high(d + 0.5) - high(d - 0.5));
	vec2 dent = vec2(vn(p * 0.011 + seed) - vn(p * 0.011 + seed + vec2(0.12, 0.0)), vn(p * 0.011 + seed) - vn(p * 0.011 + seed + vec2(0.0, 0.12)));
	vec3 n = normalize(vec3(-slope * g * 1.5 + dent * 0.16, 1.0));
	vec3 sun = normalize(vec3(-0.50, -0.62, 0.62)); float lit = max(dot(n, sun), 0.0) / sun.z;
	// white on the rim and just over its inner side, the color below; the two glazes meet in a slightly wandering line
	float seam = -d - rim * 1.12 - 1.1 * (vn(p * 0.05 + seed) - 0.5); float white = smoothstep(px, -px, seam);
	float speck = smoothstep(0.985, 0.995, h21(floor(p / 1.6) + seed)) * 0.10; vec3 alb = mix(hue * (0.99 + 0.02 * vn(p * 0.012 + seed)) * (1.0 + speck), vec3(0.80, 0.775, 0.71), white);
	// the glaze pools darker at the foot of the wall
	float foot = smoothstep(rim + wall + 16.0, rim + wall - 3.0, -d) * smoothstep(rim * 1.1, rim + wall * 0.55, -d); alb *= 1.0 - 0.20 * foot;
	// a few old chips on the rim, down to the dark iron with a thread of rust
	for (int i = 0; i < 3; i++) { float a = 6.2831853 * h21(vec2(float(i) + 0.5, seed + 2.0)); vec2 dir = vec2(cos(a), sin(a)); vec2 at = dir * size; for (int k = 0; k < 9; k++) { at -= dir * max(edge(at), 0.0); } at -= dir * rim * (0.36 + 0.4 * h21(vec2(float(i), seed)));
		float c = length((p - at) * vec2(1.0, 1.25)) - rim * (0.16 + 0.20 * h21(vec2(float(i) + 3.0, seed))) + 2.6 * (vn(p * 0.55 + seed) - 0.5); alb = mix(alb, vec3(0.42, 0.17, 0.06), smoothstep(1.4, 0.2, c) * 0.75); alb = mix(alb, vec3(0.035, 0.035, 0.045), smoothstep(0.5, -0.5, c)); }
	// the shadow the rim throws on its own floor
	float over = high(edge(p - vec2(8.0, 10.0))); float own = smoothstep(2.0, 8.0, over - high(d)) * smoothstep(rim * 1.4, rim + wall, -d);
	vec3 amb = vec3(0.40, 0.42, 0.46); vec3 col = alb * (amb + vec3(0.68, 0.64, 0.57) * lit * (1.0 - 0.55 * own));
	vec3 r = reflect(vec3(0.0, 0.0, -1.0), n); float fres = 0.045 + 0.55 * pow(1.0 - clamp(n.z, 0.0, 1.0), 2.0); col += room(r) * fres * (1.0 - 0.5 * own);
	vec3 half_ = normalize(sun + vec3(0.0, 0.0, 1.0)); col += vec3(1.0, 0.95, 0.86) * pow(max(dot(n, half_), 0.0), 190.0) * 0.9 * step(0.02, abs(slope));
	// its shadow on the cloth: tight and dark where it touches, long and soft away from the window
	float inside = smoothstep(px * 0.7, -px * 0.7, d); float s1 = smoothstep(9.0, -5.0, edge(p - vec2(3.0, 4.0))) * 0.55; float s2 = smoothstep(26.0, -14.0, edge(p - vec2(11.0, 14.0))) * 0.50; float shade = 1.0 - (1.0 - s1) * (1.0 - s2);
	float a = inside + shade * (1.0 - inside); COLOR = vec4(col * inside / max(a, 0.001), a);
}
