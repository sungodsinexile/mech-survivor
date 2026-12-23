shader_type spatial;
// Dust, soot and gas. Solid cut-out shapes in two tones that are eaten away as they age, so
// there is no see-through smear, nothing to sort, and very little to redraw.
render_mode unshaded, cull_disabled, shadows_disabled, skip_vertex_transform;
#include "res://shaders/fx/fx_common.gdshaderinc"

uniform vec3 ink : source_color = vec3(0.1, 0.1, 0.2);
// Puffs shrink away inside this distance from the camera: they must never hide the road.
uniform float near_gone = 7.0;
uniform float near_full = 19.0;
uniform float opacity_far = 420.0;

varying float age;
varying float seed;
varying vec3 tint;
varying float far;
varying float hot;

void vertex() {
	vec3 vel = MODEL_MATRIX[0].xyz;
	vec3 t = MODEL_MATRIX[1].xyz;
	vec3 k = MODEL_MATRIX[2].xyz;
	age = (now - t.x) / max(t.y, 0.001);
	seed = k.x;
	hot = k.y;
	tint = COLOR.rgb;
	float a = age * t.y;
	vec3 p = MODEL_MATRIX[3].xyz + vel * (1.0 - exp(-3.2 * a)) / 3.2 + vec3(0.0, 0.5 * a, 0.0);
	vec4 view = VIEW_MATRIX * vec4(p, 1.0);
	far = -view.z;
	float grow = mix(0.45, 1.0, smoothstep(0.0, 0.16, age)) + age * 0.7;
	float size = t.z * grow * smoothstep(near_gone, near_full, far);
	if (age < 0.0 || age > 1.0 || t.y <= 0.0 || far > opacity_far) {
		size = 0.0;
	}
	// Smeared along its own travel as seen on screen, so a trail reads as one mass.
	vec3 vv = mat3(VIEW_MATRIX) * vel;
	float pull = clamp(length(vv.xy) * 0.034, 0.0, 1.5) * (1.0 - hot * 0.4);
	vec2 dir = length(vv.xy) > 0.5 ? normalize(vv.xy) : vec2(1.0, 0.0);
	vec2 corner = dir * dot(VERTEX.xy, dir) * (1.0 + pull) + vec2(-dir.y, dir.x) * dot(VERTEX.xy, vec2(-dir.y, dir.x)) * (1.0 - pull * 0.2);
	UV2 = vec2(dot(VERTEX.xy, dir) * (1.0 + pull * 0.7), dot(VERTEX.xy, vec2(-dir.y, dir.x)));
	VERTEX = view.xyz + vec3(corner * size, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;       // upright: the light
	vec2 q = UV2 * 2.0;
	float lump = vnoise(q * 1.7 + seed * 40.0) * 0.62 + vnoise(q * 3.9 + seed * 17.0) * 0.38;
	float body = 1.0 - length(p) - (lump - 0.5) * 0.75;
	// Eaten from the inside out as it ages.
	float gone = mix(0.06, 0.95, age * age);
	float e = min(body - 0.08, lump + 0.28 - gone + (1.0 - age) * 0.35);
	if (e < 0.0) {
		discard;
	}
	float lit = -p.y * 0.55 + (lump - 0.5) * 0.9 + 0.12;
	vec3 c = tint * (lit > 0.0 ? 1.06 : 0.84);
	// A thin drawn edge up close, gone in the distance, as the ink lines do.
	float line = 0.035 * (1.0 - smoothstep(20.0, 110.0, far));
	c = mix(c, mix(tint * 0.55, ink, 0.35), step(e, line) * step(lit, 0.05) * (1.0 - hot));
	ALBEDO = c * (1.0 + hot * 1.3 * (1.0 - age));
}
