shader_type spatial;
render_mode unshaded, cull_back;
// A vehicle or an animal in a ray-marched world (scene_body.gd; its mesh: devtools/make_bodies.py). Lit here by the light that really reaches
// its spot -- the sun or moon, the sky, every lamp as it burns -- its paint giving back the place all round it (`round_pic`).
// COLOR: square root of its own color; alpha: how much of it takes the owner's `tint`. UV: gloss, kind. UV2: a wheel's hub, or an animal's bones.
#include "res://scripts/scene_body.gdshaderinc"
uniform sampler2D round_pic : hint_default_black, filter_linear;
uniform sampler2D grain : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform vec3 tint = vec3(1.0);
uniform float shine = 1.0;                 // its own lamps
uniform float brake = 0.0;
uniform float roll = 0.0;                  // its wheels' turn
uniform float steer = 0.0;
uniform float lean = 0.0;
uniform float seen = 1.0;
uniform vec4 haze = vec4(0.0);             // the far air's color, and how much of it
uniform bool alive = false;
uniform float curls = 0.0;                 // (a shell of its fur: how far out, 0..1)
uniform vec4 dark = vec4(0.0);              // a hole they go down into: its middle, and how far from it the light begins to go (Ants' nest),
uniform vec3 dark_tone = vec3(0.0);          // and what color that dark is in the picture
uniform float lid = 1000.0;                 // nothing of it is seen higher than this: what it comes out of (the light under Aliens' saucer),
uniform vec3 lid_light = vec3(0.0);         // whose light it is lost in there
uniform mat4 bones[18];
varying vec3 own;
varying vec3 wpos;
varying vec3 wn;
varying vec3 lit;
varying vec3 whence;
varying vec2 sky_sun;

void vertex() {
	vec3 p = VERTEX;
	vec3 n = NORMAL;
	own = p;
	if (alive) {
		int a = int(mod(UV2.x + 0.5, 32.0));
		int b = int((UV2.x + 0.5) / 32.0);
		mat4 m = bones[a] * (1.0 - UV2.y) + bones[b] * UV2.y;
		p = (m * vec4(p, 1.0)).xyz;
		n = normalize(mat3(m) * n);
	} else if (UV2.x > 0.5) {
		vec2 hub = vec2(UV2.x - 2.0, UV2.y);
		vec2 q = p.xy - hub;
		float c = cos(roll);
		float s = sin(roll);
		q = vec2(q.x * c + q.y * s, -q.x * s + q.y * c);
		n.xy = vec2(n.x * c + n.y * s, -n.x * s + n.y * c);
		float f = hub.x > 0.0 ? steer : 0.0;
		float side = p.z > 0.0 ? 0.172 : -0.172;
		vec2 w = vec2(q.x, p.z - side);
		float fc = cos(f);
		float fs = sin(f);
		p = vec3(hub.x + w.x * fc + w.y * fs, hub.y + q.y, side - w.x * fs + w.y * fc);
		n.xz = vec2(n.x * fc + n.z * fs, -n.x * fs + n.z * fc);
	} else {
		p.y += p.x * lean;
	}
	VERTEX = p;
	NORMAL = n;
	wpos = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(n, 0.0)).xyz);
	vec3 much;
	vec3 where_from;
	lamps_at(wpos.xz, much, where_from);
	lit = much;
	whence = where_from;
	sky_sun = probe_at(wpos.xz, 0.0).rg;
	sky_sun.r = max(sky_sun.r, sun_least);
}

