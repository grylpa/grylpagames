shader_type canvas_item;
// A PICTURE PAINTED ON AN OLD WALL (2026-12-24), for the card games that stand their cards in front of one (Dino, Dino N-Back,
// Couples): the paint worn, cracked and flaked off to the plaster in places (art/plaster.png, devtools/make_plaster.py), lit by
// one warm lamp over the cards and dark toward the edges. At full strength the cartoon fought the cards and the white words.
uniform sampler2D plaster : repeat_enable, filter_linear_mipmap;
uniform vec3 lamp : source_color = vec3(1.0, 0.80, 0.56);
uniform vec2 lamp_at = vec2(0.5, 0.36);       // in shares of the wall
uniform vec2 wall = vec2(680.0, 788.0);       // its size in units
uniform float strength = 1.0;
varying vec2 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec4 w = texture(plaster, at / 460.0);
	vec3 paint = texture(TEXTURE, UV).rgb;
	paint = pow(paint, vec3(1.5));
	paint = mix(vec3(dot(paint, vec3(0.32, 0.52, 0.16))), paint, 0.66);          // earth pigments, not poster ink
	vec3 bare = vec3(0.46, 0.39, 0.31) * (0.6 + 0.55 * w.b);
	vec3 c = mix(bare, paint * (0.86 + 0.22 * w.b), w.a);
	vec2 p = at / wall - lamp_at;
	p.y *= wall.y / wall.x;
	float far = dot(p, p);
	vec3 n = normalize(vec3((w.rg - 0.502) * -2.4, 0.55));
	vec3 l = normalize(vec3(-p * 1.1 + vec2(0.0, -0.30), 0.42));
	float lit = max(dot(n, l), 0.0);
	float pool = 0.13 + 0.62 / (1.0 + far * 7.5);
	COLOR = vec4(c * lamp * pool * (0.30 + 1.05 * lit) * strength, 1.0);
}
