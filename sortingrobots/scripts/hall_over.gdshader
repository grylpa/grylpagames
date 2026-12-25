shader_type canvas_item;
// the strips of the hall's picture that stand OVER the parcels: its alpha is 1 there and a half elsewhere (never 0: a lossy picture loses
// the colors under a clear pixel). The plain shapes drawn with it (the shade they throw) have no picture: they pass as they are.
void fragment() {
	if (TEXTURE_PIXEL_SIZE.x < 0.01) { vec4 c = texture(TEXTURE, UV); COLOR = vec4(c.rgb, clamp(c.a * 2.0 - 1.0, 0.0, 1.0)); }
}
