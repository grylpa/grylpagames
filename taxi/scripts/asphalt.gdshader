shader_type canvas_item;
#include "res://taxi/scripts/night.gdshaderinc"

// THE ROAD, on every road tile's sprite (pipe.gd gives each tile its own copy of one material). The
// tile's own art (a flat gray square with a yellow dot) is replaced by rough asphalt with a faint
// grid on the cell lines; only its alpha is kept. Worked out in WORLD coordinates, so the texture
// runs on across tiles (and whatever a tile's rotation) instead of repeating in each one. (A drawn
// city of blocks and rooftops, and a stud on each cell's center, were tried and removed.)

varying vec2 world;
varying vec2 tile_local;

// ROUNDED OUTER CORNERS (scripts/road_corners.gd convex): a corner flagged here is cut off on an arc
// of round_r, in the tile's own frame (the offset from the tile's center), so a bend's outside
// corner is round like its inside one. Each road tile has its own copy of this material.
uniform vec4 round_corners = vec4(0.0);
uniform float round_r = 8.0;
const vec2 CORNER_SIGN[4] = vec2[4](vec2(1.0, 1.0), vec2(-1.0, 1.0), vec2(-1.0, -1.0), vec2(1.0, -1.0));
// THE PLAZA'S DETAILS (2026-11-12), all flat paint and texture, so the cabs still drive over every cell:
// set per tile by pipe.gd. `cell` is the tile's board cell (picks its manhole or stain); `bay` points
// from a BAY (a notch along the edge: a dead end, road on one side only) toward the square, zero
// elsewhere -- a bay is outlined in worn yellow paint like a taxi rank.
uniform vec2 cell = vec2(0.0);
uniform vec2 bay = vec2(0.0);

