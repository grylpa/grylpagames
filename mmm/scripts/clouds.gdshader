shader_type canvas_item;
// The sea of clouds under the palace (menu_world.gd): one picture that repeats from side to side, drifting; its top wavers slowly.
uniform sampler2D pic : repeat_enable, filter_linear;
uniform float at = 0.0;          // how far it has drifted, in pictures
uniform float wide = 0.66;       // how much of the picture is seen across
uniform float t = 0.0;
uniform vec4 shade : source_color = vec4(1.0);

void fragment() {
	vec2 q = vec2(UV.x * wide + at, UV.y);
	q.y += 0.012 * sin(q.x * 23.0 + t * 0.35) * (1.0 - UV.y);
	COLOR = texture(pic, vec2(fract(q.x), clamp(q.y, 0.004, 0.996))) * shade;
}
