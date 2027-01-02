shader_type sky;

uniform vec3 sky_top_color : source_color = vec3(0.15, 0.25, 0.55);
uniform vec3 sky_horizon_color : source_color = vec3(0.95, 0.45, 0.25);
uniform vec3 sun_color : source_color = vec3(1.0, 0.9, 0.6);
uniform vec3 sun_halo_color : source_color = vec3(1.0, 0.5, 0.15);

uniform float sun_radius : hint_range(0.01, 0.3) = 0.06;
uniform float sun_edge_sharpness : hint_range(0.0001, 0.05) = 0.002; // Keep low for stylized crisp edge
uniform float halo_size : hint_range(0.05, 1.5) = 0.45;
uniform float sun_hdr_boost : hint_range(1.0, 15.0) = 4.0;

void sky() {
	// Vertical sky gradient
	float y_grad = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 sky = mix(sky_horizon_color, sky_top_color, pow(y_grad, 0.45));

	// Distance from current sky pixel to the DirectionalLight3D
	float dist = distance(EYEDIR, LIGHT0_DIRECTION);

	// 1. Crisp stylized sun disc
	float disc = 1.0 - smoothstep(sun_radius, sun_radius + sun_edge_sharpness, dist);

	// 2. Soft stylized halo around the sun
	float halo = pow(clamp(1.0 - (dist / halo_size), 0.0, 1.0), 3.0);

	// Combine sky, halo, and HDR core
	vec3 final_sun = (sun_halo_color * halo * 1.5) + (sun_color * disc * sun_hdr_boost);
	COLOR = sky + final_sun;
	}