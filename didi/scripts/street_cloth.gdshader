shader_type spatial;
render_mode specular_schlick_ggx;

// The street's people: cloth, skin, hair and leather (street_person.gd) -- the sculpt's own shading with a fine grain laid on from three sides, the
// form's edges falling a little into shade, and a coat's skirt pushed out by the legs that stride under it.
uniform vec4 tint : source_color = vec4(1.0);
uniform float rough = 0.9;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float fine = 1.0;
uniform float deep = 0.0;
uniform float edge = 0.45;             // how far the edges fall into shade
uniform float joined = 0.0;            // 1: a sleeve, whose top melts into the coat's shoulder (no edge drawn there)
uniform vec2 stride = vec2(0.0);       // the coat's skirt: how far its front and its back are pushed at 1.45 below the hips
uniform float seen = 1.0;              // 0: in the dark, as black as the doorway

varying vec3 spot;
varying vec3 facing;

void vertex() {
	spot = VERTEX;
	facing = NORMAL;
	float down = clamp(-VERTEX.y / 1.45, 0.0, 1.2);
	VERTEX.z += pow(down, 1.15) * mix(stride.y, stride.x, smoothstep(-0.35, 0.35, VERTEX.z));
}

void fragment() {
	vec3 w = abs(facing);
	w /= max(w.x + w.y + w.z, 0.001);
	vec3 q = spot * fine;
	vec3 g = texture(grain, q.zy).rgb * w.x + texture(grain, q.xz).rgb * w.y + texture(grain, q.xy).rgb * w.z;
	vec2 tip = g.xy * 2.0 - 1.0;
	float side_on = 1.0 - clamp(NORMAL.z, 0.0, 1.0);
	NORMAL = normalize(NORMAL + vec3(tip * deep, 0.0));
	ALBEDO = seen * tint.rgb * COLOR.rgb * (1.0 + (tip.x + tip.y) * deep * 0.16) * (1.0 - edge * mix(1.0, smoothstep(0.05, 0.50, -spot.y), joined) * side_on * side_on);
	ROUGHNESS = rough;
	SPECULAR = 0.4 * seen;
	EMISSION = vec3(0.020, 0.032, 0.046) * (1.0 - seen);
}
