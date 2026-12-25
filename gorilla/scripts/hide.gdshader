shader_type spatial;
render_mode cull_back;
// what lies under the fur, and the bare face, hands and feet: dark leather, creased, catching a soft light
uniform vec3 skin : source_color = vec3(0.09, 0.08, 0.08);
uniform vec3 base : source_color = vec3(0.10, 0.09, 0.085);
uniform vec3 sun : source_color = vec3(1.0, 0.80, 0.42);
uniform float sun_rim = 0.5;
uniform float crease = 16.0;
varying vec3 at;
varying vec3 grow;
float h31(vec3 p) { p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3)); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float vn(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h31(i), h31(i + vec3(1, 0, 0)), f.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), f.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
void vertex() { at = VERTEX; grow = COLOR.rgb; }
void fragment() {
	float hairy = smoothstep(0.0, 0.14, grow.r);
	float n = vn(at * crease * vec3(1.0, 1.8, 1.0));
	ALBEDO = mix(skin * (0.80 + 0.40 * n), base * 0.35, hairy) * grow.b;
	NORMAL = normalize(NORMAL + (1.0 - hairy) * 0.25 * (vec3(n, vn(at * crease * 1.7 + 5.0), n) - 0.5));
	float turned = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	EMISSION = sun * sun_rim * pow(turned, 3.5) * (1.0 - hairy) * 0.18;
	ROUGHNESS = mix(0.62, 1.0, hairy);
	SPECULAR = mix(0.35, 0.05, hairy);
}
