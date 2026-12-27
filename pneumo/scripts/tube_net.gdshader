shader_type canvas_item;

// THE TUBE NETWORK: WORN CLEAR PLASTIC (2026-12-07; the author: "it doesn't have to be glass. it can be plastic, with
// scratches etc. in any case, not something without variations"). One rect over the whole board, BAKED with the floor
// (level._bake_ground, StillGround): it runs once per board, never per frame, so it can afford to be rich.
//
// Each pixel finds its nearest tube wall from `cells` -- per cell what pipe.gd works out for its own outline (which sides
// are walls, which wall ends stop short for a rounded corner, the rounded corners, the corner posts), so the outline
// is exactly the one the floor (level._draw_plant_floor) and the empty cells' rims (empty_space.gd) are cut to. From
// the distance to that wall comes a round tube seen from above, and on it:
//   - the plastic body: nearly clear on top, thicker toward the walls; its tint drifts from cool clear to a faintly aged
//     yellow, and it clouds over in patches;
//   - smudges (milky patches that also dull the shine), grime settled along the walls and into the corners, dust specks;
//   - scratches: long fine ones running ALONG the tube, worn by the capsules, that follow its bends, and short scuffs
//     at any angle; each catches the light according to which way it runs;
//   - the walls: a bright edge, chipped here and there, the plastic's own thickness, a faint inner edge;
//   - a broad soft plastic shine on the top of the tube (key light from the top left), a cool fill from the bottom right;
//   - on the floor: a soft shadow inside the lit wall, light gathered on the far side, and a light shadow cast outside.

uniform sampler2D cells : filter_nearest;    // RGBA8 per cell, see level._build_tube_net
uniform ivec2 board_cells = ivec2(17, 17);
uniform float tile = 40.0;
uniform float fillet_r = 6.0;
uniform float seed = 0.0;
uniform vec2 origin = vec2(0.0);             // where the board's corner is in the drawing's own units
// 0: THE TUBE'S BOTTOM, under the capsules (baked with the floor): the floor seen through the plastic, darker than the
// plates outside, the shadows, the grime settled on the bottom. 1: ITS TOP, OVER the capsules and doors (drawn once into
// a picture, level._build_tube_net): the plastic's body, its walls, scratches, smudges and shine -- the capsules ride
// UNDER all that, inside the tube. All under the capsules, the network read as a metal plate they slid on (the author).
uniform int layer = 0;

varying vec2 local_p;

void vertex() {
	local_p = VERTEX - origin;
}

const vec2 KEY = vec2(-0.47, -0.88);          // toward the key light, on the board
const vec3 KEY3 = vec3(-0.40, -0.75, 1.30);

ivec4 cell_at(ivec2 c) {
	if (c.x < 0 || c.y < 0 || c.x >= board_cells.x || c.y >= board_cells.y) {
		return ivec4(0);
	}
	return ivec4(round(texelFetch(cells, c, 0) * 255.0));
}

vec2 dir_of(int i) {
	return i == 0 ? vec2(1.0, 0.0) : (i == 1 ? vec2(0.0, 1.0) : (i == 2 ? vec2(-1.0, 0.0) : vec2(0.0, -1.0)));
}

// keeps the nearest point, and sums the way to every wall weighted by how near it is: halfway between two walls the
// nearest one flips at once, and the light worked out from it creased every junction; the blend turns smoothly
void consider(vec2 p, vec2 q, inout float best, inout vec2 best_q, inout vec2 dir_sum) {
	float d = length(p - q);
	if (d < best) {
		best = d;
		best_q = q;
	}
	if (d > 1e-4) {
		dir_sum += exp(-0.30 * d) * (q - p) / d;
	}
}

vec2 seg_closest(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-5), 0.0, 1.0);
	return a + ab * t;
}

