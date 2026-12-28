// THE WATER OF A STILL PICTURE, MOVING (2026-12-28; the author: Polka Dots' pond "doesn't move now"): the picture's own water, read a little beside itself where a ripple bends it. The ripples run on the water's
// plane (y 0), seen by the picture's own camera, so they grow small toward the far bank. Used by scene_poster.gdshader and polkadots/scripts/pond.gdshader.
// `view`: sine and cosine of the camera's pitch, its focal length; returns how far aside (xy, of the picture's width and height), and how much the ripple catches the light (z)
vec3 ripple_at(vec2 uv, vec2 size, vec3 eye, vec3 view, float now) {
	vec2 q = (uv - 0.5) * size / view.z;
	float down = view.x + q.y * view.y;
	if (down < 0.012) {
		return vec3(0.0);
	}
	float far_ = eye.y / down;
	vec2 w = vec2(eye.x + q.x * far_, eye.z + (q.y * view.x - view.y) * far_);
	float px = view.z * eye.y / (far_ * far_);          // (units of the picture to one of the water, going away from us)
	float x = 0.0;
	float y = 0.0;
	w += 0.35 * vec2(sin(w.y * 0.9 + now * 0.31), sin(w.x * 1.1 - now * 0.27));
	for (int i = 0; i < 4; i++) {
		float k = float(i);
		float f = 1.7 + k * 1.75 + k * k * 0.45;
		float a = 1.35 + 1.1 * sin(k * 2.4 + 0.6);
		vec2 d = vec2(cos(a), sin(a));
		float see = smoothstep(3.0, 14.0, px * 6.283 / f);          // (a ripple too small to be seen there is left out: it would only shimmer)
		float s = cos(dot(w, d) * f + now * (0.75 * sqrt(f * 2.2)) + k * 1.7) * see / (1.0 + 0.55 * k);
		x += d.x * s;
		y += d.y * s;
	}
	return vec3(x * 0.0042, y * 0.0058, y);
}
