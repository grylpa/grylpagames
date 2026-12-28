shader_type canvas_item;
// STORM'S POSTER, THE RAIN (menu_world.gd _rain_node): every drop of one depth in one draw, falling by itself. A drop is a quad whose corners hold its own
// numbers: where across and how far down (the whole part, 0 or 2, says which corner), how fast, how long.
uniform float t = 0.0;
uniform vec2 slant = vec2(-0.2, 1.0);
uniform float wide = 680.0;
uniform float floor_y = 800.0;
uniform float len = 20.0;
uniform float speed = 600.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float behind = 0.0;                    // 1: hidden by what stands in the world (scripts/scene_veil.gdshader)
uniform sampler2D near_pic : hint_default_black, filter_linear;
uniform vec4 where = vec4(0.0, 0.0, 1.0, 1.0);
varying vec2 at;

void vertex() {
	vec2 corner = step(vec2(1.5), VERTEX);
	vec2 own = VERTEX - corner * 2.0;
	float y = mod(own.y * floor_y + t * speed * UV.x, floor_y + 60.0) - 40.0;
	vec2 p = vec2(own.x * (wide + 160.0) + y * slant.x / slant.y + 60.0, y);
	p += slant * len * UV.y * corner.y + vec2(-slant.y, slant.x) * 0.75 * (corner.x * 2.0 - 1.0);
	VERTEX = p;
	at = p;
}

void fragment() {
	COLOR = tint;
	if (behind > 0.5) {
		COLOR.a *= 1.0 - smoothstep(0.02, 0.10, texture(near_pic, (at - where.xy) / where.zw).r);
	}
}
