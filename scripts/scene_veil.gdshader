shader_type canvas_item;
// What is drawn BEHIND everything that stands in a ray-marched world (scene_poster.gd `veiled`): clouds, a bolt of lightning.
uniform sampler2D near_pic : hint_default_black, filter_linear;
uniform vec4 where = vec4(0.0, 0.0, 1.0, 1.0);
varying vec2 at;
void vertex() { at = VERTEX; }
void fragment() { COLOR.a *= 1.0 - smoothstep(0.02, 0.10, texture(near_pic, (at - where.xy) / where.zw).r); }
