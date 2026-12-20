shader_type spatial;
// HAZE INK rock: vertex-lit (PS2), colour shifts with height up the canyon wall,
// crunchy nearest-filtered grain, faint wavy sediment bands.
render_mode vertex_lighting, specular_disabled;

uniform vec3 low_color : source_color = vec3(0.9, 0.4, 0.45);
uniform vec3 high_color : source_color = vec3(1.0, 0.75, 0.62);
uniform float top = 130.0;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform sampler2D streaks : filter_linear_mipmap, repeat_enable;
uniform float grain_scale = 0.05;
uniform float strata = 0.35;
uniform vec3 strata_color : source_color = vec3(0.4, 0.1, 0.2);
uniform float strata_spacing = 11.0;

varying vec3 wpos;
varying vec3 wn;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float h = clamp(wpos.y / top, 0.0, 1.0);
	vec3 c = mix(low_color, high_color, smoothstep(0.0, 1.0, h));
	vec3 n = abs(wn);
	vec2 uv = (n.x > n.y && n.x > n.z) ? wpos.zy : ((n.y > n.z) ? wpos.xz : wpos.xy);
	c *= texture(grain, uv * grain_scale).rgb;
	float y = wpos.y + sin(wpos.x * 0.045) * 3.0 + sin(wpos.z * 0.061 + 1.7) * 2.5;
	float f = fract(y / strata_spacing);
	float line = smoothstep(0.0, 0.03, f) - smoothstep(0.05, 0.09, f);
	c = mix(c, strata_color, clamp(line, 0.0, 1.0) * strata);
	// Desert varnish: dark streaks running down the faces, and grime at the feet.
	if (n.y < 0.6) {
		float hz = (n.x > n.z) ? wpos.z : wpos.x;
		float v = texture(streaks, vec2(hz * 0.035, wpos.y * 0.0025)).r;
		c = mix(c, strata_color, smoothstep(0.52, 0.8, v) * 0.38);
	}
	c = mix(c, strata_color, (1.0 - smoothstep(0.0, 5.0, wpos.y)) * 0.3);
	// Ledge tops catch dust and light; overhung faces sink. Value structure from
	// the geometry itself, so the cliffs read in greyscale.
	c = mix(c, high_color * 1.1, smoothstep(0.5, 0.9, wn.y) * 0.55);
	c *= mix(1.0, 0.62, smoothstep(0.15, 0.7, -wn.y));
	ALBEDO = c;
}
