shader_type canvas_item;

// THE TABLECLOTH under Polka Dots' panels (2026-11-15; main.gd puts it on a full-screen rect on its own
// layer behind everything): a dark, cool slate LINEN -- a fine plain weave at very low contrast, the odd
// slub in the thread, a soft light from the top left and a gentle fall-off to the edges. It replaced
// wooden boards, which were "more distracting than beautiful": grain, knots and joints competed with
// the dots. The panels are the stimulus; the ground under them should be all but plain.

uniform vec2 size = vec2(680.0, 788.0);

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

void fragment() {
	vec2 p = UV * size;
	vec3 base = vec3(0.150, 0.176, 0.212);
	// the plain weave: warp and weft crossing, each thread rounded and lit from the upper left where it rides on top
	vec2 g = p / 3.2;
	vec2 cell = floor(g);
	vec2 f = fract(g) * 2.0 - 1.0;
	bool over = mod(cell.x + cell.y, 2.0) > 0.5;
	float across = over ? f.x : f.y;
	float along = over ? f.y : f.x;
	float round_t = 1.0 - across * across * 0.75 - along * along * 0.40;
	float own = noise(over ? vec2(cell.x * 1.7, p.y / 46.0) : vec2(p.x / 46.0, cell.y * 1.7 + 50.0));
	float weave = 0.62 + 0.46 * round_t - 0.10 * across + 0.26 * (own - 0.5);
	// slubs: the odd thicker stretch of thread
	weave += smoothstep(0.80, 0.95, noise(vec2(p.x / 34.0, cell.y * 0.37))) * 0.16;
	// the cloth lies in long soft folds
	float fold = noise(vec2(p.x * 0.006 + p.y * 0.0035, p.y * 0.0016) + 3.0);
	float fold2 = noise(vec2((p.x - 6.0) * 0.006 + (p.y - 9.0) * 0.0035, (p.y - 9.0) * 0.0016) + 3.0);
	weave *= 1.0 + clamp((fold - fold2) * 9.0, -0.28, 0.28);
	// a soft light from the top left, falling off to the edges
	vec2 q = UV - vec2(0.38, 0.30);
	float light = 1.16 - 0.95 * dot(q, q);
	COLOR = vec4(base * weave * light, 1.0);
}
