shader_type spatial;
// Hard-surface mech plating with no UVs or textures. Everything comes from the mesh:
//   COLOR.r  edge wear: 1 on chamfer faces (HardSurfaceModel bevels every plate)
//   COLOR.g  cavity: 1 on the inner frame, which sits in shadow under the armour
//   COLOR.b  decal stripe band (0 = none)
// Object-space triplanar so the detail sticks to each part while it animates.
render_mode cull_back;

uniform vec3 albedo : source_color = vec3(0.05, 0.055, 0.065);
uniform vec3 wear_color : source_color = vec3(0.52, 0.54, 0.6);
uniform vec3 stripe_color : source_color = vec3(0.85, 0.7, 0.3);
uniform float metal = 0.6;
uniform float rough = 0.38;
uniform float panel = 0.42;          // panel line spacing, metres (object space)
uniform float seam_dark = 0.55;
uniform float wear = 1.0;
uniform float grime = 1.0;
uniform vec3 rim_color : source_color = vec3(0.45, 0.6, 0.8);
uniform float rim = 0.5;
uniform float self_light = 0.12;     // keeps black armour readable in haze ambient
uniform float flash = 0.0;           // hit flash

varying vec3 opos;
varying vec3 onrm;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	opos = VERTEX;
	onrm = NORMAL;
}

void fragment() {
	vec3 an = abs(onrm);
	vec2 uv = an.x > an.y && an.x > an.z ? opos.zy : (an.y > an.z ? opos.xz : opos.xy);
	float edge = COLOR.r;
	float cav = COLOR.g;

	// panels: offset rows so seams don't make a plain grid, a tint per panel
	vec2 g = uv / panel;
	g.x += step(1.0, mod(floor(g.y), 2.0)) * 0.5;
	vec2 cell = floor(g);
	vec2 f = abs(fract(g) - 0.5);
	float seam = smoothstep(0.47, 0.49, max(f.x, f.y)) * (1.0 - edge);
	float ptint = hash(vec3(cell, 3.1));

	vec3 c = albedo * (0.82 + 0.36 * ptint);
	float r = rough * (0.85 + 0.3 * hash(vec3(cell, 7.7)));

	// fine wear noise and scratches
	float n1 = vnoise(opos * 22.0);
	float n2 = vnoise(opos * 5.0);
	float scratch = smoothstep(0.82, 0.9, vnoise(vec3(uv.x * 60.0, uv.y * 4.0, 1.0)));

	// worn edges: chamfers show bare metal, broken up by noise
	float w = clamp(edge * smoothstep(0.25, 0.6, n1 * 0.6 + n2 * 0.6) + scratch * 0.35, 0.0, 1.0) * wear;
	c = mix(c, wear_color, w);
	r = mix(r, 0.22, w);

	// stripe decal band (hazard chevrons)
	if (COLOR.b > 0.5) {
		float ch = step(0.5, fract((uv.x + uv.y) * 6.0));
		c = mix(c, stripe_color, ch * (1.0 - w * 0.6));
	}

	// seams and grime: darker, rougher in the cracks and on the frame
	c *= 1.0 - seam * seam_dark;
	c *= mix(1.0, 0.55 + 0.25 * n2, cav * grime);
	r = mix(r, 0.7, max(seam, cav * 0.6));
	// undersides a touch darker
	c *= mix(1.0, 0.75, smoothstep(0.3, 0.9, -onrm.y) * grime);

	ALBEDO = c;
	METALLIC = mix(metal, 0.2, cav * 0.5);
	ROUGHNESS = r;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = rim_color * fres * rim * (1.0 - cav * 0.7) + c * self_light + vec3(flash);
}
