shader_type canvas_item;
// STORM'S POSTER, WHO PASSES BEHIND THE CURTAIN (menu_world.gd _draw_figure): drawn in the window's own measure (its half width and half height 1), seen only in the
// four panes between the cross bars.
uniform vec2 bars = vec2(0.04, 0.04);
varying vec2 q;

void vertex() {
	q = VERTEX;
}

void fragment() {
	vec2 a = abs(q);
	if (a.x > 1.0 || a.y > 1.0 || a.x < bars.x || a.y < bars.y) {
		discard;
	}
}
