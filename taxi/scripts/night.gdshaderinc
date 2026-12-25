// THE SQUARE'S STREETLIGHTS, for whatever they light (asphalt.gdshader, pavement.gdshader; 2026-12-25): the same spots city_surround.gd
// `_lamp_spots` stands them on, worked out from the square's own rectangle. Until then they lit only the sidewalk, and the square lay gray.
uniform vec4 square = vec4(0.0);          // its corner and size, in the level's space
uniform float tile = 40.0;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
void one_lamp(vec2 at, vec2 p, vec3 n, float gloss, inout vec3 sum) {
	vec3 d = vec3(at - p, 62.0) / tile * 40.0;
	float r2 = dot(d, d);
	vec3 l = d / sqrt(r2);
	float fall = 7800.0 / (r2 + 3600.0);
	fall *= smoothstep(230.0, 60.0, sqrt(r2));
	vec3 h = normalize(l + vec3(0.0, 0.0, 1.0));
	sum += vec3(1.0, 0.74, 0.42) * fall * (max(dot(n, l), 0.0) + gloss * pow(max(dot(n, h), 0.0), 26.0));
}
// all of them on a surface at p facing n: warm light (and, wet, its glints)
vec3 lamps(vec2 p, vec3 n, float gloss) {
	vec3 sum = vec3(0.0);
	if (square.z < 1.0) {
		return sum;
	}
	float st = 4.0 * tile;
	float nx = ceil((square.z - 2.5 * tile) / st) - 1.0;
	float ny = ceil((square.w - 4.5 * tile) / st) - 1.0;
	float kx = floor((p.x - square.x - 1.5 * tile) / st);
	float ky = floor((p.y - square.y - 3.5 * tile) / st);
	for (int i = 0; i < 2; i++) {
		float x = square.x + 1.5 * tile + clamp(kx + float(i), 0.0, nx) * st;
		float y = square.y + 3.5 * tile + clamp(ky + float(i), 0.0, ny) * st;
		if (i == 0 || (kx >= 0.0 && kx < nx)) {
			one_lamp(vec2(x, square.y - 0.62 * tile), p, n, gloss, sum);
			one_lamp(vec2(x, square.y + square.w + 0.62 * tile), p, n, gloss, sum);
		}
		if (i == 0 || (ky >= 0.0 && ky < ny)) {
			one_lamp(vec2(square.x - 0.62 * tile, y), p, n, gloss, sum);
			one_lamp(vec2(square.x + square.z + 0.62 * tile, y), p, n, gloss, sum);
		}
	}
	return sum;
}
