shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// THE TYRANT'S HIDE (menu_world.gd; the body: devtools/make_tyrant.py). One skin over his bones; pebbled scales that catch the sun, its color worked into the points.
// COLOR: square root of its own color, alpha: how open the point is. UV: how much of his third bone; kind (0 hide, 1 teeth and claws, 2 the mouth, 3 an eye). UV2: his three bones (a + 32 b + 1024 c), how much of the second.
#include "res://scripts/scene_body.gdshaderinc"
uniform mat4 bones[22];
uniform sampler2D hide : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform vec3 gaze = vec3(1.0, 0.0, 0.0);          // where his right eye looks, from the head (the left one: its mirror)
uniform vec4 eye_at = vec4(0.0);                  // the middle of his right eye before he moves, and its size
uniform float lids = 0.0;                         // 0 open .. 1 shut
varying vec3 own;
varying vec3 own_n;
varying mat3 turned;

void vertex() {
	float code = floor(UV2.x + 0.5);
	int a = int(mod(code, 32.0));
	int b = int(mod(floor(code / 32.0), 32.0));
	int c = int(floor(code / 1024.0));
	mat4 m = bones[a] * (1.0 - UV2.y - UV.x) + bones[b] * UV2.y + bones[c] * UV.x;
	own = VERTEX;
	own_n = NORMAL;
	turned = mat3(MODELVIEW_MATRIX) * mat3(m);
	VERTEX = (m * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(mat3(m) * NORMAL);
}

void fragment() {
	if (hidden(SCREEN_UV, -VERTEX.z)) {
		discard;
	}
	float kind = floor(UV.y + 0.5);
	vec3 alb = COLOR.rgb * COLOR.rgb;
	float open = COLOR.a;
	vec3 n = normalize(own_n);
	float rough = 0.62;
	float spec = 0.45;
	vec3 inner = vec3(0.0);
	if (kind < 0.5) {
		vec3 w = pow(abs(n), vec3(4.0));
		w /= w.x + w.y + w.z;
		float big = mix(1.45, 1.95, step(2.80, own.x));
		vec3 tx = texture(hide, own.zy * big).rgb;
		vec3 ty = texture(hide, own.xz * big).rgb;
		vec3 tz = texture(hide, own.xy * big).rgb;
		vec3 g = w.x * vec3(0.0, tx.g - 0.5, tx.r - 0.5) + w.y * vec3(ty.r - 0.5, 0.0, ty.g - 0.5) + w.z * vec3(tz.r - 0.5, tz.g - 0.5, 0.0);
		float h = w.x * tx.b + w.y * ty.b + w.z * tz.b;
		n = normalize(n + g * 0.62);
		alb *= 0.62 + 0.52 * h;
		rough = 0.74 - 0.26 * h;
		open *= 0.72 + 0.28 * h;
	} else if (kind < 1.5) {
		rough = 0.28;
	} else if (kind < 2.5) {
		rough = 0.22;
		alb *= 0.35 + 0.65 * open;
	} else {
		// his eye: amber, dark toward its rim, a round pupil; the lid comes down over it
		vec3 e = normalize(vec3(own.xy, abs(own.z)) - eye_at.xyz);
		float off = acos(clamp(dot(e, normalize(gaze)), -1.0, 1.0));
		float vein = 0.75 + 0.35 * sin(atan(e.y, e.x) * 23.0 + 4.0 * sin(e.z * 9.0));
		alb = mix(vec3(0.95, 0.52, 0.06), vec3(0.42, 0.13, 0.02), smoothstep(0.25, 0.62, off)) * vein;
		alb = mix(alb, vec3(0.05, 0.03, 0.02), smoothstep(0.58, 0.74, off));
		alb = mix(vec3(0.004), alb, smoothstep(0.20, 0.25, off));
		inner = alb * 0.28;
		rough = 0.07;
		spec = 0.8;
		float lid = mix(0.62, -0.9, lids);
		if (e.y > lid || e.y < -0.78) {
			alb = vec3(0.150, 0.080, 0.042);
			inner = vec3(0.0);
			rough = 0.85;
			spec = 0.1;
			alb *= 0.6 + 0.9 * texture(hide, vec2(atan(e.x, e.z) * 0.22, e.y * 0.25)).b;
			n = normalize(n + vec3(0.0, 0.5, 0.0));
		} else {
			alb *= 0.45 + 0.55 * smoothstep(0.0, 0.35, lid - e.y);
			inner *= 0.45 + 0.55 * smoothstep(0.0, 0.35, lid - e.y);
		}
	}
	n = normalize(turned * n);
	n = normalize(n + VIEW * max(0.0, 0.12 - dot(n, VIEW)));          // (a scale never leans away from the eye: at his edges it glittered)
	NORMAL = n;
	ALBEDO = alb * (0.55 + 0.45 * open);
	AO = open * open;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = inner;
}
