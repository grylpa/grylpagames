shader_type spatial;
render_mode unshaded, cull_back;
// the robots of the opening poster (menu_world.gd): the game's own sculpted parts, in the light of the hall's picture -- its lamps as they burn, a
// little of the night's sky -- and gone behind what stands before them. COLOR.r: how open a point is (sculpted in).
#include "res://scripts/scene_body.gdshaderinc"
#include "res://sortingrobots/scripts/menu_hall.gdshaderinc"
uniform sampler2D round_pic : hint_default_black, filter_linear;
uniform sampler2D grain : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform vec3 tint = vec3(0.9, 0.3, 0.01);
uniform float gloss = 0.4;
uniform float wear = 0.5;
uniform float shine = 0.0;
varying vec3 own;
varying vec3 wpos;
varying vec3 wn;

void vertex() {
	own = VERTEX;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (hidden(SCREEN_UV, -VERTEX.z)) {
		discard;
	}
	vec3 n = normalize(wn);
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - wpos);
	float open = COLOR.r / 0.9;
	open *= open;
	float g = textureLod(grain, own.xy * 0.23 + own.z * 0.17, 3.0).r;
	float g2 = textureLod(grain, own.zy * 0.61 + 0.3 + own.x * 0.2, 2.0).r;
	vec3 alb = tint * (0.70 + 0.55 * g);
	alb = mix(alb, vec3(0.085, 0.072, 0.064), wear * smoothstep(0.625, 0.68, g * 0.55 + g2 * 0.45));
	float ds = max(dot(n, sun), 0.0);
	float tight = mix(14.0, 90.0, gloss);
	vec3 falls;
	vec3 back;
	hall_light(wpos, n, to_eye, tight, falls, back);
	vec3 l = sun_light * ds * sun_least + sky_light * (1.0 + 0.50 * n.y) * open + falls * (0.35 + 0.65 * open)
		+ fill * (0.45 + 0.75 * max(dot(n, normalize(to_eye + vec3(-0.45, 0.55, 0.0))), 0.0)) * open;
	vec3 c = (alb * 0.96 + 0.010) * l;
	vec3 r = reflect(-to_eye, n);
	vec3 e = textureLod(round_pic, vec2(atan(r.z, r.x) / 6.2831853 + 0.5, 0.5 - asin(clamp(r.y, -1.0, 1.0)) / 3.14159265), 0.6).rgb;
	e *= e * 2.0;
	c += e * (0.045 + 0.60 * pow(1.0 - max(dot(n, to_eye), 0.0), 4.0)) * gloss * 1.3 * open;
	c += gloss * open * back;
	c += tint * shine;
	c = c * (2.51 * c + 0.03) / (c * (2.43 * c + 0.59) + 0.14);
	c = sqrt(clamp(c, 0.0, 1.0));
	ALBEDO = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));       // (the engine turns it back)
}
