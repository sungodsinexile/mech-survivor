shader_type spatial;
// COMIC post: full-screen ink lines from depth and normal discontinuities.
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest;
uniform vec3 ink : source_color = vec3(0.06, 0.04, 0.08);
uniform float width = 1.3;
// Line weight by distance: heavier up close, finer far away (a drawn line, not a filter).
uniform float near_width = 1.3;
uniform float far_width = 1.3;
uniform float ink_alpha = 1.0;
uniform float depth_thresh = 0.06;
uniform float normal_thresh = 0.35;
uniform float fade_far = 1400.0;
uniform float saturation = 1.15;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float lin(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}

vec3 nrm(vec2 uv) {
	return texture(normal_tex, uv).xyz * 2.0 - 1.0;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float d0 = lin(uv, INV_PROJECTION_MATRIX);
	vec2 px = mix(near_width, far_width, smoothstep(8.0, 250.0, d0)) / VIEWPORT_SIZE;
	float e = 0.0;
	vec3 n0 = nrm(uv);
	vec2 offs[4] = vec2[](vec2(px.x, 0.0), vec2(-px.x, 0.0), vec2(0.0, px.y), vec2(0.0, -px.y));
	for (int i = 0; i < 4; i++) {
		float d = lin(uv + offs[i], INV_PROJECTION_MATRIX);
		e = max(e, step(depth_thresh, abs(d - d0) / max(min(d, d0), 0.01)));
		if (d0 < 5000.0) {
			e = max(e, step(normal_thresh, 1.0 - dot(n0, nrm(uv + offs[i]))));
		}
	}
	e *= 1.0 - smoothstep(fade_far * 0.5, fade_far, d0);
	vec3 c = texture(screen_tex, uv).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, saturation);
	ALBEDO = mix(c, ink, e * ink_alpha);
}
