shader_type canvas_item;
// One drawn frame of impact: the picture in two inks, with lines bursting from the hit.
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform vec2 middle = vec2(0.5);
uniform float amount = 0.0;      // 0 the normal picture, 1 all ink
uniform float flip = 0.0;        // 1 swaps paper and ink
uniform float burst = 0.0;       // how far in the lines reach
uniform vec4 paper : source_color = vec4(1.0, 0.93, 0.78, 1.0);
uniform vec4 ink : source_color = vec4(0.07, 0.02, 0.1, 1.0);

void fragment() {
	vec3 was = textureLod(screen, SCREEN_UV, 0.0).rgb;
	float light = dot(was, vec3(0.3, 0.55, 0.15));
	// Split at this picture's own brightness, so day and dusk both give half paper, half ink.
	float mid = 0.0;
	for (int i = 0; i < 9; i++) {
		mid += dot(textureLod(screen, vec2(0.2 + 0.3 * float(i % 3), 0.2 + 0.3 * float(i / 3)), 7.0).rgb, vec3(0.3, 0.55, 0.15)) / 9.0;
	}
	float lit = smoothstep(mid * 1.02, mid * 1.14, light);
	vec2 d = (UV - middle) * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	float a = atan(d.y, d.x) * 46.0;
	float jag = fract(sin(floor(a) * 91.7) * 4137.3);
	float ray = step(0.62, jag) * step(mix(1.3, 0.2, burst) * (0.7 + 0.6 * fract(jag * 17.0)), length(d));
	lit = mix(lit, 1.0 - lit, flip);
	lit = mix(lit, 1.0, ray);
	COLOR = vec4(mix(was, mix(ink.rgb, paper.rgb, lit), amount), 1.0);
}