// signed distance to the tube's outline (+ inside the tube), and the nearest point on it
float wall_dist(vec2 p, out vec2 near_q, out vec2 dir_sum, out bool junction) {
	float half_t = tile * 0.5;
	ivec2 c = ivec2(floor(p / tile));
	float best = 1e5;
	vec2 bq = p + vec2(1e5);
	bool in_bulge = false;
	dir_sum = vec2(0.0);
	ivec4 own = cell_at(c);
	junction = own.r == 1 && ((own.g >> 4) & 1) == 1;
	for (int dy = -1; dy <= 1; dy++) {
		for (int dx = -1; dx <= 1; dx++) {
			ivec2 pc = c + ivec2(dx, dy);
			ivec4 v = cell_at(pc);
			if (v.r != 1) {
				continue;
			}
			vec2 ctr = (vec2(pc) + 0.5) * tile;
			for (int i = 0; i < 4; i++) {
				vec2 n = dir_of(i);
				vec2 side = dir_of((i + 1) % 4);
				if (((v.g >> i) & 1) == 1) {
					vec2 a = ctr + (n + side) * half_t;
					vec2 b = ctr + (n - side) * half_t;
					if (((v.b >> (2 * i)) & 1) == 1) {
						a -= side * fillet_r;
					}
					if (((v.b >> (2 * i + 1)) & 1) == 1) {
						b += side * fillet_r;
					}
					consider(p, seg_closest(p, a, b), best, bq, dir_sum);
				}
				vec2 cc = ctr + (n + side) * half_t;
				if (((v.a >> i) & 1) == 1) {
					// a rounded inside corner: a quarter circle in the empty cell across the corner
					vec2 m = cc + (n + side) * fillet_r;
					vec2 w = p - m;
					float lw = length(w);
					if (dot(w, n) <= 0.0 && dot(w, side) <= 0.0 && lw > 1e-4) {
						consider(p, m + w / lw * fillet_r, best, bq, dir_sum);
					}
					vec2 rel = vec2(dot(p - cc, n), dot(p - cc, side));
					if (rel.x >= 0.0 && rel.y >= 0.0 && rel.x <= fillet_r && rel.y <= fillet_r && lw > fillet_r) {
						in_bulge = true;
						junction = ((v.g >> 4) & 1) == 1;   // the corner's glass belongs to its owner
					}
				}
				if (((v.a >> (4 + i)) & 1) == 1) {
					consider(p, cc, best, bq, dir_sum);      // a corner post: the tube runs both ways, the cell across is no tube
				}
			}
		}
	}
	near_q = bq;
	bool inside = cell_at(c).r == 1 || in_bulge;
	return inside ? best : -best;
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
	for (int k = 0; k < 4; k++) {
		s += a * vnoise(q);
		q = q * 2.03 + vec2(17.1, 9.7);
		a *= 0.5;
	}
	return s;
}

void over(inout vec4 acc, vec3 col, float a) {
	a = clamp(a, 0.0, 1.0);
	acc.rgb = acc.rgb * (1.0 - a) + col * a;
	acc.a = acc.a + a * (1.0 - acc.a);
}

// short scuffs at any angle: up to one in each 14-unit square, looked for in the 3x3 squares around
float scuffs(vec2 p, vec2 sd, float wear) {
	float s = 0.0;
	vec2 g = floor(p / 14.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 gc = g + vec2(float(x), float(y));
			float h0 = hash(gc + sd);
			float chance = mix(0.15, 0.60, wear);
			if (h0 > chance) {
				continue;
			}
			vec2 o = (gc + vec2(hash(gc + sd + 3.1), hash(gc + sd + 7.7))) * 14.0;
			float ang = hash(gc + sd + 11.3) * 6.2832;
			float len = mix(2.5, 11.0, hash(gc + sd + 5.9));
			vec2 dv = vec2(cos(ang), sin(ang));
			vec2 a = o - dv * len * 0.5;
			vec2 b = o + dv * len * 0.5;
			float d = length(p - seg_closest(p, a, b));
			float t = clamp(dot(p - a, b - a) / (len * len), 0.0, 1.0);
			float taper = sin(t * 3.1416);                          // thin at both ends
			float glint = 0.35 + 0.65 * abs(dv.x * KEY.y - dv.y * KEY.x);  // across the light it flashes
			s = max(s, exp(-pow(d / (0.22 + 0.18 * taper), 2.0)) * taper * glint * mix(0.5, 1.0, h0 / chance));
		}
	}
	return s;
}

