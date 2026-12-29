uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D jitter_tex : repeat_enable, filter_linear;
uniform vec3 ink : source_color = vec3(0.12, 0.12, 0.3);
uniform float surface_ink = 0.0;
#ifdef SURFACE_INK
uniform sampler2D scene_tex : hint_screen_texture, repeat_disable, filter_nearest;
#endif
uniform float near_width = 1.5;
uniform float far_width = 0.7;
uniform float fade_distance = 350.0;
uniform float threshold = 0.025;
uniform float softness = 0.025;
uniform float ink_alpha = 0.85;
uniform float jitter_pixels = 1.0;
uniform float jitter_speed = 0.15;
// Boost shake, set every frame by StyleDirector. The seed steps, so lines are redrawn rather
// than sliding, and changing the rate never makes the pattern lurch.
uniform float shake_pixels = 0.0;
uniform float shake_seed = 0.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec2 pixel = 1.0 / VIEWPORT_SIZE;
	vec2 uv = SCREEN_UV;
	// Shift the whole symmetric kernel, not individual taps. Independent
	// jittered taps would reintroduce first-order slope on flat roads.
	vec2 offset = vec2(0.0);
	if (jitter_pixels > 0.0) {
		vec2 noise_uv = uv * VIEWPORT_SIZE / 64.0 + TIME * jitter_speed * vec2(0.13, 0.09);
		vec2 wobble = vec2(texture(jitter_tex, noise_uv).r,
				texture(jitter_tex, noise_uv + vec2(0.37, 0.61)).r) * 2.0 - 1.0;
		offset = wobble * jitter_pixels;
	}
	if (shake_pixels > 0.0) {
		// Broader than the jitter noise, so whole strokes bend instead of fraying.
		vec2 shake_uv = uv * VIEWPORT_SIZE / 200.0 + fract(shake_seed * vec2(0.618, 0.755));
		offset += (vec2(texture(jitter_tex, shake_uv).r,
				texture(jitter_tex, shake_uv + vec2(0.37, 0.61)).r) * 2.0 - 1.0) * shake_pixels;
	}
	uv += round(offset) * pixel;
	uv = clamp(uv, pixel * 0.5, vec2(1.0) - pixel * 0.5);
	float c = texture(depth_tex, uv).r;
	// One reconstruction for distance only, with renderer-specific NDC.
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		float ndc_z = c * 2.0 - 1.0;
	#else
		float ndc_z = c;
	#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, ndc_z, 1.0);
	float distance_m = abs(view.z) / max(abs(view.w), 0.000001);
	float weight = mix(near_width, far_width, smoothstep(8.0, fade_distance * 0.5, distance_m));
	// Equal integer offsets preserve sample symmetry with nearest-filtered depth.
	float radius = max(1.0, round(weight));
	vec2 dx = vec2(pixel.x * radius, 0.0);
	vec2 dy = vec2(0.0, pixel.y * radius);
	float l = texture(depth_tex, uv - dx).r;
	float r = texture(depth_tex, uv + dx).r;
	float u = texture(depth_tex, uv - dy).r;
	float d = texture(depth_tex, uv + dy).r;
	float scale = max(max(max(c, l), max(r, u)), max(d, 0.000001));
	float sx = abs(l + r - 2.0 * c);
	float sy = abs(u + d - 2.0 * c);
	// Do not clamp a one-sided kernel at the screen border (false outlines).
	if (uv.x < dx.x + pixel.x * 0.5 || uv.x > 1.0 - dx.x - pixel.x * 0.5) { sx = 0.0; }
	if (uv.y < dy.y + pixel.y * 0.5 || uv.y > 1.0 - dy.y - pixel.y * 0.5) { sy = 0.0; }
	float edge = smoothstep(threshold, threshold + softness, max(sx, sy) / scale);
	float fade = 1.0 - smoothstep(fade_distance * 0.5, fade_distance, distance_m);
	ALBEDO = ink;
	#ifdef SURFACE_INK
		// The largest reverse-Z tap is the near side. A single opaque color
		// sample avoids bleeding sky or the distant road into a racer's ink.
		vec2 near_uv = uv;
		if (scale > c) {
			near_uv += scale == l ? -dx : (scale == r ? dx : (scale == u ? -dy : dy));
		}
		vec3 surface = textureLod(scene_tex, near_uv, 0.0).rgb;
		// Cap brightness even for intense emissive paint.
		float peak = max(max(surface.r, surface.g), surface.b);
		#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
			float cap = 0.24;
		#else
			float cap = 0.047;
		#endif
		vec3 pigment = surface * (cap / max(1.0, peak));
		ALBEDO = mix(ink, pigment, surface_ink);
	#endif
	ALPHA = edge * fade * min(weight, 1.0) * ink_alpha * step(0.0000001, c);
}
