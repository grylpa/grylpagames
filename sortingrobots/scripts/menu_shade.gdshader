shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// The shade of the robots' arms and the parcels in the opening poster (menu_world.gd), on the floor or on the belt: softer and fainter the higher they are.
// On the belt also the wear on its rollers, going round with them.
#include "res://scripts/scene_body.gdshaderinc"
uniform sampler2D grain : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform vec4 boxes[5];            // x, z, how high over this plane, how much of it is there
uniform vec4 arms[4];             // from x, z to x, z
uniform vec4 arms_up;             // how high each is over this plane
uniform vec2 half_size = vec2(0.86, 0.52);
uniform float belt = 0.0;         // half the belt's width; 0: the floor
uniform float roll = 0.0;         // how far the rollers have turned
varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	if (hidden(SCREEN_UV, -VERTEX.z)) {
		discard;
	}
	float a = 1.0;
	for (int i = 0; i < 5; i++) {
		if (boxes[i].w > 0.0) {
			float soft = 0.07 + 0.24 * boxes[i].z;
			vec2 q = abs(at - boxes[i].xy) - half_size;
			float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
			a *= 1.0 - boxes[i].w * 0.72 / (1.0 + 0.45 * boxes[i].z) * smoothstep(soft, -soft, d);
		}
	}
	for (int i = 0; i < 4; i++) {
		if (arms_up[i] > 0.0) {
			vec2 pa = at - arms[i].xy;
			vec2 ba = arms[i].zw - arms[i].xy;
			float d = length(pa - ba * clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0)) - 0.20;
			float soft = 0.05 + 0.16 * arms_up[i];
			a *= 1.0 - 0.50 / (1.0 + 0.30 * arms_up[i]) * smoothstep(soft, -soft, d);
		}
	}
	float dark = 1.0 - a;
	if (belt > 0.0) {
		dark *= smoothstep(belt, belt - 0.03, abs(at.x));
		float id = floor(at.y / 0.24);
		float x = clamp((fract(at.y / 0.24) - 0.5) * 0.24 / 0.098, -0.98, 0.98);
		float round_ = asin(x) - roll + id * 2.1;
		float w = textureLod(grain, vec2(at.x * 0.30 + id * 0.37, round_ / 6.2831853 * 0.5), 3.0).r;
		float mark = smoothstep(0.52, 0.66, w) * smoothstep(1.0, 0.75, abs(x)) * step(abs(at.x), belt);
		dark = 1.0 - (1.0 - dark) * (1.0 - 0.34 * mark);
	}
	ALBEDO = vec3(0.0);
	ALPHA = dark;
}
