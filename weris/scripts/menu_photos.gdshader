shader_type canvas_item;
render_mode unshaded, blend_mul;
// THE POSTER'S PORTRAITS (menu_world.gd): laid over the white insides of the frames in the wall's picture, so they take the light and the shade that fall there. The vertex's alpha: how far
// it is there (0: the white paper).
varying float there;

void vertex() {
	there = COLOR.a;
}

void fragment() {
	COLOR = vec4(mix(vec3(1.0), texture(TEXTURE, UV).rgb * 1.06, there), 1.0);
}
