shader_type canvas_item;

// STORM'S ROOM FLOORS (2026-11-12), drawn as ONE mesh for the whole house (level.gd _draw_floors; a sprite and
// a material a tile were ~1,000 draws a frame). Three floors a house has, ONE TILE PER CELL in every one of them -- the
// player walks, places tools and catches leaks cell by cell, so the grid must always read ("don't lose
// the tiles"). The vertex color is the room's color (room_looks.gd: a house room's material color, never
// blue -- the water must read on it): with the material, it is how the player tells the rooms apart.
//   kind 0 POLISHED MARBLE: two close tones of the room's color in a checker, soft clouding, fine pale
//          veins running on across the cells.
//   kind 1 GLAZED CERAMIC: a pillowed glossy tile in a thin grout close to its tone; with `checker`, cut corners round a
//          small dark tile where four meet (an old kitchen's octagons and dots).
//   kind 2 TERRACOTTA: matte fired clay in a narrow mortar a step darker, every tile its own hue, pitted, its
//          corners worn round.
// LIT SINCE 2026-12-24 from the house's upper left like the furniture on it: each tile's edge is a real rounded slope, each tile
// lies a hair out of level, and the windows' light is REFLECTED in the polished ones -- broken from tile to tile and bent
// over their edges, which is what makes a floor look polished. (It was a white dot on every tile.)
// They replaced boards, small kitchen tiles and carpet drawn per cell on the CPU, whose planks and
// patterns hid the cells or read as a parquet ("unclear").
//
// The pattern is laid from the tile's BOARD CELL (`cell`), never from MODEL_MATRIX: the camera
// moves the matrix, and a checker laid from it flashes between its tones as the view glides (Mind
// Palace, 2026-11-12). Hairlines are sized in SCREEN pixels so nothing shimmers when the camera zooms.

uniform vec2 origin = vec2(0.0);          // the corner of the board's first cell
varying vec2 cell;
varying float kind;
varying float checker;                    // marble: a checker of two tones ("not all rooms should be checkerboard -- most should not")

varying vec2 world;
varying vec4 tint;      // the node's tint: the room's color

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.03 + 17.1;
		a *= 0.5;
	}
	return v;
}

// distance (px) to the edge of a rounded square of half-size h and corner radius r, centered at 0;
// negative inside
float rbox(vec2 q, float h, float r) {
	vec2 d = abs(q) - vec2(h - r);
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

void vertex() {
	world = VERTEX - origin;
	cell = floor(world / 40.0 - UV + 0.5);          // (the same at a tile's four corners)
	tint = vec4(COLOR.rgb, 1.0);
	float code = floor(COLOR.a * 8.0);
	kind = floor(code / 2.0);
	checker = code - kind * 2.0;
}

// the slope of a rounded tile at c (from its center), half-size h, corner radius r, over the last `w` of it
vec2 slope(vec2 c, float h, float r, float w, out float d) {
	vec2 a = abs(c) - vec2(h - r);
	d = length(max(a, 0.0)) + min(max(a.x, a.y), 0.0) - r;
	vec2 dir = (a.x > 0.0 && a.y > 0.0) ? normalize(a) : (a.x > a.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0));
	float u = clamp(1.0 + d / w, 0.0, 1.0);
	return dir * sign(c) * u * u;
}

