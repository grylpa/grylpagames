shader_type canvas_item;
// A BILLIARD BALL THAT ROLLS (2026-12-26): the ivory's picture with a label printed on two opposite sides of it, turned by `turn` (the ball's
// own axes in the eye's: x right, y up, z to the eye). Both labels stand upright when they face the eye. `spin` is how far it turns while a
// frame's shutter is open: the four samples a pixel takes are spread over that too, so a fast ball smears instead of flickering.
uniform sampler2D label : filter_linear, repeat_disable;      // drawn once (ball_art.gd): the round label, cream to its corners
uniform sampler2D gloss : filter_linear_mipmap, repeat_disable;
uniform mat3 turn = mat3(1.0);
uniform vec3 spin = vec3(0.0);
uniform float cap = 0.63;       // the label's radius, in the ball's
uniform vec2 part = vec2(0.0, 0.5);      // which part of the picture is this ball's: from, how wide
uniform float light = 1.0;

void fragment() {
	vec4 ball = texture(TEXTURE, UV);
	vec4 shine = texture(gloss, UV);
	vec2 q = (UV - 0.5) * 2.1;
	q.y = -q.y;
	vec2 px = vec2(dFdx(q.x), dFdy(q.y));
	vec3 sum = vec3(0.0);
	float on = 0.0;
	for (int i = 0; i < 4; i++) {
		float k = float(i);
		vec2 at = q + px * vec2(mod(k, 2.0) - 0.5, floor(k * 0.5) - 0.5) * 0.55;
		vec3 n = vec3(at, sqrt(max(1.0 - dot(at, at), 0.0)));
		n = normalize(n - cross(spin, n) * ((k + 0.5) * 0.25 - 0.5));
		vec3 o = n * turn;                                    // (the turn undone)
		vec2 p = vec2(o.x, o.z < 0.0 ? -o.y : o.y) / cap;     // the far side's label is printed the other way up
		float d = length(p);
		float w = abs(px.x) / cap;
		float a = 1.0 - smoothstep(1.0 - w, 1.0 + w, d);
		sum += textureLod(label, vec2(part.x + part.y * clamp(p.x * 0.5 + 0.5, 0.01, 0.99), 0.5 - p.y * 0.5), 0.0).rgb * a;
		on += a;
	}
	float lit = clamp(dot(ball.rgb, vec3(0.3, 0.6, 0.1)) * 1.12, 0.0, 1.0);
	vec3 c = mix(ball.rgb, sum / max(on, 0.001) * mix(0.30, 1.0, lit), on * 0.25);
	c = mix(c, shine.rgb, shine.a);
	COLOR = vec4(c * light, ball.a);
}
