shader_type spatial;
render_mode specular_schlick_ggx;

// The hustler's cloth, skin and hair: the sculpt's own colors, with a fine grain laid on from three sides that tips the
// light and mottles the tone a little. (The engine's own normal map broke into see-through specks here.)
uniform vec4 tint : source_color = vec4(1.0);
uniform float rough = 0.9;
uniform float metal = 0.0;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float fine = 1.0;
uniform float deep = 0.0;
uniform float only_below = 100.0;      // of the sleeve over the cups only its rolled end is drawn (his own up-axis)

varying vec3 spot;
varying vec3 facing;

void vertex() {
	spot = VERTEX;
	facing = NORMAL;
}

void fragment() {
	if (spot.y > only_below) {
		discard;
	}
	vec3 w = abs(facing);
	w /= max(w.x + w.y + w.z, 0.001);
	vec3 q = spot * fine;
	vec3 g = texture(grain, q.zy).rgb * w.x + texture(grain, q.xz).rgb * w.y + texture(grain, q.xy).rgb * w.z;
	vec2 tip = g.xy * 2.0 - 1.0;
	NORMAL = normalize(NORMAL + vec3(tip * deep, 0.0));
	ALBEDO = tint.rgb * COLOR.rgb * (1.0 + (tip.x + tip.y) * deep * 0.16);
	ROUGHNESS = rough;
	METALLIC = metal;
}
