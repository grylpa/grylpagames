shader_type canvas_item;
render_mode blend_premul_alpha;
// TAXI'S CABS, CUSTOMERS AND STATIONS (board_art.gd). The picture is three panes, one over the other (devtools/make_taxi_things.py): the
// thing with its own colors and lights, how much it hides (1 the thing itself, less its shadow), and what takes the color it is given.
// Colors are square roots of light, halved.
uniform vec4 frame = vec4(0.0, 0.0, 1.0, 1.0);      // its place in the picture's pane (0..1 of it)
uniform vec4 around : source_color = vec4(0.0);     // the light round its outline: the state it is in (selected, assigned, blocked)
uniform vec4 around2 : source_color = vec4(0.0);    // a second one, outside the first
uniform float empty = 0.0;                          // how much of the tank is gone: red from the back
uniform vec2 way = vec2(1.0, 0.0);                  // where its front points, on the screen
uniform float dead = 0.0;                           // out of fuel: its lamps are out
varying vec4 hue;
void vertex() { hue = COLOR; }

void fragment() {
	vec2 q = frame.xy + UV * frame.zw;
	vec3 b = texture(TEXTURE, vec2(q.x, q.y / 3.0)).rgb;
	float a = texture(TEXTURE, vec2(q.x, (q.y + 1.0) / 3.0)).g;
	vec2 m = vec2(texture(TEXTURE, vec2(q.x, (q.y + 2.0) / 3.0)).g, smoothstep(0.86, 0.97, a));
	vec3 own = b.rgb * b.rgb * 2.0;
	own *= mix(1.0, 0.45 + 0.35 * m.g, dead);
	vec3 h = hue.rgb * hue.rgb;
	vec3 c = own + h * m.r * m.r * 2.0;
	if (empty > 0.01) {
		vec2 u = UV - 0.5 - vec2(0.0, 0.01);
		float al = dot(u, way) / mix(0.36, 0.33, abs(way.y));          // -1 its back .. 1 its front
		float edge = -1.0 + 2.0 * empty;
		float red = smoothstep(0.03, -0.03, al - edge) * m.g;
		c = mix(c, vec3(0.80, 0.012, 0.008) * (0.35 + 0.9 * dot(c, vec3(0.35, 0.5, 0.15))), red * 0.72);
		c += vec3(0.9, 0.35, 0.25) * smoothstep(0.045, 0.0, abs(al - edge)) * m.g * 0.55;
	}
	c *= 0.80;
	c = c * (2.51 * c + 0.03) / (c * (2.43 * c + 0.59) + 0.14);
	c = sqrt(clamp(c, 0.0, 1.0));
	if (around.a > 0.0) {
		// the outline grown by four widths: twelve looks round each. (In here, not in a function: the engine complains when TEXTURE is handed on.)
		vec4 w4 = vec4(0.0);
		for (int i = 0; i < 12; i++) {
			vec2 d = vec2(cos(float(i) * 0.5236), sin(float(i) * 0.5236));
			for (int n = 0; n < 4; n++) {
				vec2 u = clamp(UV + d * (n == 0 ? 0.036 : (n == 1 ? 0.062 : (n == 2 ? 0.075 : 0.085))), vec2(0.004), vec2(0.996));
				vec2 s = frame.xy + u * frame.zw;
				w4[n] = max(w4[n], smoothstep(0.86, 0.97, textureLod(TEXTURE, vec2(s.x, (s.y + 1.0) / 3.0), 0.0).g));
			}
		}
		float r1 = w4.x * (1.0 - m.g);
		float soft = max(w4.y, w4.w * 0.5) * (1.0 - m.g);
		vec3 k = around.rgb;
		float w = max(r1, soft * 0.45) * around.a;
		if (around2.a > 0.0) {
			float r2 = w4.z * (1.0 - max(r1, m.g));
			c = mix(c, around2.rgb, r2 * around2.a);
			a = max(a, r2 * around2.a);
		}
		c = mix(c, k, w);
		a = max(a, w);
	}
	COLOR = vec4(c, a) * hue.a;
}
