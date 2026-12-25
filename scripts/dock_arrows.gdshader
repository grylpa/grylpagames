shader_type canvas_item;
render_mode blend_premul_alpha;
// THE WAY THINGS FLOW, before a sender or a receiver: three arrows of glass set in the ground, light in them (scripts/dock_art.gd). On a
// live dock they light one after another; on an idle one they stand dim. The rect is 40 x 36 board units, x toward the board.
uniform float out_way = 1.0;          // 1: into the board (a sender); -1: out of it
uniform float live = 0.0;
varying vec4 hue;
// smoothstep that may run downhill too (a > b): the built-in one is undefined there
float ease_(float a, float b, float x) { float t = clamp((x - a) / (b - a), 0.0, 1.0); return t * t * (3.0 - 2.0 * t); }

void vertex() {
	hue = COLOR;
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(40.0, 36.0);
	vec3 h = hue.rgb * hue.rgb;
	float wide = fwidth(p.x) + 0.05;
	vec3 c = vec3(0.0);
	float a = 0.0;
	float at = fract(TIME * 1.1) * 4.4 - 0.6;
	for (int i = 0; i < 3; i++) {
		float n = float(i) - 1.0;
		vec2 q = vec2((p.x - n * 9.0 * out_way) * out_way, abs(p.y));
		vec2 s0 = vec2(2.8, 0.0);
		vec2 ba = vec2(-6.4, 8.6);
		vec2 pa = q - s0;
		float d = length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
		float on = mix(0.34, 0.70 + 1.25 * (1.0 - ease_(0.0, 1.2, abs(float(i) - at))), live);
		float rim = ease_(3.05 + wide, 3.05 - wide, d);
		float glass = ease_(2.0 + wide, 2.0 - wide, d);
		float core = ease_(1.7, 0.2, d);
		a = max(a, rim);
		a = max(a, 0.62 * exp(-max(d - 2.4, 0.0) * 0.85));       // the bed's soft shade on the ground
		c += rim * (1.0 - glass) * vec3(0.012, 0.012, 0.016) * (1.0 + 0.8 * step(q.y, 0.0));
		c += glass * (h * (0.45 + 1.3 * on) + mix(h, vec3(1.0), 0.6) * core * on * 0.75);
		c += h * on * 0.55 * exp(-d * d * 0.055) * (1.0 - glass);
	}
	float edge = ease_(0.5, 0.36, max(abs(UV.x - 0.5), abs(UV.y - 0.5)));
	c *= edge;
	c = c * (2.51 * c + 0.03) / (c * (2.43 * c + 0.59) + 0.14);
	COLOR = vec4(sqrt(clamp(c, 0.0, 1.0)) * ease_(0.0, 0.03, max(c.r, max(c.g, c.b))), a) * hue.a;
}
