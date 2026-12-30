// Shared by worn_concrete and track_deck: the damage textures, soft lines and the light.
//
// Why these surfaces have depth and illustrated.gdshader does not: that shader paints everything
// facing within about 64 degrees of the sun in one flat tone, so a floor can't show a bump.
// Here the big shape still gets those flat bands. Then light() compares the bumpy surface with
// the smooth one, and adds a lit edge or a shaded edge wherever they differ.

uniform sampler2D wear_masks : hint_default_black, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wear_slopes : hint_default_black, repeat_enable, filter_linear_mipmap_anisotropic;

group_uniforms Light;
uniform vec3 shadow : source_color = vec3(0.125, 0.114, 0.208);
uniform vec3 glint : source_color = vec3(1.0, 0.93, 0.77);
uniform float ambient_fill : hint_range(0.0, 1.0) = 0.2;
/** How strongly edges, cracks and pits catch the light. Zero is the old flat look. */
uniform float relief : hint_range(0.0, 2.0) = 1.0;
/** Metres at which fine damage has gone. Joints and plates carry on further. */
uniform float fade_m : hint_range(10.0, 400.0) = 140.0;
group_uniforms;

// 0 standing still, 1 at 400 km/h and up. Set by SpeedRefs from how fast the camera moves.
global uniform float road_rush;
/** How much fine contrast fades at racing speed. Zero keeps it all, and flickers. */
uniform float calm_at_speed : hint_range(0.0, 1.0) = 0.5;

varying vec3 smooth_n;    // the surface without its bumps, in view space
varying float shine;      // bare metal

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// How much of this pixel a line of half width `half_w` covers, `d` metres from its middle.
// A line thinner than a pixel turns faint, not flickering. `px` is the size of a pixel in metres.
float line_cover(float d, float half_w, float px) {
	px = max(px, 0.0001);
	return clamp((min(d + px * 0.5, half_w) - max(d - px * 0.5, -half_w)) / px, 0.0, 1.0);
}

// Signed distance to the nearest of a row of lines, `gap` metres apart.
float to_line(float at, float gap) {
	return at - gap * floor(at / gap + 0.5);
}

// The slope of a groove's sides: down towards the middle within `bevel` metres of its edge.
float groove(float d, float half_w, float bevel, float px) {
	float a = abs(d) - half_w;
	float side = clamp(1.0 - abs(a - bevel * 0.5) / (bevel * 0.5 + px), 0.0, 1.0);
	return sign(d) * side * min(1.0, bevel / max(px, 0.0001));
}

vec3 bands(float facing) {
	return vec3(0.38 * smoothstep(0.0, 0.055, facing) + 0.42 * smoothstep(0.38, 0.44, facing));
}
