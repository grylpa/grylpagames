shader_type canvas_item;
// scripts/relief.gdshader's pictures lit by THIS SEA'S OWN LIGHTS (the beam, the launch's lamp) in place of a fixed one: the wreck,
// the boats that cross and the pier turn a real bright side to the lamp and stay in the dark without it.
varying vec4 hue;
varying vec2 at;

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
			vec2 s = form.rg * 2.0 - 1.0;
			vec2 ux = dFdx(UV);
			vec2 uy = dFdy(UV);
			vec2 px = dFdx(at);
			vec2 py = dFdy(at);
			float way = sign(px.x * py.y - px.y * py.x);
			vec2 ax = normalize(vec2(ux.x * py.y - uy.x * px.y, uy.x * px.x - ux.x * py.x) * way);
			vec2 ay = normalize(vec2(ux.y * py.y - uy.y * px.y, uy.y * px.x - ux.y * py.x) * way);
			NORMAL = vec3(ax * s.x + ay * s.y, sqrt(max(0.02, 1.0 - dot(s, s))));
			COLOR = vec4(hue.rgb * form.b + own.rgb, form.a * hue.a);
			NORMAL_MAP_DEPTH = 1.0;
		}
	}
}

void light() {
	vec3 to_light = normalize(LIGHT_POSITION - LIGHT_VERTEX);
	float diff = 0.30 + 1.05 * max(dot(NORMAL, to_light), 0.0);
	float spec = pow(max(dot(NORMAL, normalize(to_light + vec3(0.0, 0.0, 1.0))), 0.0), 26.0) * 0.30;
	vec3 lc = LIGHT_COLOR.rgb * LIGHT_ENERGY;
	LIGHT = vec4(COLOR.rgb * lc * diff + lc * spec * step(0.01, COLOR.r + COLOR.g + COLOR.b), LIGHT_COLOR.a);
}
