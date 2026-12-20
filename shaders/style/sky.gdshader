shader_type sky;
// Gradient sky with a sun, an optional star field, and a banded, ringed gas giant:
// the planet our moon orbits.
uniform vec3 top_color : source_color = vec3(0.2, 0.4, 0.8);
uniform vec3 horizon_color : source_color = vec3(0.9, 0.8, 0.65);
uniform vec3 bottom_color : source_color = vec3(0.3, 0.22, 0.16);
uniform float horizon_sharpness = 0.5;
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.85);
uniform float sun_size = 0.03;
uniform float sun_energy = 4.0;
uniform float stars = 0.0;
uniform vec3 planet_dir = vec3(0.12, 0.45, -0.88);
uniform float planet_size = 0.32;
uniform vec3 planet_a : source_color = vec3(0.85, 0.65, 0.45);
uniform vec3 planet_b : source_color = vec3(0.6, 0.35, 0.25);
uniform float planet_bands = 18.0;
uniform float planet_haze = 0.0;
uniform float planet_dark = 0.12;
uniform float planet_steps = 0.0;
uniform vec3 ring_color : source_color = vec3(0.9, 0.85, 0.75);
uniform float ring_alpha = 0.5;
uniform float energy = 1.0;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 col;
	if (h > 0.0) {
		col = mix(horizon_color, top_color, pow(clamp(h, 0.0, 1.0), horizon_sharpness));
	} else {
		col = mix(horizon_color, bottom_color, pow(clamp(-h, 0.0, 1.0), 0.4));
	}
	if (stars > 0.0 && h > 0.0) {
		vec3 c = floor(d * 380.0);
		float s = hash(c);
		col += vec3(step(0.9975, s)) * stars * (0.5 + 0.5 * hash(c + 3.1));
	}
	vec3 pd = normalize(planet_dir);
	vec3 t = normalize(cross(pd, vec3(0.0, 1.0, 0.0)));
	vec3 b = normalize(cross(t, pd));
	float ang = acos(clamp(dot(d, pd), -1.0, 1.0));
	vec2 uv = vec2(dot(d, t), dot(d, b)) / sin(planet_size);
	float r = length(uv);
	// ring: an ellipse tilted around the planet, hidden behind the disk's upper half
	vec2 ruv = vec2(uv.x * 0.92 + uv.y * 0.25, (uv.y - uv.x * 0.25) * 3.2);
	float rr = length(ruv);
	float ring = smoothstep(1.35, 1.4, rr) * (1.0 - smoothstep(2.05, 2.15, rr));
	ring *= 0.6 + 0.4 * sin(rr * 40.0);
	float front = step(0.0, -ruv.y) + step(1.0, r);
	if (dot(d, pd) > 0.0) {
		if (r < 1.0) {
			vec3 n = normalize(t * uv.x + b * uv.y - pd * sqrt(1.0 - r * r));
			float lam = clamp(dot(n, LIGHT0_DIRECTION) * 0.9 + 0.15, 0.0, 1.0);
			if (planet_steps > 0.0) {
				lam = floor(lam * planet_steps + 0.5) / planet_steps;
			}
			float lat = uv.y + sin(uv.x * 3.0 + uv.y * 7.0) * 0.04;
			float band = 0.5 + 0.5 * sin(lat * planet_bands + sin(lat * 5.0) * 2.0);
			vec3 pc = mix(planet_b, planet_a, band) * mix(planet_dark, 1.0, lam);
			pc = mix(pc, horizon_color, planet_haze);
			float edge = smoothstep(1.0, 0.985, r);
			col = mix(col, pc, edge);
		}
		col = mix(col, ring_color * (0.4 + 0.6 * clamp(dot(b, LIGHT0_DIRECTION) + 0.6, 0.0, 1.0)), ring * ring_alpha * clamp(front, 0.0, 1.0));
	}
	float sd = dot(d, LIGHT0_DIRECTION);
	col += sun_color * sun_energy * smoothstep(cos(sun_size), cos(sun_size * 0.8), sd);
	col += sun_color * 0.25 * pow(max(sd, 0.0), 24.0);
	COLOR = col * energy;
}
