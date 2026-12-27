shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// A person's shade on the wet pavement (a flat square under each; menu_world.gd): dark right under the feet, and a long soft one away from the
// lamp, wider and fainter the farther it falls. UV.x runs along it, the feet at 0.22.
uniform float strength = 0.6;

void fragment() {
	vec2 p = vec2((UV.x - 0.22) / 0.78, (UV.y - 0.5) * 2.0);
	float under = exp(-dot(p * vec2(7.0, 2.6), p * vec2(7.0, 2.6)));
	float wide = mix(0.20, 0.62, clamp(p.x, 0.0, 1.0));
	float cast = smoothstep(-0.03, 0.05, p.x) * exp(-p.y * p.y / (wide * wide) * 2.2) * pow(clamp(1.0 - p.x, 0.0, 1.0), 1.4) * 0.62;
	ALBEDO = vec3(0.0, 0.0, 0.01);
	ALPHA = strength * clamp(max(under, cast), 0.0, 1.0) * (1.0 - smoothstep(0.75, 1.0, abs(p.y)));
}
