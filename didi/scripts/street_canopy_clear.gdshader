shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never;

// The lookout's umbrella: clear plastic, seen by its edges, its ribs and the light on it. (street_umbrella.gd; UV as in street_canopy.gdshader.)
uniform vec4 base : source_color = vec4(0.85, 0.92, 1.0, 1.0);
uniform float seen = 1.0;

void fragment() {
	float r = UV.y;
	float rib = min(UV.x, 1.0 - UV.x) * r * 0.77;
	float side_on = 1.0 - abs(NORMAL.z);
	float line = max(1.0 - smoothstep(0.008, 0.022, rib), smoothstep(0.955, 0.975, r));
	ALBEDO = base.rgb;
	ROUGHNESS = 0.12;
	EMISSION = base.rgb * (0.10 + 0.5 * line);
	ALPHA = seen * clamp(0.16 + 0.40 * side_on * side_on + 0.62 * line, 0.0, 0.92);
}
