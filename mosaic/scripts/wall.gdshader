shader_type canvas_item;
// THE WALL THE MOSAIC IS SET IN (2026-12-24): the poster's own hall -- dressed stone in courses, candle light on it from above --
// with a sunk bed for the picture and a border of glass and gold tesserae round it. Drawn once (StillGround).
uniform vec2 size = vec2(680.0, 788.0);
uniform vec4 bed = vec4(100.0, 200.0, 400.0, 400.0);        // the picture's place: x, y, w, h
varying vec2 p;

float h1(vec2 q) { q = fract(q * vec2(123.34, 456.21)); q += dot(q, q + 45.32); return fract(q.x * q.y); }
float vn(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1.0, 0.0)), f.x), mix(h1(i + vec2(0.0, 1.0)), h1(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 q) { return 0.50 * vn(q) + 0.26 * vn(q * 2.1 + 7.0) + 0.15 * vn(q * 4.3 + 3.0) + 0.09 * vn(q * 8.9); }
float rbox(vec2 q, vec2 b, float r) { vec2 d = abs(q) - b + r; return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - r; }

const vec2 BLOCK = vec2(124.0, 58.0);
// the stones: how high the wall stands, and which stone this is
float stones(vec2 q, out vec2 id) {
	float row = floor(q.y / BLOCK.y);
	float shift = mod(row, 2.0) * 0.5 + 0.16 * (h1(vec2(row, 3.0)) - 0.5);
	id = vec2(floor(q.x / BLOCK.x + shift), row);
	vec2 c = (vec2(id.x - shift, id.y) + 0.5) * BLOCK;
	float d = -rbox(q - c, BLOCK * 0.5 - 1.6, 5.0) + 1.6 * (vn(q * 0.11) - 0.5) + 0.8 * (vn(q * 0.4) - 0.5);
	float h = 6.0 * smoothstep(0.0, 6.5, d);
	h += (1.7 * fbm(q * 0.055 + id * 9.0) + 0.9 * vn(q * 0.34)) * smoothstep(1.0, 8.0, d);
	float pit = smoothstep(0.72, 0.86, vn(q * 0.17 + id * 3.0));
	return h - 1.4 * pit + 2.0 * (h1(id) - 0.5);
}

void vertex() { p = VERTEX; }

void fragment() {
	const vec3 L = vec3(-0.4208, -0.6211, 0.6612);
	const vec3 H = vec3(-0.2309, -0.3408, 0.9113);
	vec2 id;
	vec2 junk;
	float h = stones(p, id);
	vec2 g = vec2(stones(p + vec2(1.0, 0.0), junk) - h, stones(p + vec2(0.0, 1.0), junk) - h);
	vec3 n = normalize(vec3(-g, 1.35));
	float tone = h1(id + 4.0);
	vec3 stone = mix(vec3(0.225, 0.205, 0.190), vec3(0.315, 0.285, 0.255), tone) * (0.72 + 0.50 * fbm(p * 0.05 + id * 5.0));
	stone *= smoothstep(-1.5, 3.0, h) * 0.75 + 0.25;
	vec2 mid = bed.xy + bed.zw * vec2(0.5, 0.42);
	vec2 far = (p - mid) / vec2(size.x * 0.86, size.y * 0.66);
	float lamp = exp(-dot(far, far) * 2.0);
	vec3 warm = mix(vec3(0.52, 0.56, 0.74), vec3(1.25, 1.00, 0.72), lamp);
	vec3 c = stone * (0.30 + 0.92 * max(dot(n, L), 0.0)) * warm * (0.50 + 1.15 * lamp);

	// round the bed: how far outside the picture this is
	float o = rbox(p - bed.xy - bed.zw * 0.5, bed.zw * 0.5, 0.0);
	float shade = rbox(p - vec2(4.0, 7.0) - bed.xy - bed.zw * 0.5, bed.zw * 0.5 + 15.0, 3.0);
	c *= mix(0.42, 1.0, smoothstep(-2.0, 13.0, shade));
	const float T = 6.0;                                   // a tessera's side
	if (o < 15.5) {
		c = vec3(0.115, 0.095, 0.080) * (0.75 + 0.5 * vn(p * 0.9)) * (0.4 + 0.8 * lamp);      // the mortar bed
		if (o > 2.5 && o < 14.5) {
			float row = floor((o - 2.5) / T);
			vec2 q = p - bed.xy + 2.5 + row * T + T;
			vec2 whole = bed.zw + 2.0 * (2.5 + row * T + T);
			vec2 cnt = max(floor(whole / T), vec2(1.0));
			vec2 cell = whole / cnt;
			vec2 k = floor(q / cell);
			vec2 f = (fract(q / cell) - 0.5) * T + (vec2(h1(k + row * 7.0), h1(k + 9.0 + row)) - 0.5) * 0.7;
			float d = -rbox(f, vec2(T * 0.5 - 0.55), 0.9);
			if (d > 0.0) {
				bool lies = q.y < cell.y || q.y > whole.y - cell.y;
				float a = lies ? k.x : k.y;
				float r = h1(k + 31.0 + row * 3.0);
				float beat = mod(a + row * 2.0, 8.0);
				vec3 col = beat < 1.0 ? vec3(0.62, 0.10, 0.09) : (beat < 5.0 ? vec3(0.86, 0.61, 0.20) : vec3(0.10, 0.20, 0.50));
				col *= 0.72 + 0.55 * r;
				vec2 lean = (vec2(h1(k + 51.0), h1(k + 57.0)) - 0.5) * 0.34;
				vec2 rim = f / (T * 0.5) * smoothstep(1.5, 0.0, d);
				vec3 tn = normalize(vec3(lean + rim * 0.8, 1.0));
				c = col * (0.34 + 0.95 * max(dot(tn, L), 0.0)) + vec3(1.0, 0.93, 0.78) * 0.62 * pow(max(dot(tn, H), 0.0), 26.0);
				c *= (0.42 + 0.72 * lamp) * mix(0.55, 1.0, smoothstep(0.0, 0.8, d));
			}
		}
	}
	if (o < 0.0) {                                         // the bed under the pieces
		float dp = min(min(p.x - bed.x, p.y - bed.y), 24.0);
		c = vec3(0.080, 0.070, 0.066) * (0.70 + 0.55 * fbm(p * 0.35)) * mix(0.30, 1.0, smoothstep(0.0, 11.0, dp));
	}
	COLOR = vec4(c, 1.0);
}
