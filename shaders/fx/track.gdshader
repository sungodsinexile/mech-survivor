shader_type spatial;
// Marks the skates leave on the ground. Broken, scuffed lines that wear away.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;
#include "res://shaders/fx/fx_common.gdshaderinc"
uniform float opacity = 0.5;
uniform float width = 1.0;
uniform float life = 1.0;
varying float age;
varying float strength;
varying vec3 tint;
varying vec2 at;

void vertex() {
	// birth is kept modulo 64 s: that is all the precision a slow fade needs
	age = mod(now - INSTANCE_CUSTOM.x + 64.0, 64.0) / max(INSTANCE_CUSTOM.y * life, 0.001);
	strength = INSTANCE_CUSTOM.z;
	tint = COLOR.rgb;
	if (age > 1.0 || INSTANCE_CUSTOM.y <= 0.0 || opacity <= 0.0) {
		VERTEX = vec3(0.0);
	}
	VERTEX.x *= width;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	at = w.xz;
}

void fragment() {
	float across = abs(UV.x * 2.0 - 1.0);
	float n = vnoise(at * 1.1) * 0.6 + vnoise(at * 3.7) * 0.4;
	float keep = n + strength * 0.55 - age * 1.1 - across * across * 0.35;
	ALBEDO = tint;
	ALPHA = step(0.42, keep) * opacity;
}
