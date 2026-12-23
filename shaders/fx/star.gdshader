shader_type spatial;
// A hit: a jagged drawn star that is only there for a few frames. White, colour, ink edge.
render_mode unshaded, cull_disabled, shadows_disabled, skip_vertex_transform;
#include "res://shaders/fx/fx_common.gdshaderinc"
uniform vec3 ink : source_color = vec3(0.1, 0.1, 0.2);
uniform float flash = 1.0;
varying float age;
varying float seed;
varying vec3 tint;

void vertex() {
	vec3 t = MODEL_MATRIX[1].xyz;
	age = (now - t.x) / max(t.y, 0.001);
	seed = MODEL_MATRIX[2].x;
	tint = COLOR.rgb;
	vec3 v = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	float s = (age < 0.0 || age > 1.0 || t.y <= 0.0) ? 0.0 : t.z * flash * (0.7 + 0.5 * sqrt(max(age, 0.0)));
	v *= 1.0 - min(1.6 / max(length(v), 2.0), 0.5);       // a little nearer than what was hit
	VERTEX = v + vec3(VERTEX.xy * 2.0 * s, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = (atan(p.y, p.x) / 6.28318 + 0.5) * 11.0 + seed * 11.0;
	float i = floor(a);
	float spike = 1.0 - abs(fract(a) * 2.0 - 1.0);
	// Straight-edged spikes of uneven length: a comic burst, not petals.
	float tip = 0.5 + 0.5 * hash21(vec2(mod(i, 11.0), floor(seed * 91.0)));
	float reach = 1.0 / mix(1.0 / 0.27, 1.0 / tip, pow(spike, 1.5));
	float d = length(p) / reach;
	float hollow = max(0.0, age * 1.7 - 0.85);              // opens from the middle at the end
	if (d > 1.0 || d < hollow) {
		discard;
	}
	ALBEDO = d > 0.88 ? mix(tint * 0.4, ink, 0.5) : (d > 0.66 ? tint * 1.3 : vec3(1.9));
}
