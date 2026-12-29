// Painted metal and masonry. Static scenery uses a UV-free world projection.
// Moving parts use only the light bands and reflection shapes.
shader_type spatial;
render_mode specular_disabled;

uniform vec3 paint : source_color = vec3(0.8, 0.3, 0.18);
uniform vec3 shadow : source_color = vec3(0.095, 0.09, 0.16);
uniform vec3 glint : source_color = vec3(1.0, 0.93, 0.77);
uniform float ambient_fill : hint_range(0.0, 1.0) = 0.26;
uniform float highlight : hint_range(0.0, 1.0) = 0.5;
uniform float rim : hint_range(0.0, 1.0) = 0.12;
uniform float wear : hint_range(0.0, 0.5) = 0.0;
// Optional second pigment and narrow chips on static surfaces.
uniform vec3 patina : source_color = vec3(0.45, 0.20, 0.09);
uniform vec3 runoff : source_color = vec3(0.16, 0.29, 0.19);
uniform float pigment : hint_range(0.0, 1.0) = 0.0;
uniform float scratches : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D grain : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform float repeat_m : hint_range(1.0, 100.0) = 18.0;
uniform float fade_m : hint_range(5.0, 300.0) = 90.0;
varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	float weather = 1.0;
	vec3 coating = paint;
	if (wear > 0.0) {
		vec3 n = abs(world_normal);
		vec2 uv = n.y >= max(n.x, n.z) ? world_pos.xz :
			(n.x > n.z ? world_pos.zy : world_pos.xy);
		uv /= repeat_m;
		float stain = texture(grain, uv).r;
		float streak = texture(grain, uv * vec2(5.0, 1.3)).r;
		float detail = 1.0 - smoothstep(fade_m * 0.25, fade_m, length(VERTEX));
		weather -= wear * detail * (smoothstep(0.5, 0.63, stain) +
			0.65 * smoothstep(0.60, 0.71, streak));
		if (pigment > 0.0) {
			float patch_mask = smoothstep(0.49, 0.60, stain + 0.24 * (streak - 0.5));
			float drips = smoothstep(0.57, 0.66, streak) * smoothstep(0.35, 0.52, stain);
			coating = mix(coating, patina, pigment * patch_mask * detail);
			coating = mix(coating, runoff, pigment * drips * detail);
		}
		if (scratches > 0.0) {
			vec2 cut_uv = vec2(uv.x + 0.32 * uv.y, uv.y - 0.32 * uv.x);
			float cuts = texture(grain, cut_uv * vec2(0.8, 24.0)).r;
			float chips = smoothstep(0.68, 0.74, cuts) * smoothstep(0.4, 0.54, stain);
			coating = mix(coating, glint, scratches * chips * detail);
		}
	}
	ALBEDO = coating * weather;
	AO = ambient_fill;
	ROUGHNESS = 1.0;
	float edge = smoothstep(0.74, 0.8, 1.0 - max(dot(NORMAL, VIEW), 0.0));
	EMISSION = shadow + glint * rim * edge;
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	float bands = 0.38 * smoothstep(0.0, 0.055, facing)
		+ 0.42 * smoothstep(0.38, 0.44, facing);
	vec3 radiance = LIGHT_COLOR * (ATTENUATION / PI);
	DIFFUSE_LIGHT += radiance * bands;
	// A narrow bright chip inside a broader, hard-edged reflection.
	float h = dot(NORMAL, normalize(LIGHT + VIEW));
	float flash = 0.28 * smoothstep(0.90, 0.916, h)
		+ 0.72 * smoothstep(0.974, 0.98, h);
	SPECULAR_LIGHT += radiance * glint * highlight * flash * step(0.0, facing);
}
