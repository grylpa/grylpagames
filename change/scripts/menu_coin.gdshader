shader_type canvas_item;
// ONE OF THE POSTER'S COINS (menu_world.gd), a real disc seen by the picture's own camera: every pixel looks for it, on its face reads the game's own struck coin (art/coins.png: its form
// above, its colors below), and is lit by the shop's lamps. Where the shop stands nearer (the front of the till) it is hidden.
uniform vec4 view;               // the picture's top left on the screen, its scale
uniform vec2 pic;
uniform vec3 eye;
uniform vec3 cam;                // the camera's sine, cosine and focal length
uniform vec3 mid;                // the coin's middle, the way its face looks, its top, its radius and half its thickness
uniform vec3 face;
uniform vec3 up;
uniform float big = 0.4;
uniform float thick = 0.04;
uniform float which = 0.0;       // the sheet's frame
uniform float lod = 0.0;
uniform float rung = 0.0;        // the till's gold light, as it rings
uniform float near_by = 5.0;
uniform sampler2D near_pic : filter_linear;
const vec3 SUN = vec3(-0.640, 0.560, 0.526);
varying vec2 at;
varying float all;

void vertex() {
	all = COLOR.a;          // (in fragment() COLOR has the picture in it already)
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

vec3 shop(vec3 d) {
	vec3 c = mix(vec3(0.080, 0.045, 0.025), vec3(0.50, 0.38, 0.27), smoothstep(-0.25, 0.8, d.y));
	c += vec3(2.9, 2.0, 1.1) * (1.0 - smoothstep(0.24, 0.42, abs(d.y - 0.45))) * smoothstep(0.35, 0.66, -d.x);
	c += vec3(1.9, 1.35, 0.80) * smoothstep(0.90, 0.985, dot(d, normalize(vec3(0.12, 0.88, 0.40))));
	return c + vec3(2.6, 1.7, 0.6) * rung * smoothstep(0.2, 0.9, -d.z) * (1.0 - abs(d.y - 0.2));
}

void fragment() {
	vec3 fwd = vec3(0.0, -cam.x, -cam.y);
	vec3 lift = vec3(0.0, cam.y, -cam.x);
	vec3 oc = eye - mid;
	float on = dot(oc, face);
	vec3 op = oc - face * on;
	vec3 sum = vec3(0.0);
	float much = 0.0;
	vec2 dx = dFdx(at) * 0.5;
	vec2 dy = dFdy(at) * 0.5;
	vec2 shown = (at - view.xy) / view.z / pic;
	float wall = texture(near_pic, shown).r;
	for (int k = 0; k < 4; k++) {
		vec2 p = (at + dx * (float(k % 2) - 0.5) + dy * (float(k / 2) - 0.5) - view.xy) / view.z - pic * 0.5;
		vec3 rd = normalize(fwd + (vec3(1.0, 0.0, 0.0) * p.x - lift * p.y) / cam.z);
		float dn = dot(rd, face);
		float side = dn < 0.0 ? 1.0 : -1.0;
		float t = (side * thick - on) / (abs(dn) < 0.0001 ? -0.0001 * side : dn);
		vec3 q = oc + rd * t;
		vec3 qp = q - face * dot(q, face);
		vec3 n = vec3(0.0);
		vec3 own = vec3(0.0);
		float shine = 0.7;
		if (dot(qp, qp) < big * big) {
			vec3 out_ = face * side;
			vec3 rt = cross(up, out_);
			vec2 uv = vec2(dot(qp, rt), -dot(qp, up)) / big / 1.06 * 0.5 + 0.5;
			vec2 u = vec2((which + uv.x) / 6.0, uv.y * 0.5);
			vec4 form = textureLod(TEXTURE, u, lod);
			vec4 col = textureLod(TEXTURE, u + vec2(0.0, 0.5), lod);
			vec2 s = form.rg * 2.0 - 1.0;
			n = normalize(rt * s.x - up * s.y + out_ * sqrt(max(0.05, 1.0 - dot(s, s))));
			own = col.rgb;
			shine = col.a;
		} else {
			// its edge, reeded
			vec3 rp = rd - face * dn;
			float a = dot(rp, rp);
			float b = dot(op, rp);
			float d = b * b - a * (dot(op, op) - big * big);
			if (d > 0.0) {
				float t2 = (-b - sqrt(d)) / a;
				vec3 q2 = oc + rd * t2;
				if (abs(dot(q2, face)) <= thick) {
					t = t2;
					vec3 r = q2 - face * dot(q2, face);
					n = r / big;
					float turn = atan(dot(r, up), dot(r, cross(up, face)));
					own = textureLod(TEXTURE, vec2((which + 0.5) / 6.0, 0.985), 3.0).rgb * (0.62 + 0.38 * cos(turn * 60.0));
				}
			}
		}
		if (dot(n, n) > 0.1) {
			vec3 lamp = vec3(1.2, 7.6, 3.4) - (eye + rd * t);
			float dl = length(lamp);
			lamp /= dl;
			own = pow(own, vec3(1.7));
			vec3 li = vec3(0.26, 0.22, 0.20) * (0.6 + 0.4 * n.y) + vec3(3.1, 2.05, 1.12) * 0.42 * max(dot(n, SUN), 0.0) + vec3(1.0, 0.64, 0.27) * 1.15 * max(dot(n, lamp), 0.0) + vec3(1.6, 1.0, 0.3) * rung * max(-n.z + 0.5, 0.0);
			vec3 c = own * li * 0.85 + (own * 0.8 + 0.06) * shop(reflect(rd, n)) * (0.35 + 0.75 * shine);
			sum += sqrt(clamp(c * (2.51 * c + 0.03) / (c * (2.43 * c + 0.59) + 0.14), 0.0, 1.0));
			much += 1.0;
		}
	}
	float far_off = dot(mid - eye, fwd);
	float seen = 1.0 - smoothstep(0.0, 0.012, wall - near_by / far_off * 1.06);
	COLOR = vec4(sum / max(much, 1.0), much * 0.25 * seen * all);
}
