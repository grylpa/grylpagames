shader_type canvas_item;
// scripts/scene_veil.gdshader for what is drawn turned and scaled (the two on the roof): the place on the screen is taken after the drawing's own transform.
uniform sampler2D near_pic : hint_default_black, filter_linear;
uniform vec4 where = vec4(0.0, 0.0, 1.0, 1.0);
varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	COLOR.a *= 1.0 - smoothstep(0.02, 0.10, texture(near_pic, (at - where.xy) / where.zw).r);
}
