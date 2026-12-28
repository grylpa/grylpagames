shader_type canvas_item;
render_mode unshaded;
// THE POND BEHIND THE GAME (main.gd; devtools/make_behind.py polkadots): one finished picture, only its water moving. `dry`: what is no water.
#include "res://scripts/moving_water.gdshaderinc"
uniform sampler2D dry : hint_default_white, filter_linear;
uniform vec2 pic = vec2(680.0, 1200.0);
uniform vec4 lamp = vec4(0.848, 0.779, 0.028, 0.050);          // the lantern in the water: its middle and half its size, shares of the picture
uniform vec3 cam = vec3(0.0, 2.6, 9.0);
uniform vec3 cam_view = vec3(0.06, 0.9982, 760.0);

void fragment() {
	vec2 uv = UV;
	float shine = 1.0;
	vec3 gold = vec3(0.0);
	if (texture(dry, UV).r < 0.02) {
		vec3 r = ripple_at(UV, pic, cam, cam_view, TIME);
		if (texture(dry, UV + r.xy * 1.3).r < 0.02) {
			uv += r.xy;
		}
		shine += 0.10 * r.z;
		// what of the lantern each bit of water shows: broken up by the ripples, drawn out toward us
		vec2 o = (UV + r.xy * vec2(5.5, 11.0) - lamp.xy) / lamp.zw;
		float near_ = exp(-pow(abs(o.x), 3.0) - pow(abs(o.y), 3.0));
		vec2 wide = (UV - lamp.xy) / (lamp.zw * vec2(3.0, 2.2));
		gold = vec3(1.0, 0.66, 0.26) * (0.85 * near_ + 0.10 * exp(-dot(wide, wide)));
	}
	COLOR = vec4(texture(TEXTURE, uv).rgb * shine + gold, 1.0);
}
