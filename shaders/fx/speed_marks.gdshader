shader_type spatial;
// Joints, patches and lane dashes lying on the road (scripts/course/speed_refs.gd).
// UV is measured in half-widths of the mark: the mark is where |UV| < 1. Each pixel works out how
// much of itself the mark covers, so a joint thinner than a pixel turns faint, not flickering.
render_mode blend_mix, depth_draw_never, cull_disabled, vertex_lighting, specular_disabled, shadows_disabled;

uniform vec3 dark : source_color = vec3(0.2, 0.17, 0.16);
uniform vec3 paint : source_color = vec3(0.95, 0.92, 0.84);
uniform float joint_strength = 0.45;
uniform float patch_strength = 0.25;
uniform float dash_strength = 0.6;
uniform float far = 450.0;
uniform float lift = 1.0;      // stronger on roads that render near white

varying vec3 tone;
varying float strength;

void vertex() {
	float away = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	bool dash = COLOR.r > 0.75;
	bool spot = COLOR.r > 0.25 && !dash;
	tone = dash ? paint : dark;
	strength = dash ? dash_strength * (1.0 - smoothstep(far * 0.6, far * 0.95, away))
		: (spot ? patch_strength * COLOR.g : joint_strength) * lift * (1.0 - smoothstep(70.0, 150.0, away));
}

float cover(float at) {
	float w = max(fwidth(at), 0.0001);
	return clamp((min(at + w * 0.5, 1.0) - max(at - w * 0.5, -1.0)) / w, 0.0, 1.0);
}

void fragment() {
	ALBEDO = tone;
	ALPHA = strength * cover(UV.x) * cover(UV.y);
}
