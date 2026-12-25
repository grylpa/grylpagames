shader_type canvas_item;
render_mode blend_add;
// THE SCANNER'S LIGHT on the parcel inside it: constant (a flicker tires the eye), warm, strongest near the lit strips; and a soft band of
// light that keeps passing down through it, so that the machine reads as scanning. Gentle: the cards must stay easy to read.
void fragment() {
	float e = exp(-UV.x * 9.0) + exp(-(1.0 - UV.x) * 9.0) + exp(-UV.y * 7.0) + exp(-(1.0 - UV.y) * 7.0);
	float y = fract(TIME / 2.2) * 1.5 - 0.25;
	float d = UV.y - y;
	float band = exp(-d * d * 90.0) * 0.055 + exp(-d * d * 5000.0) * 0.10;
	float in_it = smoothstep(0.0, 0.05, UV.y) * smoothstep(1.0, 0.95, UV.y);
	COLOR = vec4((vec3(1.0, 0.74, 0.40) * (0.050 + 0.075 * e) + vec3(1.0, 0.82, 0.55) * band) * in_it, 1.0);
}
