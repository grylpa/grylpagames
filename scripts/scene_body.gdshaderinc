// What the bodies moving in a ray-marched world (scene_body.gd) share: the light at their spot, and what stands before them.
uniform sampler2D probe : hint_default_black, filter_linear, repeat_disable;       // devtools/make_plan.py: row 0 the sun and sky, then a row a lamp
uniform vec4 plan = vec4(-7.0, -9.0, 14.0, 16.0);                                   // the ground it covers: x0, z0, wide, deep
uniform int lamps = 0;
uniform vec3 hue[10];                                                               // each lamp's color as it burns now
uniform vec3 sun = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_light = vec3(1.0);
uniform vec3 sky_light = vec3(0.3);
uniform vec3 fill = vec3(0.0);                                                      // a soft light from where we look: these scenes are lit from behind
uniform float sun_least = 0.0;                                                      // (a low sun is behind the trees nearly everywhere: this much reaches them all the same)
uniform sampler2D near_pic : hint_default_black, filter_linear, repeat_disable;
uniform vec4 to_pic = vec4(0.0, 0.0, 1.0, 1.0);                                     // this view's own 0..1 -> the picture's
uniform float near_by = 3.0;

vec4 probe_at(vec2 q, float row) {
	float rows = float(lamps + 1);
	vec2 u = clamp((q - plan.xy) / plan.zw, vec2(0.006), vec2(0.994));
	return textureLod(probe, vec2(u.x, (row + u.y) / rows), 0.0);
}

// all lamps together at q: how much (rgb), and from where (the vector's length: how much of it comes from there)
void lamps_at(vec2 q, out vec3 much, out vec3 whence) {
	much = vec3(0.0);
	whence = vec3(0.0);
	float all = 0.0001;
	for (int i = 0; i < lamps; i++) {
		if (hue[i].r + hue[i].g + hue[i].b < 0.001) {
			continue;
		}
		vec4 e = probe_at(q, float(i) + 1.0);
		float w = e.a * e.a * 4.0;
		much += hue[i] * w;
		float l = dot(hue[i], vec3(0.33)) * w;
		whence += (e.rgb * 2.0 - 1.0) * l;
		all += l;
	}
	whence /= all;
}

// is something of the picture nearer than this point (`ahead` of the camera)?
bool hidden(vec2 screen, float ahead) {
	return texture(near_pic, to_pic.xy + screen * to_pic.zw).r > near_by / ahead * 1.02;
}