// how far off the paint of the word TAXI a point is (below 0: on it); the word 4.2 wide and 1 tall round 0
float bar(vec2 q, vec2 a, vec2 b) {
	vec2 pa = q - a;
	vec2 ba = b - a;
	vec2 u = ba / length(ba);
	vec2 d = abs(vec2(dot(pa - ba * 0.5, u), dot(pa - ba * 0.5, vec2(-u.y, u.x)))) - vec2(length(ba) * 0.5, 0.115);
	return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0);
}
float word(vec2 q) {
	float d = min(bar(q, vec2(-2.10, -0.385), vec2(-1.20, -0.385)), bar(q, vec2(-1.65, -0.4), vec2(-1.65, 0.5)));
	d = min(d, min(bar(q, vec2(-1.02, 0.5), vec2(-0.56, -0.46)), min(bar(q, vec2(-0.10, 0.5), vec2(-0.56, -0.46)), bar(q, vec2(-0.86, 0.22), vec2(-0.26, 0.22)))));
	d = min(d, min(bar(q, vec2(0.18, -0.5), vec2(0.98, 0.5)), bar(q, vec2(0.98, -0.5), vec2(0.18, 0.5))));
	d = min(d, bar(q, vec2(1.42, -0.5), vec2(1.42, 0.5)));
	return d;
}
float height(vec2 q) { return 0.95 * noise(q * 0.62) + 0.70 * noise(q * 1.25 + 9.0) + 0.9 * noise(q / 11.0); }

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	// the sprite's own pixels (a 40 px tile, centered) turned like the tile but NOT scaled, whatever
	// scale the board is drawn at
	tile_local = mat2(normalize(MODEL_MATRIX[0].xy), normalize(MODEL_MATRIX[1].xy)) * VERTEX;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float keep = 1.0;
	for (int i = 0; i < 4; i++) {
		if (round_corners[i] > 0.5) {
			vec2 q = tile_local * CORNER_SIGN[i] - vec2(20.0 - round_r);
			if (q.x > 0.0 && q.y > 0.0) {
				keep = min(keep, 1.0 - smoothstep(round_r - 0.6, round_r + 0.6, length(q)));
			}
		}
	}
	// THE SQUARE AT NIGHT (2026-12-25; it was an evenly gray sheet, "taxi in the games themselves"): coarse asphalt with its stones
	// standing out, LIT BY THE STREETLIGHTS round it -- warm pools reaching in from the edges, the moon's blue in the middle -- and,
	// big across it, the station's own name in worn yellow paint between two checkered bands, like a cab's. All flat: the cabs drive
	// over every cell, and the grid they move on stays.
	float hh = height(world);
	vec3 n = normalize(vec3(hh - height(world + vec2(0.7, 0.0)), hh - height(world + vec2(0.0, 0.7)), 1.0));
	float stone = hash(floor(world / 2.1) + 7.0);
	vec3 alb = vec3(0.088, 0.090, 0.098) * (0.80 + 0.40 * noise(world / 52.0)) * (0.86 + 0.28 * hash(floor(world / 1.1)));
	alb *= stone > 0.93 ? 1.9 : (stone < 0.06 ? 0.55 : 1.0);
	float crack = abs(noise(world / 18.0 + 5.0) - 0.5);
	alb *= 1.0 - 0.60 * (1.0 - smoothstep(0.003, 0.012, crack)) * smoothstep(0.55, 0.75, noise(world / 90.0 + 8.0));
	float gl = min(20.0 - abs(tile_local.x), 20.0 - abs(tile_local.y));
	alb = mix(alb, vec3(0.24, 0.24, 0.23), (1.0 - smoothstep(0.3, 0.9, gl)) * 0.50);
	if (square.z > 1.0) {
		float wide = min(square.z - 2.0 * tile, 9.0 * tile);
		vec2 w = (world - square.xy - square.zw * 0.5) / (wide / 4.75);
		float worn = smoothstep(0.20, 0.42, noise(world / 5.0) * 0.55 + noise(world / 21.0 + 3.0) * 0.45) * (0.72 + 0.28 * step(0.10, stone));
		float px = 4.75 / wide;
		float paint = 1.0 - smoothstep(-px, px, word(w));
		vec2 ch = vec2(w.x, abs(w.y) - 0.98);
		float band = step(abs(w.x), 2.24) * step(abs(ch.y), 0.187);
		paint = max(paint, band * mod(floor(w.x / 0.187 + 100.0) + floor((ch.y + 0.187) / 0.187), 2.0));
		alb = mix(alb, vec3(0.62, 0.40, 0.055), paint * worn * 0.70);
	}
	vec2 q = tile_local;
	// an OIL STAIN on a few cells: a dark ragged blot with a faint rainbow sheen
	if (hash(cell + 4.4) > 0.982) {
		vec2 sc = vec2(hash(cell + 1.1) - 0.5, hash(cell + 2.2) - 0.5) * 16.0;
		float r = 9.0 + 5.0 * noise((q - sc) / 4.0 + cell);
		float blot = 1.0 - smoothstep(r - 3.0, r, length(q - sc));
		alb *= 1.0 - 0.45 * blot;
		vec3 sheen = 0.5 + 0.5 * cos(6.2832 * (noise(q / 3.0 + cell) + vec3(0.0, 0.33, 0.67)));
		alb += sheen * 0.012 * blot;
	}
	// a MANHOLE COVER on a few others: cast iron, a raised rim, a ring of studs and a cross-hatched face
	if (hash(cell + 9.7) > 0.985) {
		vec2 mc = vec2(hash(cell + 3.3) - 0.5, hash(cell + 5.5) - 0.5) * 10.0;
		vec2 m = q - mc;
		float d = length(m);
		float disc = 1.0 - smoothstep(8.6, 9.4, d);
		vec3 iron = vec3(0.075, 0.075, 0.082) * (0.9 + 0.2 * noise(m / 2.0 + cell));
		float hatch = step(0.5, fract((m.x + m.y) / 2.4)) * step(0.5, fract((m.x - m.y) / 2.4));
		iron *= 0.86 + 0.24 * hatch * (1.0 - smoothstep(5.8, 6.4, d));
		iron = mix(iron, vec3(0.17, 0.17, 0.18), (1.0 - smoothstep(0.5, 1.2, abs(d - 7.6))));   // the rim
		iron += vec3(0.030, 0.014, 0.0) * smoothstep(0.65, 0.9, noise(m / 3.0 + 7.0));           // rust
		alb = mix(alb, iron, disc);
		alb *= 1.0 - 0.25 * (1.0 - smoothstep(9.0, 10.5, d)) * step(9.0, d);               // its seat
	}
	// a BAY: worn yellow lines along its three closed sides, 3 px in from the edge
	if (length(bay) > 0.5) {
		vec2 a = normalize(bay);                       // toward the square
		vec2 b = vec2(-a.y, a.x);
		float along = dot(q, a);                       // -20 (the closed end) .. 20 (open to the square)
		float across = dot(q, b);
		float w = 1.0 - smoothstep(0.7, 1.3, abs(abs(across) - 15.5));
		float sides = w * step(along, 20.0) * step(-16.6, along);
		float end = (1.0 - smoothstep(0.7, 1.3, abs(along + 15.5))) * step(abs(across), 16.3);
		float paint = clamp(sides + end, 0.0, 1.0) * (0.55 + 0.45 * step(0.35, noise(q / 2.5 + cell * 3.0)));
		alb = mix(alb, vec3(0.70, 0.46, 0.060), paint * 0.80);
	}
	vec3 warm = lamps(world, n, 0.0);
	vec3 c = alb * (vec3(0.62, 0.70, 0.98) * (0.45 + 0.55 * dot(n, vec3(-0.42, -0.62, 0.66))) + 2.9 * warm) + lamps(world, n, 1.0) * 0.014;
	COLOR = vec4(sqrt(clamp(c, 0.0, 1.0)), tex.a * keep);
}
