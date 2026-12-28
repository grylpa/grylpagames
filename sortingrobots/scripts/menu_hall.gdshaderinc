// The lamps of the opening poster's hall, one by one, as its picture has them (devtools/scenes/sortingrobots.glsl `lamp`, `aim`; its falloff, tail.glsl):
// the arms and the parcels are high over the ground, where the light map of scene_body.gdshaderinc knows nothing.
const vec4 AT[11] = { vec4(-2.35, 5.43, -0.9, 30.0), vec4(2.35, 5.43, -0.9, 30.0), vec4(0.0, 5.83, -4.3, 30.0), vec4(-0.6, 8.2, 7.6, 34.0),
	vec4(-3.70, 4.30, -6.2, 4.2), vec4(-3.70, 2.6, -6.3, 2.2), vec4(3.70, 4.30, -6.2, 4.2), vec4(3.70, 2.6, -6.3, 2.2),
	vec4(0.0, 2.02, -1.87, 2.6), vec4(0.0, 2.02, -1.03, 2.6), vec4(0.0, 2.45, -3.75, 1.4) };
const int WHICH[11] = { 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 5 };

// what falls on p (its surface facing n, seen from `to_eye`), and what a surface so `tight` throws back
void hall_light(vec3 p, vec3 n, vec3 to_eye, float tight, out vec3 falls, out vec3 back) {
	falls = vec3(0.0);
	back = vec3(0.0);
	for (int i = 0; i < 11; i++) {
		vec3 d = AT[i].xyz - p;
		float far_ = length(d);
		float reach = 5.5 * sqrt(AT[i].w);
		if (far_ > reach) {
			continue;
		}
		d /= far_;
		float aim = 1.0;
		if (i < 3) {
			aim = 0.05 + 0.95 * smoothstep(0.30, 0.75, d.y);
		} else if (i == 3) {
			aim = smoothstep(0.35, 0.80, dot(d, vec3(-0.05, 0.60, 0.80)));
		}
		float fall = 1.0 - far_ / reach;
		float nl = dot(n, d);
		vec3 h = hue[WHICH[i]] * AT[i].w * aim;
		falls += h * (max(nl, 0.0) * 0.88 + 0.12 * (0.5 + 0.5 * nl)) * fall * fall / (far_ * far_ * 0.9 + 0.12);
		back += h * pow(max(dot(n, normalize(d + to_eye)), 0.0), tight) * smoothstep(0.0, 0.1, nl) * 0.5 * fall / (far_ * far_ + 0.3);
	}
}
