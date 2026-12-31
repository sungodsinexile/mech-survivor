// The temporary track: ceramic plates laid by drones over a machine spine, then raced on.
// Drawn in road metres, so it needs a Track Lab road (UV = metres right of centre and along,
// UV2 = half the road's width and metres to where the road stops). Guide: docs/ROAD_SURFACES.md.
// The sides and underside use it too. There UV.x runs from the top edge down and inwards, and
// UV2 = minus where the flat bottom starts, and the height of the upright side.
shader_type spatial;
render_mode specular_disabled;
#include "worn.gdshaderinc"

/** 0 is just laid, 1 has had a whole season of racing on it. */
uniform float age : hint_range(0.0, 1.0) = 0.5;
uniform vec3 plate : source_color = vec3(0.71, 0.74, 0.68);
uniform vec3 grip : source_color = vec3(0.43, 0.48, 0.45);
uniform vec3 frame : source_color = vec3(0.35, 0.43, 0.40);
uniform vec3 metal : source_color = vec3(0.60, 0.59, 0.57);
uniform vec3 under : source_color = vec3(0.085, 0.08, 0.10);
uniform vec3 mark : source_color = vec3(0.80, 0.55, 0.18);
/** Dust and rubber from the ground around it. */
uniform vec3 dust : source_color = vec3(0.50, 0.42, 0.38);

/** Light bounced up onto the sides and underside, which the sun never reaches. */
uniform float underside_light : hint_range(0.0, 1.0) = 0.4;

group_uniforms Layout;
/** Across and along, in metres. */
uniform vec2 plate_m = vec2(6.0, 9.0);
uniform float corner_cut : hint_range(0.0, 2.5) = 1.1;
uniform float seam : hint_range(0.02, 0.5) = 0.13;
/** Half the width of the open channel down the middle. Zero removes it. */
uniform float spine_half : hint_range(0.0, 4.0) = 1.0;
/** The solid frame along both edges. */
uniform float frame_m : hint_range(0.0, 8.0) = 3.2;
/** Metres between the full-width couplings. Under 37 m they flicker at 400 km/h. */
uniform float coupling_m : hint_range(20.0, 200.0) = 45.0;
uniform float spine_depth : hint_range(0.0, 1.0) = 0.45;

group_uniforms Damage;
uniform float crack_m : hint_range(4.0, 80.0) = 14.0;
uniform float scratches : hint_range(0.0, 1.0) = 0.7;
uniform float chips : hint_range(0.0, 1.0) = 0.6;
/** How many plates were swapped for ones that don't match. */
uniform float replaced : hint_range(0.0, 0.5) = 0.14;

// Color picked in Track Lab for this stretch. No alpha means none was picked.
instance uniform vec4 road_paint : source_color = vec4(0.0);

varying float half_road;
varying float to_end;

void vertex() {
	half_road = UV2.x;
	to_end = UV2.y;
}

// Distance to the edge of a rectangle with its corners cut off. Negative inside.
float cut_plate(vec2 p, vec2 half_size, float cut) {
	p = abs(p);
	return max(max(p.x - half_size.x, p.y - half_size.y), (p.x + p.y - half_size.x - half_size.y + cut) * 0.7071);
}

// Which way that edge faces.
vec2 cut_dir(vec2 p, vec2 half_size, float cut) {
	vec2 a = abs(p) - half_size;
	float k = (a.x + a.y + cut) * 0.7071;
	vec2 way = k > max(a.x, a.y) ? vec2(0.7071) : (a.x > a.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0));
	return way * sign(p);
}

// Distance from the middle of the nearest hexagon, 0 to 1 at its edge.
float hexes(vec2 p, float size) {
	p /= size;
	vec2 r = vec2(1.0, 1.7320508);
	vec2 a = mod(p, r) - r * 0.5;
	vec2 b = mod(p - r * 0.5, r) - r * 0.5;
	vec2 g = abs(dot(a, a) < dot(b, b) ? a : b);
	return max(g.x, dot(g, vec2(0.5, 0.8660254))) * 2.0;
}

