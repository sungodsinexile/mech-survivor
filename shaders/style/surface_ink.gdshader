shader_type spatial;
// FRAMECROSS surface-tinted ink. Inspired by the project's original hand-drawn Sobel shader.
// Reverse-Z is affine across a projected planar surface. Symmetric second
// differences reject that slope instead of mistaking a grazing road for an edge.
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled, blend_mix;

#define SURFACE_INK
#include "hand_drawn_body.gdshaderinc"
