shader_type canvas_item;
// AN EMBROIDERED LETTER: satin stitch, the threads slanting across it. Shade only, so its color and its shape stay the level's.
varying vec2 p;
void vertex() { p = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy; }
void fragment() {
	vec4 c = COLOR;
	float a = (p.x + p.y * 0.55) / 2.3;
	float t = fract(a) * 2.0 - 1.0;
	float row = fract(sin(floor(a) * 91.7) * 437.5);
	float l = 0.90 + 0.10 * (1.0 - t * t) - 0.20 * t * t * t * t - 0.07 * row;
	vec3 lit = c.rgb * l;
	lit += (1.0 - step(0.25, dot(c.rgb, vec3(0.34)))) * 0.16 * (1.0 - t * t);          // black thread shines instead
	COLOR = vec4(lit, c.a);
}
