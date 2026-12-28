shader_type canvas_item;
render_mode blend_add;
// STORM'S POSTER, THE RINGS ON THE PUDDLES (menu_world.gd _draw_under): all of them in one draw. UV: where in the ring, in its own units; the color's red: how wide the ring is.
varying flat float r;

void vertex() {
	r = COLOR.r;
}

void fragment() {
	COLOR = vec4(0.55, 0.65, 0.80, COLOR.a * (1.0 - smoothstep(0.3, 1.55, abs(length(UV) - r))));
}
