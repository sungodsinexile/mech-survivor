shader_type spatial;
// Dust, soot and gas. Solid cut-out shapes in two tones that are eaten away as they age, so
// there is no see-through smear, nothing to sort, and very little to redraw.
render_mode unshaded, cull_disabled, shadows_disabled, skip_vertex_transform;
#include "res://shaders/fx/puff_body.gdshaderinc"
