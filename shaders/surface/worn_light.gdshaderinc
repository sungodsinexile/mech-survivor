void light() {
	float flat_facing = dot(smooth_n, LIGHT);
	float bump = dot(NORMAL, LIGHT) - flat_facing;
	float edge = 0.55 * smoothstep(0.03, 0.16, bump) - 0.62 * smoothstep(0.03, 0.18, -bump);
	vec3 radiance = LIGHT_COLOR * (ATTENUATION / PI);
	DIFFUSE_LIGHT += radiance * bands(flat_facing) * max(0.0, 1.0 + relief * edge);
	float h = dot(NORMAL, normalize(LIGHT + VIEW));
	SPECULAR_LIGHT += radiance * glint * shine * smoothstep(0.90, 0.97, h) * step(0.0, flat_facing);
}
