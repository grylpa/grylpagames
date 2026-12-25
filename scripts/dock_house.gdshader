shader_type canvas_item;
render_mode blend_premul_alpha;
// A sender or a receiver (scripts/dock_art.gd): the thing without its color, its shadow in the alpha (TEXTURE), and beside it (`light`)
// r what takes the dock's color, g the light it gives off in that color, b its own warm light. Both hold SQUARE ROOTS of light
// (devtools/make_dock_houses.py). The dock's color and fading come in COLOR, so all docks of a kind are drawn together.
uniform sampler2D light : filter_linear_mipmap, hint_default_black;
uniform float day = 1.0;              // how much of the daylight is left (a night board: less)
uniform float glow = 0.55;            // how strongly the light inside burns
uniform float warm = 0.6;             // and its lamps and windows
uniform float breathe = 0.0;          // a live dock's light slowly swells and sinks
uniform vec3 tone = vec3(1.0);         // the hour's light on it
varying vec4 hue;

void vertex() {
	hue = COLOR;
}

void fragment() {
	vec4 b = texture(TEXTURE, UV);
	vec3 h = hue.rgb * hue.rgb;
	vec3 l = texture(light, UV).rgb;
	l *= l * 2.0;
	vec3 c = (b.rgb * b.rgb * b.a + h * l.r) * day * tone;
	c += (h * 0.8 + 0.2 * dot(h, vec3(0.4))) * l.g * glow * (1.0 + breathe * 0.35 * sin(TIME * 2.6)) * 1.3;
	c += vec3(1.0, 0.62, 0.26) * l.b * warm;
	c *= 0.72;
	c = c * (2.51 * c + 0.03) / (c * (2.43 * c + 0.59) + 0.14);
	COLOR = vec4(sqrt(clamp(c, 0.0, 1.0)), b.a) * hue.a;
}
