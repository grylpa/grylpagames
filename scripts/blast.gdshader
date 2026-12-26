shader_type canvas_item;
render_mode blend_premul_alpha;
// The explosion's film (devtools/make_blast.py): 36 frames in rows of six, colors already multiplied by their alpha; `at` is the
// frame, and what lies between two frames is mixed from both. The sheets are imported LOSSLESS: stored lossy, blocks of stray
// color where they are clear were added to the board as a bright stair-stepped edge round the fire.
uniform float at = 0.0;
varying float whole;                 // (COLOR in fragment() already holds the first frame: its alpha would cut every other to its shape)
uniform vec4 tint : source_color = vec4(1.0);

// Where frame k lies in the sheet. (TEXTURE itself is never handed to a function: this renderer reports an error for it.)
vec2 frame_at(vec2 uv, float k) {
	float n = clamp(k, 0.0, 35.0);
	vec2 cell = vec2(mod(n, 6.0), floor(n / 6.0 + 0.001));
	return (cell + clamp(uv, 0.004, 0.996)) / 6.0;
}

void vertex() {
	whole = COLOR.a;
}

void fragment() {
	vec2 uv = UV * 6.0;                  // the sprite shows the first frame's corner of the sheet
	float k = floor(at);
	vec4 c = mix(texture(TEXTURE, frame_at(uv, k)), texture(TEXTURE, frame_at(uv, k + 1.0)), at - k);
	COLOR = vec4(c.rgb * tint.rgb, c.a) * whole;
}