// The carrier under the plates: a paneled side, a beveled flank with slots, then girders and open bays.
void carrier(vec2 at, vec2 px, vec2 zones, vec2 deeper, float tint, vec3 rail,
		out vec3 coat, out vec2 slope, out float hollow, out float near_edge) {
	float pixel = max(px.x, px.y);
	float panel = to_line(at.y, 15.0);
	coat = rail * (0.93 + 0.14 * hash21(vec2(floor(at.y / 15.0 + 0.5), 7.0)));
	slope = vec2(0.0);
	hollow = line_cover(abs(panel) - 7.5, 0.06, px.y);
	near_edge = exp(-min(min(at.x, abs(at.x - zones.y)), abs(abs(panel) - 7.5)) / 0.35);
	if (at.x < zones.y) {
		// Upright side, with a lip under the deck and a painted block at every coupling.
		coat *= 1.0 + 0.22 * line_cover(at.x, zones.y * 0.22, px.x);
		hollow = max(hollow, 0.8 * line_cover(at.x - zones.y * 0.26, 0.03, px.x));
		float block = line_cover(to_line(at.y, coupling_m), 1.6, px.y) * line_cover(at.x - zones.y * 0.62, zones.y * 0.18, px.x);
		coat = mix(coat, mark, block * 0.85);
	} else if (at.x < zones.x) {
		float mid = (zones.x + zones.y) * 0.5;
		vec2 half_slot = vec2((zones.x - zones.y) * 0.24, 2.6);
		vec2 q = vec2(at.x - mid, to_line(at.y, 7.5));
		float open = clamp(-cut_plate(q, half_slot, half_slot.x * 0.7) / max(pixel, 0.001) + 0.5, 0.0, 1.0);
		float wall = step(0.0, cut_plate(q + deeper * 0.3, half_slot, half_slot.x * 0.7));
		coat = mix(coat, mix(under * 1.6, rail * 0.4, wall), open);
		hollow = max(hollow, open * 0.5);
	} else {
		vec2 bay = vec2(12.0, 7.5);
		vec2 q = vec2(at.x - zones.x, at.y);
		vec2 id = floor(q / bay);
		q -= (id + 0.5) * bay;
		vec2 half_bay = bay * 0.5 - vec2(0.65, 0.45);
		float d = cut_plate(q, half_bay, 1.3);
		float open = clamp(-d / max(pixel, 0.001) + 0.5, 0.0, 1.0);
		vec2 low = q + deeper * 0.7;
		float wall = step(0.0, cut_plate(low, half_bay, 1.3));
		// Braces cross each bay, with a duct along the road in some of them.
		float brace = max(line_cover((low.x * bay.y - low.y * bay.x) / length(bay), 0.16, pixel), line_cover((low.x * bay.y + low.y * bay.x) / length(bay), 0.16, pixel));
		float duct = step(0.6, hash21(vec2(id.x, 31.0))) * line_cover(low.x - 2.2, 0.55, px.x);
		vec3 inside = mix(rail * 0.32, metal * 0.55, duct);
		inside = mix(inside, rail * 0.75, brace);
		inside = mix(inside, rail * 0.55, wall);
		hollow = 0.0;
		near_edge = exp(-abs(d) / 0.35);
		slope = -cut_dir(q, half_bay, 1.3) * clamp(1.0 - abs(d - 0.08) / (0.08 + pixel), 0.0, 1.0) * min(1.0, 0.16 / max(pixel, 0.001)) * 0.7;
		coat = mix(coat, inside, open);
		hollow = open * 0.3;
	}
	coat *= 1.0 - 0.12 * tint;
}

