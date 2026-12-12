// MultiMesh foliage — hierarchy sway, under-leaf shade, GPU flutter.

shader_type spatial;
render_mode unshaded, cull_back;

uniform float sway_speed = 1.6;
uniform float sway_phase_offset = 0.0;
uniform float sway_amplitude = 0.08;
// Distance sway fade — see foliage.gdshader. The tank renders into a
// 512x288 buffer with pixel snapping, so full world-space sway on a plant
// that covers a few pixels reads as those pixels jumping rather than
// as motion. Far foliage settles instead.
uniform float sway_fade_start = 6.0;
uniform float sway_fade_end = 16.0;
uniform float sway_fade_floor : hint_range(0.0, 1.0) = 0.12;
uniform float flutter_speed = 3.6;
uniform float flutter_amplitude = 0.03;
uniform float tip_sway_mult : hint_range(1.0, 3.0) = 2.1;
uniform float canopy_shade : hint_range(0.0, 1.0) = 0.0;
uniform float water_surface_y = 99.0;
uniform float daylight : hint_range(0.0, 1.0) = 1.0;
uniform vec3 flow_dir = vec3(0.0, 0.0, 1.0);
uniform float flow_strength : hint_range(0.0, 1.0) = 0.0;
uniform float tank_fixture_glow : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tank_fixture_color : source_color = vec3(1.0, 0.94, 0.82);
uniform float fixture_water_floor = 0.0;
uniform float aquatic_caustic_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float caustic_leaf : hint_range(0.0, 1.0) = 1.0;
uniform vec3 aquatic_light_color : source_color = vec3(0.55, 0.75, 0.95);
uniform float aquatic_shimmer : hint_range(0.0, 1.0) = 0.0;
uniform float day_phase_offset = 0.0;
uniform float spectrum_bias : hint_range(0.0, 1.0) = 0.5;
uniform float dawn_top : hint_range(0.0, 1.0) = 0.0;
uniform float wet_sheen_strength : hint_range(0.0, 1.0) = 0.32;
uniform vec4 gust_wave = vec4(0.0); // xyz origin, w radius
uniform vec3 gust_direction = vec3(1.0, 0.0, 0.0);
uniform float gust_age = 99.0;
uniform float gust_strength : hint_range(0.0, 1.0) = 0.0;
uniform float gust_response : hint_range(0.0, 1.0) = 1.0;
uniform float red_potential : hint_range(0.0, 1.0) = 0.0;
uniform float golden_hour : hint_range(0.0, 1.0) = 0.0;
uniform vec3 foliage_light_dir = vec3(0.25, 0.8, 0.35);
uniform vec3 underside_tint : source_color = vec3(0.55, 0.62, 0.32);
uniform float underside_amount : hint_range(0.0, 1.0) = 0.0;
uniform float iridescence : hint_range(0.0, 1.0) = 0.0;
// Subsurface rim — same warm translucent rim as foliage.gdshader so the
// node-based and MultiMesh paths look identical.
uniform float sss_strength : hint_range(0.0, 1.0) = 0.42;
uniform vec3 sss_color : source_color = vec3(1.00, 0.94, 0.62);
uniform float backlight_boost : hint_range(0.0, 1.0) = 0.55;
uniform float palette_hue_shift : hint_range(-0.5, 0.5) = 0.0;
uniform float palette_saturation : hint_range(0.5, 1.5) = 1.0;
uniform float palette_warmth : hint_range(-1.0, 1.0) = 0.0;
uniform float palette_value : hint_range(0.7, 1.3) = 1.0;
// PlantSkeleton chain motion (world units / radians). Zero = legacy look.
uniform vec2 chain_bend = vec2(0.0);
uniform float chain_sway_amp = 0.0;
uniform float chain_speed = 0.8;
uniform float chain_lag = 2.0;
// Per-blade chain desync, 0..1. Only ribbon crowns set it: every blade is
// its own organ there, so blades in one crown drifting in lockstep read as
// a rigid sheet. Stem plants keep 0 - their leaves must ride the stem.
uniform float chain_desync : hint_range(0.0, 1.0) = 0.0;
// Ribbon margin / midrib shading strength (0 = off). See foliage_light.
uniform float blade_shade : hint_range(0.0, 1.0) = 0.0;
// Broad-leaf midrib + chevron veins along the blade axis (VISUAL_TRUTH #293).
uniform float leaf_axis_veins : hint_range(0.0, 1.0) = 0.0;
uniform float edge_bias : hint_range(-1.0, 1.0) = 0.0;

