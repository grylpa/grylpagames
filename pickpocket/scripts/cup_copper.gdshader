shader_type spatial;
render_mode unshaded, cull_disabled;

// SPUN COPPER: turned on a lathe, so it is brushed in fine circles round its axis, and a light on it is drawn out ACROSS
// the brushing -- a bright streak down the side, a fan of sheen from the middle of the closed base. (Plain shading left
// the flat base one even tone, like paper: a flat mirror shows one thing only.) The lights are the street's: the lantern
// low at the left, a street lamp high on either side; round them the evening.
varying vec3 at;
varying vec3 facing;

const vec3 COPPER = vec3(0.74, 0.44, 0.28);

float sheen(vec3 t, vec3 n, vec3 l, vec3 v, float tight) {
	vec3 half_way = normalize(l + v);
	float along = dot(t, half_way);
	return pow(max(0.0, 1.0 - along * along), tight) * smoothstep(-0.15, 0.35, dot(n, l));
}

void vertex() {
	at = VERTEX;
	facing = NORMAL;
}

void fragment() {
	vec3 n = normalize(facing);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
	vec3 round_it = normalize(vec3(-at.z, 0.0, at.x) + vec3(0.0001, 0.0, 0.0));
	float out_at = length(at.xz);
	// the lathe's marks: rings of slightly different polish, on the base by the radius, on the side by the height
	float ring = mix(at.y * 9.0, out_at * 26.0, smoothstep(0.5, 0.95, n.y));
	float marks = 0.5 + 0.5 * sin(ring * 7.0) * sin(ring * 3.1 + 1.0);
	vec3 lantern = normalize(vec3(-0.80, 0.42, 0.62));
	vec3 lamp_l = normalize(vec3(-0.35, 0.90, 0.25));
	vec3 lamp_r = normalize(vec3(0.72, 0.66, 0.35));
	vec3 r = reflect(-v, n);
	// what the metal mirrors: baize and dark below, a warm street at eye level, the evening's blue above
	vec3 street = mix(vec3(0.05, 0.10, 0.06), vec3(0.34, 0.25, 0.20), smoothstep(-0.7, 0.1, r.y));
	street = mix(street, vec3(0.24, 0.25, 0.42), smoothstep(0.35, 1.0, r.y));
	street *= 0.75 + 0.35 * sin(r.x * 5.0 + 0.6);
	float lit = max(0.0, dot(n, lantern)) * 0.62 + max(0.0, dot(n, lamp_l)) * 0.24 + max(0.0, dot(n, lamp_r)) * 0.16 + 0.13;
	vec3 c = COPPER * (lit * vec3(1.0, 0.90, 0.78) + street * 1.1);
	float polish = 1.0 + 0.30 * (marks - 0.5) * mix(0.35, 1.0, smoothstep(0.5, 0.95, n.y));
	c += vec3(1.0, 0.70, 0.42) * sheen(round_it, n, lantern, v, 26.0) * 0.62 * polish;
	c += vec3(1.0, 0.74, 0.50) * sheen(round_it, n, lamp_l, v, 60.0) * 0.20 * polish;
	c += vec3(0.95, 0.66, 0.48) * sheen(round_it, n, lamp_r, v, 40.0) * 0.26 * polish;
	float lum = dot(c, vec3(0.30, 0.59, 0.11));
	c = mix(vec3(lum), c, 0.86) * mix(0.55, 1.05, smoothstep(0.10, 0.75, lum)) * 0.94;       // metal: deeper darks, no glow
	ALBEDO = clamp(c, 0.0, 1.0);
}
