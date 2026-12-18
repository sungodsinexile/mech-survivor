shader_type spatial;
// NEON NIGHT style rock: dark basalt traced with glowing survey lines (world-space,
// all three axes), fading with distance so far walls don't shimmer. A slow pulse
// runs along the lines.
render_mode specular_schlick_ggx;

uniform vec3 base : source_color = vec3(0.05, 0.055, 0.07);
uniform vec3 line_color : source_color = vec3(0.1, 0.9, 1.0);
uniform vec3 line_color_b : source_color = vec3(1.0, 0.25, 0.7);
uniform float spacing = 12.0;
uniform float width = 0.06;
uniform float energy = 3.0;
uniform float fade_far = 600.0;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float grid(vec2 p) {
	vec2 g = abs(fract(p / spacing + 0.5) - 0.5) * spacing;
	vec2 w = fwidth(p) * 1.2 + width;
	vec2 l = 1.0 - smoothstep(vec2(0.0), w, g);
	return max(l.x, l.y);
}

void fragment() {
	vec3 n = abs(wnorm);
	float gx = grid(wpos.yz);
	float gy = grid(wpos.xz);
	float gz = grid(wpos.xy);
	float g = n.x > n.y && n.x > n.z ? gx : (n.y > n.z ? gy : gz);
	float dist = length(VERTEX);
	g *= 1.0 - smoothstep(fade_far * 0.4, fade_far, dist);
	float pulse = 0.55 + 0.45 * sin(wpos.z * 0.02 + TIME * 2.0);
	vec3 lc = mix(line_color, line_color_b, step(0.5, fract(floor(wpos.y / spacing) * 0.5)));
	ALBEDO = base;
	ROUGHNESS = 0.35;
	METALLIC = 0.2;
	EMISSION = lc * g * energy * pulse;
}