void fragment() {
	vec2 c = UV * 40.0 - 20.0;                 // px from the cell's center
	float px = max(fwidth(world.x), 0.001);
	vec3 base;
	vec3 joint_col;
	vec2 g;
	float d;
	float gloss;
	vec2 lie = vec2(hash(cell + 3.3), hash(cell + 8.1)) - 0.5;          // how far out of level it lies
	if (kind < 0.5) {
		g = slope(c, 19.75, 0.8, max(1.5, 1.6 * px), d) * 0.75;
		float shade = mix(1.0, 0.80, mod(cell.x + cell.y, 2.0) * checker);
		shade *= 0.93 + 0.12 * hash(cell + 13.7);
		vec2 m = world + 60.0 * vec2(hash(cell + 1.0), hash(cell + 2.0));           // every slab cut from its own place
		float cloud = fbm(m / 24.0);
		shade *= 0.88 + 0.24 * cloud;
		float v = abs(fbm(m / 62.0 + vec2(3.1, 7.7) + 0.35 * cloud) - 0.5);
		float av = fwidth(v);
		float vein = (1.0 - smoothstep(0.0, 0.009 + av, v)) * smoothstep(0.04, 0.008, av);
		base = tint.rgb * shade;
		base = mix(base, base * vec3(0.70, 0.66, 0.62), smoothstep(0.10, 0.0, v) * 0.35);
		base = mix(base, vec3(0.96, 0.94, 0.90), vein * 0.26);
		joint_col = tint.rgb * 0.42;
		gloss = 1.0;
	} else if (kind < 1.5) {
		vec2 ac = abs(c);
		g = slope(c, 19.35, 1.6, 2.6, d) * 0.80;
		base = tint.rgb * (0.95 + 0.10 * hash(cell + 1.7)) * (0.965 + 0.07 * noise(world / 9.0 + cell));
		joint_col = mix(vec3(0.80, 0.78, 0.74), tint.rgb, 0.5) * (0.72 + 0.10 * noise(world / 2.0));
		if (checker > 0.5) {
			float e = (ac.x + ac.y - 33.0) * 0.7071;                 // the cut corner
			if (e > d) { d = e; g = sign(c) * 0.7071 * pow(clamp(1.0 + e / 2.6, 0.0, 1.0), 2.0) * 0.80; }
			float dot_ = (33.9 - ac.x - ac.y) * 0.7071;              // the small dark tile the four corners leave
			dot_ = max(dot_, max(ac.x, ac.y) - 20.5);
			if (dot_ < 0.0) {
				d = dot_;
				base = tint.rgb * vec3(0.36, 0.33, 0.34);
				g = -sign(c) * 0.7071 * pow(clamp(1.0 + dot_ / 1.6, 0.0, 1.0), 2.0) * 0.7;
			}
		}
		float cr = abs(fbm(world / 7.0 + cell * 3.1) - 0.5);
		float acr = fwidth(cr);
		base *= 1.0 - 0.07 * (1.0 - smoothstep(0.004, 0.006 + acr, cr)) * smoothstep(0.03, 0.008, acr);
		gloss = 1.25;
	} else {
		g = slope(c + lie * 0.6, 18.8, 3.2, 4.2, d) * 0.62;
		float h = hash(cell + 4.4);
		float body = fbm(world / 6.0 + cell * 2.3);
		base = tint.rgb * mix(vec3(1.10, 0.98, 0.88), vec3(0.88, 0.82, 0.78), h) * (0.80 + 0.36 * body);
		base = mix(base, tint.rgb * vec3(0.62, 0.52, 0.48), smoothstep(0.55, 0.80, fbm(world / 15.0 + cell * 7.0)) * 0.35);       // where the kiln was hotter
		float pit = smoothstep(0.80, 0.88, noise(world / 1.6 + cell * 5.0)) * smoothstep(0.6, 0.2, px);
		base *= 1.0 - 0.30 * pit;
		joint_col = tint.rgb * 0.62 * (0.80 + 0.30 * noise(world / 1.5));
		g += (vec2(noise(world / 4.0), noise(world / 4.0 + 40.0)) - 0.5) * 0.16;
		gloss = 0.16;
	}
	float on = 1.0 - smoothstep(-0.5 * max(0.6, px), 0.5 * max(0.6, px), d);
	vec3 n = normalize(vec3(g + lie * 0.035, 1.0));
	float lit = 0.40 + 0.60 * max(dot(n, vec3(-0.4208, -0.6211, 0.6612)), 0.0) / 0.6612;
	vec3 col = base * lit;
	// the windows' light in the polish
	vec2 r = world / 95.0 + n.xy * 1.1 + lie * 0.28;
	float win = smoothstep(0.50, 0.78, noise(vec2(r.x + r.y * 0.55, r.y * 0.35 - r.x * 0.12)));
	col += vec3(0.86, 0.94, 1.0) * gloss * (0.105 * win + 0.42 * pow(max(dot(n, vec3(-0.2309, -0.3408, 0.9113)), 0.0), 60.0) * smoothstep(0.10, 0.45, length(g)));
	COLOR = vec4(mix(joint_col, col, on), 1.0);
}
