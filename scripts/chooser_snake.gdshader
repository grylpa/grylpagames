shader_type canvas_item;
// THE SNAKE, whole from nose to tail in one ribbon. UV.x: how far back from the nose, UV.y: across (-1..1), both in body widths;
// COLOR.rg: which way that stretch of her points. Everything else -- her outline, scales, pattern, face, light -- is worked out here.
uniform float len = 14.0;            // nose to tail, in body widths
uniform float wide = 1.0;            // half the ribbon, in body widths
uniform float ghost = 0.0;           // 1: her shadow
uniform vec3 base = vec3(0.90, 0.64, 0.25);
uniform vec3 mark = vec3(0.20, 0.115, 0.075);
uniform vec3 pale = vec3(1.0, 0.90, 0.64);
uniform float blink = 0.0;

// half her width at u
float half_w(float u) {
	float snout = 0.42 * sqrt(clamp(1.0 - pow(1.0 - clamp(u / 0.42, 0.0, 1.0), 2.0), 0.0, 1.0));
	float jaw = mix(snout, 0.62, smoothstep(0.25, 1.15, u));
	float neck = mix(jaw, 0.36, smoothstep(1.25, 2.05, u));
	float body = mix(neck, 0.56, smoothstep(2.1, 5.2, u));
	float back = mix(body, 0.17, smoothstep(len * 0.58, len - 1.1, u));
	return back * smoothstep(len + 0.02, len - 0.22, u);
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	float u = UV.x;
	float y = UV.y;
	float w = max(half_w(u), 0.001);
	float aa = fwidth(y) * 1.2;
	if (ghost > 0.5) {
		COLOR = vec4(0.0, 0.0, 0.02, 0.50 * (1.0 - smoothstep(w - 0.20, w + 0.26, abs(y))) * smoothstep(-0.05, 0.25, u) * smoothstep(len + 0.1, len - 0.5, u));
	} else {
		float x = clamp(y / w, -1.0, 1.0);
		vec2 dir = normalize(COLOR.rg * 2.0 - 1.0);           // toward the head
		vec2 side = vec2(-dir.y, dir.x);
		float head = 1.0 - smoothstep(1.35, 2.0, u);
		// THE PATTERN: dark diamonds tip to tip down the back, pale-rimmed, lighter at heart; blotches on the flanks between
		float cell = 1.35;
		float du = u - 2.0;
		float n = floor(du / cell);
		float fu = fract(du / cell) - 0.5;
		float wob = 0.035 * sin(du * 9.0) + 0.05 * (hash(vec2(n, 3.0)) - 0.5);
		float d = abs(fu) / 0.50 + abs(x) / (0.70 + wob);
		vec3 col = mix(base, base * 0.86, smoothstep(0.2, 1.0, abs(x)));
		float ad = fwidth(d) * 1.1 + 0.03;
		float dia = 1.0 - smoothstep(1.0 - ad, 1.0 + ad, d);
		float rim = 1.0 - smoothstep(0.13, 0.13 + ad, abs(d - 1.0));
		float heart = 1.0 - smoothstep(0.34 - ad, 0.34 + ad, d);
		float on = smoothstep(2.0, 2.5, u) * smoothstep(len - 1.7, len - 2.3, u);
		col = mix(col, mark, dia * on);
		col = mix(col, mix(mark, base, 0.42), heart * on);
		col = mix(col, pale, rim * on * 0.85);
		float fb = abs(fract(du / cell) - 0.0);
		fb = min(fb, 1.0 - fb);
		float blot = 1.0 - smoothstep(0.75, 1.05, length(vec2(fb / 0.17, (abs(x) - 0.86) / 0.17)));
		col = mix(col, mark, blot * on * 0.8);
		// the tail: black and white rings, then the rattle
		float tail = smoothstep(len - 2.1, len - 1.9, u);
		float ring = smoothstep(0.42, 0.50, abs(fract((u - len) / 0.40) - 0.5) * 2.0);
		col = mix(col, mix(vec3(0.90, 0.86, 0.78), vec3(0.10, 0.08, 0.075), ring), tail);
		float rat = smoothstep(len - 0.86, len - 0.80, u);
		float seg = fract((u - len) / 0.17);
		col = mix(col, vec3(0.80, 0.62, 0.36) * (0.65 + 0.5 * seg), rat);
		// THE HEAD: a dark mask from the eye back to the jaw, pale-edged; a crown mark
		float stripe = abs(abs(y) - mix(0.27, 0.50, smoothstep(0.55, 1.5, u)));
		float mask = (1.0 - smoothstep(0.075, 0.105, stripe)) * smoothstep(0.50, 0.62, u) * (1.0 - smoothstep(1.5, 1.85, u));
		float edge = (1.0 - smoothstep(0.125, 0.15, stripe)) * smoothstep(0.50, 0.62, u) * (1.0 - smoothstep(1.5, 1.85, u));
		vec3 hc = mix(base * 0.98, base * 0.80, smoothstep(0.35, 1.0, abs(x)));
		hc = mix(hc, pale, edge);
		hc = mix(hc, mark, mask);
		float crown = abs(u - 1.42) / 0.42 + abs(y) / 0.17;
		hc = mix(hc, mark, (1.0 - smoothstep(0.92, 1.05, crown)) * 0.9);
		hc = mix(hc, mark, 1.0 - smoothstep(0.030, 0.048, length(vec2(u - 0.13, abs(y) - 0.105))));     // the nostrils
		col = mix(col, hc, head);

		// HER FORM: round across, the head flatter with a ridge over each eye; and the scales, staggered, each a little shingle
		float nx = x * mix(0.93, 0.80, head);
		float round_ = sign(nx) * pow(abs(nx), mix(1.15, 2.2, head));
		vec2 sc = vec2(u / mix(0.190, 0.120, head), asin(clamp(x, -1.0, 1.0)) * mix(4.6, 5.2, head) * mix(1.0, 0.9, tail));
		float row = floor(sc.y);
		sc.x += mod(row, 2.0) * 0.5;
		vec2 f = vec2(fract(sc.x) - 0.5, fract(sc.y) - 0.5);
		float shade = 1.0 - smoothstep(0.42, 0.72, length(f * vec2(1.0, 1.12)));
		float fine = clamp(1.0 - fwidth(sc.x) * 0.9, 0.0, 1.0) * (1.0 - rat);        // too small to be seen: gone, not shimmering
		vec2 slope = (dir * f.x * 0.55 + side * f.y * 0.40) * fine * mix(1.0, 0.45, head);
		float front = head * (1.0 - smoothstep(0.0, 0.40, u));
		vec3 nrm = vec3(side * round_ + dir * front * 0.75 + slope, 0.0);
		nrm.z = sqrt(max(0.05, 1.0 - dot(nrm.xy, nrm.xy)));
		nrm = normalize(nrm);
		const vec3 L = vec3(-0.4208, -0.6211, 0.6612);
		const vec3 H = vec3(-0.2309, -0.3408, 0.9113);
		float lit = max(dot(nrm, L), 0.0);
		col *= mix(1.0, 0.72 + 0.34 * shade, fine);
		vec3 c = col * (vec3(0.30, 0.32, 0.42) + vec3(1.06, 0.98, 0.84) * lit);
		float gloss = max(dot(nrm, H), 0.0);
		c += vec3(1.0, 0.95, 0.85) * (0.20 * pow(gloss, 22.0) + 0.16 * pow(gloss, 90.0)) * (0.45 + 0.55 * shade);
		c += vec3(0.25, 0.33, 0.60) * pow(1.0 - nrm.z, 3.0) * 0.45;          // the night round her edges

		// HER EYES: amber balls under a brow, a slit pupil, the lamp in them
		vec2 e = vec2(u - 0.66, abs(y) - 0.335);
		float er = length(e * vec2(1.0, 1.15));
		float aw = aa * 1.2;
		float ball = 1.0 - smoothstep(0.125 - aw, 0.125 + aw, er);
		float lid = 1.0 - smoothstep(0.165 - aw, 0.165 + aw, er);
		c = mix(c, col * 0.16, lid);
		vec3 iris = mix(vec3(1.0, 0.74, 0.16), vec3(0.72, 0.30, 0.04), smoothstep(0.02, 0.125, er));
		float slit = 1.0 - smoothstep(0.024 - aw * 0.5, 0.024 + aw * 0.5, abs(e.y) + e.x * e.x * 1.4);
		iris = mix(iris, vec3(0.03, 0.02, 0.02), slit);
		c = mix(c, iris, ball * (1.0 - blink));
		vec2 lamp = dir * -(u - 0.66) + side * (y - sign(y) * 0.335) - vec2(-0.045, -0.055);
		c += vec3(1.0) * (1.0 - smoothstep(0.020, 0.045, length(lamp))) * (1.0 - blink);
		COLOR = vec4(c, 1.0 - smoothstep(w - aa, w + aa * 0.2, abs(y)));
	}
}