void fragment() {
	vec2 p = local_p;
	vec2 sd = vec2(seed * 0.731, seed * 1.37);
	vec2 near_q;
	vec2 dir_sum;
	bool junction;
	float d = wall_dist(p, near_q, dir_sum, junction);
	// where a duct meets a junction: how far this point is from that end (1e5: no end near), along the duct
	float to_end = 1e5;
	ivec2 pc0 = ivec2(floor(p / tile));
	if (!junction && cell_at(pc0).r == 1) {
		vec2 ctr0 = (vec2(pc0) + 0.5) * tile;
		for (int i = 0; i < 4; i++) {
			ivec2 st = ivec2(dir_of(i));
			ivec4 nb = cell_at(pc0 + st);
			if (nb.r == 1 && ((nb.g >> 4) & 1) == 1) {
				to_end = min(to_end, tile * 0.5 - dot(p - ctr0, dir_of(i)));
			}
		}
	}
	if (d < -12.0) {
		COLOR = vec4(0.0);
	} else {
		float half_t = tile * 0.5;
		vec2 to_q = near_q - p;
		vec2 hard = length(to_q) > 1e-4 ? normalize(to_q) : vec2(0.0);
		vec2 soft = length(dir_sum) > 1e-6 ? normalize(dir_sum) : hard;
		vec2 outward = soft * sign(d);                         // from the axis toward the walls, smooth across junctions
		vec4 acc = vec4(0.0);
		if (layer == 1 && (d < 0.0 || junction)) {
			// outside the tube, and over a junction (open), nothing is drawn over the floor
		} else if (d < 0.0) {
			// outside: the tube's light shadow on the floor, away from the key light
			float away = max(dot(-outward, -KEY), 0.0);
			float sh = 0.30 * away * exp(d / 3.2) * smoothstep(-12.0, -6.0, d);
			over(acc, vec3(0.0, 0.01, 0.03), sh);
		} else {
			float s = 1.0 - clamp(d / half_t, 0.0, 1.0);          // 0 on the axis .. 1 at the wall
			vec3 nrm = normalize(vec3(outward * s, sqrt(max(1.0 - s * s, 0.03))));
			float lit_side = max(dot(outward, KEY), 0.0);
			float far_side = max(dot(outward, -KEY), 0.0);
			// which way the tube runs here, and a coordinate along it (around a bend it follows the bend)
			vec2 along_dir = vec2(-outward.y, outward.x);
			float along = dot(p, abs(along_dir));
			// slow variations over the network
			float age = smoothstep(0.35, 0.80, fbm(p * 0.011 + sd));
			float cloud = smoothstep(0.45, 0.75, fbm(p * 0.032 + sd + 40.0));
			float wear = smoothstep(0.30, 0.75, fbm(p * 0.018 + sd + 150.0));     // well-worn stretches and nearly new ones
			float smudge = smoothstep(0.55, 0.85, fbm(p * 0.075 + sd + 90.0));
			float grain = vnoise(p * 0.9 + sd) - 0.5;
			if (layer == 0) {
			// the inside: the floor seen through two layers of clear plastic, only a little cooler and darker than outside
			// (2026-12-07, the author: "i want to see more stuff through the transparent ducts"); a junction is open, no tint
			// THE NETWORK IS LIGHTER THAN THE FLOOR (contrast, 2026-12-07): the clear plastic gathers the room's light, a cool
			// lift over the floor it shows; an open junction a fainter one, so the route reads as one continuous path
			if (!junction) {
				over(acc, mix(vec3(0.62, 0.72, 0.80), vec3(0.70, 0.70, 0.64), age * 0.5), 0.17 + 0.04 * cloud + 0.02 * grain);
			} else {
				over(acc, vec3(0.60, 0.64, 0.68), 0.16);
			}
			// the floor seen through it
			over(acc, vec3(0.0, 0.02, 0.05), 0.14 * exp(-pow((d - 7.0) / 3.5, 2.0)) * lit_side);
			over(acc, vec3(0.95, 0.97, 0.92), (0.09 + 0.08 * fbm(p * 0.05 + sd + 7.0)) * exp(-pow((d - 5.5) / 2.4, 2.0)) * far_side);
			// grime settled on the bottom along the walls and into corners, and dust specks
			float grime_b = (1.0 - smoothstep(1.5, 9.0, d)) * smoothstep(0.38, 0.72, fbm(p * 0.16 + sd + 23.0));
			over(acc, vec3(0.13, 0.11, 0.08), 0.30 * grime_b);
			float speck_b = step(0.995, hash(floor(p * 1.4) + sd)) * (0.5 + 0.5 * hash(floor(p * 1.4) + sd + 2.0));
			over(acc, vec3(0.06, 0.05, 0.04), 0.55 * speck_b * step(1.5, d));
			if (junction) {
				// an open junction: the floor itself, a soft shade just inside its low steel kerbs, lit on the far side of the light
				// (no bed and no tint since 2026-12-07: they made every junction a black square; the floor shows as it is)
				over(acc, vec3(0.0), 0.18 * (1.0 - smoothstep(2.5, 6.0, d)));
				float kerb = 1.0 - smoothstep(2.2, 3.0, d);
				over(acc, vec3(0.36, 0.40, 0.45) * (0.85 + 0.3 * grain), 0.9 * kerb);
				over(acc, vec3(0.80, 0.86, 0.92), (0.30 + 0.45 * far_side) * exp(-pow((d - 2.3) / 0.5, 2.0)));
				over(acc, vec3(0.0), 0.35 * exp(-pow((d - 3.6) / 1.0, 2.0)) * (0.4 + 0.6 * lit_side));
			}
			} else {
			// the plastic body
			float fres = pow(1.0 - nrm.z, 2.0);
			vec3 body = mix(vec3(0.62, 0.76, 0.88), vec3(0.80, 0.77, 0.60), age * 0.9);
			over(acc, body * (0.94 + 0.10 * grain), 0.015 + 0.16 * fres + 0.06 * cloud + 0.012 * grain);
			// a thin film of tinted plastic over all of the duct: whatever rides inside is seen through it
			over(acc, mix(vec3(0.58, 0.72, 0.84), vec3(0.74, 0.72, 0.58), age * 0.6), 0.07 + 0.04 * cloud);
			// milky smudges
			over(acc, vec3(0.86, 0.90, 0.93), 0.08 * smudge * (0.7 + 0.3 * vnoise(p * 0.4 + sd)));
			float grime = (1.0 - smoothstep(1.5, 5.0, d)) * smoothstep(0.45, 0.75, fbm(p * 0.16 + sd + 31.0));
			over(acc, vec3(0.16, 0.14, 0.11), 0.22 * grime);
			// long scratches along the tube: lanes across it, each scratched in stretches
			float lane_w = 1.25;
			float li = floor(d / lane_w);
			float lf = fract(d / lane_w) - 0.5;
			float lh = hash(vec2(li, 3.7) + sd);
			float run_len = mix(14.0, 46.0, hash(vec2(li, 8.1) + sd));
			float run_i = floor((along + lh * 300.0) / run_len);
			float run_f = fract((along + lh * 300.0) / run_len);
			float has_run = step(mix(0.88, 0.50, wear), hash(vec2(li, run_i) + sd + 5.0));
			float run_shape = smoothstep(0.0, 0.25, run_f) * (1.0 - smoothstep(0.6, 1.0, run_f));
			float wobble = (vnoise(vec2(along * 0.15, li) + sd) - 0.5) * 0.5;
			float scratch = has_run * run_shape * exp(-pow((lf + wobble) * lane_w / 0.20, 2.0)) * step(2.0, d) * (1.0 - smoothstep(half_t * 0.80, half_t * 0.95, d));
			float glint = 0.35 + 0.65 * abs(along_dir.x * KEY.y - along_dir.y * KEY.x);
			float sc = max(scratch * (0.45 + 0.55 * hash(vec2(li, run_i) + sd + 9.0)), scuffs(p, sd, wear) * step(1.8, d));
			over(acc, vec3(0.94, 0.97, 1.0), 0.34 * sc * glint);
			// the walls: chipped bright edge, the plastic's thickness, a faint inner edge
			float lit = 0.62 + 0.50 * lit_side - 0.12 * far_side;
			float chip = smoothstep(0.74, 0.90, vnoise(vec2(along * 0.22, 1.0) + sd + 61.0));
			over(acc, vec3(0.28, 0.36, 0.42), (0.40 + 0.12 * grain) * smoothstep(0.8, 1.6, d) * (1.0 - smoothstep(2.6, 3.9, d)));
			over(acc, vec3(0.90, 0.96, 1.0), 0.26 * lit * exp(-pow((d - 4.3) / 0.75, 2.0)) * (1.0 - 0.5 * grime));
			over(acc, vec3(0.94, 0.98, 1.0), 0.82 * lit * (1.0 - 0.45 * chip) * (1.0 - smoothstep(0.3, 1.3, abs(d - 0.25))));
			// the shine: broad and soft (plastic), dulled where smudged or clouded, and a cool fill from the far side
			vec3 h = normalize(normalize(KEY3) + vec3(0.0, 0.0, 1.0));
			float nh = max(dot(nrm, h), 0.0);
			float dull = 1.0 - 0.55 * smudge - 0.30 * cloud;
			over(acc, vec3(1.0, 1.0, 0.98), dull * (0.42 * pow(nh, 70.0) + 0.05 * pow(nh, 10.0)));
			over(acc, vec3(0.62, 0.78, 1.0), 0.16 * far_side * exp(-pow((d - 2.2) / 1.3, 2.0)));
			// the room's light reflected in the curved top: a crisp streak along the duct on the lit side and a fainter
			// one on the far side -- they run straight over a capsule inside, which is what puts it inside
			float streak_a = exp(-pow((d - half_t * 0.42) / 1.1, 2.0)) * lit_side;
			float streak_b = exp(-pow((d - half_t * 0.30) / 0.8, 2.0)) * far_side;
			over(acc, vec3(1.0, 1.0, 0.98), dull * (0.55 * streak_a + 0.22 * streak_b));
			// THE DUCT'S END at a junction: the plastic's cut edge seen from above -- a band of its thickness across the
			// tube, its outer edge lit, brightest toward the walls where we look along the ring
			if (to_end < 4.0) {
				float ring = 0.55 + 0.45 * pow(1.0 - nrm.z, 0.6);
				float band = smoothstep(0.0, 0.6, to_end) * (1.0 - smoothstep(2.4, 3.2, to_end));
				over(acc, vec3(0.70, 0.80, 0.86), 0.55 * band * ring);
				over(acc, vec3(0.96, 0.99, 1.0), 0.75 * ring * exp(-pow((to_end - 0.7) / 0.45, 2.0)));
				over(acc, vec3(0.05, 0.07, 0.09), 0.30 * exp(-pow((to_end - 3.3) / 0.5, 2.0)));
				acc *= smoothstep(0.0, 0.5, to_end);
			}
			}
		}
		acc.a *= smoothstep(-12.0, -11.0, d);
		COLOR = acc.a > 0.0 ? vec4(acc.rgb / acc.a, acc.a) : vec4(0.0);
	}
}
