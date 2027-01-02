shader_type spatial;
// The same puffs, see-through. Only used while dust opacity is below 100%.
render_mode unshaded, cull_disabled, shadows_disabled, skip_vertex_transform, blend_mix, depth_draw_never;
#define SEE_THROUGH
#include "res://shaders/fx/puff_body.gdshaderinc"
