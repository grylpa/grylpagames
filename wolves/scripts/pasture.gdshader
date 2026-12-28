shader_type canvas_item;

// THE FIELD inside the farm fence, on every field tile's sprite (pipe.gd): A SHEEP PASTURE, blade by blade (2026-12-28; it was one flat
// green with a little noise): three layers of short grass, each blade darker at its root and lit at its tip from the upper left, lusher
// and drier stretches running into one another, low clover in drifts, and small daisies and buttercups here and there. A lighter,
// yellower green than the lawn outside the fence, so the farm still reads as its own place, and kept MID-LIGHT: the sheep are white and
// the wolves dark, and both must stand out on it; the flowers are far smaller than anything that moves. In world coordinates, so it runs
// across the tiles. Drawn once per board (level.gd _bake_ground), so its cost is paid once.

varying vec2 world;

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
	return 0.55 * noise(p) + 0.3 * noise(p * 2.1 + 7.3) + 0.15 * noise(p * 4.3 + 19.1);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

// THE CELLS AS FAINT LINES (2026-11-13): a thin soft seam, a little darker, between every two cells --
// BROKEN, so it blends: wobbling, uneven, with gaps. The
// animals move cell to cell, and with no grid to be seen their square turns looked arbitrary. (A mown
// checkerboard was tried first; long before, mowing stripes read as bands across the board.) Anti-aliased
// to about one screen pixel whatever the zoom.
uniform vec2 origin = vec2(0.0);       // the board's top-left corner, in the same space as `world`
uniform float tile = 40.0;

// one layer of blades, `s` units apart: x how much of a blade is here, y how far up it (0 root, 1 tip), z a number of its own
vec3 blades(vec2 p, float s, float seed) {
	vec2 c = floor(p / s);
	vec3 best = vec3(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 k = c + vec2(float(x), float(y));
			float h1 = hash(k + seed);
			float h2 = hash(k + seed + 31.7);
			vec2 root = (k + vec2(h1, h2)) * s;
			float a = -1.57 + (hash(k + seed + 57.1) - 0.5) * 2.4 + (noise(root / 26.0 + seed) - 0.5) * 1.6;
			vec2 along = vec2(cos(a), sin(a));
			vec2 q = p - root;
			float len = s * (0.9 + 0.7 * h2);
			float t = clamp(dot(q, along) / len, 0.0, 1.0);
			float bend = (h1 - 0.5) * 0.7 * t * t * s;
			float off = abs(dot(q, vec2(-along.y, along.x)) - bend);
			float w = s * 0.17 * (1.05 - t);
			float in_it = (1.0 - smoothstep(w, w + 0.45, off)) * step(0.0, dot(q, along)) * step(dot(q, along), len);
			if (in_it * (0.4 + t) > best.x * (0.4 + best.y)) {
				best = vec3(in_it, t, h1);
			}
		}
	}
	return best;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec2 g = (world - origin) / tile;
	vec2 ci = floor(g + 0.5);                            // which line, per axis
	// BROKEN: each line wobbles a little, varies in strength along its length and fades out in gaps,
	// like a seam worn into the grass rather than a ruled line
	vec2 wob = vec2(noise(vec2(world.y / 7.0, ci.x * 3.7)), noise(vec2(world.x / 7.0, ci.y * 5.3 + 40.0))) - 0.5;
	vec2 d = abs(fract(g + 0.5) - 0.5) * tile + wob * 1.4; // units to the nearest cell edge, per axis
	d = abs(d);
	vec2 px = fwidth(world);
	vec2 keep = vec2(smoothstep(0.30, 0.62, noise(vec2(world.y / 13.0, ci.x * 7.1 + 9.0))),
		smoothstep(0.30, 0.62, noise(vec2(world.x / 13.0, ci.y * 6.3 + 21.0))));
	float lx = (1.0 - smoothstep(0.0, 0.9 + px.x, d.x)) * keep.x;
	float ly = (1.0 - smoothstep(0.0, 0.9 + px.y, d.y)) * keep.y;

	// lush, plain and dry, running into one another; and the ground's own gentle rise and fall, lit from the upper left
	float lush = fbm(world / 95.0 + 3.0);
	vec3 base = mix(vec3(0.43, 0.53, 0.23), vec3(0.30, 0.49, 0.20), smoothstep(0.32, 0.62, lush));
	base = mix(base, vec3(0.25, 0.45, 0.22), smoothstep(0.62, 0.80, lush) * 0.7);
	float lie = fbm((world + vec2(6.0, 8.0)) / 48.0) - fbm((world - vec2(6.0, 8.0)) / 48.0);
	base *= 1.0 + clamp(lie, -0.4, 0.4) * 0.45;

	vec3 col = base * (0.70 + 0.12 * noise(world / 2.5));          // the shade between the blades
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		vec3 b = blades(world + vec2(fi * 17.3, fi * 9.1), 6.2 - fi * 0.9, fi * 13.0);
		vec3 tone = base * mix(0.74, 1.24, b.y) * (0.90 + 0.22 * b.z);
		tone += vec3(0.05, 0.045, 0.0) * step(0.86, b.z) * b.y;    // a dry blade
		col = mix(col, tone, b.x * 0.92);
	}
	// clover: round leaves in threes, low and darker, in drifts
	float drift = smoothstep(0.58, 0.72, noise(world / 36.0 + 11.0));
	vec2 cc = floor(world / 6.5);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 k = cc + vec2(float(x), float(y));
			vec2 q = world - (k + 0.2 + 0.6 * vec2(hash(k + 3.1), hash(k + 8.7))) * 6.5;
			float a = atan(q.y, q.x) + hash(k) * 6.28;
			float lobe = length(q) - (1.35 + 0.85 * abs(cos(a * 1.5)));
			float leaf = (1.0 - smoothstep(-0.3, 0.35, lobe)) * drift * step(0.35, hash(k + 21.0));
			vec3 green = vec3(0.24, 0.44, 0.22) * (0.95 + 0.25 * hash(k + 5.0) - 0.10 * dot(q, vec2(0.5, 0.7)));
			col = mix(col, green, leaf * 0.85);
		}
	}
	// flowers: a daisy or a buttercup, never much bigger than a hoof print
	vec2 fc = floor(world / 15.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 k = fc + vec2(float(x), float(y));
			vec2 at = (k + 0.15 + 0.7 * vec2(hash(k + 41.0), hash(k + 77.0))) * 15.0;
			float grows = smoothstep(0.50, 0.66, noise(at / 70.0 + 27.0));
			if (hash(k + 13.0) < grows * 0.55) {
				vec2 q = world - at;
				float yellow = step(0.62, noise(at / 90.0 + 61.0));
				float a = atan(q.y, q.x) + hash(k) * 6.28;
				float r = mix(1.75, 1.35, yellow) * (0.82 + 0.18 * cos(a * mix(9.0, 5.0, yellow)));
				float dist = length(q);
				col *= 1.0 - 0.30 * (1.0 - smoothstep(r * 0.6, r + 1.1, length(q - vec2(0.6, 0.8))));
				vec3 petal = mix(vec3(0.88, 0.89, 0.84), vec3(0.93, 0.78, 0.20), yellow) * (0.93 - 0.05 * (q.x + q.y));
				col = mix(col, petal, 1.0 - smoothstep(r - 0.35, r + 0.25, dist));
				col = mix(col, vec3(0.86, 0.66, 0.16), (1.0 - smoothstep(0.45, 0.80, dist)) * (1.0 - 0.6 * yellow));
			}
		}
	}
	col *= 1.0 - 0.24 * max(lx, ly);
	COLOR = vec4(col, tex.a);
}
