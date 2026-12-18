shader_type spatial;
// HAZE INK machinery: vertex-lit plating that has been out in the dust for decades.
// Plate seams and per-plate tint (world-space), grime streaks running down, dirt
// near the ground, sand settled on top faces, dark undersides.
render_mode vertex_lighting, specular_disabled;

uniform vec3 albedo : source_color = vec3(0.4, 0.4, 0.45);
uniform vec3 dirt : source_color = vec3(0.25, 0.15, 0.12);
uniform vec3 dust : source_color = vec3(0.9, 0.8, 0.6);
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform sampler2D streaks : filter_linear_mipmap, repeat_enable;
uniform float panel = 2.6;
uniform float grime = 1.0;

varying vec3 wpos;
varying vec3 wn;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec3 n = abs(wn);
	bool side_x = n.x > n.y && n.x > n.z;
	bool top = n.y >= n.x && n.y >= n.z;
	vec2 uv = side_x ? wpos.zy : (top ? wpos.xz : wpos.xy);
	vec3 c = albedo;
	// plating: seams and a slightly different tint per plate
	vec2 cell = floor(uv / panel);
	vec2 f = abs(fract(uv / panel) - 0.5);
	float seam = smoothstep(0.455, 0.485, max(f.x, f.y));
	c *= 0.86 + 0.2 * hash(cell);
	// some plates are older: stained, replaced, never cleaned
	c = mix(c, dirt, step(0.72, hash(cell + 17.0)) * 0.38 * grime);
	c *= 1.0 - 0.5 * seam;
	// mottled wear
	c *= 0.86 + 0.22 * texture(streaks, uv * 0.07).r;
	// grime streaks down the sides
	if (!top) {
		float h = side_x ? wpos.z : wpos.x;
		float st = texture(streaks, vec2(h * 0.11, wpos.y * 0.006)).r;
		c = mix(c, dirt, smoothstep(0.42, 0.75, st) * 0.65 * grime);
	}
	// dirt splashed up from the ground
	c = mix(c, dirt, (1.0 - smoothstep(0.0, 9.0, wpos.y)) * 0.55 * grime);
	// a film of the canyon's dust over everything
	c = mix(c, dust * 0.8, 0.12 * grime);
	// sand settled on top
	c = mix(c, dust, smoothstep(0.55, 0.92, wn.y) * 0.5 * grime * (0.5 + 0.5 * texture(streaks, uv * 0.03).r));
	// undersides sink
	c *= mix(1.0, 0.58, smoothstep(0.2, 0.8, -wn.y));
	ALBEDO = c;
}
