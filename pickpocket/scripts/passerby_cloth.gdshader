shader_type spatial;
render_mode specular_schlick_ggx;

// A passer-by's cloth, skin, hair and leather: the sculpt's own shading with a fine grain laid on from three sides, the
// form's edges falling a little into shade (so a sleeve stands out from the coat it lies on, as a contour does in a
// drawing), and, for a coat, its skirt pushed out by the legs that stride under it.
uniform vec4 tint : source_color = vec4(1.0);
uniform float rough = 0.9;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float fine = 1.0;
uniform float deep = 0.0;
uniform float edge = 0.55;             // how far the edges fall into shade
uniform float joined = 0.0;            // 1: a sleeve, whose top melts into the coat's shoulder (no edge drawn there)
uniform vec2 stride = vec2(0.0);       // the coat's skirt: how far its front and its back are pushed at 1.45 below the hips

varying vec3 spot;
varying vec3 facing;

void vertex() {
	spot = VERTEX;
	facing = NORMAL;
	float down = clamp(-VERTEX.y / 1.45, 0.0, 1.2);
	float ahead = smoothstep(-0.35, 0.35, VERTEX.z);
	VERTEX.z += down * down * mix(stride.y, stride.x, ahead);
}

void fragment() {
	vec3 w = abs(facing);
	w /= max(w.x + w.y + w.z, 0.001);
	vec3 q = spot * fine;
	vec3 g = texture(grain, q.zy).rgb * w.x + texture(grain, q.xz).rgb * w.y + texture(grain, q.xy).rgb * w.z;
	vec2 tip = g.xy * 2.0 - 1.0;
	float side_on = 1.0 - clamp(NORMAL.z, 0.0, 1.0);
	NORMAL = normalize(NORMAL + vec3(tip * deep, 0.0));
	ALBEDO = tint.rgb * COLOR.rgb * (1.0 + (tip.x + tip.y) * deep * 0.16) * (1.0 - edge * mix(1.0, smoothstep(0.05, 0.50, -spot.y), joined) * side_on * side_on);
	ROUGHNESS = rough;
}
