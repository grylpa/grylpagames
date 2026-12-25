shader_type canvas_item;
render_mode blend_add, unshaded;

// Two things seen WITHOUT the game's lights, drawn above the dark, added to it:
//   mode 0, the moonlit sheen: the sea under a small moon (the upper right), over the whole screen, so the
//     dark reads as water at night rather than a void. It is the same everywhere it is drawn and knows nothing of the rocks,
//     so it gives none of them away.
//   mode 1, mist in the beam: the beam's own texture, faint, broken by slowly drifting haze.
// `t` is the game's clock in seconds (it stops when the game does).

uniform float t = 0.0;
uniform float k = 1.0;
uniform int mode = 0;
uniform float strength = 1.0;
uniform vec4 clip = vec4(-1e6, -1e6, 1e6, 1e6);   // the sea: x0, y0, x1, y1

uniform sampler2D waves : filter_linear_mipmap, repeat_enable;
uniform vec2 size = vec2(680.0, 788.0);

varying vec2 world;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	world = VERTEX;
}

void fragment() {
	vec2 q = world / k;
	if (mode == 0) {
		// the sea's own waves (sea.gdshader reads them the same way): their backs a shade lighter toward the moon, and where one
		// happens to tilt just so, a glint -- many along the moon's path, few elsewhere
		vec4 a = texture(waves, q / 640.0 - vec2(t * 0.050, t * 0.004));
		vec4 b = texture(waves, mat2(vec2(0.93, 0.37), vec2(-0.37, 0.93)) * q / 300.0 - vec2(t * 0.082, -t * 0.012));
		vec2 s = (a.xy - 0.5) * 1.5 + (b.xy - 0.5) * 1.35;
		vec3 n = normalize(vec3(-s * 0.9, 1.0));
		vec2 uv = world / size;
		float path = exp(-pow((uv.x - 0.86 + 0.42 * uv.y) * 3.0, 2.0));
		float up = dot(n.xy, vec2(0.62, -0.78));
		vec3 c = vec3(0.010, 0.026, 0.050) * (0.75 + 0.5 * uv.y) + vec3(0.050, 0.092, 0.150) * clamp(0.16 + up * 0.80, 0.0, 1.0) * (0.42 + 0.60 * path);
		c += vec3(0.62, 0.74, 0.90) * smoothstep(0.52, 0.86, up + 0.10 * path) * (0.03 + 0.26 * path);
		COLOR = vec4(c * strength, 1.0);
	} else {
		if (world.x < clip.x || world.y < clip.y || world.x > clip.z || world.y > clip.w) {
			discard;
		}
		vec4 tex = texture(TEXTURE, UV);
		float haze = noise(q * 0.018 - vec2(t * 0.25, t * 0.08)) * 0.6
			+ noise(q * 0.045 + vec2(t * 0.15, 0.0)) * 0.4;
		COLOR = vec4(tex.rgb * tex.a * (0.05 + 0.13 * haze) * strength, 1.0);
	}
}
