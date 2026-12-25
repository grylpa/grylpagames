shader_type canvas_item;
// THE HALL'S DECK (2026-12-24; it was flat dark squares): big steel plates let into the floor -- each a shade and a finish of its
// own: brushed, or with raised treads -- bevelled seams, a screw at every corner, scuffs and scratches where feet pass, a raised
// curb round it all. NEUTRAL slate and DARK on purpose (the aliens' colors are what is judged), and nothing round that could
// pass for a gate. The form is a height, the light falls on it from the upper left like on the aliens. Drawn once (StillGround).
uniform vec2 size = vec2(660.0, 600.0);
uniform float plate = 165.0;
varying vec2 p;

float h1(vec2 q) { q = fract(q * vec2(123.34, 456.21)); q += dot(q, q + 45.32); return fract(q.x * q.y); }
float vn(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1.0, 0.0)), f.x), mix(h1(i + vec2(0.0, 1.0)), h1(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 q) { return 0.5 * vn(q) + 0.28 * vn(q * 2.1 + 7.0) + 0.15 * vn(q * 4.3 + 3.0) + 0.07 * vn(q * 8.7); }

float edge_in(vec2 q) { return min(min(q.x, size.x - q.x), min(q.y, size.y - q.y)); }

float height(vec2 q) {
	float in_d = edge_in(q);
	float curb = smoothstep(9.0, 6.0, in_d) * 4.0 * smoothstep(0.0, 2.5, in_d);
	vec2 cell = floor(q / plate);
	vec2 f = fract(q / plate) * plate;
	vec2 e = min(f, plate - f);
	float d = min(e.x, e.y);
	float h = 1.6 * smoothstep(0.4, 3.4, d);                                                   // the plate's bevelled edge
	float kind = h1(cell + 3.7);
	if (kind > 0.52) {                                                                         // treads: short raised bars, crossing
		vec2 t = f / 13.0;
		vec2 c = floor(t);
		vec2 g = fract(t) - 0.5;
		float s = mod(c.x + c.y, 2.0) < 0.5 ? 1.0 : -1.0;
		g = vec2(g.x + s * g.y, g.y - s * g.x) * 0.7071;
		float bar = length(vec2(max(abs(g.x) - 0.26, 0.0), g.y)) - 0.075;
		h += 0.75 * smoothstep(0.075, -0.03, bar) * smoothstep(13.0, 15.0, d);
	}
	vec2 sc = e - 9.0;
	float r = length(sc);
	h += 0.9 * smoothstep(4.0, 2.8, r) - 0.8 * smoothstep(1.0, 0.4, abs(sc.x + sc.y) * 0.7) * smoothstep(3.0, 2.4, r);   // screws
	return h * smoothstep(5.0, 9.0, in_d) + curb;
}

void vertex() { p = VERTEX; }

void fragment() {
	vec2 e = vec2(0.6, 0.0);
	vec2 grad = vec2(height(p + e.xy) - height(p - e.xy), height(p + e.yx) - height(p - e.yx)) / 1.2;
	vec2 cell = floor(p / plate);
	float tone = h1(cell + 11.0);
	bool across = h1(cell + 5.0) > 0.5;
	vec2 br = across ? p.yx : p;
	float brush = vn(vec2(br.x * 0.035, br.y * 1.9)) * 0.6 + vn(vec2(br.x * 0.012, br.y * 0.7) + 9.0) * 0.4;
	float grime = fbm(p / 58.0);
	float wear = smoothstep(0.52, 0.72, fbm(p / 90.0 + 21.0));
	float scr = 0.0;                                                                           // a few long scratches
	for (int i = 0; i < 14; i++) {
		float k = float(i);
		vec2 o = vec2(h1(vec2(k, 1.0)), h1(vec2(k, 2.0))) * size;
		float an = h1(vec2(k, 3.0)) * 6.2832;
		vec2 dir = vec2(cos(an), sin(an));
		vec2 q = p - o;
		float al = dot(q, dir);
		float ln = 22.0 + 50.0 * h1(vec2(k, 4.0));
		scr = max(scr, smoothstep(1.1, 0.2, abs(dot(q, vec2(-dir.y, dir.x)) + 5.0 * sin(al / 38.0 + k))) * smoothstep(ln, ln * 0.5, abs(al)));
	}
	vec3 n = normalize(vec3(-grad * 0.95 + vec2(0.0, (brush - 0.5) * 0.10) , 1.0));
	const vec3 L = vec3(-0.4208, -0.6211, 0.6612);
	const vec3 H = vec3(-0.2309, -0.3408, 0.9113);
	vec3 base = vec3(0.178, 0.187, 0.212) * (0.86 + 0.28 * tone) * (0.84 + 0.30 * brush) * (0.72 + 0.52 * grime);
	base = mix(base, base * 1.28 + 0.012, wear * 0.55) + scr * 0.050;
	float d = max(dot(n, L), 0.0);
	float gloss = pow(max(dot(n, H), 0.0), 26.0) * (0.09 + 0.10 * wear) * (0.6 + 0.8 * brush);
	vec2 uv = p / size;
	float pool = 0.80 + 0.42 * exp(-dot(uv - vec2(0.42, 0.40), uv - vec2(0.42, 0.40)) * 3.2);    // the hall's lamps overhead
	vec3 c = (base * (0.30 + 1.02 * d) + gloss * vec3(0.85, 0.92, 1.0)) * pool;
	float in_d = edge_in(p);
	c *= mix(0.55, 1.0, smoothstep(8.0, 24.0, in_d) + (in_d < 9.0 ? 1.0 : 0.0));                 // the curb's shade on the floor
	float seam = min(min(mod(p.x, plate), plate - mod(p.x, plate)), min(mod(p.y, plate), plate - mod(p.y, plate)));
	c *= mix(0.42, 1.0, smoothstep(0.2, 1.8, seam));
	// guide lights let into the curb
	float run = abs(p.x - size.x * 0.5) / size.x > abs(p.y - size.y * 0.5) / size.y ? p.y : p.x;
	float lamp = smoothstep(4.5, 3.4, abs(mod(run, 34.0) - 17.0)) * smoothstep(1.6, 0.9, abs(in_d - 4.4));
	float halo = exp(-length(vec2(abs(mod(run, 34.0) - 17.0) * 0.55, max(0.0, in_d - 4.4))) / 7.0);
	c += vec3(0.72, 0.84, 1.0) * (lamp * 0.95 + halo * 0.075);
	COLOR = vec4(c, 1.0);
}
