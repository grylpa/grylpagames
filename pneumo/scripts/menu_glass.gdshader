shader_type canvas_item;
render_mode unshaded;
// THE FRONT OF THE TUBES' GLASS, over the capsules: what it gives back of the lamps and the window (the scene's sixth lamp, its third color)
void fragment() { float v = texture(TEXTURE, UV).b; COLOR = vec4(0.86, 0.97, 0.94, clamp(v * 1.25 - 0.04, 0.0, 0.85)); }
