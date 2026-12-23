// The drawing itself, shared by puff (solid) and puff_soft (see-through).
#include "res://shaders/fx/fx_common.gdshaderinc"

uniform vec3 ink : source_color = vec3(0.1, 0.1, 0.2);
// Puffs shrink away inside this distance from the camera: they must never hide the road.
uniform float clear_distance = 19.0;
uniform float opacity = 1.0;
uniform float edge = 1.0;
uniform float kick = 1.0;
// One number per kind of puff: skating dust, hot gas, soot, burst dust (landings and hits).
uniform vec4 amount_of = vec4(1.0);
uniform vec4 size_of = vec4(1.0);
uniform vec4 life_of = vec4(1.0);
uniform float rivals = 1.0;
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
	int kind = int(k.y + 0.5);
	bool dust = kind == 0 || kind == 3;
	float a = now - t.x;
	age = a / max(t.y * life_of[kind], 0.001);
	seed = k.x;
	hot = kind == 1 ? 1.0 : 0.0;
	vel *= dust ? kick : 1.0;
	tint = COLOR.rgb;
	vec3 p = MODEL_MATRIX[3].xyz + vel * (1.0 - exp(-3.2 * a)) / 3.2 + vec3(0.0, 0.5 * a, 0.0);
	vec4 view = VIEW_MATRIX * vec4(p, 1.0);
	far = -view.z;
	float grow = mix(0.45, 1.0, smoothstep(0.0, 0.16, age)) + age * 0.7;
	float clear = dust ? clear_distance : 19.0;
	float size = t.z * size_of[kind] * grow * smoothstep(clear * 0.37, clear, far);
	// COLOR.a is this puff's place in the queue, so turning an amount down thins out what is
	// already on screen. k.z marks a rival's dust.
	if (COLOR.a >= amount_of[kind] * (k.z > 0.5 ? rivals : 1.0)) {
		size = 0.0;
	}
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
	float line = 0.035 * edge * (1.0 - smoothstep(20.0, 110.0, far));
	c = mix(c, mix(tint * 0.55, ink, 0.35), step(e, line) * step(0.01, edge) * step(lit, 0.05) * (1.0 - hot));
	ALBEDO = c * (1.0 + hot * 1.3 * (1.0 - age));
#ifdef SEE_THROUGH
	ALPHA = opacity;
#endif
}
