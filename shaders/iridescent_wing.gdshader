shader_type spatial;
// Insect-wing blades: thin-film iridescence (hue shifts with viewing angle), dark
// veins, a darker frame along the edges, brighter toward the tip. UV.x runs root to
// tip, UV.y across (0..1).
render_mode cull_disabled;

uniform vec3 root_color : source_color = vec3(0.12, 0.14, 0.32);
uniform vec3 film_a : source_color = vec3(0.2, 0.75, 0.8);
uniform vec3 film_b : source_color = vec3(0.5, 0.36, 0.9);
uniform vec3 film_c : source_color = vec3(0.75, 0.88, 1.0);
uniform vec3 vein_color : source_color = vec3(0.03, 0.035, 0.06);
uniform float glow = 0.45;
uniform float flash = 0.0;

void fragment() {
	float along = UV.x;
	float across = UV.y;
	float facing = abs(dot(NORMAL, VIEW));
	float fres = 1.0 - facing;
	// thin film: phase from angle + position along the blade
	float ph = fract(fres * 1.6 + along * 0.7);
	vec3 film = ph < 0.33 ? mix(film_a, film_b, ph / 0.33)
		: (ph < 0.66 ? mix(film_b, film_c, (ph - 0.33) / 0.33) : mix(film_c, film_a, (ph - 0.66) / 0.34));
	vec3 c = mix(root_color, film, smoothstep(0.0, 0.35, along));
	// veins: the spine, two long veins, and cross veins
	float spine = 1.0 - smoothstep(0.0, 0.025, abs(across - 0.5));
	float lv = 1.0 - smoothstep(0.0, 0.018, min(abs(across - 0.25), abs(across - 0.75)));
	// sparse, slanted cross veins (cells get longer toward the tip, like a real wing)
	float cvp = fract(pow(along, 0.8) * 5.0 + across * 0.6 + sin(across * 9.0) * 0.08);
	float cv = smoothstep(0.475, 0.495, abs(cvp - 0.5)) * step(0.12, along);
	float frame = smoothstep(0.42, 0.5, abs(across - 0.5));
	float vein = clamp(spine + lv * 0.8 + cv * 0.5 + frame, 0.0, 1.0);
	c = mix(c, vein_color, vein * 0.85);
	ALBEDO = c * 0.6;
	METALLIC = 0.4;
	ROUGHNESS = 0.18;
	SPECULAR = 0.8;
	EMISSION = c * glow * (0.5 + along) * (1.0 - vein * 0.8) + film * fres * 0.5 + vec3(flash);
}
