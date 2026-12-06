shader_type canvas_item;

// THE RULE OVER EACH BELT IS A DEPOT SIGN (2026-12-06; the user: the rule boxes were "too plain", wanted "something that
// matches the game theme"): a gunmetal plate, brushed and scuffed, in a bevelled steel frame with cut corners, a domed
// rivet in each corner and a worn hazard band along its foot. Drawn behind the rule's Label (rule_sign.gd), in the
// label's own pixels; nothing moves, so it costs one quad.

uniform vec2 size = vec2(300.0, 100.0);
uniform float frame_w = 6.0;
uniform float band_h = 8.0;

const vec2 LIGHT_DIR = vec2(-0.45, -0.89);     // from the top left, like every drawn thing in the app

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// a box with its corners cut at 45 degrees: < 0 inside
float chamfer_box(vec2 p, vec2 half_size, float cut) {
	vec2 q = abs(p) - half_size;
	float box = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
	float diag = (abs(p.x) + abs(p.y) - (half_size.x + half_size.y - cut)) * 0.70710678;
	return max(box, diag);
}

vec4 over(vec4 under, vec4 top) {
	return vec4(mix(under.rgb, top.rgb, top.a), top.a + under.a * (1.0 - top.a));
}

void fragment() {
	vec2 p = UV * size;
	vec2 c = size * 0.5;
	vec2 hs = c - vec2(2.0, 4.0);                 // room for the shadow below
	vec2 at = p - c + vec2(0.0, 2.0);
	float d = chamfer_box(at, hs, 9.0);
	float aa = 0.8;

	// the drop shadow, soft, falling down and a little right
	float ds = chamfer_box(p - c - vec2(1.0, 1.5), hs, 9.0);
	vec4 col = vec4(0.0, 0.0, 0.0, 0.5 * (1.0 - smoothstep(-2.0, 5.0, ds)));

	// the outer steel frame: brushed, bevelled toward the light at its outer edge, grooved at its inner
	vec2 g = vec2(dFdx(d), dFdy(d));
	vec2 n = length(g) > 0.0 ? normalize(g) : vec2(0.0, -1.0);
	float facing = dot(n, -LIGHT_DIR);                // + on the sides that face the light
	float brushed = noise(vec2(p.x * 0.05, p.y * 1.7)) * 0.10 + noise(vec2(p.x * 0.6, p.y * 3.1)) * 0.05;
	vec3 steel = vec3(0.46, 0.48, 0.52) * (0.9 + brushed);
	float rim = 1.0 - smoothstep(0.0, 2.2, -d);   // the outer 2 px roll over
	steel *= 1.0 + facing * 0.45 * rim + 0.08 * (1.0 - at.y / hs.y) * 0.5;
	float groove = smoothstep(frame_w - 1.6, frame_w - 0.6, -d) * (1.0 - smoothstep(frame_w - 0.4, frame_w + 0.6, -d));
	steel = mix(steel, vec3(0.08, 0.09, 0.10), groove * 0.85);
	vec4 frame = vec4(steel, 1.0 - smoothstep(-aa, aa, d));
	col = over(col, frame);

	// the plate inside: gunmetal, brushed along its length, scuffs and a darker grime toward the foot, sunk a step
	// (shade along its top and left inner edges, a lit line along the bottom and right)
	float di = d + frame_w;
	if (di < 0.5) {
		float streak = noise(vec2(p.x * 0.03, p.y * 2.3)) * 0.09 + noise(vec2(p.x * 0.25, p.y * 0.9)) * 0.05;
		vec3 plate = vec3(0.18, 0.21, 0.25) * (0.92 + streak);
		plate *= 1.0 - 0.18 * smoothstep(0.35, 0.8, noise(p * 0.045 + 3.0));                          // grime
		float scratch = smoothstep(0.985, 1.0, noise(vec2(p.x * 0.09 + p.y * 0.35, p.y * 0.09)));
		plate += scratch * 0.10;
		plate *= 0.92 + 0.14 * (1.0 - at.y / hs.y) * 0.5;                                             // the light from above
		float inner = 1.0 - smoothstep(0.0, 4.0, -di);
		plate *= 1.0 - inner * 0.45 * clamp(-facing, 0.0, 1.0);
		plate += inner * 0.10 * clamp(facing, 0.0, 1.0);

		// the hazard band along the foot: yellow and black at 45 degrees, chipped
		float band_top = c.y - 2.0 + hs.y - frame_w - band_h;
		if (p.y > band_top) {
			float sw = fract((p.x + p.y) / 18.0);
			float stripe = smoothstep(0.47, 0.53, sw) * (1.0 - smoothstep(0.97, 1.0, sw));
			vec3 haz = mix(vec3(0.07, 0.07, 0.07), vec3(0.93, 0.70, 0.12), stripe);
			float chip = smoothstep(0.80, 0.86, noise(p * vec2(0.12, 0.3))) * 0.7;
			haz = mix(haz, plate * 0.9, chip);
			haz *= 0.85 + 0.15 * noise(p * 0.7);
			haz *= 1.0 - 0.35 * (1.0 - smoothstep(0.0, 1.5, p.y - band_top));   // the band's top edge in shade
			plate = haz;
		}
		col = over(col, vec4(plate, 1.0 - smoothstep(-aa, aa, di)));
	}

	// rivets: domed steel, a dark ring, a highlight toward the light, in each corner of the plate
	vec2 rv[4] = vec2[](vec2(-1.0, -1.0), vec2(1.0, -1.0), vec2(-1.0, 1.0), vec2(1.0, 1.0));
	for (int i = 0; i < 4; i++) {
		vec2 rc = c - vec2(0.0, 2.0) + rv[i] * (hs - vec2(frame_w + 9.0, frame_w + 7.0 + (rv[i].y > 0.0 ? band_h : 0.0)));
		vec2 q = p - rc;
		float r = 3.4;
		float rd = length(q);
		if (rd < r + 2.5) {
			vec4 sh = vec4(0.0, 0.0, 0.0, 0.45 * (1.0 - smoothstep(r - 0.5, r + 1.8, length(q - vec2(0.8, 1.2)))));
			col = over(col, sh);
			float dome = clamp(1.0 - rd / r, 0.0, 1.0);
			vec3 head = vec3(0.50, 0.52, 0.56) * (0.7 + 0.5 * dome);
			head += vec3(1.0) * 0.55 * (1.0 - smoothstep(0.0, r * 0.45, length(q - LIGHT_DIR * r * 0.4)));
			head = mix(head, vec3(0.12, 0.12, 0.13), smoothstep(r - 1.0, r, rd));
			col = over(col, vec4(head, 1.0 - smoothstep(r - 0.6, r + 0.6, rd)));
		}
	}
	COLOR = col * COLOR;
}
