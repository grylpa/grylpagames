shader_type canvas_item;
// What is drawn BEHIND everything that stands in a ray-marched world (scene_poster.gd `veiled`): clouds, a bolt of lightning.
uniform sampler2D near_pic : hint_default_black, filter_linear;
uniform vec4 where = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec2 from = vec2(0.02, 0.10);          // how near a thing must stand to hide it (CAM_NEAR / its distance): more for what flies before the far hills
varying vec2 at;
void vertex() { at = VERTEX; }
void fragment() { COLOR.a *= 1.0 - smoothstep(from.x, from.y, texture(near_pic, (at - where.xy) / where.zw).r); }
