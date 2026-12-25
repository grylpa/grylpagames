shader_type canvas_item;
render_mode blend_disabled;
// the hall's picture, whole: its alpha only says what stands over the parcels (hall_over.gdshader draws those parts again)
void fragment() { COLOR.a = 1.0; }
