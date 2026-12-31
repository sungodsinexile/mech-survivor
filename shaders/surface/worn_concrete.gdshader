// Old poured concrete, and rough ground with the joints turned off. Needs no UVs: it is laid out
// in world metres, so put it on scenery that stays still. Guide: docs/ROAD_SURFACES.md.
shader_type spatial;
render_mode specular_disabled;
#include "worn.gdshaderinc"

/** 0 is freshly poured, 1 is ruined. Drives cracks, chips and dirt together. */
uniform float age : hint_range(0.0, 1.0) = 0.7;
uniform vec3 paint : source_color = vec3(0.671, 0.635, 0.635);
/** What shows where the surface has broken away. */
uniform vec3 core : source_color = vec3(0.50, 0.44, 0.42);
uniform vec3 dirt : source_color = vec3(0.30, 0.23, 0.24);
uniform vec3 runoff : source_color = vec3(0.30, 0.34, 0.27);
/** Streaks down walls, tide marks on floors. */
uniform float staining : hint_range(0.0, 1.0) = 0.5;
/** Loose sand and gravel lying on top. */
uniform float grit : hint_range(0.0, 1.0) = 0.25;

group_uniforms Slabs;
uniform float joints : hint_range(0.0, 1.0) = 1.0;
/** Size of one pour on the ground, and along and up a wall (m). */
uniform vec2 slab_m = vec2(14.0, 18.0);
uniform vec2 lift_m = vec2(20.0, 9.0);
uniform float joint_width : hint_range(0.02, 1.0) = 0.16;
/** How much neighbouring pours differ in tone. */
uniform float patchwork : hint_range(0.0, 0.4) = 0.13;
/** Turns the slabs to follow the road. */
uniform float turn_deg : hint_range(-90.0, 90.0) = 0.0;

group_uniforms Damage;
/** Metres covered by one copy of the damage texture. Larger means bigger cracks. */
uniform float crack_m : hint_range(4.0, 80.0) = 22.0;
/** Walls take less than the ground does. */
uniform float wall_damage : hint_range(0.0, 1.0) = 0.6;
uniform float pitting : hint_range(0.0, 1.0) = 0.5;
/** Breaks the pattern into patches, each turned and shifted at random, so wide ground and big rocks don't repeat like wallpaper. Costs more texture reads. */
uniform bool break_repeats = false;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

// Both damage textures from randomly turned patches on a triangle grid. A pixel lies between three
// patches. Most are nearly all one patch, and the ones that hardly count are never read.
void scattered(vec2 uv, vec2 gx, vec2 gy, float seed, out vec4 masks, out vec4 slopes) {
	vec2 grid = uv * 1.7;
	grid = vec2(grid.x - grid.y * 0.57735, grid.y * 1.15470);
	vec2 base = floor(grid);
	vec2 f = grid - base;
	float upper = step(1.0, f.x + f.y);
	float side = 2.0 * upper - 1.0;
	vec3 weight = vec3((f.x + f.y - 1.0) * side, upper - f.y * side, upper - f.x * side);
	vec2 corner[3] = {base + upper, base + vec2(upper, 1.0 - upper), base + vec2(1.0 - upper, upper)};
	weight = pow(max(weight, vec3(0.0)), vec3(7.0));
	weight /= weight.x + weight.y + weight.z;
	masks = vec4(0.0);
	slopes = vec4(0.0);
	float total = 0.0;
	for (int i = 0; i < 3; i++) {
		if (weight[i] < 0.03) { continue; }
		vec2 id = corner[i] + seed;
		float turn = hash21(id) * TAU;
		mat2 spin = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
		vec2 at = spin * uv + vec2(hash21(id + 19.0), hash21(id + 47.0));
		// Some patches are barely cracked, so the most recognizable cracks don't keep turning up.
		vec4 strength = vec4(smoothstep(0.15, 0.75, hash21(id + 83.0)), 1.0, 1.0, 1.0);
		masks += weight[i] * strength * textureGrad(wear_masks, at, spin * gx, spin * gy);
		vec4 bump = (textureGrad(wear_slopes, at, spin * gx, spin * gy) * 2.0 - 1.0) * strength.rrba;
		// Turned back, or the light would come from a different side in every patch.
		slopes += weight[i] * vec4(bump.rg * spin, bump.ba * spin);
		total += weight[i];
	}
	masks /= total;
	slopes /= total;
}

