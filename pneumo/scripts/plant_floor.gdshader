shader_type canvas_item;

// THE PLANT-ROOM FLOOR: POURED CONCRETE (2026-12-07; the author: "maybe a totally different background? a concrete floor
// with rivets and some texture?" -- after brushed steel plates, "still all very gray"). Big slabs split by saw-cut
// joints, warm grey concrete, mottled, with fine aggregate, pores, faint trowel swirls, oil stains and the odd hairline
// crack; where the joints cross, a small bevelled steel plate held by four domed rivets; all under a warm light from the
// top left. It runs UNDER THE TUBES too (they are see-through: tube_net.gdshader's bottom only tints it). Baked with the
// rest of the still ground (level._bake_ground): drawn once per board, never per frame, so it can afford the detail.
// The steel-plate version (the chooser tile's floor) was tried first the same day.

uniform vec2 area = vec2(680.0, 1200.0);     // the floor's size in units (the light is placed in it)
uniform float slab = 150.0;                  // the slabs between saw cuts: NOT a multiple of a cell (40)
uniform float angle_deg = 27.0;              // the slabs are laid at an angle to the board: not 45, the DOORS' angle
                                             // (at 45 the joints through the open junctions read as door bars)
// (2026-12-07, the author: "the grid lines match the ducts too much": slabs of exactly four cells laid square to the board
// put a joint along a duct every fourth row and column, so the floor read as part of the network)
uniform float seed = 0.0;

varying vec2 local_p;

void vertex() {
	local_p = VERTEX;
}

float hash(vec2 q) {
	q = fract(q * vec2(0.1031, 0.1030));
	q += dot(q, q.yx + 33.33);
	return fract((q.x + q.y) * q.x);
}

float vnoise(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 q) {
	float s = 0.0;
	float a = 0.5;
	for (int k = 0; k < 5; k++) {
		s += a * vnoise(q);
		q = q * 2.03 + vec2(17.1, 9.7);
		a *= 0.5;
	}
	return s;
}

// a thin, winding line where a ridged noise is near its crest: hairline cracks
float crack(vec2 q) {
	float n = fbm(q);
	return 1.0 - smoothstep(0.0, 0.006, abs(n - 0.5));
}

