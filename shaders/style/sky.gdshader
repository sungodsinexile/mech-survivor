shader_type sky;
// Gradient sky with a sun, optional stars, and flat-toned drawn clouds. Earth's sky: see
// docs/WORLD.md.
uniform vec3 top_color : source_color = vec3(0.2, 0.4, 0.8);
uniform vec3 horizon_color : source_color = vec3(0.9, 0.8, 0.65);
uniform vec3 bottom_color : source_color = vec3(0.3, 0.22, 0.16);
uniform float horizon_sharpness = 0.5;
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.85);
uniform float sun_size = 0.03;
uniform float sun_energy = 4.0;
uniform float stars = 0.0;
uniform vec3 cloud_color : source_color = vec3(1.0, 0.97, 0.92);
uniform vec3 cloud_shade : source_color = vec3(0.75, 0.72, 0.78);
uniform float cloud_amount = 0.0;    // 0 clear, 1 overcast
uniform float cloud_stretch = 2.5;   // above 1 draws them out along the wind
uniform float cloud_soft = 0.02;     // edge width: small reads as ink wash, large as smoke
uniform float energy = 1.0;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(vec3(i, 1.0));
	float b = hash(vec3(i + vec2(1.0, 0.0), 1.0));
	float c = hash(vec3(i + vec2(0.0, 1.0), 1.0));
	float d = hash(vec3(i + vec2(1.0, 1.0), 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float cloud_field(vec2 p) {
	return noise(p) * 0.55 + noise(p * 2.3 + 7.1) * 0.28 + noise(p * 5.1 + 3.7) * 0.17;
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
	if (cloud_amount > 0.0 && h > 0.0) {
		// A flat sheet overhead, so clouds bunch toward the horizon as real ones do.
		vec2 p = d.xz / (h + 0.14);
		p = vec2(p.x + p.y * 0.35, (p.y - p.x * 0.35) * cloud_stretch) * 0.9;
		float n = cloud_field(p);
		float cut = mix(0.78, 0.3, cloud_amount);
		float body = smoothstep(cut, cut + cloud_soft, n);
		float lit = smoothstep(cut + 0.07, cut + 0.07 + cloud_soft, cloud_field(p + vec2(0.12, 0.2)));
		col = mix(col, mix(cloud_color, cloud_shade, lit), body * smoothstep(0.02, 0.16, h));
	}
	float sd = dot(d, LIGHT0_DIRECTION);
	col += sun_color * sun_energy * smoothstep(cos(sun_size), cos(sun_size * 0.8), sd);
	col += sun_color * 0.25 * pow(max(sd, 0.0), 24.0);
	COLOR = col * energy;
}
