shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, skip_vertex_transform;
// Sparks from heavy steel dragged along the road. Every streak lives under a second, then
// starts again somewhere else with new luck. Positions are in the machine's own space.
uniform vec4 source[12];          // xyz where steel touches, w which way sparks lean
uniform int count = 0;
uniform float amount : hint_range(0.0, 1.0) = 0.5;
uniform float power = 1.0;
uniform float size = 1.0;
varying vec3 hue;

float luck(float a, float b) {
	vec3 p = fract(vec3(a, b, a + b) * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}
float spread(float a, float b) { return luck(a, b) + luck(a, b + 1.7) + luck(a, b + 3.1) - 1.5; }

void vertex() {
	float me = UV2.x * 97.0;
	float clock = TIME * (1.15 + luck(me, 1.0) * 0.5) + luck(me, 2.0) * 9.0;
	float turn = mod(floor(clock), 61.0);
	float a = me + turn * 0.731;
	float t = fract(clock) * (0.15 + 0.6 * pow(luck(a, 4.0), 1.2));
	vec4 s = source[clamp(int(luck(a, 5.0) * float(count)), 0, 11)];
	vec3 v = vec3(s.w * mix(0.1, 1.0, luck(a, 6.0)) * 25.0 + spread(a, 7.0) * 10.0,
			pow(luck(a, 8.0), 1.6) * 30.0 + 1.5, mix(18.0, 64.0, luck(a, 9.0))) * power;
	vec3 p = s.xyz + v * t + vec3(0.0, -33.0, 0.0) * t * t;
	p.y = max(p.y, 0.08 + 0.3 * luck(a, 10.0));
	vec3 w = v + vec3(0.0, -66.0, 0.0) * t;
	vec3 d = normalize(w);
	vec3 side = normalize(cross(d, vec3(0.3, 1.0, 0.2)));
	if (UV.y > 0.5) { side = cross(d, side); }
	float wide = mix(0.13, 0.05, t / 0.75) * size;
	float len = clamp(length(w) * 0.024, 0.5, 2.4) * (1.0 - t * 0.6) * size;
	p += UV.x < 0.5 ? -side * wide : (UV.x < 1.5 ? side * wide : d * len);
	if (UV2.x > amount || count == 0) { p = vec3(0.0); }
	VERTEX = (MODELVIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	hue = mix(vec3(1.0, 0.93, 0.63), vec3(1.0, 0.43, 0.03), clamp(t * 4.0, 0.0, 1.0));
	hue = mix(hue, vec3(1.0, 0.07, 0.008), clamp(t * 1.9 - 0.45 + luck(a, 12.0) * 0.25, 0.0, 1.0));
}

void fragment() {
	ALBEDO = hue;
}
