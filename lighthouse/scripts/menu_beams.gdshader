shader_type canvas_item;
render_mode unshaded, blend_add;
// THE LIGHTHOUSE'S TWO BEAMS turning over the sea in true 3-D: for each point of the screen, how near its line of sight comes to each
// beam's axis and how far out, hidden behind the tower where it passes in front; the light each lays on the water; and the glints of the
// moon and the lamp, twinkling. The camera is the scene's (scripts/scene_poster.gd).
uniform sampler2D near_pic : hint_default_black, filter_linear;
uniform vec4 where = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec2 pic = vec2(920.0, 1240.0);
uniform vec3 eye;
uniform float pitch;
uniform float focal;
uniform float near_by;
uniform vec3 lamp;
uniform vec2 moon;
uniform float turn;
uniform float t;
varying vec2 at;
void vertex() { at = VERTEX; }
float h21(vec2 p) { p = fract(p * vec2(0.1031, 0.1130)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 7.13); }
float vn(vec2 x) { vec2 i = floor(x); vec2 f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y); }
void fragment() {
	vec2 uv = (at - where.xy) / where.zw;
	vec2 px = (uv - 0.5) * pic;
	vec3 f = vec3(0.0, -sin(pitch), -cos(pitch));
	vec3 u = vec3(0.0, cos(pitch), -sin(pitch));
	vec3 rd = normalize(f + (vec3(px.x, 0.0, 0.0) - u * px.y) / focal);
	float n = texture(near_pic, uv).r;
	float stands = n > 0.03 ? near_by / n : 1e4;
	vec3 o = eye - lamp;
	float light = 0.0;
	vec3 way = vec3(cos(turn), 0.0, sin(turn));
	float d0 = dot(rd, o);
	float b = dot(rd, way);
	float e0 = dot(way, o);
	float den = max(1.0 - b * b, 0.0008);
	float s = (b * e0 - d0) / den;
	float w = (e0 - b * d0) / den;
	float m = length(o + rd * s - way * w);
	float out_by = abs(w);
	float r = 0.10 + 0.075 * out_by;
	float seen = 1.0 - smoothstep(-0.25, 0.05, s * dot(rd, f) - stands);
	if (s > 0.0) light += 0.085 * exp(-m * m / (r * r) * 1.6) / (r * sqrt(den) + 0.12) * exp(-out_by * 0.045) * smoothstep(0.20, 0.75, out_by) * seen;
	vec3 c = vec3(1.0, 0.86, 0.58) * light;
	if (rd.y < -0.002 && n < 0.03) {
		vec3 q = eye - rd * (eye.y / rd.y);
		vec2 v = q.xz - lamp.xz;
		float far = length(v);
		float on = abs(dot(v / far, way.xz));
		vec2 g = q.xz * vec2(2.3, 6.0 / (1.0 + 0.06 * max(eye.z - q.z, 0.0)));
		float tw = vn(g + vec2(0.35 * t, 0.9 * t)) * vn(g * 1.7 - vec2(0.5 * t, -0.6 * t) + 9.0);
		tw = smoothstep(0.30, 0.62, tw);
		c += vec3(1.0, 0.86, 0.58) * smoothstep(0.962, 0.998, on) * (0.05 + 0.85 * tw) * 2.4 / (3.0 + far) * smoothstep(3.0, 4.5, far);
		float across = q.x - moon.x * (eye.z - q.z);
		float wide = 0.6 + 0.06 * (eye.z - q.z);
		c += vec3(0.60, 0.72, 1.0) * exp(-across * across / (wide * wide)) * tw * 0.75 * smoothstep(9.0, 4.0, q.z);
	}
	COLOR = vec4(c, 1.0);
}
