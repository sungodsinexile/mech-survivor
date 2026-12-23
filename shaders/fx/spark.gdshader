shader_type spatial;
// Sparks (kind 0) are needles drawn along their own path. Chips (kind 1) are tumbling bits of
// plate. Both fall, and bounce once off the height they were told is the floor.
render_mode unshaded, cull_disabled, shadows_disabled, skip_vertex_transform;
#include "res://shaders/fx/fx_common.gdshaderinc"

uniform vec3 hot_color : source_color = vec3(1.0, 0.97, 0.8);
uniform vec3 mid_color : source_color = vec3(1.0, 0.62, 0.16);
uniform vec3 cool_color : source_color = vec3(0.72, 0.16, 0.12);

uniform float amount = 1.0;
uniform float debris = 1.0;
uniform float thick = 1.0;
uniform float life = 1.0;

varying float age;
varying float kind;
varying vec3 tint;

vec3 path(vec3 p0, vec3 v, float a, float ground) {
	vec3 p = p0 + v * (1.0 - exp(-1.1 * a)) / 1.1 - vec3(0.0, 13.0 * a * a, 0.0);
	if (p.y < ground) {
		p.y = ground + (ground - p.y) * 0.32;
	}
	return p;
}

void vertex() {
	vec3 vel = MODEL_MATRIX[0].xyz;
	vec3 t = MODEL_MATRIX[1].xyz;
	vec3 k = MODEL_MATRIX[2].xyz;
	kind = k.y;
	float a = now - t.x;
	age = a / max(t.y * (kind < 0.5 ? life : 1.0), 0.001);
	tint = COLOR.rgb;
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 head = path(o, vel, a, k.z);
	vec3 v0 = (VIEW_MATRIX * vec4(head, 1.0)).xyz;
	vec2 q = VERTEX.xy;
	float alive = (age < 0.0 || age > 1.0 || t.y <= 0.0 || COLOR.a >= (kind < 0.5 ? amount : debris)) ? 0.0 : 1.0;
	if (kind < 0.5) {
		vec3 v1 = (VIEW_MATRIX * vec4(path(o, vel, max(a - 0.03, 0.0), k.z), 1.0)).xyz;
		vec3 along = v0 - v1;
		vec3 wide = normalize(cross(along + vec3(0.0001, 0.0, 0.0), v0));
		// never thinner than about a pixel and a half, so they don't twinkle out far away
		float w = max(t.z * thick * (1.0 - age * 0.7), -v0.z * 0.0016) * alive;
		VERTEX = mix(v1, v0, q.y + 0.5) + wide * q.x * w * (0.25 + 0.75 * (q.y + 0.5)) * 2.0;
	} else {
		float r = k.x * 6.283 + a * (12.0 + 20.0 * k.x);
		q = mat2(vec2(cos(r), sin(r)), vec2(-sin(r), cos(r))) * vec2(q.x, q.y * (0.35 + 0.65 * abs(sin(a * 17.0 + k.x * 9.0))));
		VERTEX = v0 + vec3(q * t.z * alive * (1.0 - smoothstep(0.8, 1.0, age)), 0.0);
	}
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	if (kind < 0.5) {
		vec3 c = age < 0.3 ? hot_color * 1.8 : (age < 0.68 ? mid_color * 1.35 : cool_color);
		ALBEDO = c;
	} else {
		ALBEDO = tint;
	}
}
