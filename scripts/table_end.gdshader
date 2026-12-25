// The near end of Pockets' table (scripts/table_end_art.gd): varnished mahogany (kind 0), the cushion's cloth (kind 1), or a
// pocket's lining, dark with depth (kind 2). The three pockets are HOLES in it: whatever stands over one is left out.
shader_type spatial;
render_mode cull_disabled;

uniform int kind = 0;
uniform vec3 holes[3];        // x, z, radius
uniform float leans[3];       // how far x slides for each unit of z
varying vec3 at;

float h1(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1.0, 0.0)), f.x), mix(h1(i + vec2(0.0, 1.0)), h1(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) { return 0.5 * vn(p) + 0.3 * vn(p * 2.1 + 7.0) + 0.2 * vn(p * 4.3 + 19.0); }

void vertex() { at = VERTEX; }

void fragment() {
	if (kind != 2) {
		for (int i = 0; i < 3; i++) {
			// only what lies ABOVE the front board is cut: the holes go down through the top, never through the front
			vec2 d = at.xz - holes[i].xy;
			d.x -= leans[i] * d.y;
			if (UV.y < 1.0 && length(d) < holes[i].z) { discard; }
		}
	}
	if (kind == 0) {
		// long grain along the rail, with a slow wander and darker pores
		vec2 g = vec2(at.x * 0.55, UV.y * 5.0);
		float warp = fbm(g * vec2(0.8, 0.7)) * 2.2;
		float ring = 0.5 + 0.5 * sin((UV.y * 9.0 + warp * 3.0) * 3.1);
		float pore = smoothstep(0.62, 0.9, vn(vec2(at.x * 5.0, UV.y * 95.0)));
		vec3 c = mix(vec3(0.215, 0.092, 0.036), vec3(0.440, 0.215, 0.092), 0.30 + 0.45 * ring + 0.25 * fbm(g * 6.0));
		ALBEDO = c * (1.0 - 0.35 * pore);
		ROUGHNESS = 0.30;
		SPECULAR = 0.55;
	} else if (kind == 1) {
		ALBEDO = mix(vec3(0.030, 0.165, 0.085), vec3(0.050, 0.225, 0.120), vn(at.xz * 60.0));
		ROUGHNESS = 1.0;
		SPECULAR = 0.05;
	} else {
		// down the wall of the hole: the cloth turned over the edge, the pale edge of the slate, then leather going dark
		float d = 0.085 - at.y;
		vec3 c = vec3(0.20, 0.115, 0.060) * (0.8 + 0.4 * vn(vec2(atan(at.z, at.x) * 14.0, at.y * 16.0)));
		c = mix(vec3(0.34, 0.33, 0.31), c, smoothstep(0.105, 0.120, d));
		c = mix(vec3(0.045, 0.200, 0.105), c, smoothstep(0.035, 0.050, d));
		ALBEDO = c * pow(clamp(1.0 - d / 0.34, 0.0, 1.0), 1.4);
		ROUGHNESS = 0.9;
		SPECULAR = 0.0;
	}
}
