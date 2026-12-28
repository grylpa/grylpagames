shader_type canvas_item;
render_mode unshaded;
// The walk's picture (walk.gd): the park at dusk, plus each pair of lamps' own light, as bright as it burns now. The pictures hold SQUARE ROOTS of light
// (devtools/make_scene.py friends): squared, added, then toned, as in scripts/scene_poster.gdshader.
uniform sampler2D light_1 : hint_default_black, filter_linear;
uniform vec3 lamps = vec3(1.0);
uniform vec3 hue = vec3(1.0, 0.565, 0.195);
uniform float dim = 1.0;

void fragment() {
	vec3 c = texture(TEXTURE, UV).rgb;
	vec3 a = texture(light_1, UV).rgb;
	c = c * c * 2.0 + hue * dot(a * a, lamps) * 4.0;
	c *= dim;
	c = c * (2.51 * c + 0.03) / (c * (2.43 * c + 0.59) + 0.14);
	COLOR = vec4(sqrt(clamp(c, 0.0, 1.0)), 1.0);
}