void fragment() {
	float ahead = -VERTEX.z;
	if (wpos.y < -0.004 || wpos.y > lid || hidden(SCREEN_UV, ahead)) {
		discard;
	}
	if (seen < 0.996 && fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) > seen) {
		discard;
	}
	vec3 n = normalize(wn);
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - wpos);
	float kind = floor(UV.y + 0.5);
	float gloss = UV.x;
	vec3 alb = COLOR.rgb * COLOR.rgb;
	float open = 1.0;
	float soft = 0.0;
	vec3 glow = vec3(0.0);
	if (COLOR.a > 0.01) {
		alb = mix(alb, tint, COLOR.a);
	}
	if (kind == 1.0) {
		glow = vec3(1.0, 0.86, 0.60) * 2.6 * shine * smoothstep(-0.1, 0.5, dot(n, normalize(mat3(MODEL_MATRIX) * vec3(1.0, 0.0, 0.0))));
	} else if (kind == 2.0) {
		glow = vec3(1.0, 0.05, 0.02) * (0.75 * shine + 2.0 * brake);
	} else if (kind == 3.0) {
		glow = alb * 1.7 * shine;
	} else if (kind == 5.0) {
		vec2 c = floor(vec2(own.x, own.y - 0.186) / 0.0165);
		alb = mod(c.x + c.y, 2.0) < 0.5 ? vec3(0.015) : vec3(0.85, 0.83, 0.76);
	} else if (kind == 6.0) {
		alb *= 0.45 + 0.95 * texture(grain, vec2(own.x * 0.5 + floor(own.z / 0.058) * 0.37, (own.z + own.y) * 3.5)).r;
	} else if (kind == 7.0) {
		alb *= 0.82 + 0.34 * texture(grain, own.xy * 1.7 + own.z).r;
	} else if (kind == 8.0) {
		alb *= (0.90 + 0.12 * texture(grain, own.xy * 1.2).r) * (abs(fract(own.y * 7.0) - 0.5) < 0.04 ? 0.82 : 1.0);
		soft = 0.5;
	} else if (kind == 9.0) {
		// fur: strands lying back along the body, darker between
		float s = texture(grain, vec2(own.x * 1.3 + own.y * 0.5, (own.z + own.y * 0.8) * 7.0)).r;
		float s2 = texture(grain, vec2(own.x * 2.9, (own.z * 0.7 - own.y) * 17.0)).r;
		float h = s * 0.6 + s2 * 0.4;
		alb *= 0.50 + 1.0 * h;
		n = normalize(n + (s2 - 0.5) * 0.55 * vec3(0.2, 1.0, 0.5) + (s - 0.5) * 0.35 * vec3(0.5, 0.3, 1.0));
		soft = 0.55;
	} else if (kind == 14.0) {
		// a monster's shaggy coat, hanging down all round it (UV.x: how long; no shine)
		float a = atan(own.z, own.x) / 6.2831853;
		float s = texture(grain, vec2(own.y * 0.9, a * 9.0)).r;
		float s2 = texture(grain, vec2(own.y * 2.1 + 0.3, a * 21.0)).r;
		alb *= 0.45 + 1.05 * (s * 0.55 + s2 * 0.45);
		n = normalize(n + vec3(-sin(a * 6.2831853), 0.35, cos(a * 6.2831853)) * ((s2 - 0.5) * 0.55 + (s - 0.5) * 0.35));
		gloss = 0.0;
		soft = 0.55;
	} else if (kind == 15.0) {
		// an alien's skin: smooth and a little wet, darker freckles, light coming through where it is thin
		vec3 g = own * 11.5;
		vec3 id = floor(g);
		float r = fract(sin(dot(id, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		float r2 = fract(r * 57.31);
		float dotted = step(0.66, r) * (1.0 - smoothstep(0.20 + 0.10 * r2, 0.27 + 0.10 * r2, length(fract(g) - 0.5 - 0.22 * (vec3(r2, fract(r * 91.7), fract(r * 23.3)) - 0.5))));
		alb *= (0.90 + 0.18 * texture(grain, own.xy * 1.3 + own.z).r) * (1.0 - 0.40 * dotted);
		soft = 0.38;
	} else if (kind == 16.0) {
		// an ant's leaf: its color says where on the leaf a point is; veins, and the sun coming through it
		vec2 l = vec2(alb.r * 4.0 - 2.0, alb.g * 2.0 - 1.0);
		float g = texture(grain, l * 0.35).r;
		float v = abs(fract((l.x + abs(l.y) * 0.75) * 2.6) - 0.5);
		alb = mix(vec3(0.060, 0.265, 0.025), vec3(0.165, 0.430, 0.045), g);
		alb = mix(alb, vec3(0.50, 0.70, 0.20), 0.65 * max(1.0 - smoothstep(0.02, 0.06, v), 1.0 - smoothstep(0.02, 0.045, abs(l.y))));
		glow = alb * sun_light * sky_sun.r * 0.45 * smoothstep(-0.2, 0.9, -dot(n, sun));
		soft = 0.35;
	} else if (kind == 10.0) {
		alb *= 0.80 + 0.34 * texture(grain, own.xy * 6.0 + own.z * 4.0).r;
		soft = 0.7;
	} else if (kind == 13.0) {
		glow = alb * 0.9 * pow(max(dot(n, to_eye), 0.0), 2.0) * shine;
	}
	// the light
	float ds = max(dot(n, sun), 0.0);
	float from = length(whence);
	vec3 dir = whence / max(from, 0.001);
	float dl = max(dot(n, dir), 0.0);
	if (soft > 0.0) {
		ds = mix(ds, ds * 0.7 + 0.3 * (0.5 + 0.5 * dot(n, sun)), soft);
		dl = mix(dl, dl * 0.6 + 0.4 * (0.5 + 0.5 * dot(n, dir)), soft);
	}
	float low = smoothstep(-0.02, 0.16, own.y);          // darker toward the ground it stands on
	vec3 l = sun_light * ds * sky_sun.r + sky_light * (0.45 + 0.75 * sky_sun.g) * (0.85 + 0.50 * n.y) * (0.45 + 0.55 * low) + lit * (from * dl + (1.0 - from) * 0.42 + 0.10) + fill * (0.45 + 0.75 * max(dot(n, normalize(to_eye + vec3(-0.45, 0.55, 0.0))), 0.0)) * (0.55 + 0.45 * low);
	vec3 c = (alb * 0.96 + 0.012) * l;
	float facing = max(dot(n, to_eye), 0.0);
	if (soft > 0.0) {
		// light caught in the hair along its edge
		c += (alb * 0.5 + 0.10) * soft * pow(1.0 - facing, 3.0) * (sky_light * 1.6 + sun_light * sky_sun.r * 0.35 * smoothstep(-0.3, 0.6, dot(-to_eye, sun) + 0.6) + lit * 0.5);
	}
	if (gloss > 0.02) {
		vec3 r = reflect(-to_eye, n);
		vec2 u = vec2(atan(r.z, r.x) / 6.2831853 + 0.5, 0.5 - asin(clamp(r.y, -1.0, 1.0)) / 3.14159265);
		vec3 e = textureLod(round_pic, u, kind == 11.0 || kind == 4.0 ? 0.0 : 0.6).rgb;
		e *= e * 2.0;
		float fr = kind == 11.0 ? 0.62 : 0.045 + 0.60 * pow(1.0 - facing, 4.0);
		c += e * fr * gloss * 1.25 * (0.35 + 0.65 * low);
		float tight = mix(14.0, 110.0, gloss);
		c += gloss * sun_light * sky_sun.r * pow(max(dot(n, normalize(sun + to_eye)), 0.0), tight) * 1.1;
		c += gloss * lit * from * pow(max(dot(n, normalize(dir + to_eye)), 0.0), tight) * 1.6;
	}
	c += glow;
	c = c * (2.51 * c + 0.03) / (c * (2.43 * c + 0.59) + 0.14);
	c = sqrt(clamp(c, 0.0, 1.0));
	c = mix(c, haze.rgb, haze.a);
	if (dark.w > 0.0) {
		c = mix(dark_tone, c, smoothstep(0.38 * dark.w, dark.w, distance(wpos, dark.xyz)));
	}
	c = mix(lid_light, c, clamp((lid - wpos.y) / 0.55, step(500.0, lid), 1.0));
	ALBEDO = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));       // (the engine turns it back)
}
