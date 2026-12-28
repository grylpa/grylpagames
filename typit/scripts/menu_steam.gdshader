shader_type canvas_item;
// The locomotive's steam in Night Wire's poster (menu_world.gd): UV is the place out there, in the world's own units from the chimney's top; COLOR.r is how near a thing must
// stand to hide it (what stands nearer than that is drawn over it), COLOR.g 0 the plume, 1 the low steam round her wheels.
uniform sampler2D near_pic : hint_default_black, filter_linear;
uniform vec4 where = vec4(0.0, 0.0, 1.0, 1.0);
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float now = 0.0;
varying vec2 at;
varying flat vec4 what;
void vertex() { at = VERTEX; what = COLOR; }
void fragment() {
	vec2 q = UV;
	float s;
	if (what.g < 0.5) {
		// up out of the chimney and away behind her
		float t = -q.x * 0.55 + q.y * 0.85;
		float mid = 0.17 * pow(max(-q.x, 0.0), 0.80) + 0.26;          // (a wind lays it along her: higher, it went up behind the poster's name)
		vec2 flow = q - vec2(-0.80, 0.16) * now;
		float n = texture(grain, flow * 0.160).r * 0.62 + texture(grain, (q - vec2(-1.05, 0.26) * now) * 0.36 + 0.37).r * 0.38;
		float w = 0.26 + 0.17 * max(t, 0.0);
		s = (1.0 - smoothstep(0.25, 1.05, abs(q.y - mid) / w + (n - 0.5) * 1.7 - 0.30)) * exp(-max(t, 0.0) * 0.13) * smoothstep(0.0, 0.22, t);
		s *= (0.80 + 0.20 * sin(now * 5.2 - t * 5.0)) * smoothstep(-7.4, -4.8, q.x);
	} else {
		float n = texture(grain, (q - vec2(0.10, 0.20) * now) * 0.16).r * 0.6 + texture(grain, (q - vec2(-0.14, 0.34) * now) * 0.33 + 0.2).r * 0.4;
		s = 0.95 * (1.0 - smoothstep(0.1, 1.0, length(q * vec2(0.46, 0.95)) + (n - 0.5) * 1.5 - 0.30)) * (1.0 - smoothstep(0.55, 1.0, abs(q.x) / 2.0)) * (1.0 - smoothstep(0.45, 1.0, abs(q.y) / 1.0));
	}
	float hid = smoothstep(what.r * 0.6, what.r, texture(near_pic, (at - where.xy) / where.zw).r);
	float lit = texture(grain, q * 0.21 + 0.11 * now * vec2(0.6, -0.3)).r;
	COLOR = vec4(mix(vec3(0.50, 0.47, 0.54), vec3(1.0, 0.92, 0.78), 0.25 + 0.75 * lit), clamp(s, 0.0, 1.0) * 0.92 * (1.0 - hid));
}
