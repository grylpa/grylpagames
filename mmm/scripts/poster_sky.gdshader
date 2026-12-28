shader_type canvas_item;
render_mode unshaded;
// MIND PALACE'S POSTER, THE SKY: the clouds from their small canvas (poster_haze.gdshader) and the stars at two sizes, twinkling.
uniform sampler2D haze : filter_linear, repeat_disable;
varying vec2 world;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// one star layer: at most one star in each `cell`-sized square, `p` of the squares have one
vec3 stars(vec2 w, float cell, float p, float size, float t) {
	vec2 c = floor(w / cell);
	float h = hash(c + 0.37);
	if (h < 1.0 - p) {
		return vec3(0.0);
	}
	vec2 at = (c + 0.2 + 0.6 * vec2(hash(c + 1.3), hash(c + 7.9))) * cell;
	float d = length(w - at);
	float lum = (h - (1.0 - p)) / p;
	float tw = 0.65 + 0.35 * sin(t * (0.8 + 2.2 * hash(c + 4.2)) + h * 60.0);
	float core = 1.0 - smoothstep(0.0, size, d);
	float glow = (1.0 - smoothstep(0.0, size * 4.0, d)) * 0.25;
	vec3 hue = mix(vec3(0.75, 0.82, 1.0), vec3(1.0, 0.92, 0.80), hash(c + 9.1));
	return hue * (core + glow) * (0.45 + 0.55 * lum) * tw;
}

void vertex() {
	world = VERTEX;
}

void fragment() {
	vec3 col = texture(haze, UV).rgb;
	col *= col;
	col += stars(world, 11.0, 0.10, 0.9, TIME) * 0.55;
	col += stars(world + 300.0, 47.0, 0.20, 1.5, TIME * 0.7) * 0.85;
	COLOR = vec4(col, 1.0);
}
