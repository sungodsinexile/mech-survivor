shader_type spatial;
// COMIC style: hard-banded cel lighting, cool shadow tint, halftone dots in the
// half-lit band, a rim light, and (for rock) wavy sediment "strata" ink lines.
render_mode diffuse_lambert, specular_disabled;

uniform vec3 albedo : source_color = vec3(0.8);
uniform vec3 shadow_tint : source_color = vec3(0.45, 0.42, 0.65);
uniform vec3 rim_color : source_color = vec3(1.0);
uniform float rim_strength = 0.25;
uniform float halftone = 0.6;
uniform float strata = 0.0;
uniform float strata_spacing = 9.0;
uniform vec3 strata_color : source_color = vec3(0.2, 0.1, 0.08);
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy = 0.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 a = albedo;
	if (strata > 0.5) {
		float y = wpos.y + sin(wpos.x * 0.045) * 3.0 + sin(wpos.z * 0.061 + 1.7) * 2.5;
		float f = fract(y / strata_spacing);
		float ink = 1.0 - smoothstep(0.0, 0.06, f) * smoothstep(0.16, 0.10, f);
		// thin dark line at the bottom of each layer, lighter band above it
		float line = smoothstep(0.0, 0.025, f) - smoothstep(0.035, 0.06, f);
		a = mix(a, strata_color, clamp(line, 0.0, 1.0) * 0.85);
		a *= mix(1.0, 0.9, step(0.5, fract(y / strata_spacing * 0.5)));
	}
	ALBEDO = a;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	EMISSION = rim_color * rim * rim_strength + emission_color * emission_energy;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	float lit = step(0.3, ndl);
	float mid = step(0.06, ndl) * (1.0 - lit);
	// halftone dots in the mid band (screen space, comic print look)
	vec2 cell = fract(FRAGCOORD.xy / 5.0) - 0.5;
	float dots = step(length(cell), 0.34 * halftone);
	float k = lit + mid * mix(0.55, 0.85, dots);
	vec3 tint = mix(shadow_tint, vec3(1.0), k);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * tint * k;
}
