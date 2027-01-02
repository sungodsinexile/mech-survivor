shader_type spatial;
// Exhaust as a drawn flame: three flat tones, torn at the tail, hollow so that from behind you
// look into the hot end. The mesh is a unit tube along +Z; everything else happens here.
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/fx/fx_common.gdshaderinc"

uniform float length_scale = 1.0;
uniform float width_scale = 1.0;
uniform float glow = 1.0;
instance uniform vec4 tint : source_color = vec4(0.4, 1.0, 0.95, 1.0);
instance uniform float reach = 1.0;      // length in metres
instance uniform float fat = 0.3;        // radius at the nozzle
instance uniform float drive = 0.0;      // 0 cruising, 1 full boost: brings out the shock rings
instance uniform float square = 0.0;     // 0 round nozzle, 1 box nozzle
instance uniform float seed = 0.0;
instance uniform vec2 bend = vec2(0.0);  // sideways drag on the tail, metres

varying float along;
varying float around;

void vertex() {
	along = UV.y;
	around = UV.x;
	float a = UV.x * 6.28318;
	vec2 dir = vec2(cos(a), sin(a));
	vec2 box = dir / max(max(abs(dir.x) * 0.82, abs(dir.y)), 0.001);
	dir = mix(dir, box, square);
	// Bulges just past the nozzle, then tapers. On boost it pinches at every shock ring.
	float r = mix(1.0, 1.22, smoothstep(0.0, 0.14, along)) * pow(1.0 - along, mix(0.62, 0.9, drive)) + 0.02;
	r *= 1.0 - drive * 0.24 * (0.5 - 0.5 * cos(along * 6.28318 * 4.0)) * (1.0 - along);
	r *= 1.0 + 0.2 * (vnoise(vec2(around * 6.0 + seed * 9.0, along * 5.0 - now * 22.0)) - 0.5) * (0.4 + along);
	float flick = 0.9 + 0.2 * vnoise(vec2(now * 26.0, seed * 31.0));
	VERTEX = vec3(dir * r * fat * width_scale * UV2.x, along * reach * length_scale * flick);      // UV2.x is 0 at the middle of the hot disc
	VERTEX.xy += bend * along * along;
}

void fragment() {
	float t = now * (7.0 + 7.0 * drive);
	// wraps: the noise is sampled on a circle so there is no seam
	float a = around * 6.28318;
	float n = vnoise(vec2(cos(a), sin(a)) * 1.6 + vec2(seed * 20.0, along * 3.2 - t)) * 0.6
		+ vnoise(vec2(cos(a), sin(a)) * 3.4 + vec2(along * 6.5 - t * 1.7, seed * 7.0)) * 0.4;
	if (n < smoothstep(0.22, 1.0, along) * 0.92) {
		discard;
	}
	float ring = drive * smoothstep(0.62, 0.95, 0.5 + 0.5 * cos(along * 6.28318 * 4.0)) * (1.0 - along * 0.9);
	float heat = 0.86 - along * mix(1.5, 1.15, drive) + (n - 0.5) * 0.4 - drive * 0.16 + ring * 0.62;
	vec3 deep = tint.rgb * tint.rgb * 0.75;
	vec3 c = heat > 0.62 ? mix(tint.rgb, vec3(1.0), 0.82) * 1.9 : (heat > 0.2 ? tint.rgb * 1.25 : deep);
	ALBEDO = c * glow;
}