void fragment() {
	vec3 n = normalize(world_normal) * (FRONT_FACING ? 1.0 : -1.0);
	smooth_n = NORMAL;

	// Pick the flattest of three projections. u and v are metres along two world directions.
	float c = cos(radians(turn_deg));
	float s = sin(radians(turn_deg));
	vec3 ax = vec3(c, 0.0, s);
	vec3 az = vec3(-s, 0.0, c);
	vec3 a = vec3(abs(dot(n, ax)), abs(n.y), abs(dot(n, az)));
	bool ground = a.y >= max(a.x, a.z) * 0.8;
	vec3 du = ground ? ax : (a.x > a.z ? az : ax);
	vec3 dv = ground ? az : vec3(0.0, 1.0, 0.0);
	vec2 at = vec2(dot(world_pos, du), dot(world_pos, dv));
	// Pixel size from the position, not from `at`: that jumps where the projection changes.
	vec3 wx = dFdx(world_pos);
	vec3 wy = dFdy(world_pos);
	vec2 gx = vec2(dot(wx, du), dot(wx, dv));
	vec2 gy = vec2(dot(wy, du), dot(wy, dv));
	vec2 px = abs(gx) + abs(gy);

	float away = length(VERTEX);
	float fine = 1.0 - smoothstep(fade_m * 0.3, fade_m, away);

	// Two copies of the damage, the second larger and turned, so the tile doesn't show.
	vec2 uv = at / crack_m;
	mat2 turn = mat2(vec2(0.342, 0.177), vec2(-0.177, 0.342));
	vec4 big;
	vec4 mask;
	vec4 bump;
	vec4 big_bump;
	if (break_repeats) {
		scattered(uv, gx / crack_m, gy / crack_m, 0.0, mask, bump);
		scattered(uv * 0.385, gx * 0.385 / crack_m, gy * 0.385 / crack_m, 113.0, big, big_bump);
	} else {
		big = textureGrad(wear_masks, turn * uv, turn * gx / crack_m, turn * gy / crack_m);
		mask = textureGrad(wear_masks, uv, gx / crack_m, gy / crack_m);
		bump = textureGrad(wear_slopes, uv, gx / crack_m, gy / crack_m) * 2.0 - 1.0;
		big_bump = textureGrad(wear_slopes, turn * uv, turn * gx / crack_m, turn * gy / crack_m) * 2.0 - 1.0;
	}

	// Slabs. Joints wander a little, because the edges have crumbled.
	vec2 size = ground ? slab_m : lift_m;
	float ragged = (mask.g - 0.5) * 0.14 * age * fine;
	vec2 d = vec2(to_line(at.x, size.x), to_line(at.y, size.y)) + ragged;
	vec2 cell = floor(at / size + 0.5);
	vec2 slab = floor(at / size);
	float tone = (hash21(slab + (ground ? 0.0 : 71.0)) - 0.5) * 2.0;
	float half_w = joint_width * 0.5 * (0.7 + 0.6 * hash21(cell));
	vec2 gap = vec2(line_cover(d.x, half_w, px.x), line_cover(d.y, half_w, px.y));
	float joint = max(gap.x, gap.y) * joints * (1.0 - 0.55 * smoothstep(80.0, 400.0, away));

	// The one damage mask. Everything below reads it, so cracks, chips and dirt keep together.
	float near_joint = exp(-min(abs(d.x), abs(d.y)) / 0.9) * joints;
	float corner = exp(-length(d) / 2.6) * joints;
	float hurt = clamp(age * (0.45 + 0.9 * near_joint + 0.8 * corner + 0.9 * (big.b - 0.45)), 0.0, 1.0);

	if (!ground) { hurt *= wall_damage; }

	// The big copy is sharpened, or its cracks look melted.
	float big_crack = smoothstep(0.45, 0.8, big.r) * smoothstep(0.1, 0.45, hurt);
	float crack = max(smoothstep(0.15, 0.6, mask.r * smoothstep(0.25, 0.6, hurt)), big_crack);
	float line = 1.05 - 0.55 * hurt;
	float chip = smoothstep(line, line + 0.05, mask.g + 0.25 * near_joint * age);
	float rim = chip * (1.0 - smoothstep(line + 0.05, line + 0.13, mask.g + 0.25 * near_joint * age));

	vec3 coat = paint * (1.0 + patchwork * tone * joints);
	// Broad discoloration, in two steps so it still reads as painted.
	float cloud = big.b + 0.22 * (mask.b - 0.5);
	coat *= 1.0 - 0.10 * smoothstep(0.52, 0.58, cloud) - 0.07 * smoothstep(0.72, 0.76, cloud);
	if (staining > 0.0) {
		vec2 k = ground ? vec2(0.045, 0.012) : vec2(0.11, 0.012);
		float streak;
		if (break_repeats && (ground || joints <= 0.0)) {
			streak = big.b; // bare ground and rock get stains, as streaks would line up in rows
		} else {
			vec2 shift = break_repeats ? vec2(hash21(slab + 23.0), hash21(slab + 59.0)) : vec2(0.0);
			streak = textureGrad(wear_masks, at * k + shift, gx * k, gy * k).b;
		}
		// Water runs from the joint above. Without joints there is nothing for it to run from.
		float from_joint = ground ? 0.5 : mix(0.5, 1.0 - fract(at.y / size.y), joints);
		float wet = smoothstep(0.60, 0.68, streak * 0.75 + 0.35 * (1.0 - from_joint));
		coat = mix(coat, coat * runoff * 2.1, wet * staining * 0.6);
	}
	coat = mix(coat, core * (0.92 + 0.16 * mask.g), chip * 0.85);
	float grime = clamp(0.75 * near_joint * (ground ? 1.0 : 0.6) * smoothstep(0.35, 0.65, mask.b + 0.3 * near_joint) + 0.5 * corner, 0.0, 1.0);
	coat = mix(coat, coat * dirt * 2.2, grime * age * 0.7);
	coat = mix(coat, dirt * 0.45, clamp(crack * 0.9, 0.0, 1.0));
	coat = mix(coat, dirt * 0.38, joint * 0.92);
	// Loose grit gathers in the low, broken places and never on walls.
	float sand = 0.0;
	if (grit > 0.0 && ground) {
		sand = smoothstep(0.98 - 0.55 * grit, 1.02 - 0.45 * grit, 0.62 * mask.b + 0.30 * near_joint + 0.22 * mask.g);
		coat = mix(coat, mix(core, vec3(0.80, 0.70, 0.60), 0.45) * (0.88 + 0.24 * mask.g), sand * 0.75);
	}

	// Bumps, as a slope along u and v.
	// Small marks blur together at racing speed. Slabs and shade stay.
	float calm = road_rush * calm_at_speed * (ground ? 0.65 : 0.3);
	coat = mix(coat, paint * (1.0 + 0.6 * patchwork * tone * joints) * 0.93, calm);
	fine *= 1.0 - calm;
	vec2 slope = vec2(0.0);
	slope += bump.rg * smoothstep(0.25, 0.6, hurt) * 1.3 * fine;
	slope += big_bump.rg * smoothstep(0.35, 0.6, big.r) * smoothstep(0.1, 0.45, hurt) * 1.2;
	slope += bump.ba * (0.55 * pitting + 0.7 * chip + 0.5 * sand) * fine;
	slope += vec2(groove(d.x, half_w, 0.14, px.x), groove(d.y, half_w, 0.14, px.y)) * 0.9 * joints;
	// Pours are never quite level with each other.
	slope += (vec2(hash21(slab + 3.1), hash21(slab + 8.7)) - 0.5) * 0.05 * joints;
	vec3 lumpy = normalize(n - (du * slope.x + dv * slope.y) * 0.8);
	NORMAL = normalize((VIEW_MATRIX * vec4(lumpy, 0.0)).xyz);

	float hollow = clamp(joint * 0.75 + crack * 0.55 + chip * 0.18 - rim * 0.1, 0.0, 1.0) * (1.0 - calm);
	shine = 0.0;
	ALBEDO = coat;
	AO = ambient_fill * (1.0 - hollow);
	ROUGHNESS = 1.0;
	// The colored floor of the shadows carries the detail too, or shade would erase it.
	float lum = dot(coat, vec3(0.3, 0.6, 0.1)) / max(dot(paint, vec3(0.3, 0.6, 0.1)), 0.01);
	float sky = dot(lumpy - n, vec3(0.3, 0.6, 0.45));
	EMISSION = shadow * clamp(0.25 + 0.75 * lum + sky * 0.9 * relief, 0.25, 1.5) * (1.0 - 0.7 * hollow);
}

#include "worn_light.gdshaderinc"
