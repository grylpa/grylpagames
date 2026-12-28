shader_type canvas_item;
render_mode unshaded;
// A ray-marched world (scripts/scene_poster.gd): the scene by its sun or moon, plus each lamp's own light in its color, as bright as it
// burns now. The pictures hold SQUARE ROOTS of light (devtools/make_scene.py): squared, added, then toned.
#include "res://scripts/moving_water.gdshaderinc"
uniform float water = 0.0;                 // how strongly the picture's water moves (what is no water stands in near_pic, or over the horizon)
uniform sampler2D near_pic : hint_default_black, filter_linear;
uniform sampler2D light_1 : hint_default_black, filter_linear;
uniform sampler2D light_2 : hint_default_black, filter_linear;
uniform sampler2D light_3 : hint_default_black, filter_linear;
uniform sampler2D light_4 : hint_default_black, filter_linear;
uniform mat3 hue_1 = mat3(vec3(0.0), vec3(0.0), vec3(0.0));       // a color a lamp, times how bright it burns
uniform mat3 hue_2 = mat3(vec3(0.0), vec3(0.0), vec3(0.0));
uniform mat3 hue_3 = mat3(vec3(0.0), vec3(0.0), vec3(0.0));
uniform mat3 hue_4 = mat3(vec3(0.0), vec3(0.0), vec3(0.0));

// HEADLAMPS that drive about in the picture (scene_poster.gd `beam`): what each really falls on, worked out from the surfaces' own colors, which way
// they face and where they are; trees and walls in its way throw their shadows (`solid`: how far each spot of the ground is from anything standing).
uniform int beams = 0;
uniform vec4 beam_at[8];                   // where it is; how strong
uniform vec4 beam_way[8];                  // which way it points; how far it reaches
uniform vec4 beam_box[8];                  // the part of the picture it can touch
uniform vec3 beam_hue = vec3(1.0, 0.80, 0.52);
uniform float mist = 0.0;                  // how much of it is seen in the air
uniform sampler2D skin : hint_default_black, filter_linear;
uniform sampler2D turn_pic : hint_default_black, filter_linear;
uniform sampler2D solid : hint_default_white, filter_linear, repeat_disable;
uniform vec4 plan = vec4(-7.0, -9.0, 14.0, 16.0);
uniform vec3 cam = vec3(0.0);
uniform vec4 cam_view = vec4(0.0, 1.0, 600.0, 1.0);          // sine and cosine of its pitch, its focal length
uniform vec2 pic = vec2(920.0, 1240.0);
uniform vec2 fog = vec2(20.0, 40.0);

vec3 headlamps(vec2 uv) {
	vec3 sum = vec3(0.0);
	vec2 q = (uv - 0.5) * pic / cam_view.z;
	vec3 ray = vec3(q.x, -cam_view.x - q.y * cam_view.y, -cam_view.y + q.y * cam_view.x);
	vec4 tn = vec4(0.0);
	vec3 p = vec3(0.0);
	vec3 n = vec3(0.0);
	vec3 alb = vec3(0.0);
	bool got = false;
	for (int i = 0; i < beams; i++) {
		vec4 b = beam_box[i];
		if (uv.x < b.x || uv.x > b.z || uv.y < b.y || uv.y > b.w) {
			continue;
		}
		if (!got) {
			got = true;
			tn = texture(turn_pic, uv);
			n = normalize(tn.rgb * 2.0 - 1.0);
			p = cam + ray * max((tn.a * 4.4 - 0.4 - cam.y) / min(ray.y, -0.02), 0.0);
			alb = texture(skin, uv).rgb;
			alb *= alb;
		}
		vec3 o = beam_at[i].xyz;
		vec3 w = beam_way[i].xyz;
		float reach = beam_way[i].w;
		vec3 d = p - o;
		float dd = length(d);
		vec3 ld = d / max(dd, 0.001);
		float cone = 0.75 * smoothstep(0.80, 0.985, dot(ld, w)) + 0.25 * smoothstep(0.45, 0.95, dot(ld, w));
		float nl = max(dot(n, -ld), 0.0) * 0.9 + 0.10;
		float fall = max(1.0 - dd / reach, 0.0);
		float e = beam_at[i].w * cone * nl * fall * fall / (dd * dd * 0.55 + 0.35);
		if (e > 0.002) {
			float s = 1.0;
			float a = 0.25;
			for (int k = 0; k < 14; k++) {
				if (a > dd - 0.22) {
					break;
				}
				vec2 m = ((o + ld * a).xz - plan.xy) / plan.zw;
				float h = textureLod(solid, m, 0.0).r * 0.5;
				s = min(s, 7.0 * h / a + 0.02);
				a += clamp(h * 0.95, 0.10, 0.5);
			}
			sum += beam_hue * alb * e * clamp(s, 0.0, 1.0);
		}
		// its tail lamps on what is close behind
		vec3 bd = p - (o - w * 1.12);
		float bb = dot(bd, bd);
		float behind = smoothstep(-0.10, 0.30, dot(bd, -w));
		sum += vec3(1.0, 0.05, 0.025) * alb * behind * beam_at[i].w * 0.034 * max(dot(n, -normalize(bd)), 0.10) / (bb + 0.10) * (1.0 - smoothstep(0.4, 1.7, sqrt(bb)));
		// the light in the air itself
		if (mist > 0.0) {
			float far_ = length(p - cam);
			vec3 rd = normalize(ray);
			float near_ = max(dot(o - cam, rd) - reach * 0.5, 0.5);
			float end = min(far_, near_ + reach);
			float v = 0.0;
			for (int k = 0; k < 10; k++) {
				vec3 m = cam + rd * mix(near_, end, (float(k) + 0.5) / 10.0) - o;
				float ml = length(m);
				v += smoothstep(0.88, 0.995, dot(m / ml, w)) / (ml * ml + 0.4) * max(1.0 - ml / reach, 0.0);
			}
			sum += beam_hue * v * max(end - near_, 0.0) / 10.0 * mist * beam_at[i].w * 0.1;
		}
	}
	return sum * exp(-max(length(p - cam) - fog.x, 0.0) / (fog.y * 1.6));
}

void fragment() {
	vec2 uv = UV;
	float shine_ = 1.0;
	if (water > 0.0 && texture(near_pic, UV).r < 0.004) {
		vec3 r = ripple_at(UV, pic, cam, cam_view.xyz, TIME) * water;
		if (texture(near_pic, UV + r.xy * 1.3).r < 0.004) {
			uv += r.xy;
		}
		shine_ += 0.16 * r.z;
	}
	vec3 c = texture(TEXTURE, uv).rgb;
	c *= c * 2.0;
	vec3 a = texture(light_1, uv).rgb;
	vec3 b = texture(light_2, uv).rgb;
	vec3 d = texture(light_3, uv).rgb;
	vec3 e = texture(light_4, uv).rgb;
	c += (hue_1 * (a * a) + hue_2 * (b * b) + hue_3 * (d * d) + hue_4 * (e * e)) * 4.0;
	if (beams > 0) {
		c += headlamps(UV);
	}
	c *= shine_;
	c = c * (2.51 * c + 0.03) / (c * (2.43 * c + 0.59) + 0.14);
	COLOR = vec4(sqrt(clamp(c, 0.0, 1.0)), 1.0);
}
