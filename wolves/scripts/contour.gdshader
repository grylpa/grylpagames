shader_type canvas_item;
// THE ACTIVE DOG'S GOLD CONTOUR: its relief pictures' own outline, widened by reading them blurred, a soft glow beyond it
varying float strength;          // (COLOR in fragment() is already multiplied by the picture: nothing outside the dog)

void vertex() {
	strength = COLOR.a;
}

void fragment() {
	float near = textureLod(TEXTURE, UV, 3.0).a;
	float far = textureLod(TEXTURE, UV, 4.0).a;
	float a = max(smoothstep(0.10, 0.22, near), 0.40 * smoothstep(0.02, 0.30, far));
	COLOR = vec4(0.98, 0.80, 0.36, a * strength);
}
