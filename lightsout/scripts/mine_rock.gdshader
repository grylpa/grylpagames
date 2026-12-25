shader_type canvas_item;

// THE ROCK OF THE COAL MINE (LightsoutLevelConfig.LOOK 1): what the tunnels are cut through, in place of
// the garden's lawn (level.gd _fit_ground_to_board puts this on a rect where the lawn was). Dark rough
// rock in broad blocky masses with cracks between them, a seam of coal running through here and there
// (near-black, with a faint sheen), and now and then a fleck of mineral catching the light. In WORLD
// coordinates, like the floor.

// THE ROCK STANDS UP (2026-12-24): the pillars between the tunnels were dark squares with a shade all round, which read
// as pits. Now the light comes from the top left: a pillar has a lit top with a bright rim toward the light, its SOUTH
// FACE shows below its top, and it throws its shadow down and to the right on the tunnel floor. Both the rock
// (mine_rock) and the floor (garden_path) read where the rock is from the board's own cells: `cells`, one texel a cell
// -- 0 rock, 0.5 a dock, 1 floor -- with its corners rounded as RoadCorners rounds them.
uniform sampler2D cells : filter_nearest, repeat_disable;
uniform vec2 cells_n = vec2(1.0);
uniform vec2 grid0 = vec2(0.0);          // the top left corner of cell (0, 0)
const float CELL = 40.0;
const float ROUND = 8.0;                 // RoadCorners.R

float cell_kind(vec2 c) {
	if (c.x < 0.0 || c.y < 0.0 || c.x >= cells_n.x || c.y >= cells_n.y) { return 0.0; }
	return textureLod(cells, (c + 0.5) / cells_n, 0.0).r;
}

// What is at a point: 0 rock, 0.5 a dock, 1 floor.
float ground_at(vec2 p) {
	vec2 g = (p - grid0) / CELL;
	vec2 c = floor(g);
	float k = cell_kind(c);
	vec2 f = (g - c - 0.5) * CELL;
	vec2 q = abs(f) - (CELL * 0.5 - ROUND);
	if (q.x > 0.0 && q.y > 0.0 && length(q) > ROUND && (k < 0.25 || k > 0.75)) {
		vec2 s = sign(f);
		float a = cell_kind(c + vec2(s.x, 0.0));
		if (abs(a - k) > 0.75 && a == cell_kind(c + vec2(0.0, s.y)) && a == cell_kind(c + s)) { return a; }
	}
	return k;
}

uniform vec2 origin = vec2(0.0);         // where this rect stands on the board
varying vec2 board;
varying vec2 world;
varying vec4 tint;      // the node's tint (modulate): dimmed with the tunnels when the lanterns go out

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 hash2(vec2 p) {
	return vec2(hash(p), hash(p + 17.3));
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	tint = COLOR;
	board = origin + VERTEX;
}

void fragment() {
	// blocky masses: the nearest of a coarse jittered grid; cracks where two masses meet
	vec2 g = world / 34.0;
	vec2 gi = floor(g);
	float d1 = 9.0;
	float d2 = 9.0;
	vec2 id = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = gi + vec2(float(x), float(y));
			vec2 pt = c + 0.1 + 0.8 * hash2(c);
			float d = length(g - pt);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				id = c;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	float crack = 1.0 - smoothstep(0.0, 0.05, d2 - d1);
	vec3 rock = mix(vec3(0.150, 0.146, 0.150), vec3(0.205, 0.198, 0.196), hash(id + 2.0));     // darker and cooler than the floor
	rock *= 0.80 + 0.35 * noise(world / 7.0) + 0.10 * (noise(world / 2.0) - 0.5);
	// facets: each mass a little lighter on one side
	rock *= 0.92 + 0.12 * clamp(dot(normalize(g - (id + 0.5)), vec2(-0.6, -0.8)), -1.0, 1.0);
	vec3 col = mix(rock, vec3(0.03, 0.03, 0.03), crack * 0.8);
	// coal seams: broad, nearly level STRATA, gently warped, near-black with a faint bluish sheen, only
	// in some stretches (thin wiggly bands read as scribbles)
	float strata = (world.y + 26.0 * noise(world / 160.0) + 6.0 * noise(world / 40.0)) / 120.0;
	float band = abs(fract(strata) - 0.5) * 2.0;                     // 0 at a seam's middle
	float seam = (1.0 - smoothstep(0.10, 0.20, band)) * smoothstep(0.45, 0.65, noise(world / 200.0 + 5.0));
	vec3 coal = vec3(0.04, 0.04, 0.05) + vec3(0.05, 0.06, 0.08) * step(0.82, noise(world / 3.0));
	col = mix(col, coal, seam);
	// a rare mineral fleck
	float fleck = step(0.996, hash(floor(world / 1.5))) * step(0.6, noise(world / 50.0));
	col += vec3(0.30, 0.26, 0.16) * fleck * 0.45;
	// the south face: from where the top ends down to the floor, FACE units of it
	const float FACE = 11.0;
	float jag = 2.2 * (noise(vec2(world.x / 5.0, 3.0)) - 0.5);          // a broken edge, not a ruled one
	float below = 99.0;
	for (int k = 1; k <= 12; k++) {
		if (ground_at(board + vec2(0.0, float(k))) > 0.75) { below = float(k); break; }
	}
	if (below < FACE + jag) {
		float up = below / FACE;                                          // 0 at its foot
		float rib = noise(vec2(world.x / 2.6, world.y / 14.0));
		vec3 face = vec3(0.165, 0.128, 0.098) * (0.55 + 0.75 * rib) * (0.35 + 0.65 * up);
		face = mix(face, vec3(0.03), smoothstep(0.62, 0.75, noise(vec2(world.x / 3.4 + 40.0, world.y / 30.0))) * 0.7);
		col = face;
		// the lip where the top turns down into it
		col += vec3(0.20, 0.160, 0.115) * smoothstep(FACE + jag - 2.4, FACE + jag - 0.6, below);
	} else {
		// the rim toward the light catches it; the one away from it falls off dark
		float lit = 0.0;
		float dark = 0.0;
		for (int k = 1; k <= 4; k++) {
			float w = 0.30 - 0.05 * float(k);
			lit += w * step(0.75, ground_at(board + vec2(-0.75, -0.85) * float(k)));
			dark += w * step(0.75, ground_at(board + vec2(1.0, 0.0) * float(k)));
		}
		lit *= 0.75 + 0.5 * noise(world / 3.0);
		col += vec3(0.30, 0.245, 0.180) * lit;
		col *= 1.0 - 0.55 * dark;
	}
	COLOR = vec4(col, 1.0) * tint;
}
