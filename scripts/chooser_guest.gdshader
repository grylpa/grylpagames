shader_type canvas_item;
render_mode blend_premul_alpha;
// A visitor of the chooser: two neighboring frames of its sheet, one melting into the next, so a loop of a few frames moves smoothly.
uniform vec2 grid = vec2(6.0, 4.0);
uniform vec2 one = vec2(0.0);         // the frame now, and the next (column, row)
uniform vec2 two = vec2(0.0);
uniform float along = 0.0;
varying float whole;

void vertex() {
	whole = COLOR.a;
}

void fragment() {
	vec4 a = texture(TEXTURE, (one + UV) / grid);
	vec4 b = texture(TEXTURE, (two + UV) / grid);
	a.rgb *= a.a;
	b.rgb *= b.a;
	COLOR = mix(a, b, along) * whole;
}