#include "res://shaders/look_globals.gdshaderinc"
#include "res://shaders/leaf_hold.gdshaderinc"
#include "res://shaders/palette_tint.gdshaderinc"
#include "res://shaders/beam_cone.gdshaderinc"
#include "res://shaders/foliage_light.gdshaderinc"
#include "res://shaders/flow_field.gdshaderinc"
#include "res://shaders/foliage_overhead_shadow.gdshaderinc"

varying vec3 v_inst_color;
varying vec3 v_world_pos;
varying float v_leaf_thickness;
varying float v_leaf_phase;
varying float v_light_dose;
// Per-instance bend weight.  Plant.gd writes this from the voxel's local
// height, making a ribbon's root stationary while its successive segments
// progressively yield to the current.
varying float v_flex_weight;
// Unit-box coordinate before any displacement: which face, and where across
// the blade's width, a fragment sits.
varying vec3 v_local;
// Aufwuchs load from the instance colour's alpha (opaque = clean leaf).
varying float v_fuzz;

void vertex() {
	v_inst_color = COLOR.rgb;
	v_local = VERTEX;
	v_fuzz = clamp(1.0 - COLOR.a, 0.0, 1.0);
	v_leaf_thickness = clamp(INSTANCE_CUSTOM.r, 0.0, 1.0);
	v_leaf_phase = INSTANCE_CUSTOM.g * 6.2831853;
	v_light_dose = clamp(INSTANCE_CUSTOM.b, 0.0, 1.0);
	v_flex_weight = clamp(INSTANCE_CUSTOM.a, 0.0, 1.0);
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_pos = world_pos;

	// Local bend weight is the important difference between a shader wobble
	// and a rooted plant: every blade starts pinned at the substrate, then its
	// successive voxel segments lag farther behind in the current.
	float height_factor = pow(v_flex_weight, 1.42) * tip_sway_mult;

	// Settle distant foliage so it does not pixel-jitter.
	float view_dist = length((VIEW_MATRIX * vec4(world_pos, 1.0)).xyz);
	float dist_fade = mix(1.0, sway_fade_floor,
		smoothstep(sway_fade_start, sway_fade_end, view_dist));

	float time_sway = TIME * sway_speed + sway_phase_offset + v_leaf_phase;
	float phase = world_pos.x * 0.4 + world_pos.z * 0.3
		+ sway_phase_offset * 0.37 + v_leaf_phase + v_flex_weight * 2.35;
	// A travelling phase, rather than every segment swinging together, makes
	// long ribbons describe a slow S-curve through the water.
	float sway = sin(time_sway + phase) * sway_amplitude * height_factor * dist_fade;
	// The water at THIS vertex (flow_field.gdshaderinc), not one probe for
	// the whole tank: a blade in the filter's stream streams, one in the lee
	// of the wood barely moves. The steady lean is CPU-side per plant
	// (chain_bend); this is the pulsing push and the sub-grid shiver.
	vec2 flow_xz = flow_dir.xz;
	float local_strength = flow_strength;
	float turb = 0.0;
	if (iaq_flow_dims.w > 0.5) {
		vec3 water = iaq_flow_at(world_pos);
		flow_xz = water.xz;
		local_strength = clamp(length(water.xz) * 2.2, 0.0, 1.0);
		turb = iaq_flow_turb(world_pos);
	}
	float flow_len = length(flow_xz);
	if (flow_len > 0.0001 && local_strength > 0.001) {
		vec2 current_dir = flow_xz / flow_len;
		float current_phase = dot(world_pos.xz, current_dir) * 0.72
			- TIME * (0.52 + local_strength * 0.72) + v_leaf_phase * 0.55
			+ v_flex_weight * 2.8;
		float current_pulse = 0.44 + sin(current_phase) * 0.26;
		VERTEX.xz += current_dir * current_pulse * local_strength
			* sway_amplitude * height_factor * dist_fade;
	}
	float gust_dist = distance(world_pos.xz, gust_wave.xz);
	float gust_front = 1.0 - smoothstep(0.0, max(gust_wave.w * 0.22, 0.01),
		abs(gust_dist - gust_age * max(gust_wave.w, 0.01) * 0.72));
	float gust_fade = 1.0 - smoothstep(0.0, 2.2, gust_age);
	vec2 gust_push = normalize(gust_direction.xz + vec2(0.0001)) * gust_front
		* gust_fade * gust_strength * gust_response * height_factor * 0.11 * dist_fade;
	float going = cos(time_sway + phase);
	float depth = max(-(VIEW_MATRIX * vec4(world_pos, 1.0)).z, 0.05);
	float pixel = (depth * 2.0) / (max(PROJECTION_MATRIX[1][1], 0.001) * max(VIEWPORT_SIZE.y, 64.0));
	VERTEX.x += leaf_hold(sway, pixel, going);
	VERTEX.z += leaf_hold(sway * 0.35, pixel, going);
	VERTEX.xz += gust_push;

	float time_flutter = TIME * flutter_speed + sway_phase_offset * 1.15 + v_leaf_phase;
	float phase_flutter = world_pos.x * 1.5 + world_pos.y * 2.0
		+ sway_phase_offset * 0.61 + v_leaf_phase * 1.7;
	// Churned water makes a leaf shiver; still water lets it hang.
	float flutter = sin(time_flutter + phase_flutter) * flutter_amplitude * dist_fade
		* (0.55 + clamp(turb * 0.9 + local_strength * 0.6, 0.0, 1.6));
	VERTEX.y += leaf_hold(flutter * height_factor * 0.3, pixel, cos(time_flutter + phase_flutter));

	// Articulated stem chain (PlantSkeleton). Unlike the terms above, which
	// displace in instance-local space and therefore scale with each voxel's
	// size and rotation, this is a WORLD-space deflection evaluated from the
	// shared flex weight, so a stem internode and the leaf attached at the
	// same node move together. Cantilever shape: stiff base, compliant tip.
	// chain_bend is the slow CPU-side rest pose (phototropic bow + flow lean
	// + fish brush); the sway phase lags with height so motion travels up.
	if (chain_sway_amp > 0.0 || dot(chain_bend, chain_bend) > 1e-8) {
		float cs = v_flex_weight;
		float cshape = cs * cs * (3.0 - cs) * 0.5;
		vec2 cdir = flow_len > 0.0001 ? flow_xz / flow_len : vec2(0.8, 0.6);
		float cph = TIME * chain_speed + sway_phase_offset - cs * chain_lag
			- v_leaf_phase * 0.45 * chain_desync;
		vec2 cwave = cdir * sin(cph) + vec2(-cdir.y, cdir.x) * sin(cph * 0.71 + 1.3) * 0.35;
		float blade_amp = mix(1.0, 0.8 + 0.4 * fract(v_leaf_phase * 0.159), chain_desync);
		vec2 coff = (chain_bend + cwave * chain_sway_amp * blade_amp * dist_fade) * cshape;
		vec3 mx = MODEL_MATRIX[0].xyz;
		vec3 my = MODEL_MATRIX[1].xyz;
		vec3 mz = MODEL_MATRIX[2].xyz;
		vec3 cvec = vec3(coff.x, 0.0, coff.y);
		VERTEX += vec3(
			dot(mx, cvec) / max(dot(mx, mx), 1e-6),
			dot(my, cvec) / max(dot(my, my), 1e-6),
			dot(mz, cvec) / max(dot(mz, mz), 1e-6));
	}

	// VISUAL_TRUTH #025 — emersed stem voxels shear at the waterline (fauna #024).
	if (iaq_tank_box.x > 0.001) {
		float surface_y = iaq_tank_box.w;
		float above = smoothstep(surface_y - 0.03, surface_y + 0.04, world_pos.y);
		if (above > 0.001) {
			vec3 ax_x = MODEL_MATRIX[0].xyz;
			float sx = max(length(ax_x), 1e-4);
			vec3 shear_dir = ax_x / sx;
			VERTEX += shear_dir * (0.06 * above);
			// One-voxel ghost band right at the line so the stem reads doubled.
			float at_line = 1.0 - smoothstep(0.0, 0.06, abs(world_pos.y - surface_y));
			VERTEX += shear_dir * (0.03 * at_line);
		}
	}
}

