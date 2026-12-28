shader_type canvas_item;
// THE POSTER'S BALLS (menu_world.gd), hidden where they are inside a thing: `lip` is the near half of a round brass lip or bucket's rim, as it is seen -- its
// middle, half its width, how far its near side stands off the middle line (down is more), in screen units; `side` 1 hides what is under it, -1 what is over it.
uniform vec4 lip;
uniform float side = 0.0;
varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	COLOR = texture(TEXTURE, UV) * COLOR;
	if (side != 0.0) {
		float x = (at.x - lip.x) / lip.z;
		float edge = lip.y + lip.w * sqrt(max(1.0 - x * x, 0.0));
		float off = (at.y - edge) * side;
		if (abs(x) < 1.0) COLOR.a *= 1.0 - smoothstep(-0.7, 0.7, off);
	}
}
