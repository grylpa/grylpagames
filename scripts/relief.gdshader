shader_type canvas_item;
// A SCULPTED ACTOR SEEN FROM ABOVE, LIT (2026-12-24, devtools/relief.py): the picture's upper half holds its form (red, green:
// which way the spot faces; blue: how much of the actor's color it takes), the lower half what it shows of its own (alpha:
// how glossy; full = it glows). The vertex color is the actor's color; pure black asks for its shadow. The light stays at
// the board's upper left however the actor turns. Anything drawn without the picture (a spark, a badge) passes unchanged.
uniform float whole = 0.0;       // 1: the vertex color (with every parent's modulate in it) tints the picture's OWN colors too
varying vec4 hue;
varying vec2 at;                 // where on the board: with UV, it says how the picture lies there (turned, mirrored, stretched)

void vertex() {
	hue = COLOR;
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	if (textureSize(TEXTURE, 0).x > 64) {
		vec4 form = texture(TEXTURE, UV);
		if (hue.r + hue.g + hue.b < 0.004) {
			COLOR = vec4(0.0, 0.0, 0.0, smoothstep(0.1, 0.9, textureLod(TEXTURE, UV, 2.6).a) * hue.a);
		} else {
			vec4 own = texture(TEXTURE, UV + vec2(0.0, 0.5));
			own.rgb *= mix(vec3(1.0), hue.rgb, whole);
			vec2 s = form.rg * 2.0 - 1.0;
			// the picture's own right and down, as directions on the board (whether the node turned or the drawing did)
			vec2 ux = dFdx(UV);
			vec2 uy = dFdy(UV);
			vec2 px = dFdx(at);
			vec2 py = dFdy(at);
			float way = sign(px.x * py.y - px.y * py.x);
			vec2 ax = normalize(vec2(ux.x * py.y - uy.x * px.y, uy.x * px.x - ux.x * py.x) * way);
			vec2 ay = normalize(vec2(ux.y * py.y - uy.y * px.y, uy.y * px.x - ux.y * py.x) * way);
			vec3 n = vec3(ax * s.x + ay * s.y, sqrt(max(0.02, 1.0 - dot(s, s))));
			const vec3 L = vec3(-0.4208, -0.6211, 0.6612);
			const vec3 H = vec3(-0.2309, -0.3408, 0.9113);
			float d = max(dot(n, L), 0.0);
			vec3 c = (hue.rgb * form.b + own.rgb) * (0.40 + 0.92 * d);
			c += own.a * 0.75 * pow(max(dot(n, H), 0.0), 8.0 + 60.0 * own.a);          // the shine
			c += hue.rgb * form.b * (1.0 - n.z) * (1.0 - n.z) * 0.30 * clamp(0.4 - n.y, 0.0, 1.0);     // light round the far edge
			c = mix(c, own.rgb * 1.05, smoothstep(0.95, 0.985, own.a));
			COLOR = vec4(c, form.a * hue.a);
		}
	}
}
