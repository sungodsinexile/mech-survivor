shader_type spatial;
// Wall ribs and edge markers beside the road (scripts/course/speed_refs.gd). COLOR.r: 0 body, 1 reflector.
render_mode vertex_lighting, specular_disabled;

uniform vec3 body : source_color = vec3(0.3, 0.31, 0.34);
uniform vec3 cap : source_color = vec3(1.0, 0.75, 0.3);

void fragment() {
	float lit = step(0.5, COLOR.r);
	ALBEDO = mix(body, cap, lit);
	EMISSION = cap * lit * 0.35;
}
