// Watercolor look pass (BEAUTY_2000 #0101–#0171).
// Runs on PostDisplay at internal resolution. Paper grain is the finish pass.
// Worst-case taps: Kuwahara radius 4 is 4 * 25 samples. Lite look stays under 12.

shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/look_common.gdshaderinc"
#include "res://shaders/region_classify.gdshaderinc"
#include "res://shaders/health_grade.gdshaderinc"

uniform vec2 internal_resolution = vec2(512.0, 288.0);
uniform vec3 palette_tint = vec3(1.0);
uniform float health_grade : hint_range(0.0, 1.0) = 1.0;
uniform float seasonal_warmth : hint_range(-0.15, 0.15) = 0.0;
uniform float look_time = 0.0;
uniform float tint_water_keep : hint_range(0.0, 1.0) = 0.6;
uniform vec3 paper_tint = vec3(0.965, 0.945, 0.905);
uniform float pigment_load : hint_range(0.6, 1.4) = 1.0;
uniform float wash_radius : hint_range(1.0, 4.0) = 2.0;
uniform float wet_edge : hint_range(0.0, 1.5) = 0.65;
uniform float granulation : hint_range(0.0, 0.6) = 0.18;
uniform float reserve_white : hint_range(0.7, 0.98) = 0.86;
uniform float paper_strength : hint_range(0.0, 0.2) = 0.06;
uniform sampler2D pigment_tex : filter_linear, repeat_disable;
uniform float pigment_gain : hint_range(0.0, 2.0) = 0.0;
uniform float water_wash_thin : hint_range(0.0, 1.0) = 0.35;
uniform float depth_absorption : hint_range(0.0, 1.0) = 0.4;
uniform float pigment_debug : hint_range(0.0, 1.0) = 0.0;
uniform float ink_line : hint_range(0.0, 1.0) = 0.25;
uniform vec3 line_color = vec3(0.33, 0.24, 0.18);
uniform float line_debug : hint_range(0.0, 1.0) = 0.0;
uniform float glaze_layers : hint_range(1.0, 3.0) = 1.0;
uniform float spatter : hint_range(0.0, 1.0) = 0.0;
uniform float spatter_seed = 1.0;
uniform sampler2D flow_tex : filter_linear, repeat_disable;
uniform float region_debug : hint_range(0.0, 1.0) = 0.0;
uniform float edge_debug : hint_range(0.0, 1.0) = 0.0;
uniform float temperature_split : hint_range(0.0, 1.0) = 0.0;
uniform float max_chroma : hint_range(0.4, 1.2) = 1.0;
uniform float palette_night_blend : hint_range(0.0, 1.0) = 0.0;
uniform float bloom_strength : hint_range(0.0, 1.0) = 0.85;
uniform float bloom_threshold : hint_range(0.0, 1.0) = 0.68;
uniform float day_phase = 0.25;
uniform float sunset_warmth : hint_range(0.0, 1.0) = 0.0;
uniform float moonlight : hint_range(0.0, 1.0) = 0.0;
uniform float photo_marks : hint_range(0.0, 1.0) = 0.0;
uniform float night_bias : hint_range(0.0, 1.0) = 0.0;
uniform float lamp_settle : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec3 src = texture(TEXTURE, UV).rgb;
	float tw_cool = clamp(((src.g + src.b) * 0.5 - src.r) / 0.08, 0.0, 1.0);
	vec3 tint_eff = mix(palette_tint, vec3(luma_of(palette_tint)), tw_cool * tint_water_keep);
	src *= tint_eff;
	src = mix(src, src * vec3(1.06, 1.0, 0.94), max(seasonal_warmth, 0.0));
	src = mix(src, src * vec3(0.94, 0.98, 1.06), max(-seasonal_warmth, 0.0));
	src = apply_health_grade(src, health_grade);

	vec2 px = 1.0 / max(internal_resolution, vec2(1.0));
	float luma = luma_of(src);
	float maxc = max(max(src.r, src.g), src.b);
	float minc = min(min(src.r, src.g), src.b);
	float sat = (maxc - minc) / max(maxc, 0.001);
	float water_like;
	float glass_like;
	float plant_like;
	float fauna_like;
	float room_like;
	region_weights(src, luma, sat, water_like, glass_like, plant_like, fauna_like, room_like);

	float radius = wash_radius;
	radius *= clamp(internal_resolution.y / 288.0, 0.5, 1.25);
	radius *= mix(1.0, 1.5, clamp(max(water_like, room_like), 0.0, 1.0));
	radius *= mix(1.0, 0.6, clamp(fauna_like, 0.0, 1.0));
	// TEXTURE is only legal inside fragment(), so the Kuwahara stays here.
	int r = int(clamp(radius, 1.0, 4.0));
	vec3 density = vec3(0.0);
	float best_var = 1e9;
	for (int q = 0; q < 4; q++) {
		int x_sign = q < 2 ? 1 : -1;
		int y_sign = (q == 0 || q == 2) ? 1 : -1;
		vec3 sum_c = vec3(0.0);
		float sum_l = 0.0;
		float sum_l2 = 0.0;
		float n = 0.0;
		for (int y = 0; y <= 4; y++) {
			if (y > r) {
				continue;
			}
			for (int x = 0; x <= 4; x++) {
				if (x > r) {
					continue;
				}
				vec2 off = vec2(float(x * x_sign), float(y * y_sign)) * px;
				vec3 rgb = texture(TEXTURE, UV + off).rgb;
				vec3 dens = -log(max(rgb, vec3(0.02)));
				float l = luma_of(dens);
				sum_c += dens;
				sum_l += l;
				sum_l2 += l * l;
				n += 1.0;
			}
		}
		vec3 mean = sum_c / max(n, 1.0);
		float mean_l = sum_l / max(n, 1.0);
		float variance = max(sum_l2 / max(n, 1.0) - mean_l * mean_l, 0.0);
		if (variance < best_var) {
			best_var = variance;
			density = mean;
		}
	}

	density *= mix(1.0, water_wash_thin, clamp(water_like, 0.0, 1.0));
	if (pigment_gain > 0.001) {
		vec3 pig = texture(pigment_tex, UV).rgb;
		float depth_ramp = smoothstep(0.42, 0.95, UV.y);
		vec3 absorb = vec3(1.0 - depth_ramp * 0.72, 1.0 - depth_ramp * 0.32, 1.0);
		pig *= mix(vec3(1.0), absorb, depth_absorption);
		float night = clamp(max(palette_night_blend, night_bias), 0.0, 1.0);
		float emissive = step(0.001, -min(pig.r, min(pig.g, pig.b)));
		float night_mul = mix(1.0, 0.6, night * (1.0 - emissive));
		vec3 indigo = vec3(0.20, 0.16, 0.48);
		pig = mix(pig, indigo, night * 0.35 * (1.0 - emissive));
		float behind = (1.0 - clamp(fauna_like, 0.0, 1.0)) * (1.0 - clamp(plant_like, 0.0, 1.0));
		density += pig * night_mul * pigment_gain * clamp(water_like, 0.0, 1.0) * behind;
	}

	float tl = luma_of(texture(TEXTURE, UV + vec2(-px.x, -px.y)).rgb);
	float tc = luma_of(texture(TEXTURE, UV + vec2(0.0, -px.y)).rgb);
	float tr = luma_of(texture(TEXTURE, UV + vec2(px.x, -px.y)).rgb);
	float ml = luma_of(texture(TEXTURE, UV + vec2(-px.x, 0.0)).rgb);
	float mr = luma_of(texture(TEXTURE, UV + vec2(px.x, 0.0)).rgb);
	float bl = luma_of(texture(TEXTURE, UV + vec2(-px.x, px.y)).rgb);
	float bc = luma_of(texture(TEXTURE, UV + vec2(0.0, px.y)).rgb);
	float br = luma_of(texture(TEXTURE, UV + vec2(px.x, px.y)).rgb);
	float edge = length(vec2(-tl - 2.0 * ml - bl + tr + 2.0 * mr + br, -tl - 2.0 * tc - tr + bl + 2.0 * bc + br));
	float centre_l = luma_of(texture(TEXTURE, UV).rgb);
	vec3 blur_rgb = texture(TEXTURE, UV).rgb * 0.4;
	blur_rgb += texture(TEXTURE, UV + vec2(px.x, 0.0)).rgb * 0.15;
	blur_rgb += texture(TEXTURE, UV + vec2(-px.x, 0.0)).rgb * 0.15;
	blur_rgb += texture(TEXTURE, UV + vec2(0.0, px.y)).rgb * 0.15;
	blur_rgb += texture(TEXTURE, UV + vec2(0.0, -px.y)).rgb * 0.15;
	float neigh_l = luma_of(blur_rgb);
	if (fauna_like > 0.55 && (neigh_l - centre_l) > 0.25) {
		density = -log(max(src, vec3(0.02)));
	}
	float denser_side = smoothstep(0.0, 0.04, neigh_l - centre_l);
	float rim_w = mix(0.25, 0.45, clamp(fauna_like, 0.0, 1.0));
	rim_w = mix(rim_w, 0.8, clamp(plant_like, 0.0, 1.0));
	rim_w = mix(rim_w, 0.2, clamp(room_like, 0.0, 1.0));
	float broken = 0.6 + 0.4 * value_noise(UV * 90.0);
	float vary = abs(centre_l - tc) + abs(centre_l - bc) + abs(centre_l - ml) + abs(centre_l - mr);
	float caustic_false = (1.0 - smoothstep(0.04, 0.22, sat)) * (1.0 - smoothstep(0.02, 0.14, vary));
	float gy = -tl - 2.0 * tc - tr + bl + 2.0 * bc + br;
	float rim = wet_edge * edge * denser_side * rim_w * broken * (1.0 - caustic_false);
	rim += 0.2 * max(-gy, 0.0) * wet_edge;
	float soft = 1.0 - smoothstep(0.02, 0.12, edge);
	vec2 wet_step = px * (1.0 + 2.0 * clamp(texture(pigment_tex, UV).a, 0.0, 1.0));
	vec3 wet_blur = texture(TEXTURE, UV).rgb * 0.4;
	wet_blur += texture(TEXTURE, UV + vec2(wet_step.x, 0.0)).rgb * 0.15;
	wet_blur += texture(TEXTURE, UV + vec2(-wet_step.x, 0.0)).rgb * 0.15;
	wet_blur += texture(TEXTURE, UV + vec2(0.0, wet_step.y)).rgb * 0.15;
	wet_blur += texture(TEXTURE, UV + vec2(0.0, -wet_step.y)).rgb * 0.15;
	density = mix(density, -log(max(wet_blur, vec3(0.02))), soft * 0.35);
	density += vec3(rim);
	float hi = smoothstep(0.88, 0.98, luma_of(src));
	density *= 1.0 - hi * 0.4;
	vec3 blur13 = texture(TEXTURE, UV).rgb * 0.28;
	float blur_w = 0.28;
	for (int i = 1; i <= 3; i++) {
		float w = 0.12;
		vec2 step_px = vec2(float(i) * 2.0) * px;
		blur13 += texture(TEXTURE, UV + vec2(step_px.x, 0.0)).rgb * w;
		blur13 += texture(TEXTURE, UV - vec2(step_px.x, 0.0)).rgb * w;
		blur13 += texture(TEXTURE, UV + vec2(0.0, step_px.y)).rgb * w;
		blur13 += texture(TEXTURE, UV - vec2(0.0, step_px.y)).rgb * w;
		blur_w += w * 4.0;
	}
	blur13 /= max(blur_w, 0.001);
	float ray = max(luma_of(src) - luma_of(blur13) - 0.06, 0.0);
	density -= vec3(ray * 1.35) * clamp(water_like, 0.0, 1.0);
	if (luma > bloom_threshold) {
		float glow = smoothstep(bloom_threshold, 1.05, luma) * bloom_strength;
		density -= vec3(glow * 0.32);
	}
	float stone = (1.0 - clamp(water_like + fauna_like + plant_like + room_like + glass_like, 0.0, 1.0));
	float floater = plant_like * (1.0 - smoothstep(0.18, 0.42, UV.y));
	density += vec3(0.07, 0.09, 0.15) * (stone * 0.65 + floater * 0.4);
	density *= 1.0 + 0.08 * sin(lamp_settle * 3.14159265);
	density = min(density, vec3(-log(0.12)));

	float dawn_d = min(day_phase, 1.0 - day_phase);
	float dawn_w = 1.0 - smoothstep(0.02, 0.16, dawn_d);
	float noon_w = 1.0 - smoothstep(0.02, 0.14, abs(day_phase - 0.25));
	float load = pigment_load * mix(1.0, 0.85, dawn_w);
	float reserve_live = mix(reserve_white, min(reserve_white + 0.04, 0.98), noon_w);
	vec3 paper = paper_tint;
	paper = mix(paper, paper * vec3(1.04, 1.0, 0.94), max(seasonal_warmth, 0.0));
	paper = mix(paper, paper * vec3(0.94, 0.98, 1.05), max(-seasonal_warmth, 0.0));
	paper = mix(paper, paper * vec3(1.06, 0.94, 0.9), dawn_w * 0.65);
	vec3 col = paper * exp(-density * load);
	float rim_amt = clamp(edge * wet_edge, 0.0, 1.0);
	vec3 chroma = mix(vec3(luma_of(col)), col, 1.15);
	col = mix(col, chroma, rim_amt * 0.35);
	if (max_chroma < 0.99) {
		float cap = mix(max_chroma, 1.0, clamp(fauna_like, 0.0, 1.0));
		float cl = luma_of(col);
		float cmax = max(max(col.r, col.g), col.b);
		float cmin = min(min(col.r, col.g), col.b);
		float csat = (cmax - cmin) / max(cmax, 0.001);
		col = mix(vec3(cl), col, min(cap / max(csat, 0.001), 1.0));
	}
	float lift = smoothstep(reserve_live - 0.05, reserve_live + 0.02, luma_of(src));
	col = mix(col, paper, lift);
	col = mix(col, mix(vec3(luma_of(col)), col, 1.12), noon_w * 0.45);
	if (luma > bloom_threshold) {
		float halo = smoothstep(bloom_threshold, 1.05, luma) * bloom_strength;
		col = mix(col, col * vec3(1.08, 1.03, 0.9), halo * 0.55);
	}
	float dense = clamp(luma_of(density), 0.0, 1.0);
	vec3 cool = col * vec3(0.92, 0.96, 1.08);
	vec3 warm = col * vec3(1.06, 1.0, 0.9);
	col = mix(col, mix(warm, cool, dense), temperature_split);
	if (glaze_layers > 1.5) {
		vec3 extra = max(density - vec3(0.15), vec3(0.0)) * 0.45;
		col *= exp(-extra * pigment_load);
	}
	if (glaze_layers > 2.5) {
		vec3 extra2 = max(density - vec3(0.35), vec3(0.0)) * 0.3;
		col *= exp(-extra2 * pigment_load);
	}
	vec4 flow_s = texture(flow_tex, UV);
	vec2 stream_uv = UV + (flow_s.rg - vec2(0.5)) * 0.01;
	vec2 grain_uv = mix(UV, stream_uv, clamp(water_like, 0.0, 1.0));
	float floc = fbm4(grain_uv * 16.0 + flow_s.rg * look_time * 0.02);
	col *= 1.0 + (floc - 0.5) * 0.10 * clamp(water_like, 0.0, 1.0);
	if (water_like > 0.45 && flow_s.a > 0.5) {
		vec2 vel = flow_s.rg - vec2(0.5);
		float mag = length(vel);
		if (mag > 0.002) {
			vec2 axis = vel / mag;
			vec3 warm_px = texture(TEXTURE, UV + axis * 1.5 * px).rgb;
			vec3 cool_px = texture(TEXTURE, UV - axis * 1.5 * px).rgb;
			col = mix(col, vec3(warm_px.r, col.g, cool_px.b), 0.35);
		}
	}
	if (spatter > 0.001 && UV.y > 0.66) {
		vec2 cell = floor(UV * internal_resolution * 0.35 + vec2(spatter_seed, spatter_seed * 1.7));
		float fleck = hash21(cell);
		if (fleck > 1.0 - spatter * 0.045) {
			col *= 0.55;
		}
	}
	vec2 wob = (vec2(
		value_noise(UV * 9.0),
		value_noise(UV * 9.0 + vec2(3.1, 8.4))) - vec2(0.5)) * 1.5 * px;
	float wl = luma_of(texture(TEXTURE, UV + wob + vec2(-px.x, 0.0)).rgb);
	float wr = luma_of(texture(TEXTURE, UV + wob + vec2(px.x, 0.0)).rgb);
	float wt = luma_of(texture(TEXTURE, UV + wob + vec2(0.0, -px.y)).rgb);
	float wb = luma_of(texture(TEXTURE, UV + wob + vec2(0.0, px.y)).rgb);
	float line_e = length(vec2(wr - wl, wb - wt));
	float weight = 0.55 + 0.45 * value_noise(UV * 140.0);
	weight *= mix(0.7, 1.35, smoothstep(0.0, 0.12, neigh_l - centre_l));
	float life = clamp(max(fauna_like, plant_like), 0.0, 1.0);
	life *= 1.0 - clamp(max(water_like, room_like), 0.0, 1.0);
	float line_a = clamp(line_e * ink_line * weight * 2.2, 0.0, 1.0) * life;
	col = mix(col, line_color, line_a);
	if (fauna_like > 0.55 && luma < 0.12) {
		col = mix(col, line_color, 0.85);
	}
	float night_w = max(palette_night_blend, night_bias);
	col = mix(col, col * vec3(1.08, 0.9, 0.88), dawn_w * (1.0 - UV.y) * 0.4);
	vec3 dusk_grade = mix(vec3(1.06, 0.84, 0.52), vec3(0.7, 0.6, 0.96), UV.y);
	col = mix(col, col * dusk_grade, sunset_warmth * 0.3);
	col = mix(col, col * vec3(0.55, 0.62, 0.92), night_w * 0.42);
	float lamp = smoothstep(0.78, 0.96, luma) * night_w;
	float lamp_edge = 0.75 + 0.25 * value_noise(UV * 70.0);
	col = mix(col, paper * vec3(1.04, 0.96, 0.84), lamp * lamp_edge);
	col = mix(col, col * vec3(0.42, 0.48, 0.6), fauna_like * night_w * 0.5);
	col = mix(col, paper, fauna_like * night_w * clamp(rim, 0.0, 1.0) * 0.45);
	float surface = water_like * (1.0 - smoothstep(0.08, 0.4, UV.y)) * moonlight;
	col = mix(col, paper * vec3(0.86, 0.93, 1.0), surface * 0.45);
	col = mix(col, col * vec3(0.9, 0.96, 1.08), fauna_like * moonlight * smoothstep(0.2, 0.6, luma) * 0.4);
	if (photo_marks > 0.5 && edge > 0.4) {
		vec2 tick_dir = vec2(wr - wl, wb - wt);
		float tick_len = length(tick_dir);
		if (tick_len > 0.08) {
			vec2 past = UV + tick_dir / tick_len * px * 3.0;
			float past_l = luma_of(texture(TEXTURE, past).rgb);
			if (abs(past_l - centre_l) < 0.05 && hash21(floor(UV * 48.0)) > 0.72) {
				col = mix(col, line_color, 0.22);
			}
		}
	}
	if (region_debug > 0.5) {
		col = vec3(water_like, plant_like, fauna_like);
	}
	if (edge_debug > 0.5) {
		col = vec3(clamp(rim, 0.0, 1.0));
	}
	if (line_debug > 0.5) {
		col = vec3(line_a);
	}
	if (pigment_debug > 0.5) {
		vec4 pig = texture(pigment_tex, UV);
		float check_x = step(0.5, fract(UV.x * 12.0));
		float check_y = step(0.5, fract(UV.y * 12.0));
		float board = abs(check_x - check_y);
		board = mix(0.18, 0.82, board);
		float wet = clamp(pig.a, 0.0, 1.0);
		col = mix(vec3(board), pig.rgb, wet);
	}
	COLOR = vec4(apply_cvd(max(col, vec3(0.0))), 1.0);
}
