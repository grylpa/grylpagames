shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, shadows_disabled;

// The hustler's torso among his arms: it draws nothing and wipes away what lies behind it, so the picture of the arms can lie over
// the table and still go into the armholes of the waistcoat in the picture under it.
void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
