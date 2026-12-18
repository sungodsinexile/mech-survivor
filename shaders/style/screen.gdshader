shader_type canvas_item;
// Post on the final (tone-mapped) image, under the HUD.
// mode 1 = PS2: 15-bit colour with ordered dithering, soft vignette.
// mode 2 = NEON: chromatic fringe at the edges, scanlines, vignette.
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform int mode = 1;
uniform float levels = 31.0;
uniform float vignette = 0.35;
uniform float pixel = 2.0;

float bayer4(vec2 p) {
	ivec2 i = ivec2(mod(p, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return float(m[i.y * 4 + i.x]) / 16.0;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 c;
	if (mode == 1) {
		vec2 px = floor(FRAGCOORD.xy / pixel);
		vec2 suv = (px + 0.5) * pixel * SCREEN_PIXEL_SIZE;
		c = texture(screen_tex, suv).rgb;
		c += (bayer4(px) - 0.5) / levels;
		c = floor(c * levels + 0.5) / levels;
	} else {
		vec2 dc = uv - 0.5;
		float k = dot(dc, dc) * 0.012;
		c.r = texture(screen_tex, uv + dc * k).r;
		c.g = texture(screen_tex, uv).g;
		c.b = texture(screen_tex, uv - dc * k).b;
		c *= 0.94 + 0.06 * sin(FRAGCOORD.y * 3.14159);
	}
	vec2 v = uv - 0.5;
	c *= 1.0 - dot(v, v) * vignette * 2.0;
	COLOR = vec4(c, 1.0);
}
