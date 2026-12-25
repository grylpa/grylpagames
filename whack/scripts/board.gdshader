shader_type canvas_item;
// THE FAIRGROUND BOX LOOKED DOWN INTO (2026-12-24; board_backdrop.gd says what it is and what it must never be): mown turf in two
// tones -- blade over blade, combed one way and then the other as a mower leaves it -- and round it a stuffed, striped bolster of
// red and cream cloth, tied in at every stripe, its shade on the grass. Nothing round and filled anywhere. Drawn once (StillGround).
uniform vec2 size = vec2(680.0, 788.0);
uniform float rail = 20.0;
uniform float seg = 44.0;
uniform float mown = 56.0;
varying vec2 p;

float h1(vec2 q) { q = fract(q * vec2(123.34, 456.21)); q += dot(q, q + 45.32); return fract(q.x * q.y); }
float vn(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1.0, 0.0)), f.x), mix(h1(i + vec2(0.0, 1.0)), h1(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 q) { return 0.52 * vn(q) + 0.27 * vn(q * 2.1 + 7.0) + 0.14 * vn(q * 4.3 + 3.0) + 0.07 * vn(q * 8.9); }

// blades: one tapering stroke in every small cell, several layers deep; returns its light, and how high it stands
vec2 blades(vec2 q, float lean) {
	vec2 best = vec2(0.30, 0.0);
	for (int l = 0; l < 5; l++) {
		float fl = float(l);
		vec2 s = vec2(2.7, 6.4);
		vec2 u = q / s + vec2(fl * 0.37, fl * 0.61);
		vec2 c = floor(u);
		for (int k = -1; k <= 1; k++) {
			vec2 cc = c + vec2(float(k), 0.0);
			float r = h1(cc + fl * 17.0);
			vec2 g = (u - cc - vec2(0.5)) * s;
			float t = clamp(0.5 - g.y / s.y, 0.0, 1.0);                                              // 0 at its root, 1 at its tip
			float x = g.x - (r - 0.5) * 2.2 - (lean + (h1(cc + 5.0) - 0.5) * 2.4) * t * t;
			float w = mix(1.05, 0.12, t);
			float on = smoothstep(w, w * 0.35, abs(x)) * step(0.02, t) * step(t, 0.98);
			float z = (fl + 1.0) / 5.0 * (0.4 + 0.6 * t);
			if (on > 0.35 && z > best.y) {
				best = vec2(0.42 + 0.62 * t * (0.65 + 0.35 * r) + 0.16 * step(x, 0.0), z);
			}
		}
	}
	return best;
}

void vertex() { p = VERTEX; }

void fragment() {
	// the mown bands, the comb of the grass turning from one to the next
	float b = floor(p.y / mown);
	float odd = mod(b, 2.0);
	vec2 bl = blades(p, odd < 0.5 ? 1.5 : -1.5);
	float patchy = fbm(p / 74.0);
	vec3 g = mix(vec3(0.105, 0.190, 0.085), vec3(0.265, 0.390, 0.165), clamp(bl.x * 0.78 + 0.32 * (patchy - 0.5), 0.0, 1.0));
	g *= odd < 0.5 ? 1.10 : 0.86;
	g = mix(g, g * vec3(1.22, 1.08, 0.62), smoothstep(0.60, 0.85, fbm(p / 31.0 + 40.0)) * 0.30);     // a little dry straw
	vec2 uv = p / size;
	float pool = exp(-dot((uv - 0.5) * vec2(1.0, 1.1), (uv - 0.5) * vec2(1.0, 1.1)) * 3.4);
	g *= 0.50 + 0.72 * pool;
	g += vec3(0.075, 0.055, 0.020) * pool;

	// the bolster
	vec2 far = min(p, size - p);
	bool side = far.x < far.y;
	float across = min(far.x, far.y);                         // in from the screen's edge
	float along = side ? p.y : p.x;
	float n = floor(along / seg);
	float t = fract(along / seg) * 2.0 - 1.0;
	float puff = sqrt(max(0.0, 1.0 - pow(abs(t), 5.0)));      // each stripe stuffed, tied in at its ends
	float rw = rail * (1.0 + 0.24 * puff);
	float v = across / rw;                                    // 0 at the screen's edge .. 1 at the inner side
	vec2 to_in = side ? vec2(p.x < size.x * 0.5 ? 1.0 : -1.0, 0.0) : vec2(0.0, p.y < size.y * 0.5 ? 1.0 : -1.0);
	vec2 along_d = side ? vec2(0.0, 1.0) : vec2(1.0, 0.0);
	// its shade on the grass: deeper where the box's upper left wall stands
	float out_d = across - rw;
	float deep = dot(to_in, vec2(0.45, 0.70)) > 0.0 ? 20.0 : 7.0;
	g *= 1.0 - 0.66 * exp(-max(out_d, 0.0) / deep);
	vec3 c = g;
	if (v < 1.0) {
		float u = v * 1.55 - 0.55;                            // the roll's middle a third of the way in from the edge
		vec3 nn = vec3(0.0);
		nn.xy = to_in * u * 0.96 + along_d * sign(t) * pow(abs(t), 4.0) * 0.72;
		float fold = sin(along * 0.55 + 3.0 * vn(vec2(n, across * 0.2))) * smoothstep(0.45, 1.0, abs(t));          // the cloth's gathers at the ties
		nn.xy += along_d * fold * 0.16;
		nn.z = sqrt(max(0.05, 1.0 - dot(nn.xy, nn.xy)));
		nn = normalize(nn);
		const vec3 L = vec3(-0.4208, -0.6211, 0.6612);
		const vec3 H = vec3(-0.2309, -0.3408, 0.9113);
		float weave = 0.5 + 0.25 * sin(p.x * 2.6) + 0.25 * sin(p.y * 2.6);
		vec3 cloth = mod(n + (side ? 1.0 : 0.0), 2.0) < 0.5 ? vec3(0.700, 0.120, 0.130) : vec3(0.930, 0.865, 0.720);
		cloth *= (0.90 + 0.12 * weave) * (0.80 + 0.36 * fbm(p / 17.0 + n * 3.0));
		c = cloth * (0.32 + 0.90 * max(dot(nn, L), 0.0)) + 0.10 * pow(max(dot(nn, H), 0.0), 14.0);
		c *= mix(0.38, 1.0, smoothstep(1.0, 0.90, abs(t)));   // the tie
		c *= mix(0.55, 1.0, smoothstep(1.0, 0.80, v));
		vec2 cr = abs(far.x - far.y) * vec2(1.0);
		c *= mix(0.45, 1.0, smoothstep(0.0, 2.4, cr.x));      // the corner's seam
	}
	COLOR = vec4(c, 1.0);
}
