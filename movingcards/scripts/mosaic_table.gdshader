shader_type canvas_item;
// THE TABLE OF MOVING CARDS (2026-12-26): a garden table seen from straight above, its top laid with small blue glass tiles inside an
// edge of pale stone. (The author liked the blue tiles and the moving light of a POOL tried here, "but the idea of a pool doesn't
// make sense": cards lie on a table.) Every tile is cut by hand -- its size, tone and tilt its own -- and catches the light from the
// upper left. Quiet on purpose: the backs of the cards are patterns to be followed, and nothing here looks like one. It never
// changes, so it is drawn once (StillGround); the sun drifting over it is a layer of its own (sunlight.gdshader).
// The rect runs past the screen's edges: `table` is the part of it on screen, in its own pixels (level.gd _dress_ground).
uniform vec2 size = vec2(680.0, 788.0);
uniform vec4 table = vec4(0.0, 0.0, 680.0, 788.0);
uniform vec3 edge = vec3(30.0, 60.0, 30.0);       // the stone's width at the sides, the top (the instruction line lies on it) and the foot
varying vec2 px;
float h2(vec2 p) { p = fract(p * vec2(123.34, 345.45)); p += dot(p, p + 34.345); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y); }
void vertex() { px = VERTEX; }
void fragment() {
	vec2 t = px - table.xy; vec2 a = vec2(edge.x, edge.y); vec2 b = table.zw - vec2(edge.x, edge.z); vec2 in_s = b - a;
	vec2 n = floor(in_s / 20.0 + 0.5); vec2 ce = in_s / n; vec2 q = t - a; vec2 out2 = max(a - t, t - b); float d = -max(out2.x, out2.y);
	vec3 o;
	if (d >= 0.0) {
		vec2 g = q / ce; vec2 id = floor(g); vec2 l = (fract(g) - 0.5) * ce; vec2 ci = min(id, n - 1.0 - id); float k = min(ci.x, ci.y);
		float r1 = h2(id); float r2 = h2(id + 41.0); float r3 = h2(id + 83.0); l -= (vec2(r2, r3) - 0.5) * 0.9; float an = (r1 - 0.5) * 0.10; l = vec2(l.x - an * l.y, l.y + an * l.x);
		vec2 hs = ce * 0.5 - vec2(0.70 + 0.45 * r3, 0.70 + 0.45 * r1); vec2 e = abs(l) - hs + 2.0; float s = length(max(e, 0.0)) + min(max(e.x, e.y), 0.0) - 2.0;
		vec3 c = mix(vec3(0.085, 0.400, 0.540), vec3(0.135, 0.500, 0.620), r1); c = mix(c, vec3(0.060, 0.300, 0.480), step(0.87, r2)); c = mix(c, vec3(0.190, 0.590, 0.670), step(0.94, r3));
		if (k < 0.5) c = vec3(0.055, 0.205, 0.375) * (0.90 + 0.25 * r1); else if (k < 1.5) c = mix(vec3(0.52, 0.72, 0.74), vec3(0.64, 0.80, 0.80), r1);
		float tilt = dot(l / hs, normalize(vec2(-0.55, -0.83))); float own = (r2 - 0.5) * 0.9 + (r3 - 0.5) * 0.5;       // which way the tile leans, and how much light it takes for it
		c *= 0.97 + 0.09 * own + 0.06 * tilt + 0.05 * vn(t * 0.9); c += vec3(0.75, 0.88, 0.90) * 0.15 * smoothstep(0.55, 1.1, tilt + own * 0.6) * smoothstep(0.2, -1.2, s);
		float rim = smoothstep(-2.4, -0.4, s); c *= 1.0 + rim * (0.30 * clamp(tilt, 0.0, 1.0) - 0.30 * clamp(-tilt, 0.0, 1.0));
		vec3 grout = vec3(0.30, 0.50, 0.56) * (0.90 + 0.16 * vn(t * 0.8)); grout *= 0.80 + 0.20 * smoothstep(0.0, 1.6, s);
		o = mix(c, grout, smoothstep(-0.35, 0.45, s)); o *= 0.56 + 0.44 * smoothstep(-1.0, 9.0, min(q.x, q.y) - 0.5); o *= 0.86 + 0.14 * smoothstep(0.0, 5.0, d);
	} else {
		// the stone edge: blocks with fine joints, mitered at the corners, rounded over where it meets the tiles
		float wx = edge.x; float wy = t.y < a.y ? edge.y : edge.z; bool across = out2.y / wy > out2.x / wx; float far = across ? out2.y : out2.x; float al = across ? q.x : q.y; float len = across ? in_s.x : in_s.y; float m = floor(len / 124.0 + 0.5); float sg = al / (len / m); float bl = floor(sg);
		float js = min(fract(sg), 1.0 - fract(sg)) * len / m; float mit = abs(out2.y / wy - out2.x / wx) * 24.0; if (al < 0.0 || al > len) js = mit; else js = min(js, mit + 1e3 * step(0.0, -min(out2.x, out2.y)));
		float course = 0.0; if (across && t.y < a.y) { js = min(js, abs(far - edge.y - 1.0)); course = step(edge.y + 1.0, far); }
		vec2 id = vec2(bl + 7.0 * course, across ? (t.y < a.y ? 1.0 : 2.0) : (t.x < a.x ? 3.0 : 4.0)); float n1 = 0.6 * vn(t * 0.035 + id * 9.0) + 0.4 * vn(t * 0.16 + id); float n2 = vn(t * 0.9);
		o = mix(vec3(0.800, 0.755, 0.660), vec3(0.900, 0.865, 0.775), n1) * (0.92 + 0.12 * h2(id + 3.0)) * (0.93 + 0.10 * n2); o *= 1.0 - 0.10 * smoothstep(0.80, 0.94, vn(t * 0.50 + 30.0));
		o *= 0.52 + 0.48 * smoothstep(0.3, 1.7, js); vec2 nr = across ? vec2(0.0, t.y < a.y ? 1.0 : -1.0) : vec2(t.x < a.x ? 1.0 : -1.0, 0.0); float lit = dot(nr, vec2(-0.55, -0.83)); float cv = smoothstep(9.0, 0.0, far); o *= 1.0 + 0.34 * cv * lit; o *= 0.70 + 0.30 * smoothstep(0.0, 1.6, far);
	}
	vec2 uv = (t / table.zw - 0.5) * vec2(1.0, table.w / table.z); o *= 0.86 + 0.26 / (1.0 + 2.4 * dot(uv, uv)); COLOR = vec4(o * vec3(1.03, 1.0, 0.96), 1.0);
}
