shader_type spatial;
render_mode specular_schlick_ggx;

// The strollers' cloth, skin, hair and leather (walker_body.gd): the sculpt's own shading with a fine grain laid on from
// three sides, the form's edges falling a little into shade; a coat's skirt pushed out by the legs that stride under it; a
// SMILE that lifts the corners of the mouth and the cheeks; and THE LOW SUN BEHIND THEM, a rim of gold on the edges that
// face it.
uniform vec4 tint : source_color = vec4(1.0);
uniform float rough = 0.9;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float fine = 1.0;
uniform float deep = 0.0;
uniform float edge = 0.55;             // how far the edges fall into shade
uniform float joined = 0.0;            // 1: a sleeve, whose top melts into the coat's shoulder (no edge drawn there)
uniform vec2 stride = vec2(0.0);       // the coat's skirt: how far its front and its back are pushed at 1.45 below the hips

uniform float smile = 0.0;
uniform float face = 0.0;              // 1: this is part of a head (the smile is laid out in the head's own space)
uniform vec3 sun_at = vec3(0.0);       // in the view's world
uniform vec4 rim : source_color = vec4(1.0, 0.80, 0.48, 1.0);

varying vec3 spot;
varying vec3 place;
varying vec3 facing;

void vertex() {
	spot = VERTEX;
	facing = NORMAL;
	vec2 corner = (vec2(abs(VERTEX.x), VERTEX.y) - vec2(0.092, -0.280)) / vec2(0.052, 0.050);
	vec2 cheek = (vec2(abs(VERTEX.x), VERTEX.y) - vec2(0.190, -0.130)) / vec2(0.090, 0.080);
	float ahead_of = face * smile * smoothstep(0.15, 0.28, VERTEX.z);
	VERTEX += ahead_of * exp(-dot(corner, corner)) * vec3(sign(VERTEX.x) * 0.026, 0.040, -0.004);
	VERTEX += ahead_of * exp(-dot(cheek, cheek)) * vec3(0.0, 0.014, 0.012);
	float down = clamp(-VERTEX.y / 1.45, 0.0, 1.2);
	float ahead = smoothstep(-0.35, 0.35, VERTEX.z);
	VERTEX.z += (1.0 - face) * pow(down, 1.15) * mix(stride.y, stride.x, ahead);        // (a thigh swings in a straight line)
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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
	// the camera is level and looks straight in: the view's x and y are the world's
	vec2 toward = normalize(sun_at.xy - place.xy + vec2(0.0, 0.6));
	float turned = dot(NORMAL.xy, toward);
	EMISSION = rim.rgb * (0.55 + 0.45 * ALBEDO) * rim.a * 1.7 * smoothstep(0.34, 0.80, side_on) * smoothstep(0.05, 0.60, turned);
}
