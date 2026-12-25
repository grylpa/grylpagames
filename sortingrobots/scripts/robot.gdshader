shader_type spatial;
render_mode unshaded, cull_back;
// the robots' surfaces, lit here the way the hall's picture is (the same key from behind and above, the cool fill, the lamps in the metal),
// so no engine light, no shadow map and one kind of shader for all their parts. COLOR.r: how open a point is (sculpted in).
uniform vec3 tint : source_color = vec3(0.9, 0.5, 0.1);
uniform float gloss = 0.4;
uniform float wear = 0.5;
uniform float shine = 0.0;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
varying vec3 at;
varying vec3 wn;
void vertex() { at = VERTEX; wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }
void fragment() {
	vec3 n = normalize(wn); vec3 f = vec3(0.0, -0.7643, -0.6448); vec3 key = normalize(vec3(-0.34, 0.86, -0.42));
	float open = COLOR.r / 0.9; open *= open;
	float g = texture(grime, at.xy * 0.62 + at.z * 0.31).r; float g2 = texture(grime, at.zy * 2.6 + 0.3).r;
	vec3 alb = tint * (0.86 + 0.28 * g); alb = mix(alb, vec3(0.10, 0.085, 0.075), wear * smoothstep(0.66, 0.74, g * 0.55 + g2 * 0.45));
	float nl = max(dot(n, key), 0.0);
	vec3 c = alb * (vec3(1.0, 0.86, 0.68) * 1.25 * nl * (0.4 + 0.6 * open) + open * (vec3(0.17, 0.22, 0.31) * (0.7 + 0.5 * n.y) + vec3(0.42, 0.33, 0.24) * max(n.z, 0.0) + vec3(0.18, 0.14, 0.10) * max(n.x, 0.0)));
	vec3 h = normalize(key - f); c += vec3(1.0, 0.90, 0.75) * gloss * pow(max(dot(n, h), 0.0), mix(18.0, 90.0, gloss)) * 0.9 * open;
	vec3 r = reflect(f, n); float row = smoothstep(0.30, 0.12, abs(fract(r.z / max(abs(r.y), 0.12) * 0.45 + 0.25) - 0.5)) * step(0.0, r.y);
	float fr = pow(1.0 - max(dot(n, -f), 0.0), 3.0); c += (vec3(0.06, 0.08, 0.11) + vec3(1.0, 0.86, 0.66) * row * 0.7) * gloss * open * (0.10 + 0.75 * fr);
	c += tint * shine; c *= 1.05; c = clamp(c * (2.51 * c + 0.03) / (c * (2.43 * c + 0.59) + 0.14), 0.0, 1.0);
	ALBEDO = c;
}
