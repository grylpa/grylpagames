shader_type canvas_item;
render_mode blend_premul_alpha;
// MIND PALACE'S POSTER (menu_world.gd): the palace as it stands in the moonlight, plus each room's own light. The pictures come from
// devtools/make_palace.* and hold SQUARE ROOTS of light: here they are squared, each lamp's picture is added in its color and by how
// brightly it burns now, and the sum is toned. The water's streaks run on the picture's twelfth part.
uniform sampler2D light_1 : hint_default_black;
uniform sampler2D light_2 : hint_default_black;
uniform sampler2D light_3 : hint_default_black;
uniform sampler2D light_4 : hint_default_black;
uniform vec3 on_a = vec3(1.0);              // the lower rooms: left, the gate, right
uniform vec3 on_b = vec3(1.0);              // the upper rooms
uniform vec3 on_c = vec3(1.0);              // the front towers, the great tower
uniform vec2 on_d = vec2(1.0);              // the pavilion, the crystals and stepping stones
uniform float t = 0.0;

float h(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), f.x), f.y); }

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	vec3 c = base.rgb * base.rgb * base.a;
	vec3 a = texture(light_1, UV).rgb; a *= a * 2.0 * on_a;
	vec3 b = texture(light_2, UV).rgb; b *= b * 2.0 * on_b;
	vec3 d = texture(light_3, UV).rgb; d *= d * 2.0 * on_c;
	vec3 e = texture(light_4, UV).rgb; e *= e * 2.0;
	vec3 l = a.r * vec3(0.92, 0.145, 0.145) + a.g * vec3(1.0, 0.59, 0.195) + a.b * vec3(0.195, 0.44, 1.0)
		+ b.r * vec3(0.186, 0.875, 0.279) + b.g * vec3(0.70, 0.25, 1.0) + b.b * vec3(1.0, 0.384, 0.076)
		+ d.r * vec3(0.146, 0.845, 0.875) + d.g * vec3(1.0, 0.728, 0.162) + d.b * vec3(1.0, 0.845, 0.565)
		+ e.r * vec3(0.92, 0.279, 0.631) * on_d.x + e.g * vec3(0.466, 0.33, 1.0) * on_d.y;
	c += l;
	float w = clamp(e.b, 0.0, 1.0);
	if (w > 0.004) {
		vec2 q = vec2(UV.x * 170.0, UV.y * 9.0 - t * 1.5 * (0.6 + UV.y));
		float s = 0.55 * n(q) + 0.30 * n(q * vec2(2.3, 2.1) - vec2(0.0, t * 0.9)) + 0.15 * n(q * vec2(4.0, 5.0));
		float veil = w * smoothstep(0.10, 0.62, s + 0.25 * w);
		c = mix(c, vec3(0.30, 0.42, 0.66) * (0.35 + 1.5 * s * s) + l * 0.5, veil * 0.85);
		base.a = max(base.a, veil * 0.85);
	}
	c = c * (2.51 * c + 0.03) / (c * (2.43 * c + 0.59) + 0.14);
	COLOR = vec4(sqrt(clamp(c, 0.0, 1.0)) * COLOR.a, base.a * COLOR.a);
}
