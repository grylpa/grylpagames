shader_type spatial;
render_mode cull_back, unshaded;
// FUR IN LAYERS (2026-12-24): the figure's own skin drawn again and again a little further out (one MultiMesh instance a
// layer), each layer keeping only the spots a hair still reaches (hairs.png, seen end on). Red of the vertex color is
// how long the hair grows there, green how silver it is, blue how shaded the spot.
uniform sampler2D hairs : filter_linear_mipmap, repeat_enable;
uniform vec3 base : source_color = vec3(0.10, 0.09, 0.085);
uniform vec3 silver : source_color = vec3(0.55, 0.55, 0.56);
uniform vec3 sun : source_color = vec3(1.0, 0.80, 0.42);
uniform float sun_rim = 0.9;
uniform float layers = 10.0;
uniform float hair = 0.16;             // the longest hair, in the mesh's units
uniform float joined = 0.0;             // a limb: no bright edge where it goes into the body
uniform float freq = 1.3;              // tiles of hairs a unit
uniform vec3 comb = vec3(0.0, -1.0, 0.0);
varying vec3 at;
varying vec3 side;
varying float up;
varying vec3 grow;
varying vec3 lit;                      // the light on the hair and the sun caught at its edge, worked out per point: ten layers of
varying vec3 rim;                      // pixels under three lights cost a phone too much
uniform vec3 key_dir = vec3(0.4575, 0.6691, 0.5856);
uniform vec3 fill_dir = vec3(-0.1574, 0.4226, 0.8925);
uniform vec3 sun_dir = vec3(0.262, 0.643, -0.720);
uniform vec3 key : source_color = vec3(1.0, 0.90, 0.72);
uniform vec3 fill : source_color = vec3(0.70, 0.80, 0.72);
uniform vec3 around : source_color = vec3(0.26, 0.40, 0.20);
uniform vec3 strength = vec3(0.95, 0.62, 1.5);
void vertex() {
	up = (float(INSTANCE_ID) + 1.0) / layers;
	at = VERTEX;
	side = NORMAL;
	grow = COLOR.rgb;
	vec3 lie = comb - NORMAL * dot(comb, NORMAL);
	float len = hair * COLOR.r;
	VERTEX += (NORMAL * up * (1.0 - 0.45 * up) + lie * up * up * 0.75) * len;
	NORMAL = normalize(NORMAL + lie * 0.35 * up);
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
	lit = key * strength.x * max(dot(n, key_dir), 0.0) + fill * strength.y * max(dot(n, fill_dir), 0.0)
		+ sun * strength.z * max(dot(n, sun_dir), 0.0) + around * 0.55;
	lit *= mix(0.28, 1.45, up) * COLOR.b;
	float edge = mix(1.0, smoothstep(0.05, -0.55, at.y), joined);
	rim = sun * sun_rim * edge * pow(1.0 - clamp(dot(n, to_eye), 0.0, 1.0), 3.0) * up * clamp(n.y * 0.8 + 0.35, 0.0, 1.0) * 0.55;
}
void fragment() {
	vec3 a = abs(side);
	vec2 uv = a.x > a.y && a.x > a.z ? at.yz : (a.z > a.y ? at.xy : at.xz);
	vec4 s = texture(hairs, uv * freq);
	if (s.r < up * 0.92 || grow.r < 0.03) {
		discard;
	}
	vec3 c = mix(base, silver, grow.g * (0.60 + 0.30 * s.g));
	ALBEDO = c * lit * mix(0.55 + 0.9 * s.g, 0.80 + 0.35 * s.g, grow.g) + rim * (0.35 + 0.65 * s.g);
}
