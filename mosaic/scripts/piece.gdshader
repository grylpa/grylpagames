shader_type canvas_item;
// ONE PIECE OF THE PICTURE (2026-12-24). Whole (`cut` 0) the picture is seamless; cut, each piece is a glazed tile of its own: rounded
// corners, a beveled edge lit from the upper left whichever way the piece is turned, a gap to its neighbors.
uniform vec2 size = vec2(100.0);
uniform float cut : hint_range(0.0, 1.0) = 0.0;
varying vec2 p;
varying vec2 ax;

void vertex() {
	p = VERTEX;
	ax = normalize(MODEL_MATRIX[0].xy);
}

void fragment() {
	float small = min(size.x, size.y);
	float gap = 1.3 * cut;
	float r = small * 0.065 * cut;
	vec2 half_s = size * 0.5 - gap;
	vec2 q = p - size * 0.5;
	vec2 d2 = abs(q) - half_s + r;
	float d = -(length(max(d2, vec2(0.0))) + min(max(d2.x, d2.y), 0.0) - r);         // in from the edge
	vec4 c = COLOR;
	if (cut > 0.001) {
		float w = clamp(small * 0.050, 3.0, 8.0);
		vec2 out_n = d2.x > 0.0 && d2.y > 0.0 ? normalize(d2) * sign(q) : (d2.x > d2.y ? vec2(sign(q.x), 0.0) : vec2(0.0, sign(q.y)));
		out_n = vec2(out_n.x * ax.x - out_n.y * ax.y, out_n.x * ax.y + out_n.y * ax.x);
		float slope = smoothstep(w, 0.0, d);
		vec3 n = normalize(vec3(out_n * slope * 1.05, 1.0));
		float l = dot(n, vec3(-0.4208, -0.6211, 0.6612)) - 0.6612;
		float shine = pow(max(dot(n, vec3(-0.2309, -0.3408, 0.9113)), 0.0), 40.0) - pow(0.9113, 40.0);
		vec3 lit = c.rgb * (1.0 + 1.15 * l) + max(l, 0.0) * 0.16 + max(shine, 0.0) * slope * 0.34;
		lit *= mix(0.62, 1.0, smoothstep(0.0, 1.6, d));
		c.rgb = mix(c.rgb, lit, cut);
		c.a *= smoothstep(-0.6, 0.6, d);
	}
	COLOR = c;
}
