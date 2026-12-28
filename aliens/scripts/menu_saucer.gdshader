shader_type canvas_item;
// THE POSTER'S SAUCER, TURNING (2026-12-28). Its picture (scene_part.webp) has bare plates and no lamps; `where_pic` says how high the thing seen at each
// pixel is, so the pixel's own ray finds its spot on the saucer, and there the plates (`plates`, unrolled) and the rim's lamps are read, turned by `spin`.
// Its dome, its pilot and the light on it stay as they are. Pictures: devtools/make_saucer.py.
uniform sampler2D where_pic : filter_linear;
// (red: the metal, half = 1; green: its small windows' light)
uniform sampler2D plates : repeat_enable, filter_linear_mipmap;
uniform vec4 part;             // where it is in the poster's picture
uniform vec2 pic = vec2(1240.0, 1240.0);
uniform vec3 eye;              // from the saucer's middle, in its own units
uniform vec3 view;             // the camera's sin and cos of its pitch, its focal length
uniform float spin = 0.0;

const float R = 2.10;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec3 w = texture(where_pic, UV).rgb;
	vec2 px = part.xy + UV * part.zw - pic * 0.5;
	vec3 d = vec3(px.x, -view.x * view.z - px.y * view.y, -view.y * view.z + px.y * view.x);
	float y = w.r * 0.70 - 0.45;
	float t = (y - eye.y) / d.y;
	if (w.g > 0.0) {
		// a step or two onto the bowl itself: the picture's heights are coarse
		for (int i = 0; i < 2; i++) {
			vec3 p = eye + d * t;
			float v = max(1.0 - dot(p.xz, p.xz) / (R * R), 0.004);
			float off = p.y + 0.34 * pow(v, 0.62);
			float slope = d.y - 0.34 * 0.62 * pow(v, -0.38) * 2.0 * dot(p.xz, d.xz) / (R * R);
			t -= clamp(off / slope * step(0.00001, abs(slope)), -0.00006, 0.00006);
		}
	}
	if (w.b > 0.0) {
		float e = length(d);
		t -= 0.04 / e;
		for (int i = 0; i < 5; i++) {
			vec3 p = eye + d * t;
			t += min(length(vec2(length(p.xz) - 2.06, p.y)) - 0.115, 0.05) / e;
		}
	}
	vec3 p = eye + d * t;
	float u = length(p.xz);
	float a = atan(p.z, p.x) - spin;
	vec2 at = vec2(a / TAU, (u - 0.5) / 1.6);
	// (its own slopes: the way round jumps from 1 to 0 at one place)
	vec2 gx = dFdx(p.xz);
	vec2 gy = dFdy(p.xz);
	vec2 across = vec2(-p.z, p.x) / (max(u * u, 0.1) * TAU);
	vec2 out_ = p.xz / (max(u, 0.1) * 1.6);
	vec4 m = textureGrad(plates, at, vec2(dot(across, gx), dot(out_, gx)), vec2(dot(across, gy), dot(out_, gy)));
	c.rgb *= mix(vec3(1.0), m.r * vec3(2.5, 2.6, 2.75), w.g);
	c.rgb = mix(c.rgb, vec3(0.62, 0.95, 1.0), m.g * w.g);
	// the lamps on its rim
	float k = (floor(a / TAU * 24.0) + 0.5) * TAU / 24.0 + spin;
	float near_ = length(p - vec3(cos(k) * 2.15, 0.0, sin(k) * 2.15));
	float px_ = max(fwidth(near_), 0.001);
	c.rgb = mix(c.rgb, c.rgb * 0.35, w.b * (1.0 - smoothstep(0.112 - px_, 0.112 + px_, near_)));
	c.rgb = mix(c.rgb, mix(vec3(1.0, 0.97, 0.84), vec3(1.0, 0.84, 0.52), smoothstep(0.03, 0.09, near_)), w.b * (1.0 - smoothstep(0.090 - px_, 0.090 + px_, near_)));
	COLOR = c;
}
