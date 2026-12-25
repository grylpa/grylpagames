shader_type canvas_item;

// THE TABLECLOTH under Polka Dots' tray (2026-12-25; after the slate linen it was): a deep blue linen with a polka dot of its own woven in, only a little
// lighter than the cloth and smaller than any dot of the game, so it never competes with what is read on the tray. Drawn once (main.gd).

uniform vec2 size = vec2(680.0, 788.0);

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y); }
// the cloth lies in long soft folds
float lie(vec2 p) { return 26.0 * vn(vec2(p.x * 0.0052 + p.y * 0.0030, p.y * 0.0017) + 3.0) + 9.0 * vn(p * vec2(0.013, 0.007) + 7.0); }

void fragment() {
	vec2 p = UV * size; float h = lie(p); vec2 g = vec2(lie(p + vec2(1.5, 0.0)) - h, lie(p + vec2(0.0, 1.5)) - h) / 1.5; vec2 q = p + g * 16.0;
	vec2 c = q / 3.0; vec2 cell = floor(c); vec2 f = fract(c) * 2.0 - 1.0; bool warp = mod(cell.x + cell.y, 2.0) > 0.5; float across = warp ? f.x : f.y; float along = warp ? f.y : f.x;
	float own = vn(warp ? vec2(cell.x * 1.7, q.y / 46.0) : vec2(q.x / 46.0, cell.y * 1.7 + 50.0)); float weave = 0.70 + 0.40 * (1.0 - across * across * 0.75 - along * along * 0.40) - 0.10 * across + 0.24 * (own - 0.5);
	vec2 s = q / vec2(34.0, 29.4); s.x += 0.5 * mod(floor(s.y), 2.0); vec2 o = (fract(s) - 0.5) * vec2(34.0, 29.4); float dot_ = smoothstep(6.4, 5.4, length(o) + 0.5 * (own - 0.5));
	vec3 n = normalize(vec3(-g * 1.5, 1.0)); float lit = dot(n, normalize(vec3(-0.50, -0.62, 0.62))) / 0.62; vec2 v = UV - vec2(0.36, 0.26); float pool = 1.22 - 0.95 * dot(v, v);
	COLOR = vec4(mix(vec3(0.075, 0.125, 0.235), vec3(0.125, 0.190, 0.320), dot_) * weave * clamp(lit, 0.3, 1.7) * pool, 1.0);
}
