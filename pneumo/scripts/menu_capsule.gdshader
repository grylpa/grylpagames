shader_type canvas_item;
render_mode unshaded;
// A canister in a tube of Air Tubes' poster: a lit cylinder in its color with brass ends, felt rings and a paper label that rolls round,
// gone behind the collars and into the receivers (near_pic: scripts/scene_poster.gd).
uniform sampler2D near_pic : hint_default_black, filter_linear;
uniform vec4 where = vec4(0.0, 0.0, 1.0, 1.0);
uniform float near = 1.0;
uniform vec3 hue = vec3(1.0);
uniform float turn = 0.0;
uniform float roll = 0.0;
uniform float lit = 1.0;
varying vec2 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy; }
void fragment() {
	vec2 p = (UV - 0.5) * vec2(0.68, 0.40);
	float x = abs(p.x);
	float dome = max(x - 0.225, 0.0) / 0.075;
	float R = 0.168 * sqrt(max(1.0 - dome * dome, 0.0)) * (x > 0.215 ? 0.93 : 1.0);
	float ring = 1.0 - smoothstep(0.012, 0.016, abs(x - 0.195));
	R += 0.012 * ring;
	float e = abs(p.y) - R;
	float a = 1.0 - smoothstep(-0.004, 0.004, e);
	float ny = clamp(p.y / max(R, 0.001), -1.0, 1.0);
	vec3 n = normalize(vec3(sign(p.x) * dome * 0.9, ny, sqrt(max(1.0 - ny * ny, 0.0)) + 0.02));
	n.xy = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * n.xy;
	float phi = asin(ny) + roll;
	float w = atan(sin(phi), cos(phi));
	vec3 alb = hue;
	float gl = 0.5;
	if (x < 0.11 && abs(w) < 0.85) { alb = vec3(0.80, 0.74, 0.58); if (abs(abs(w) - 0.30) < 0.06 && x < 0.075) alb = vec3(0.25, 0.20, 0.18); gl = 0.15; }
	if (x > 0.17) alb = hue * 0.55;
	if (ring > 0.5) { alb = vec3(0.05); gl = 0.05; }
	if (x > 0.212) { alb = vec3(0.70, 0.46, 0.17); gl = 1.2; }
	vec3 l = normalize(vec3(-0.35, -0.72, 0.60));
	float up = 0.5 - 0.5 * n.y;
	vec3 c = alb * (0.13 + 0.32 * up + 0.95 * max(dot(n, l), 0.0)) * vec3(1.0, 0.93, 0.80) + gl * (pow(max(dot(n, normalize(l + vec3(0.0, 0.0, 1.0))), 0.0), 40.0) * 0.9 + 0.12 * smoothstep(0.3, 0.9, up)) * vec3(1.0, 0.92, 0.78);
	c *= lit;
	c = c * (2.51 * c + 0.03) / (c * (2.43 * c + 0.59) + 0.14);
	float s = texture(near_pic, (at - where.xy) / where.zw).r;
	COLOR = vec4(sqrt(clamp(c, 0.0, 1.0)), a * (1.0 - smoothstep(near * 1.004, near * 1.014, s)));
}