void fragment() {
	vec2 p0 = local_p;                                   // the board's frame: the light is placed in it
	float ang = radians(angle_deg);
	vec2 p = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang))) * p0 + vec2(37.0, 61.0);
	vec2 sd = vec2(seed * 0.37, seed * 0.71);
	vec2 id = floor(p / slab);
	vec2 f = p - id * slab;                              // 0 .. slab within this slab
	float tone = (hash(id + sd) - 0.5) * 0.035;          // each pour a little different
	vec3 col = vec3(0.250, 0.240, 0.228) + tone;     // dark enough that the lighter tube network stands out (contrast)
	// mottling: large soft clouds, then smaller ones
	col *= 0.90 + 0.20 * fbm(p * 0.010 + sd);
	col *= 0.95 + 0.10 * fbm(p * 0.045 + sd + 11.0);
	// trowel swirls: faint arcs left by the float
	float sw = sin(fbm(p * 0.02 + sd + 5.0) * 28.0 + p.x * 0.01);
	col *= 1.0 + 0.018 * sw;
	// fine aggregate: light and dark grains, and pores
	// round grains: in each 3-unit cell maybe one, at a random spot, of a random size
	vec2 gc = floor(p / 3.0);
	float g = hash(gc + sd + 3.0);
	vec2 gp = (gc + 0.2 + 0.6 * vec2(hash(gc + sd + 4.1), hash(gc + sd + 6.3))) * 3.0;
	float gr = mix(0.35, 0.9, hash(gc + sd + 8.7));
	float gin = 1.0 - smoothstep(gr - 0.3, gr + 0.3, length(p - gp));
	if (g > 0.72) {
		col = mix(col, vec3(0.50, 0.48, 0.45), 0.40 * gin);
	} else if (g < 0.30) {
		col = mix(col, vec3(0.18, 0.17, 0.16), 0.45 * gin);
	}
	// pores: rare small round pits, a dark hole with a lit lower rim
	vec2 pc = floor(p / 9.0);
	if (hash(pc + sd + 9.0) > 0.80) {
		vec2 pp = (pc + 0.2 + 0.6 * vec2(hash(pc + sd + 2.2), hash(pc + sd + 5.5))) * 9.0;
		float pr = mix(0.5, 1.1, hash(pc + sd + 7.4));
		float pd = length(p - pp);
		col = mix(col, vec3(0.11, 0.10, 0.10), 0.65 * (1.0 - smoothstep(pr - 0.3, pr + 0.2, pd)));
		col = mix(col, vec3(0.48, 0.46, 0.43), 0.30 * (1.0 - smoothstep(0.0, 0.5, abs(length(p - pp - vec2(0.3, 0.4)) - pr - 0.2))));
	}
	// oil and water stains, darker and a little warm
	float stain = smoothstep(0.60, 0.78, fbm(p * 0.008 + sd + 40.0));
	col = mix(col, col * vec3(0.66, 0.62, 0.56), stain * 0.7);
	// the odd hairline crack, some slabs only
	if (hash(id + sd + 21.0) < 0.20) {
		col = mix(col, vec3(0.16, 0.15, 0.14), 0.28 * crack(p * 0.009 + id * 3.1 + sd));
	}
	// the saw-cut joints: a dark groove, its far lip catching the light
	vec2 e = min(f, slab - f);
	float groove = min(e.x, e.y);
	col = mix(col, vec3(0.13, 0.12, 0.11), 0.75 * (1.0 - smoothstep(0.4, 1.1, groove)));
	float lip = (f.x < slab * 0.5 ? smoothstep(2.6, 1.3, max(f.x, 1.3)) : 0.0) + (f.y < slab * 0.5 ? smoothstep(2.6, 1.3, max(f.y, 1.3)) : 0.0);
	col = mix(col, vec3(0.50, 0.48, 0.45), 0.15 * clamp(lip, 0.0, 1.0));
	// where the joints cross, a bevelled steel plate held by four domed rivets
	vec2 cr = p - floor(p / slab + 0.5) * slab;           // from the nearest crossing
	float hp = 9.0;
	if (abs(cr.x) < hp + 1.5 && abs(cr.y) < hp + 1.5) {
		float sh = max(abs(cr.x - 0.8), abs(cr.y - 1.0));
		col = mix(col, vec3(0.05, 0.05, 0.05), 0.6 * (1.0 - smoothstep(hp, hp + 1.5, sh)));
		float box = max(abs(cr.x), abs(cr.y));
		if (box < hp) {
			vec3 steel = vec3(0.40, 0.42, 0.45) * (0.92 + 0.16 * vnoise(cr * vec2(0.6, 3.0) + id));
			float lit_e = min(cr.x + hp, cr.y + hp);
			float dark_e = min(hp - cr.x, hp - cr.y);
			if (lit_e < 1.4 && lit_e <= dark_e) {
				steel = mix(steel, vec3(0.70, 0.72, 0.76), 0.6);
			} else if (dark_e < 1.4) {
				steel = mix(steel, vec3(0.12, 0.12, 0.13), 0.6);
			}
			col = steel;
			vec2 rc = vec2(sign(cr.x), sign(cr.y)) * (hp - 3.2);
			vec2 dv = cr - rc;
			float rr = 1.7;
			col = mix(col, vec3(0.06, 0.06, 0.07), 0.6 * (1.0 - smoothstep(rr * 1.0, rr * 1.4, length(dv - vec2(0.5, 0.6)))));
			float dr = length(dv);
			if (dr < rr + 0.4) {
				vec2 n2 = dv / rr;
				float z = sqrt(max(0.0, 1.0 - dot(n2, n2)));
				vec3 nrm = normalize(vec3(n2, z + 0.15));
				float lam = max(dot(nrm, normalize(vec3(-0.5, -0.7, 0.9))), 0.0);
				vec3 head = vec3(0.24, 0.25, 0.27) + vec3(0.44, 0.45, 0.47) * lam + vec3(0.6) * pow(lam, 18.0);
				col = mix(col, head, 1.0 - smoothstep(rr - 0.35, rr + 0.35, dr));
			}
		}
	}
	// the light: a warm wash over most of the floor and a soft pool from the top left, falling off to a shade
	vec2 uv = p0 / area;
	float dist = length((uv - vec2(0.25, 0.18)) * vec2(1.0, area.y / area.x * 0.75));
	float pool = pow(max(0.0, 1.0 - dist / 1.0), 2.2);
	float wash = pow(max(0.0, 1.0 - dist / 1.5), 1.3);
	col = mix(col, vec3(1.0, 0.93, 0.80), 0.12 * wash);
	col = mix(col, col * vec3(1.18, 1.12, 1.02) + vec3(0.025, 0.02, 0.012), pool * 0.7);
	col *= mix(1.0, 0.74, smoothstep(0.55, 1.35, dist));
	COLOR = vec4(col, 1.0);
}
