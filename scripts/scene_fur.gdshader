shader_type spatial;
render_mode unshaded, cull_back;
// THE FUR OF AN ANIMAL IN LAYERS (scene_body.gd): its skin drawn again and again a little farther out, each layer keeping only the spots a hair still reaches.
#include "res://scripts/scene_body.gdshaderinc"
uniform sampler2D grain : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform float seen = 1.0;
uniform vec4 haze = vec4(0.0);
uniform float hair = 0.030;                // the longest hair, in the animal's lengths
uniform vec3 tint = vec3(1.0);             // (the owner's color, where COLOR's alpha asks for it: Detour's monsters)
uniform mat4 bones[18];
varying vec3 own;
varying vec3 wpos;
varying vec3 wn;
varying vec3 light;
varying vec3 rim;
varying float up;
varying float grow;
varying float shaggy;                      // 1: hair hanging down all round (a monster's), its length in UV.x

void vertex() {
	int a = int(mod(UV2.x + 0.5, 32.0));
	int b = int((UV2.x + 0.5) / 32.0);
	mat4 m = bones[a] * (1.0 - UV2.y) + bones[b] * UV2.y;
	up = (float(INSTANCE_ID) + 1.0) / 7.0;
	own = VERTEX;
	// long on the neck, the back and the tail, next to none on the face and the legs
	grow = UV.y > 8.5 && UV.y < 9.5 ? smoothstep(0.20, 0.36, VERTEX.y + (VERTEX.x < -0.36 ? 0.25 : 0.0)) * mix(1.0, 0.22, smoothstep(0.30, 0.40, VERTEX.x)) * (1.0 + 0.35 * smoothstep(0.10, 0.22, VERTEX.x) * (1.0 - smoothstep(0.28, 0.34, VERTEX.x))) : 0.0;
	shaggy = 0.0;
	vec3 lie = vec3(-1.0, -0.45, 0.0);
	if (UV.y > 13.5) {
		shaggy = 1.0;
		grow = UV.x;
		lie = vec3(-0.15, -1.0, 0.0);
	}
	lie -= NORMAL * dot(lie, NORMAL);
	vec3 q = VERTEX + (NORMAL * up * (1.0 - 0.35 * up) + lie * up * up * 0.8) * hair * grow;
	vec3 n = normalize(mat3(m) * normalize(NORMAL + lie * 0.4 * up));
	q = (m * vec4(q, 1.0)).xyz;
	VERTEX = q;
	NORMAL = n;
	wpos = (MODEL_MATRIX * vec4(q, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(n, 0.0)).xyz);
	vec3 lit;
	vec3 whence;
	lamps_at(wpos.xz, lit, whence);
	vec2 ss = probe_at(wpos.xz, 0.0).rg;
	ss.r = max(ss.r, sun_least);
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - wpos);
	float from = length(whence);
	float ds = 0.72 * max(dot(wn, sun), 0.0) + 0.28 * (0.5 + 0.5 * dot(wn, sun));
	float dl = 0.6 * max(dot(wn, whence), 0.0) + 0.4 * (0.5 * from + 0.5 * dot(wn, whence));
	light = (sun_light * ds * ss.r + sky_light * (0.45 + 0.75 * ss.g) * (0.85 + 0.50 * wn.y) + lit * (dl + (1.0 - from) * 0.42 + 0.10)) * mix(0.42, 1.35, up);
	light += fill * (0.45 + 0.75 * max(dot(wn, normalize(to_eye + vec3(-0.45, 0.55, 0.0))), 0.0));
	rim = up * pow(1.0 - clamp(dot(wn, to_eye), 0.0, 1.0), 2.5) * (sky_light * 0.55 + sun_light * ss.r * 0.55 * smoothstep(-0.2, 0.7, dot(-to_eye, sun) + 0.5) + lit * 0.3);
}

void fragment() {
	if (grow < 0.05 || hidden(SCREEN_UV, -VERTEX.z)) {
		discard;
	}
	float s = texture(grain, shaggy > 0.5 ? vec2(own.y * 2.2, atan(own.z, own.x) / 6.2831853 * 22.0) : vec2(own.x * 3.2 + own.y * 1.0, (own.z * 0.8 - own.y) * 15.0)).r;
	if (s < 0.22 + up * 0.52) {
		discard;
	}
	if (seen < 0.996 && fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) > seen) {
		discard;
	}
	vec3 alb = mix(COLOR.rgb * COLOR.rgb, tint, COLOR.a * shaggy);
	vec3 c = alb * (0.55 + 0.85 * s) * light + (alb * 0.8 + 0.06) * rim;
	c = c * (2.51 * c + 0.03) / (c * (2.43 * c + 0.59) + 0.14);
	c = mix(sqrt(clamp(c, 0.0, 1.0)), haze.rgb, haze.a);
	ALBEDO = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}