void fragment() {
	smooth_n = NORMAL;
	vec2 at = UV;
	vec2 gx = dFdx(at);
	vec2 gy = dFdy(at);
	vec2 px = abs(gx) + abs(gy);
	float pixel = max(px.x, px.y);
	float away = length(VERTEX);
	float fine = 1.0 - smoothstep(fade_m * 0.3, fade_m, away);

	// Eye direction laid along the road, for looking down into the channel.
	vec3 t = normalize(TANGENT);
	vec3 f = normalize(BINORMAL); // forward along the road
	vec3 eye = vec3(dot(VIEW, t), dot(VIEW, f), max(dot(VIEW, NORMAL), 0.06));
	vec2 deeper = -eye.xy / eye.z;

	vec4 mask = textureGrad(wear_masks, at / crack_m, gx / crack_m, gy / crack_m);
	vec4 bump = textureGrad(wear_slopes, at / crack_m, gx / crack_m, gy / crack_m) * 2.0 - 1.0;
	vec2 far_scale = vec2(1.0 / 61.0, 1.0 / 97.0);
	vec4 broad = textureGrad(wear_masks, at * far_scale, gx * far_scale, gy * far_scale);

	// A picked color repaints the plates. Grip and frame keep their own contrast with it.
	vec3 skin = plate;
	vec3 tread_paint = grip;
	vec3 rail = frame;
	if (road_paint.a > 0.0) {
		skin = road_paint.rgb;
		tread_paint = skin * grip / max(plate, vec3(0.05));
		rail = skin * frame / max(plate, vec3(0.05));
	}

	vec3 coat;
	vec2 slope;
	float hollow = 0.0;
	float bare = 0.0;
	float near_edge;
	float hurt;
	float calm = 0.0;
	float edge_in = 100.0;
	float on_top = step(0.0, half_road);
	if (half_road < 0.0) {
		carrier(at, px, vec2(-half_road, to_end), deeper, step(0.55, broad.b), rail, coat, slope, hollow, near_edge);
		hurt = clamp(age * (0.4 + 0.8 * near_edge), 0.0, 1.0);
	} else {
		edge_in = half_road - abs(at.x);            // metres in from the edge
		float beside = to_line(at.y, coupling_m);          // metres from the nearest coupling

		// Plates. Every column starts at its own offset, so seams never line up across the road.
		float column = floor(at.x / plate_m.x);
		vec2 p = vec2(at.x - (column + 0.5) * plate_m.x, at.y + hash21(vec2(column, 4.0)) * plate_m.y);
		float row = floor(p.y / plate_m.y);
		p.y -= (row + 0.5) * plate_m.y;
		vec2 id = vec2(column, row);
		float kind = hash21(id + 17.0);
		vec2 half_plate = plate_m * 0.5;
		float d = cut_plate(p, half_plate, corner_cut);
		vec2 way = cut_dir(p, half_plate, corner_cut);

		// Nearest of the things that hold the damage together.
		float to_edge = min(min(-d, abs(beside)), min(abs(abs(at.x) - spine_half), abs(edge_in - frame_m)));
		near_edge = exp(-max(to_edge, 0.0) / 0.45);
		float lane = smoothstep(0.35, 0.7, broad.b);       // where the pack runs
		hurt = clamp(age * (0.5 + 0.9 * near_edge + 0.7 * lane), 0.0, 1.3);

		coat = skin * (0.93 + 0.14 * hash21(id));
		if (hash21(id + 41.0) < replaced) { coat = mix(coat, rail * 1.35, 0.55); }
		slope = (vec2(hash21(id + 5.0), hash21(id + 9.0)) - 0.5) * 0.07;

		// Seams around the plates.
		float gap = clamp(((d + seam * 0.5) / max(pixel, 0.001)) + 0.5, 0.0, 1.0) * min(1.0, seam / max(pixel, 0.001));
		float bevel = clamp(1.0 - abs(d + seam * 0.5 + 0.07) / (0.07 + pixel), 0.0, 1.0) * min(1.0, 0.14 / max(pixel, 0.001));
		slope -= way * bevel * 0.8;
		// Where cut corners meet you look through to the carrier frame, not into a black hole.
		float well = clamp((d - 0.14) / max(pixel, 0.001) + 0.5, 0.0, 1.0);
		vec2 low_at = at + deeper * 0.3;
		float strut = max(line_cover(to_line(low_at.x + low_at.y, 1.1), 0.17, pixel), line_cover(to_line(low_at.x, 2.0), 0.14, pixel));
		coat = mix(coat, mix(under * 2.0, rail * 0.62, strut), well);
		hollow = max(hollow, gap * (1.0 - 0.55 * well));

		// Grip panels: a raised hex tread set into two plates out of three.
		float inner = cut_plate(p, half_plate - 0.75, corner_cut);
		if (kind < 0.66) {
			float tread = clamp(-inner / max(pixel, 0.001) + 0.5, 0.0, 1.0);
			float hole = kind < 0.33 ? cut_plate(p, vec2(0.85, 2.1), 0.5) : 10.0;
			tread *= clamp(hole / max(pixel, 0.001) + 0.5, 0.0, 1.0);
			float hex_fade = 1.0 - smoothstep(0.05, 0.16, pixel);
			float cell = hexes(at, 0.34);
			coat = mix(coat, tread_paint * (0.94 + 0.12 * hash21(id + 2.0)), tread);
			float ditch = smoothstep(0.72, 0.88, cell) * hex_fade * tread;
			coat *= 1.0 - 0.42 * ditch - 0.10 * tread * (1.0 - hex_fade);
			float lip = clamp(1.0 - abs(inner) / (0.06 + pixel), 0.0, 1.0) * min(1.0, 0.12 / max(pixel, 0.001));
			slope += cut_dir(p, half_plate - 0.75, corner_cut) * lip * 0.55;
		} else {
			// Plain plates have a service hatch line and four fixings.
			float hatch = line_cover(cut_plate(p, vec2(1.3, 2.4), 0.6), 0.035, pixel);
			coat *= 1.0 - 0.45 * hatch;
			float bolt = length(abs(p) - (half_plate - vec2(0.55, 1.5)));
			float dot_ = clamp((0.13 - bolt) / max(pixel, 0.001) + 0.5, 0.0, 1.0) * min(1.0, 0.1 / max(pixel, 0.001));
			coat = mix(coat, under * 2.5, dot_ * 0.8);
		}

		// Plates pass a dozen times a second at racing speed. Their contrast drops as you speed up.
		calm = road_rush * calm_at_speed;
		coat = mix(coat, mix(skin, tread_paint, 0.42), calm);
		hollow *= 1.0 - 0.35 * calm;
		slope *= 1.0 - 0.3 * calm;

		// The frame along each edge, with a painted line and slots you can see into.
		if (frame_m > 0.0) {
			float on = clamp((frame_m - edge_in) / max(px.x, 0.001) + 0.5, 0.0, 1.0);
			float panel = to_line(at.y, 15.0);
			float panel_id = floor(at.y / 15.0 + 0.5) + 200.0 * sign(at.x);
			coat = mix(coat, rail * (0.93 + 0.14 * hash21(vec2(panel_id, 1.0))), on);
			slope = mix(slope, vec2(0.0), on);
			slope.x += sign(at.x) * -0.8 * clamp(1.0 - abs(edge_in - frame_m) / (0.12 + px.x), 0.0, 1.0) * min(1.0, 0.24 / max(px.x, 0.001));
			gap *= 1.0 - on;
			hollow *= 1.0 - on;
			float cut = line_cover(abs(panel) - 7.5, 0.06, px.y) * on;
			hollow = max(hollow, cut);
			coat = mix(coat, mark, on * line_cover(edge_in - 0.55, 0.14, px.x) * 0.85);
			// Slots.
			vec2 q = vec2(edge_in - frame_m * 0.58, panel);
			float slot = cut_plate(q, vec2(0.42, 3.4), 0.3);
			float open = clamp(-slot / max(pixel, 0.001) + 0.5, 0.0, 1.0) * on;
			if (open > 0.0) {
				float rungs = to_line(at.y + deeper.y * 0.25, 0.8);
				vec3 inside = mix(under, metal * 0.45, line_cover(rungs, 0.12, px.y));
				vec2 floor_at = q + vec2(-sign(at.x) * deeper.x, deeper.y) * 0.25;
				inside = mix(inside, rail * 0.35, step(0.0, cut_plate(floor_at, vec2(0.42, 3.4), 0.3)));
				coat = mix(coat, inside, open);
				hollow = max(hollow, open * 0.55);
				slope *= 1.0 - open;
			}
		}

		// Couplings: heavy bars that lock one laid section to the next.
		float bar = line_cover(beside, 0.55, px.y);
		coat = mix(coat, metal * 0.72, bar);
		slope = mix(slope, vec2(0.0, clamp(beside * 3.0, -1.0, 1.0) * smoothstep(0.30, 0.5, abs(beside))), bar);
		hollow = max(hollow * (1.0 - bar), line_cover(abs(beside) - 0.62, 0.07, px.y));

		// Where the deck stops, a heavy ramp plate with worn paint, so it ends like a thing with weight.
		float cap = clamp((2.4 - to_end) / max(px.y, 0.001) + 0.5, 0.0, 1.0);
		if (cap > 0.0) {
			vec3 lip_tone = mix(rail * 0.9, metal * 0.8, smoothstep(0.55, 0.45, to_end));
			float tooth = to_line(at.x, 3.0);
			float block = line_cover(tooth, 0.75, px.x) * line_cover(to_end - 1.45, 0.4, px.y);
			lip_tone = mix(lip_tone, mark, block * step(mask.g, 0.72));
			coat = mix(coat, lip_tone, cap);
			slope = mix(slope, vec2(0.0), cap);
			hollow = mix(hollow, line_cover(to_end - 2.32, 0.08, px.y), cap);
			bar = max(bar, cap);
		}

		// The spine: a channel with a floor below the road, so it shifts as you move over it.
		if (spine_half > 0.0) {
			float open = line_cover(at.x, spine_half, px.x) * (1.0 - bar);
			if (open > 0.0) {
				vec2 low = at + deeper * spine_depth;
				vec3 inside;
				if (abs(low.x) < spine_half) {
					float link = to_line(low.y, 3.0);
					inside = under * (1.2 + 0.8 * broad.g);
					float chain = cut_plate(vec2(low.x, link), vec2(0.42, 1.25), 0.35);
					inside = mix(inside, metal * (0.42 + 0.2 * mask.g), clamp(-chain / max(pixel, 0.001) + 0.5, 0.0, 1.0));
					inside = mix(inside, under * 2.2, line_cover(abs(low.x) - spine_half * 0.78, 0.07, px.x));
				} else {
					// How far down the side wall the eye lands.
					float down = clamp((spine_half - abs(at.x)) / max(abs(deeper.x) * spine_depth, 0.001), 0.0, 1.0);
					inside = rail * mix(0.75, 0.25, down);
				}
				coat = mix(coat, inside, open);
				slope *= 1.0 - open;
				hollow = mix(hollow, 0.35, open);
			}
			float lip = clamp(1.0 - abs(abs(at.x) - spine_half - 0.16) / (0.16 + px.x), 0.0, 1.0) * min(1.0, 0.3 / max(px.x, 0.001)) * (1.0 - bar);
			coat = mix(coat, metal, lip * 0.8);
			bare = max(bare, lip * 0.7);
		}
	}

	// Wear. Edges lose their coating first, then where the pack runs.
	float solid = (1.0 - clamp(hollow * 1.6, 0.0, 1.0)) * (1.0 - 0.6 * calm);
	float line = 1.12 - 0.55 * hurt * chips;
	float worn = mask.g + 0.32 * near_edge * chips * min(age * 2.0, 1.0);
	float chip = smoothstep(line, line + 0.05, worn) * solid;
	float rim = chip * (1.0 - smoothstep(line + 0.05, line + 0.16, worn));
	vec3 exposed = mix(metal, metal * vec3(0.62, 0.46, 0.38), smoothstep(0.5, 0.7, mask.b));
	coat = mix(coat, exposed, chip * 0.85);
	bare = max(bare, chip * 0.35);
	// Long gouges down the road from skates and machines that came down hard.
	vec2 g_scale = vec2(1.0 / 34.0, 1.0 / 75.0);
	float gouge = textureGrad(wear_masks, at * g_scale, gx * g_scale, gy * g_scale).a;
	float cut = smoothstep(0.16, 0.5, max(gouge, 0.7 * mask.a)) * scratches * clamp(hurt * 1.6, 0.0, 1.0) * solid * mix(0.4, 1.0, on_top);
	coat = mix(coat, mix(metal * 1.2, under * 3.0, step(0.55, mask.b)), cut * 0.75);
	bare = max(bare, cut * 0.5);
	float crack = smoothstep(0.2, 0.6, mask.r) * smoothstep(0.55, 0.95, hurt) * solid;
	coat = mix(coat, under * 1.5, crack * 0.85);
	// Rubber from skates, in pairs that wander with the road.
	float weave = 5.0 * sin(at.y * 0.013) + 3.0 * sin(at.y * 0.031 + 2.0);
	float track = to_line(at.x - weave, 11.0);
	float skid = line_cover(abs(track) - 0.7, 0.16, px.x) * smoothstep(0.50, 0.62, broad.g * 0.25 + broad.b * 0.75);
	coat *= 1.0 - 0.38 * skid * age * solid * on_top;
	// Dust collects by the edges, rubber and soot darken the lanes.
	float film = smoothstep(0.50, 0.56, broad.b + 0.25 * (mask.b - 0.5));
	coat *= 1.0 - 0.17 * film * age;
	float dusty = clamp(near_edge * 0.55 + smoothstep(9.0, 0.0, edge_in) * 0.5, 0.0, 1.0) * smoothstep(0.35, 0.65, mask.b + 0.2 * mask.g);
	coat = mix(coat, dust, dusty * age * 0.75 * solid);

	slope += bump.rg * crack * 1.2 * fine + bump.ba * (chip * 0.9 + 0.12 * age) * fine;
	slope.x += (cut - 0.5) * cut * 0.8 * fine;
	vec3 lumpy = normalize(NORMAL - (t * slope.x + f * slope.y) * 0.8);
	vec3 up = (VIEW_MATRIX * vec4(0.3, 0.6, 0.45, 0.0)).xyz;
	float sky = dot(lumpy - NORMAL, up);
	NORMAL = lumpy;

	float dark = clamp(hollow * 0.9 + crack * 0.4 - rim * 0.1, 0.0, 1.0);
	coat = mix(coat, under, smoothstep(0.56, 0.75, hollow));
	shine = bare * 1.6 * fine;
	ALBEDO = coat;
	AO = ambient_fill * (1.0 - dark);
	ROUGHNESS = 1.0;
	float lum = dot(coat, vec3(0.3, 0.6, 0.1)) / max(dot(plate, vec3(0.3, 0.6, 0.1)), 0.01);
	EMISSION = coat * vec3(0.92, 0.96, 1.0) * underside_light * (1.0 - on_top) * (1.0 - 0.4 * dark);
	EMISSION += shadow * clamp(0.25 + 0.75 * lum + sky * 0.9 * relief, 0.2, 1.5) * (1.0 - 0.7 * dark);
}

#include "worn_light.gdshaderinc"
