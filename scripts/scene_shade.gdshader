shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// The shade a body casts on the ground of a ray-marched world (scene_body.gd): dark and close under it, and away from the light that is strongest there.
#include "res://scripts/scene_body.gdshaderinc"
uniform vec4 form = vec4(0.46, 0.18, 0.05, 0.30);        // half its length and width, how high its belly is, how tall it is
uniform vec4 feet[2];                                    // an animal's four feet (x, z); none: all 0
uniform float seen = 1.0;
varying vec2 at;
varying vec2 away;
varying float hard;

void vertex() {
	at = VERTEX.xz;
	vec2 q = MODEL_MATRIX[3].xz;
	vec3 much;
	vec3 whence;
	lamps_at(q, much, whence);
	float s = probe_at(q, 0.0).r;
	vec3 d = sun * dot(sun_light, vec3(0.33)) * s + whence * dot(much, vec3(0.33));
	float all = dot(sun_light, vec3(0.33)) * s + dot(much, vec3(0.33)) + dot(sky_light, vec3(0.33)) * 0.8;
	hard = clamp(length(d) / max(all, 0.001), 0.0, 1.0);
	vec3 w = d / max(length(d), 0.001);
	vec3 o = transpose(mat3(MODEL_MATRIX)) * w;
	away = -o.xz / max(o.y, 0.35) / max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 0.0001);
	away *= length(MODEL_MATRIX[0].xyz);
	if (length(away) > 1.6) {
		away *= 1.6 / length(away);
	}
}

float slab(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	if (hidden(SCREEN_UV, -VERTEX.z)) {
		discard;
	}
	float under = (1.0 - smoothstep(-form.z * 0.8 - 0.03, form.z * 1.1 + 0.03, slab(at, form.xy, form.y * 0.8))) * (form.z > 0.1 ? 0.42 : 0.80);
	for (int i = 0; i < 4; i++) {
		vec2 f = i < 2 ? (i == 0 ? feet[0].xy : feet[0].zw) : (i == 2 ? feet[1].xy : feet[1].zw);
		if (form.z > 0.1) {
			under = max(under, 0.62 * (1.0 - smoothstep(0.015, 0.075, length((at - f - away * 0.01) * vec2(0.8, 1.0)))));
		}
	}
	float cast = 0.0;
	for (int i = 0; i < 6; i++) {
		float h = mix(form.z, form.w, float(i) / 5.0);
		cast = max(cast, 1.0 - smoothstep(-0.03 - 0.10 * h, 0.03 + 0.10 * h, slab(at - away * h, form.xy * (i > 3 ? 0.72 : 0.94), form.y * 0.7)));
	}
	float a = 1.0 - (1.0 - under) * (1.0 - cast * 0.72 * hard);
	ALBEDO = vec3(0.0);
	ALPHA = a * seen * 0.92;
}
