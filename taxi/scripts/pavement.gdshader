shader_type canvas_item;
// THE SIDEWALK round Taxi's square at night, after rain (2026-12-25; city_surround.gd): granite slabs on the board's own grid, each a
// little tipped and off in tone, their joints sunk, damp in patches; lit by the streetlights (night.gdshaderinc). Drawn into the still ground.
#include "res://taxi/scripts/night.gdshaderinc"
varying vec2 p;
void vertex() { p = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy; }

float height(vec2 q) {
	vec2 g = (q - square.xy) / (tile * 0.5);
	vec2 id = floor(g);
	vec2 e = min(fract(g), 1.0 - fract(g)) * tile * 0.5;
	float m = min(e.x, e.y);
	return 1.5 * smoothstep(0.2, 2.0, m) + 0.022 * ((hash(id + 3.0) - 0.5) * q.x + (hash(id + 8.0) - 0.5) * q.y) + 0.35 * noise(q * 0.5) + 0.25 * noise(q * 1.1);
}
void fragment() {
	float h = height(p);
	vec3 n = normalize(vec3(h - height(p + vec2(0.7, 0.0)), h - height(p + vec2(0.0, 0.7)), 0.9));
	vec2 g = (p - square.xy) / (tile * 0.5);
	vec2 id = floor(g);
	vec2 e = min(fract(g), 1.0 - fract(g)) * tile * 0.5;
	vec3 stone = mix(vec3(0.070, 0.068, 0.078), vec3(0.120, 0.114, 0.118), hash(id)) * (0.78 + 0.30 * noise(p * 0.8) + 0.25 * noise(p * 0.12));
	stone *= 0.35 + 0.65 * smoothstep(0.2, 1.5, min(e.x, e.y));
	float damp = smoothstep(0.42, 0.62, noise(p / 46.0 + 7.0));
	stone *= 1.0 - 0.35 * damp;
	vec3 c = stone * (vec3(0.30, 0.34, 0.50) * (0.55 + 0.45 * n.z) + 2.7 * lamps(p, n, 0.0)) + 0.10 * lamps(p, n, 3.2) * (0.25 + 0.75 * damp) * (1.0 - step(9.0, 0.0)) * 0.55;
	COLOR = vec4(sqrt(clamp(c, 0.0, 1.0)), 1.0);
}
