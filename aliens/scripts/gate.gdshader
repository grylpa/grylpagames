shader_type canvas_item;
// A GATE set into the deck (2026-12-24; it was two flat discs): a heavy steel ring round a sunk queue floor -- brushed in circles,
// jointed, with a lamp at each joint and a paler lane where the aliens stand -- and in its middle the BOARDING PAD, raised, its
// face a lit lattice under glass inside a bright ring. Neutral like the deck. Lit from the upper left. Drawn once (StillGround);
// what breathes or marks a legal drop is drawn live over it (field.gd).
uniform float r_in = 57.0;
uniform float r_out = 118.0;
uniform float lane = 88.0;
uniform float lane_w = 26.0;
varying vec2 p;

float h1(vec2 q) { q = fract(q * vec2(123.34, 456.21)); q += dot(q, q + 45.32); return fract(q.x * q.y); }
float vn(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1.0, 0.0)), f.x), mix(h1(i + vec2(0.0, 1.0)), h1(i + vec2(1.0, 1.0)), f.x), f.y);
}

const float JOINTS = 12.0;

float height(vec2 q) {
	float r = length(q);
	float h = 5.0 * smoothstep(r_out + 6.0, r_out + 2.5, r) - 4.2 * smoothstep(r_out - 4.0, r_out - 8.0, r);     // the outer ring's lip, the floor sunk in it
	float a = atan(q.y, q.x) / 6.28318 * JOINTS;
	float off = abs(fract(a) - 0.5) - 0.5;
	float gap = abs(off) * 6.28318 / JOINTS * r;
	float on_floor = smoothstep(r_out - 7.0, r_out - 10.0, r) * smoothstep(r_in + 5.0, r_in + 8.0, r);
	h -= 1.1 * smoothstep(1.8, 0.5, gap) * on_floor;                                           // the floor's joints
	h -= 0.7 * smoothstep(1.4, 0.4, abs(abs(r - lane) - lane_w * 0.5)) * on_floor;              // the lane's two grooves
	float mid = abs(fract(a) - 0.5) * 6.28318 / JOINTS * r;
	float bolt = length(vec2(mid, r - (r_out - 1.0)));
	h += 1.4 * smoothstep(3.0, 1.6, bolt);                                                     // a bolt on the ring between two lamps
	h += 6.0 * smoothstep(r_in + 5.0, r_in + 0.5, r) - 1.6 * smoothstep(r_in - 5.0, r_in - 7.0, r);              // the pad, its face a little sunk
	return h;
}

float lattice(vec2 q) {                                                                        // squares set cornerwise, their thin edges
	q = vec2(q.x + q.y, q.x - q.y) * 0.7071 / 9.0;
	vec2 g = abs(fract(q) - 0.5);
	return smoothstep(0.38, 0.47, max(g.x, g.y));
}

void vertex() { p = VERTEX; }

void fragment() {
	float r = length(p);
	vec2 e = vec2(0.6, 0.0);
	vec2 grad = vec2(height(p + e.xy) - height(p - e.xy), height(p + e.yx) - height(p - e.yx)) / 1.2;
	const vec3 L = vec3(-0.4208, -0.6211, 0.6612);
	const vec3 H = vec3(-0.2309, -0.3408, 0.9113);
	vec3 n = normalize(vec3(-grad * 0.8, 1.0));
	vec2 dir = p / max(r, 0.01);
	float ang = atan(p.y, p.x);
	float brush = vn(vec2(r * 1.7, ang * 3.0)) * 0.6 + vn(vec2(r * 0.6, ang * 2.0 + 5.0)) * 0.4;
	float grime = 0.5 * vn(p / 31.0 + 4.0) + 0.3 * vn(p / 13.0) + 0.2 * vn(p / 5.0);
	// steel brushed in circles shines in two opposite wedges, toward and away from the light
	float wedge = pow(abs(dot(dir, normalize(L.xy))), 6.0);
	float on_ring = smoothstep(r_out - 7.0, r_out - 5.0, r);
	float on_pad = smoothstep(r_in + 4.0, r_in + 1.0, r);
	vec3 base = vec3(0.235, 0.245, 0.275);
	base = mix(base, vec3(0.50, 0.52, 0.57), on_ring);
	base = mix(base, vec3(0.42, 0.44, 0.49), on_pad);
	float in_lane = smoothstep(lane_w * 0.5, lane_w * 0.5 - 1.5, abs(r - lane));
	base *= (0.80 + 0.36 * brush) * (0.74 + 0.46 * grime) * (1.0 + 0.22 * in_lane);
	float d = max(dot(n, L), 0.0);
	vec3 c = base * (0.28 + 0.98 * d) + vec3(0.88, 0.94, 1.0) * (pow(max(dot(n, H), 0.0), 30.0) * 0.16 + wedge * (0.055 + 0.10 * on_ring) * (0.5 + brush));
	// shade: the ring's on the sunk floor from the upper left, the pad's falling to the lower right
	float fl = (1.0 - on_ring) * (1.0 - on_pad);
	c *= 1.0 - fl * 0.55 * smoothstep(20.0, 0.0, (r_out - 7.0) - length(p + vec2(-5.0, -7.5)));
	c *= 1.0 - fl * 0.60 * smoothstep(9.0, -3.0, length(p - vec2(5.0, 7.5)) - r_in);
	// the lamps in the joints, on the floor just inside the ring
	float a = ang / 6.28318 * JOINTS;
	float gap = abs(abs(fract(a) - 0.5) - 0.5) * 6.28318 / JOINTS * r;
	float ld = length(vec2(gap, r - (r_out - 14.0)));
	c += vec3(0.75, 0.87, 1.0) * (smoothstep(2.9, 1.7, ld) * 0.9 + exp(-ld / 6.0) * 0.16);
	// the pad's face: glass over a lit lattice, brightest at its heart; a bright ring round it
	float face = smoothstep(r_in - 6.0, r_in - 7.5, r);
	float q = clamp(r / r_in, 0.0, 1.0);
	vec3 glass = vec3(0.150, 0.160, 0.190) + vec3(0.62, 0.68, 0.80) * (1.0 - q) * (1.0 - q) * 0.62 + vec3(0.70, 0.78, 0.92) * lattice(p) * (0.22 * (1.0 - q * 0.75));
	glass += 0.10 * smoothstep(0.5, 0.0, abs(dot(p, vec2(0.62, 0.78)) / r_in + 0.42)) * smoothstep(1.0, 0.7, q);     // a sheen across the glass
	glass *= mix(0.55, 1.0, smoothstep(0.0, 9.0, r_in - 6.0 - length(p + vec2(-2.0, -3.0)) + 4.0));
	c = mix(c, glass, face);
	float tube = abs(r - (r_in - 3.4));
	c = mix(c, vec3(0.93, 0.96, 1.0), smoothstep(1.9, 1.0, tube));
	c += vec3(0.72, 0.82, 1.0) * exp(-tube / 5.5) * 0.24;
	float a_out = smoothstep(r_out + 6.4, r_out + 5.2, r);
	float shade = 0.55 * smoothstep(r_out + 17.0, r_out + 3.0, length(p - vec2(4.0, 6.0)));
	COLOR = vec4(c * a_out, max(a_out, shade * (1.0 - a_out)));
	if (a_out < 1.0) {
		float al = a_out + shade * (1.0 - a_out);
		COLOR = vec4(c * a_out / max(al, 0.001), al);
	}
}
