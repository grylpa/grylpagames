shader_type canvas_item;

// THE RULE UNDER EACH POCKET IS A BRASS PLAQUE ON A MAHOGANY BOARD (2026-12-06; the author: the rule boxes were "too
// plain", wanted "something that matches the game theme"): a varnished board with its grain and a rolled edge, and on
// it a brushed brass plate with a sheen across it, an engraved border line and a slotted screw in each corner. Drawn behind
// the rule's Label (level.gd _rule_plaque), in the label's own pixels; nothing moves, so it costs one quad.

uniform vec2 size = vec2(240.0, 50.0);
uniform float wood_w = 5.0;
uniform float seed = 0.0;

const vec2 LIGHT_DIR = vec2(-0.45, -0.89);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float round_box(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - half_size + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec4 over(vec4 under, vec4 top) {
	return vec4(mix(under.rgb, top.rgb, top.a), top.a + under.a * (1.0 - top.a));
}

void fragment() {
	vec2 p = UV * size;
	vec2 c = size * 0.5 - vec2(0.0, 1.5);
	vec2 hs = size * 0.5 - vec2(2.0, 3.5);
	vec2 at = p - c;
	float d = round_box(at, hs, 7.0);
	float aa = 0.8;

	// the shadow the board throws on the carpet
	float ds = round_box(at - vec2(1.0, 2.5), hs, 7.0);
	vec4 col = vec4(0.0, 0.0, 0.0, 0.55 * (1.0 - smoothstep(-2.0, 5.0, ds)));

	// the mahogany board: grain running along it, wavy, with darker late-wood lines; varnish rolled at the edge
	vec2 g = vec2(dFdx(d), dFdy(d));
	vec2 n = length(g) > 0.0 ? normalize(g) : vec2(0.0, -1.0);
	float facing = dot(n, -LIGHT_DIR);
	vec2 wp = p + vec2(seed * 37.0, seed * 11.0);
	float wave = noise(vec2(wp.x * 0.015, wp.y * 0.08)) * 6.0 + noise(vec2(wp.x * 0.05, wp.y * 0.3)) * 1.5;
	float grain = 0.5 + 0.5 * sin((wp.y + wave) * 1.35);
	vec3 wood = mix(vec3(0.30, 0.10, 0.05), vec3(0.47, 0.19, 0.09), grain);
	wood *= 0.88 + 0.22 * noise(vec2(wp.x * 0.4, wp.y * 2.0));
	wood *= 1.0 - 0.35 * smoothstep(0.86, 0.97, sin((wp.y + wave * 1.3) * 0.45) * 0.5 + 0.5);    // late-wood lines
	float rim = 1.0 - smoothstep(0.0, 2.5, -d);
	wood *= 1.0 + facing * 0.55 * rim;
	wood += vec3(1.0, 0.85, 0.7) * 0.10 * rim * clamp(facing, 0.0, 1.0);                         // varnish catching light
	col = over(col, vec4(wood, 1.0 - smoothstep(-aa, aa, d)));

	// the brass plate, raised a little off the board (its own shadow down and right)
	vec2 ph = hs - vec2(wood_w);
	float db = round_box(at, ph, 4.0);
	float dbs = round_box(at - vec2(0.8, 1.4), ph, 4.0);
	col = over(col, vec4(0.0, 0.0, 0.0, 0.45 * (1.0 - smoothstep(-0.5, 2.5, dbs))));
	if (db < 1.0) {
		// THE PLATE UNDER THE WORDS IS PALE AND EVEN (2026-12-26, the author: "very nice but its harder to read the rules"): the sheen, the
		// brushing and the tarnish crossed the letters and its foot was half as light as its top. They stay near its edges.
		float v = (at.y + ph.y) / (2.0 * ph.y);                       // 0 at the plate's top, 1 at its foot
		float field = smoothstep(3.0, 15.0, -db);                      // 1 where the words are
		float brushed = noise(vec2(p.x * 0.04, p.y * 2.6)) * 0.10 + noise(vec2(p.x * 0.5, p.y * 4.0)) * 0.05;
		vec3 brass = mix(vec3(0.66, 0.46, 0.18), vec3(0.87, 0.67, 0.33), field) * (0.95 + brushed * mix(1.0, 0.55, field));
		brass *= 1.05 - 0.12 * v;
		brass += vec3(1.0, 0.92, 0.70) * 0.16 * exp(-pow((v - 0.15) / 0.10, 2.0));               // a sheen along its top
		brass *= 1.0 - 0.14 * smoothstep(0.5, 0.85, noise(p * 0.06 + 7.0)) * (1.0 - field);       // a little tarnish
		// the edge bevel
		vec2 gb = vec2(dFdx(db), dFdy(db));
		vec2 nb = length(gb) > 0.0 ? normalize(gb) : vec2(0.0, -1.0);
		float bevel = 1.0 - smoothstep(0.0, 1.8, -db);
		brass *= 1.0 + dot(nb, -LIGHT_DIR) * 0.5 * bevel;
		// an engraved line round it, 4 px in: a dark cut with a lit lower lip
		float ld = abs(db + 4.0);
		brass = mix(brass, vec3(0.25, 0.16, 0.05), (1.0 - smoothstep(0.35, 0.95, ld)) * 0.85);
		float lip = abs(db + 5.0);
		brass = mix(brass, vec3(1.0, 0.90, 0.62), (1.0 - smoothstep(0.3, 0.8, lip)) * 0.35);
		col = over(col, vec4(brass, 1.0 - smoothstep(-aa, aa, db)));

		// a slotted brass screw in each corner (at the ends they took room from the words)
		for (int i = 0; i < 4; i++) {
			vec2 q = at - vec2((i % 2 == 0 ? -1.0 : 1.0) * (ph.x - 9.5), (i < 2 ? -1.0 : 1.0) * (ph.y - 9.5));
			float r = 3.0;
			float rd = length(q);
			col = over(col, vec4(0.0, 0.0, 0.0, 0.40 * (1.0 - smoothstep(r - 0.5, r + 1.6, length(q - vec2(0.7, 1.0))))));
			float dome = clamp(1.0 - rd / r, 0.0, 1.0);
			vec3 head = vec3(0.62, 0.46, 0.19) * (0.75 + 0.45 * dome);
			head += vec3(1.0, 0.93, 0.75) * 0.45 * (1.0 - smoothstep(0.0, r * 0.5, length(q - LIGHT_DIR * r * 0.4)));
			head = mix(head, vec3(0.28, 0.18, 0.06), smoothstep(r - 0.9, r, rd));
			vec2 slot_dir = normalize(vec2(1.0, i == 0 ? 0.55 : (i == 1 ? -0.35 : (i == 2 ? -1.6 : 0.1))));
			float slot = abs(dot(q, vec2(-slot_dir.y, slot_dir.x)));
			head = mix(head, vec3(0.16, 0.10, 0.03), (1.0 - smoothstep(0.5, 1.0, slot)) * step(rd, r - 0.8));
			col = over(col, vec4(head, 1.0 - smoothstep(r - 0.6, r + 0.4, rd)));
		}
	}
	COLOR = col * COLOR;
}
