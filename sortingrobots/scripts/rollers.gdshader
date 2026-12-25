shader_type canvas_item;
// THE ROLLERS TURN (2026-12-25): the still picture has the steel; this adds only what a turn shows -- a glint and the scuffs riding over
// each roller's front, each roller a step behind the one above, so that the ripple runs down the belt at the parcels' own pace (a true turn
// would put each roller nearly half a turn behind the next, and the eye could not tell which way it runs).
uniform vec2 span = vec2(298.0, 680.0);   // the belt, in the game's units
uniform float top_y = 430.0;
uniform float half_h = 600.0;             // half the screen
uniform float unit = 100.0;               // the game's units to one of the hall's
uniform float turn = 0.0;
uniform float side = 0.0;
const float STEP = 0.2225;
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y); }
void fragment() {
	vec2 p = UV * span;
	float z = (p.y + top_y - half_h + 0.806 * unit * 0.6448) / (unit * 0.7643) / STEP;
	float i = floor(z);
	float v = (fract(z) - 0.5) * STEP * 0.7643 / 0.094;
	float on = smoothstep(1.0, 0.86, abs(v));
	float a = asin(clamp(v, -1.0, 1.0));
	float t = turn - i * 0.55;
	float d = mod(a - t + 3.14159, 6.28318) - 3.14159;
	float glint = exp(-d * d * 42.0) * 0.30 + exp(-d * d * 5.0) * 0.07;
	float sc = smoothstep(0.62, 0.86, vn(vec2(p.x * 0.055 + i * 13.0 + side, (a - t) * 1.6 + i * 7.0)));
	float dark = sc * 0.20 * (1.0 - glint * 2.0);
	glint *= 0.75 + 0.5 * vn(vec2(p.x * 0.4, i * 5.0));
	float edge = smoothstep(0.0, 10.0, p.x) * smoothstep(0.0, 10.0, span.x - p.x);
	float al = max(glint, dark) * on * edge;
	COLOR = vec4(glint > dark ? vec3(1.0, 0.95, 0.86) : vec3(0.05, 0.04, 0.035), al);
}
