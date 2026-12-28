shader_type canvas_item;
render_mode unshaded;
// The glass itself of the poster's magnifying glass (menu_world.gd): darker toward its edge, where it bends away; the gallery's lamps on it.
uniform float there = 1.0;

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float rim = smoothstep(0.62, 1.0, r);
	vec4 c = vec4(0.02, 0.05, 0.04, 0.55 * rim * rim);
	// a window of light, bent along the upper left; its ghost at the lower right
	float a = atan(q.y, q.x);
	float up = smoothstep(0.06, 0.0, abs(r - 0.80) - 0.035) * smoothstep(0.62, 0.42, abs(a + 2.30));
	float low = smoothstep(0.05, 0.0, abs(r - 0.86) - 0.012) * smoothstep(0.55, 0.25, abs(a - 0.85));
	float sheen = 0.10 * smoothstep(0.9, -0.6, dot(q, vec2(0.62, 0.78)));
	float shine = 0.55 * up + 0.30 * low + sheen;
	c.rgb = mix(c.rgb, vec3(1.0, 0.98, 0.92), clamp(shine / max(shine + c.a, 0.001), 0.0, 1.0));
	c.a = max(c.a, shine);
	COLOR = vec4(c.rgb, c.a * there * smoothstep(1.0, 0.985, r));
}
