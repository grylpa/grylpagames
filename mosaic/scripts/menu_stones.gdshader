shader_type canvas_item;
// THE MOSAIC'S STONES, every one of the picture in one draw (menu_world.gd): each works out its own flight here. An instance's number is its cell; its custom data its turn (0 .. 1; under 0: it
// stays) as the picture is laid (x) and as it comes down (y), and a number of its own (w); its COLOR the stone's. In the air it is a stone turning over (stones_tumble.png), and as it lands it becomes its own
// cell of the finished picture. Drawn three times over: `which` 0 those that lie, 1 the shadows of those in the air, 2 those in the air.
uniform sampler2D whole : filter_linear_mipmap;
uniform sampler2D tumble : filter_linear_mipmap;
uniform vec4 whole_at;         // where that picture lies in the poster's
uniform float now;             // seconds into the round
uniform vec4 times;            // the laying takes, a flight takes, the taking back begins, it takes
uniform int which = 0;
uniform int across = 60;
uniform vec2 first = vec2(-30.0, -31.0);
uniform vec3 eye;
uniform vec3 view;             // the camera's sin and cos of its pitch, its focal length
uniform vec2 pic = vec2(1240.0, 1240.0);
const float CELL = 0.0960;
const vec2 MID = vec2(0.0, 4.72);
varying float land;
varying vec2 frame;
varying vec2 spot;
varying float soft;
varying float fresh;           // just laid: it catches the light

vec2 at(vec3 p) {
	vec3 d = p - eye;
	float z = -d.y * view.x - d.z * view.y;
	return pic * 0.5 + vec2(d.x, -(d.y * view.y - d.z * view.x)) * view.z / z;
}

vec3 bowl(float n) { return n < 0.5 ? vec3(-2.10, 1.66, 1.75) : (n < 1.5 ? vec3(0.16, 1.56, 1.50) : vec3(2.12, 1.66, 1.75)); }

void vertex() {
	vec2 cell = (first + vec2(float(INSTANCE_ID % across), float(INSTANCE_ID / across)) + 0.5) * CELL + MID;
	float turn = INSTANCE_CUSTOM.x;
	float back = INSTANCE_CUSTOM.y;
	float own = INSTANCE_CUSTOM.w;
	float a = turn < -0.5 ? 1.0 : clamp((now - turn * times.x) / times.y, 0.0, 1.0);
	float b = back < -0.5 ? 0.0 : clamp((now - times.z - back * times.w) / times.y, 0.0, 1.0);
	float f = b > 0.0 ? 1.0 - b : a;
	// off slowly, on faster, and down on the wall gently
	float e = f * f * (3.0 - 2.0 * f);
	vec3 col = COLOR.rgb;
	float from = col.b > col.r ? 0.0 : (col.g > col.r * 0.72 ? 1.0 : 2.0);
	vec3 s = bowl(from) + vec3(cos(own * 40.0) * 0.42, 0.0, sin(own * 40.0) * 0.30);
	vec3 g = vec3(cell, 0.10);
	vec3 c = mix(s, g, 0.45) + vec3((own - 0.5) * 0.9, 0.7 + 0.6 * fract(own * 7.0), 0.55 + 0.5 * fract(own * 13.0));
	vec3 p = mix(mix(s, c, e), mix(c, g, e), e);
	land = smoothstep(0.93, 1.0, f);
	fresh = turn < -0.5 || b > 0.0 ? 0.0 : clamp(1.0 - (now - turn * times.x - times.y) / 0.55, 0.0, 1.0);
	float big = CELL * mix(1.62, 1.85, smoothstep(0.0, 0.2, f) * (1.0 - smoothstep(0.75, 1.0, f)));
	float up = smoothstep(0.0, 0.10, f);
	vec2 q = UV - 0.5;
	vec2 out_;
	soft = 0.0;
	if (which == 1) {
		// where the sun throws it on the wall
		vec3 w = p + vec3(0.560, -0.640, -0.526) * (p.z - 0.10) / 0.526;
		float off = clamp((p.z - 0.10) / 1.2, 0.0, 1.0);
		out_ = at(w) + q * view.z / 10.8 * CELL * (2.4 + 3.0 * off);
		soft = (1.0 - off) * 0.60 * up * (1.0 - land);
	} else {
		float z = -(p.y - eye.y) * view.x - (p.z - eye.z) * view.y;
		vec2 air = at(p) + q * big * view.z / z * up;
		vec2 laid = at(vec3(cell + vec2(q.x, -q.y) * CELL, 0.10));
		out_ = mix(air, laid, land);
	}
	spot = (at(vec3(cell + vec2(q.x, -q.y) * CELL, 0.10)) - whole_at.xy) / whole_at.zw;
	float n = mod(floor((1.0 - f) * (22.0 + 14.0 * own)), 16.0);
	frame = (vec2(mod(n, 4.0), floor(n / 4.0)) + UV) / 4.0;
	if (f <= 0.0 || (which == 0) != (f >= 1.0)) out_ = vec2(-999.0);
	VERTEX = out_;
	COLOR = vec4(col, 1.0);
}

void fragment() {
	if (which == 1) {
		float d = length(UV - 0.5) * 2.0;
		COLOR = vec4(0.10, 0.045, 0.02, soft * (1.0 - smoothstep(0.25, 1.0, d)));
	} else {
		vec4 s = texture(tumble, frame);
		vec3 laid = texture(whole, spot).rgb;
		vec3 lit = COLOR.rgb * s.r * 2.15;
		laid = laid * (1.0 + 0.55 * fresh * fresh) + vec3(0.13, 0.10, 0.05) * fresh * fresh;
		COLOR = vec4(mix(lit, laid, land), mix(s.a, 1.0, land));
	}
}
