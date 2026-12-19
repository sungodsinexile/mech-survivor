shader_type spatial;
// The Cutter's hull: a tunnel-boring shield with a squid's skin. Chromatophore
// spots (dark pigment cells, gold and teal iridophores) laid out on the hull's
// own surface, and waves of light that run along it. The waves are how the
// machine talks: calm = slow green ripples running aft; warning = fast red
// waves running toward the part that's about to act; eye open = white pulses.
render_mode vertex_lighting, specular_disabled;

uniform vec3 base_color : source_color = vec3(0.42, 0.36, 0.3);
uniform vec3 spot_dark : source_color = vec3(0.08, 0.05, 0.05);
uniform vec3 irid_a : source_color = vec3(0.95, 0.75, 0.3);
uniform vec3 irid_b : source_color = vec3(0.35, 0.95, 0.8);
uniform vec3 tell_color : source_color = vec3(0.4, 1.0, 0.7);
uniform float tell_amount = 0.25;
uniform float wave_speed = 6.0;      // m/s along the body; negative runs forward
uniform float wave_len = 18.0;
uniform float body_z = 0.0;          // this segment's place along the body (m)
uniform float spot_scale = 1.0;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;

varying vec3 lpos;
varying vec3 lnrm;
varying vec3 wnrm;

void vertex() {
	lpos = VERTEX;
	lnrm = NORMAL;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

void fragment() {
	// surface coordinates: around the hull (arc length) and along it
	float ang = atan(lpos.y, lpos.x);
	float r = length(lpos.xy);
	vec2 uv = vec2(ang * max(r, 1.0), lpos.z) / spot_scale;
	vec2 cell = floor(uv);
	vec2 f = fract(uv);
	float best = 9.0;
	vec2 bid = vec2(0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 o = vec2(float(i), float(j));
			vec2 h = hash2(cell + o);
			float d = length(o + h * 0.8 + 0.1 - f);
			if (d < best) { best = d; bid = cell + o; }
		}
	}
	vec2 hid = hash2(bid + 7.0);
	float size = mix(0.06, 0.26, hid.x * hid.x);
	float spot = 1.0 - smoothstep(size - 0.05, size, best);
	vec3 c = base_color * (0.85 + 0.25 * texture(grain, uv * 0.05).r);
	// dark pigment spots, some iridescent ones (they catch light by angle)
	float iri = step(0.82, hid.y);
	float facing = abs(dot(wnrm, normalize(vec3(0.3, 0.8, 0.5))));
	vec3 ic = mix(irid_a, irid_b, facing);
	c = mix(c, iri > 0.5 ? ic * 0.9 : spot_dark, spot);
	// the waves
	float z = lpos.z + body_z;
	float w = 0.5 + 0.5 * sin((z / wave_len + TIME * wave_speed / wave_len) * 6.2832 + hid.x * 1.5);
	w = pow(w, 3.0);
	float glow = spot * w * tell_amount;
	ALBEDO = c;
	EMISSION = tell_color * glow * 3.0 + ic * spot * iri * 0.15;
}
