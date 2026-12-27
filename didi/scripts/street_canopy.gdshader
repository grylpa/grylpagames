shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

// A wet umbrella's cloth (street_umbrella.gd). UV: across a panel (0..1) and from the top to the rim; UV2.x: which panel. The prints are the game's
// (agent.gd PRINTS): 0 plain, 1 stripes, 2 dots, 3 rim, 4 cap, 5 half, 6 ribs. Seen from below the cloth is in its own shade, the lamp's light a
// little through it. A seam along each rib, the edge hemmed.
uniform vec4 base : source_color = vec4(0.8, 0.2, 0.2, 1.0);
uniform vec4 second : source_color = vec4(1.0);
uniform int print_i = 0;
uniform float seen = 1.0;

float soft(float d) {                       // 1 inside (d < 0), its edge a pixel wide
	return clamp(0.5 - d / max(fwidth(d), 1e-4), 0.0, 1.0);
}

void fragment() {
	float r = UV.y;
	float rib = min(UV.x, 1.0 - UV.x) * r * 0.77;          // how far from the nearest rib, in radii
	float p = 0.0;
	if (print_i == 1) {
		p = mod(UV2.x + 0.5, 2.0) < 1.0 ? 1.0 : 0.0;
	} else if (print_i == 2) {
		p = soft(length(vec2((UV.x - 0.5) * r * 0.77, r - 0.62)) - 0.13);
	} else if (print_i == 3) {
		p = soft(0.76 - r);
	} else if (print_i == 4) {
		p = soft(r - 0.42);
	} else if (print_i == 5) {
		p = UV2.x < 3.5 ? 1.0 : 0.0;
	} else if (print_i == 6) {
		p = soft(rib - 0.05);
	}
	vec3 c = mix(base.rgb, second.rgb, p);
	c *= 1.0 - 0.45 * soft(rib - 0.010);                  // the seams
	c *= 1.0 - 0.35 * soft(0.972 - r);                    // the hem
	if (!FRONT_FACING) {
		c *= 0.42;
	}
	ALBEDO = c * seen;
	ROUGHNESS = 0.34;
	SPECULAR = 0.45;
	EMISSION = c * 0.05 * seen;
}
