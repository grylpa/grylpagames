shader_type canvas_item;
render_mode blend_mul, unshaded;
// SUN AND LEAF SHADE drifting over the mosaic table (level.gd _dress_ground): one repeating picture of soft round patches of sun
// (devtools/make_dapple.py) laid twice, each going its own slow way, one with the other -- so the patches open, close and wander as
// a tree's do in a light wind. It only ever takes light away (white is full sun), so nothing burns out. Two reads of a picture a
// pixel: cheap on a phone. Under the cards, never on them.
uniform sampler2D sun : repeat_enable, filter_linear;
uniform vec2 size = vec2(680.0, 1200.0);
uniform vec3 shade = vec3(0.64, 0.70, 0.78);
void fragment() {
	vec2 p = UV * size / 1150.0; float s = sin(TIME * 0.23);
	float a = texture(sun, p + vec2(TIME * 0.0060 + 0.008 * s, TIME * 0.0028)).r; float b = texture(sun, vec2(p.y, -p.x) * 0.71 + vec2(0.37 - TIME * 0.0046, 0.61 + TIME * 0.0050 - 0.007 * s)).r;
	COLOR = vec4(mix(shade, vec3(1.0), smoothstep(0.16, 0.86, a + b * 0.75)), 1.0);
}