void fragment() {
	vec3 n = normalize(NORMAL);
	// World-space normal. The face table, canopy shade, top catch and the
	// dawn rim all used to read the VIEW-space normal as if it were world
	// space, which is right only for a level camera: pitch the camera and the
	// "top" of every leaf moved.
	vec3 n_ws = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float f = iaq_leaf_face_value(n_ws);
	// A ribbon's broad face is its lit face and its edge its darkest line -
	// the reverse of the cube table above.
	if (blade_shade > 0.001) {
		float upright = 1.0 - smoothstep(0.55, 0.85, abs(n_ws.y));
		f = mix(f, 0.86, blade_shade * upright);
	}
	vec3 col = v_inst_color * f * iaq_blade_margin(v_local, blade_shade);
	col *= iaq_leaf_axis_veins(v_local, leaf_axis_veins);
	// Subtle per-leaf botanical variation so overlapping stands separate naturally.
	float blade_var = sin(v_leaf_phase * 3.0);
	float blade_warm = cos(v_leaf_phase * 5.0);
	col *= vec3(1.0 + blade_warm * 0.05, 1.0 + blade_var * 0.06, 1.0 - blade_warm * 0.04);
	// VISUAL_TRUTH #089 — stem-near / inner-canopy leaves read darker than tips.
	float inner_k = (1.0 - v_flex_weight) * (1.0 - v_flex_weight);
	float inner_amt = inner_k * mix(0.26, 0.17, daylight);
	col *= 1.0 - inner_amt;
	col = mix(col, col * vec3(0.66, 0.88, 0.74), inner_amt * 0.60);
	// Sunlit chlorophyll-lime lift on green growing tips (gated off on red plants).
	float tip_lift = smoothstep(0.55, 0.96, v_flex_weight) * daylight * 0.22
		* (1.0 - red_potential * 0.85);
	col = mix(col, col * vec3(1.08, 1.14, 0.88), tip_lift);
	float shadow_k = clamp(1.0 - f, 0.0, 1.0);
	if (dot(iaq_water_body.rgb, vec3(1.0)) > 0.04) {
		col = mix(col, iaq_water_body.rgb * v_inst_color, shadow_k * 0.4);
	}
	float spec = spectrum_bias - 0.5;
	col.g *= 1.0 - spec * 0.22;
	col.r *= 1.0 + spec * 0.16;
	if (dawn_top > 0.001) {
		float low = smoothstep(water_surface_y * 0.70, water_surface_y * 0.28, v_world_pos.y);
		col *= 1.0 - dawn_top * low * 0.7;
	}
	col = apply_category_palette_tint(col, iaq_palette_foliage,
		palette_hue_shift, palette_saturation, palette_warmth, palette_value);
	vec3 anthocyanin = vec3(col.r * 1.55 + 0.24, col.g * 0.22, col.b * 0.58 + 0.08);
	float tipward = mix(0.35, 1.0, smoothstep(0.10, 0.85, v_flex_weight));
	col = mix(col, anthocyanin, red_potential * clamp(v_light_dose * 1.15, 0.30, 1.0) * 0.86 * tipward);
	col = iaq_leaf_aufwuchs(col, v_world_pos, v_local, v_fuzz);
	// Under broad canopies / lily pads — dim lower-facing leaf pixels.
	// Also soften near-surface blades so overlapping tips read as gaps rather
	// than one luminous sheet (HOLISTIC #047).
	if (v_world_pos.y > water_surface_y - 0.85) {
		float near_cap = smoothstep(water_surface_y - 0.85, water_surface_y - 0.05,
			v_world_pos.y);
		float under = step(n_ws.y, -0.15);
		float shade_k = canopy_shade * (0.38 + under * 0.28) * (1.0 - daylight * 0.28);
		vec3 green_shade = col * vec3(0.5, 0.7, 0.48);
		col = mix(col, green_shade, shade_k * near_cap);
		// Stronger midrib/margin so overlapping tips split into highlight +
		// shadow instead of one midtone sheet (HOLISTIC #047).
		col *= mix(1.0, iaq_blade_margin(v_local, 1.0), near_cap * 0.42);
	} else if (n_ws.y < -0.2 && v_world_pos.y > water_surface_y - 1.2) {
		col *= 1.0 - canopy_shade * 0.38 * (1.0 - daylight * 0.35);
	}
	// Bounded two-wave caustic shared with voxel.gdshader. This deliberately
	// stays cheaper than the substrate Worley web and is disabled on low tier.
	if (aquatic_caustic_intensity > 0.001 && v_world_pos.y < water_surface_y - 0.08) {
		vec2 cuv = v_world_pos.xz * 1.12;
		float t = TIME * 0.76 + day_phase_offset * 6.28318;
		float cwave = sin(cuv.x * 2.0 + t) * sin(cuv.y * 1.65 - t * 0.9)
			+ sin((cuv.x + cuv.y) * 1.3 + t);
		float caustics = smoothstep(0.08, 0.75, cwave) * aquatic_caustic_intensity;
		float leaf_up = smoothstep(0.08, 0.55, n_ws.y);
		caustics *= caustic_leaf * leaf_up;
		col += aquatic_light_color * caustics * 0.22;
		float shim = sin(v_world_pos.x * 4.2 + t * 2.1) * aquatic_shimmer * 0.035 * caustic_leaf * leaf_up;
		col += vec3(shim, shim * 0.6, -shim * 0.4);
	}
	// Subsurface rim — thin grazing-angle warm halo. Red plants transmit
	// ruby-magenta anthocyanin light instead of chlorophyll yellow-green.
	vec3 eff_sss = mix(sss_color, vec3(1.0, 0.24, 0.42), red_potential * 0.85);
	float rim = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	float thin_transmission = mix(1.0, 0.28, v_leaf_thickness);
	col = mix(col, col * 0.7 + eff_sss * 0.55,
		rim * sss_strength * daylight * thin_transmission * 0.55);
	// REAL_TANK_FIDELITY #121 — backlit translucency, in world space from
	// the key light and the rear lamp (see foliage_light.gdshaderinc).
	vec4 beam_sample = iaq_beam_at(v_world_pos);
	vec3 key_rgb = (tank_fixture_color * tank_fixture_glow + eff_sss * daylight * 0.35)
		* backlight_boost;
	vec3 lit_col = iaq_leaf_light_sampled(col, v_world_pos, n_ws, CAMERA_POSITION_WORLD,
		thin_transmission, key_rgb, beam_sample.w);
	// Parallel veins show only where light comes through the blade.
	float glow = clamp(dot(lit_col - col, vec3(0.333)) * 3.0, 0.0, 1.0);
	float vein = step(0.78, fract(v_local.x * 3.0 + 0.5)) * blade_shade;
	col = lit_col * (1.0 - vein * glow * 0.2);
	vec3 view_vs = normalize(VIEW);
	col = iaq_leaf_light_read(col, n, n_ws, v_world_pos, CAMERA_POSITION_WORLD, view_vs,
		foliage_light_dir, golden_hour, eff_sss, sss_strength, daylight,
		thin_transmission, wet_sheen_strength, underside_tint, underside_amount);
	if (iridescence > 0.001) {
		float graze = pow(1.0 - abs(dot(n, view_vs)), 2.2);
		col = mix(col, vec3(0.32, 0.55, 0.95), graze * iridescence * 0.55);
	}
	if (tank_fixture_glow > 0.001 && v_world_pos.y < water_surface_y - 0.05) {
		float span = max(water_surface_y - fixture_water_floor, 0.5);
		float depth = clamp((water_surface_y - v_world_pos.y) / span, 0.0, 1.0);
		float wash = (1.0 - depth * 0.7) * tank_fixture_glow;
		float top_catch = smoothstep(0.20, 0.88, n_ws.y);
		col = iaq_leaf_fixture(col, tank_fixture_color, wash, top_catch);
	}
	// Shaped lamp. In an unshaded pipeline nothing responds to a light on
	// its own, so the cone is evaluated here - this is what puts the beam
	// ON the leaves instead of only in the water in front of them.
	col = iaq_beam_light_n_sampled(v_world_pos, n_ws, col, beam_sample);
	iaq_leaf_apply_overhead_shadow(col, v_world_pos, water_surface_y);
	// Extinction acts on the complete reflected/transmitted radiance once.
	col = apply_water_column_ws(col, v_world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = col;
}
