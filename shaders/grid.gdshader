// Graybox grid: world-space lines so you can read distance and speed.
// Minor line every `cell` meters, major line every `major` meters.
shader_type spatial;

uniform vec3 base_color : source_color = vec3(0.5);
uniform vec3 line_color : source_color = vec3(0.32);
uniform float cell = 2.0;
uniform float major = 10.0;
uniform float line_width = 0.035;
uniform float roughness_value = 0.92;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float grid(vec2 p, float c, float w) {
	vec2 g = abs(fract(p / c - 0.5) - 0.5) * c;
	float d = min(g.x, g.y);
	float aa = fwidth(d) * 1.5;
	return 1.0 - smoothstep(w, w + aa, d);
}

void fragment() {
	vec3 n = abs(wnorm);
	vec2 p = n.y > 0.6 ? wpos.xz : (n.x > n.z ? wpos.zy : wpos.xy);
	float minor = grid(p, cell, line_width);
	float maj = grid(p, major, line_width * 2.0);
	vec3 col = mix(base_color, line_color, max(minor * 0.45, maj * 0.85));
	ALBEDO = col;
	ROUGHNESS = roughness_value;
}
