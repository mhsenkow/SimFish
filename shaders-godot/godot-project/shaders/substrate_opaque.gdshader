shader_type spatial;
render_mode unshaded, cull_back;

uniform vec4 albedo : source_color = vec4(1.0, 1.0, 1.0, 1.0);
// 1=gravel 2=aquasoil 3=sand 4=eco 5=peat — matches TerrainVoxelGrid.CellMaterial
uniform int material_id = 0;
// Region-density variation. Real substrate beds aren't uniformly
// speckled — fine vs coarse grain patches break up the tile pattern.
// See substrate_caustic.gdshader — lowered with the palette lock so grain
// stays sub-rung (VISUAL_DIRECTIONS #5/#7).
uniform float grain_variation : hint_range(0.0, 1.0) = 0.22;
// Hardscape contact-shadow AO. Legacy point proxies (occluder merge + fallback).
// xyz = footprint center, w = radius.
uniform vec4 contact_ao_points[12];
// VISUAL_TRUTH #063 — projected hardscape footprints (2–4 capsules per piece).
uniform vec4 hardscape_shadow_pos[32];
uniform vec4 hardscape_shadow_dir_len[32];
uniform int hardscape_shadow_count = 0;
// VISUAL_TRUTH #061 — fish substrate shadows (capsules along heading).
uniform vec4 blob_shadow_points[32];
uniform vec4 blob_shadow_dir_len[32];
uniform int blob_shadow_count = 0;
uniform float blob_shadow_gain : hint_range(0.0, 1.5) = 1.0;
uniform vec2 sun_shadow_offset = vec2(0.0);
uniform float shadow_clarity : hint_range(0.0, 1.0) = 1.0;
uniform float shadow_dusk : hint_range(0.0, 1.0) = 0.0;
uniform float palette_hue_shift : hint_range(-0.5, 0.5) = 0.0;
uniform float palette_saturation : hint_range(0.5, 1.5) = 1.0;
uniform float palette_warmth : hint_range(-1.0, 1.0) = 0.0;
uniform float palette_value : hint_range(0.7, 1.3) = 1.0;
// Per-profile direct-beam response — bright sand blooms, dark soil stays matte
// (VISUAL_TRUTH #168). VoxelMat sets this from material_id; 1 = neutral.
uniform float beam_response : hint_range(0.4, 1.8) = 1.0;

// REAL_TANK_FIDELITY §A — stratified cross-section at the glass.
// World-space bed bounds; side faces sample depth to paint soil under cap.
uniform float bed_bottom_y = 0.0;
uniform float bed_top_y = 1.6;
uniform float cap_fraction : hint_range(0.05, 0.95) = 0.42;
uniform vec4 soil_color : source_color = vec4(0.10, 0.07, 0.05, 1.0);
uniform vec4 cap_color : source_color = vec4(0.55, 0.50, 0.42, 1.0);
uniform float boundary_wave : hint_range(0.0, 0.5) = 0.18;
uniform float mix_band : hint_range(0.0, 0.5) = 0.30;
uniform float anoxic_darken : hint_range(0.0, 1.0) = 0.55;
uniform float grain_population : hint_range(0.0, 1.0) = 0.85;
uniform float root_density : hint_range(0.0, 1.0) = 0.0;
uniform float tunnel_strength : hint_range(0.0, 1.0) = 0.0;
uniform float detritus_amount : hint_range(0.0, 1.0) = 0.25;
uniform float bed_age : hint_range(0.0, 1.0) = 0.35;
// VISUAL_TRUTH #169 — cap patina deepens over established months.
uniform float tank_age_months : hint_range(0.0, 24.0) = 0.0;
uniform float wet_line_y = 99.0;
// Low-water / emersed band reads against the live surface (VISUAL_TRUTH #162).
uniform float water_surface_y = 6.0;
uniform float glass_contact : hint_range(0.0, 1.0) = 0.7;
uniform float gas_pocket : hint_range(0.0, 1.0) = 0.15;
uniform float slope_hint : hint_range(0.0, 1.0) = 0.0;
uniform float path_strength : hint_range(0.0, 1.0) = 0.0;
// VISUAL_TRUTH #093 — 0=rectangular (off), 1=sphere bowl, 2=cylinder (lens caustic on floor).
uniform float curved_vessel_shape : hint_range(0.0, 3.0) = 0.0;

// ---- Canopy shade (VISUAL_DIRECTIONS #4) ----
// Plants shading the floor beneath them. canopy_density.gd already builds this
// 16x8 R-float map every three seconds and, until now, handed it only to the
// god-ray material — so the beams dimmed under the canopy while the substrate
// they landed on did not. Same convention as god_ray.gdshader: bounds are
// (min xz, size xz), and a strength of 0 skips the sample entirely, which also
// keeps an unbound sampler (white, i.e. full shade) from blacking the floor.
uniform sampler2D canopy_density_tex : filter_linear, repeat_disable;
uniform vec4 canopy_bounds = vec4(-7.5, -3.5, 15.0, 7.0);
uniform float canopy_shade : hint_range(0.0, 1.0) = 0.0;
#include "res://shaders/substrate_grain.gdshaderinc"
#include "res://shaders/palette_tint.gdshaderinc"
#include "res://shaders/beam_cone.gdshaderinc"
#include "res://shaders/surface_field.gdshaderinc"
#include "res://shaders/backlight.gdshaderinc"
#include "res://shaders/soft_shadow.gdshaderinc"

// VISUAL_TRUTH #352 / GlintBudget — same sparse threshold as water.gdshader #054.
const float IAQ_OPEN_GLINT_THRESHOLD = 0.9962;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float hash31(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

vec3 apply_material_grain(vec3 col, vec3 n, int mat_id, vec3 world_pos, float variation) {
	vec2 xz = world_pos.xz * 3.5;
	float patch = sg_grain_neighborhood(world_pos.xz);
	float region_hash = sg_grain_neighborhood(world_pos.xz * 0.65 + vec2(3.7, 1.9));
	float density_mod = mix(1.0, region_hash * 1.3 + 0.35, variation);
	density_mod *= mix(1.0, 0.86 + patch * 0.28, variation);
	col *= mix(1.0, mix(0.94, 1.07, patch), variation * 0.38);
	if (mat_id == 3) {
		float speck = step(0.78, hash21(floor(xz * 6.0)));
		col = mix(col, col * 1.18, speck * 0.35 * density_mod);
		// VISUAL_TRUTH #160 — near-black blasting sand: rare single-cell glints.
		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		if (luma < 0.22) {
			float spark = step(0.986, hash21(floor(world_pos.xz * 11.0) + 5.3));
			col = mix(col, col + vec3(0.40, 0.43, 0.48), spark * 0.62 * density_mod);
		}
	} else if (mat_id == 1) {
		float chip = step(0.62, hash21(floor(xz * 2.5)));
		float coarse = step(0.55, hash21(floor(xz * 1.1) + 9.7));
		float coarse_chip = step(0.74, hash21(floor(xz * 1.1) + 3.4)) * coarse;
		col = mix(col, col * 0.82 + vec3(0.08, 0.09, 0.12), chip * 0.45 * density_mod);
		col = mix(col, col * 0.72 + vec3(0.12, 0.13, 0.16), coarse_chip * 0.35 * density_mod);
		// VISUAL_TRUTH #161 — porous clay gravel: warm gaps darken slightly.
		float pore = step(0.70, hash21(floor(world_pos.xz * 4.2 + world_pos.y * 1.6) + 1.9));
		col *= mix(1.0, 0.80, pore * 0.22 * smoothstep(0.18, 0.32, col.r - col.b));
	} else if (mat_id == 2) {
		float fleck = step(0.7, hash21(floor(xz * 4.0) + 0.31));
		col = mix(col, col * 0.88 + vec3(0.06, 0.03, 0.0), fleck * 0.3 * density_mod);
	} else if (mat_id == 5) {
		float streak = smoothstep(0.45, 0.85, sin(xz.x * 2.1 + xz.y * 1.7) * 0.5 + 0.5);
		col = mix(col, col * 0.75 + vec3(0.04, 0.02, 0.0), streak * 0.25);
	} else if (mat_id == 4) {
		float spark = step(0.88, hash21(floor(xz * 5.0) + 1.7));
		col = mix(col, col + vec3(0.12, 0.08, 0.14), spark * 0.4 * density_mod);
	}
	return col;
}

// Base-corner grounding — analytic darkening where the bed meets the glass floor
// (VISUAL_TRUTH #077).
// VISUAL_TRUTH #088 — trim/rim shadow strip on the bed perimeter at high sun.
float substrate_noon_perimeter_band(vec3 world_pos) {
	if (iaq_tank_box.x <= 0.001 || iaq_sun_light.w <= 0.001) {
		return 1.0;
	}
	float elev = smoothstep(0.52, 0.90, clamp(-iaq_sun_light.y, 0.0, 1.0));
	if (elev <= 0.001) {
		return 1.0;
	}
	vec2 half_ext = iaq_tank_box.xy;
	vec2 inset = half_ext - abs(world_pos.xz);
	float edge_dist = min(inset.x, inset.y);
	float band = smoothstep(0.38, 0.12, edge_dist);
	band *= 1.0 - smoothstep(0.0, 0.055, edge_dist);
	return 1.0 - elev * band * 0.20;
}

float tank_corner_ao(vec3 world_pos, vec3 n) {
	if (iaq_tank_box.x <= 0.001) {
		return 1.0;
	}
	vec2 half_ext = iaq_tank_box.xy;
	vec2 inset = half_ext - abs(world_pos.xz);
	float corner_dist = min(inset.x, inset.y);
	float at_corner = smoothstep(0.50, 0.0, corner_dist);
	float floor_y = iaq_tank_box.z;
	float near_floor = smoothstep(floor_y + 0.55, floor_y + 0.04, world_pos.y);
	float top_face = smoothstep(0.58, 0.78, n.y);
	float side_face = (1.0 - top_face) * (1.0 - smoothstep(0.38, 0.68, abs(n.y)));
	float junction = max(top_face, side_face * 0.70);
	return 1.0 - at_corner * near_floor * junction * 0.26;
}

float compute_contact_ao_disks(vec3 world_pos) {
	float ao = 1.0;
	for (int i = 0; i < 12; i++) {
		vec4 p = contact_ao_points[i];
		if (p.w < 0.001) {
			continue;
		}
		vec2 d = vec2(world_pos.x - p.x, world_pos.z - p.z);
		float dist2 = dot(d, d);
		float n_d2 = dist2 / max(p.w * p.w, 0.001);
		ao = min(ao, mix(0.60, 1.0, clamp(n_d2, 0.0, 1.0)));
	}
	return ao;
}

float compute_hardscape_footprint_ao(vec3 world_pos) {
	if (hardscape_shadow_count <= 0) {
		return compute_contact_ao_disks(world_pos);
	}
	float occ = soft_shadow_capsules(
		world_pos.xz, hardscape_shadow_pos, hardscape_shadow_dir_len,
		hardscape_shadow_count, 0.68);
	return clamp(1.0 - occ * 0.42, 0.55, 1.0);
}

float compute_substrate_fish_blob_shadow(vec3 world_pos) {
	if (blob_shadow_count <= 0 || blob_shadow_gain <= 0.001) {
		return 1.0;
	}
	vec2 xz = world_pos.xz;
	float occ = 0.0;
	bool have = false;
	const float UNION_K = 0.14;
	int max_i = min(blob_shadow_count, 32);
	for (int i = 0; i < 32; i++) {
		if (i >= max_i) {
			break;
		}
		vec4 p = blob_shadow_points[i];
		if (p.w < 0.001) {
			continue;
		}
		vec4 dl = blob_shadow_dir_len[i];
		float height = max(p.y - world_pos.y, 0.0);
		float span = max(water_surface_y - world_pos.y, 0.4);
		float rel_h = height / span;
		float radius = p.w * (1.0 + height * 0.35);
		radius *= mix(1.0, 1.45, clamp(rel_h, 0.0, 0.6));
		float softness = mix(0.55, 1.0, clamp(rel_h, 0.0, 1.0));
		float strength = 0.42 * blob_shadow_gain * clamp(1.0 - height * 0.12, 0.25, 1.0);
		strength *= 1.0 - smoothstep(0.60, 0.85, rel_h);
		strength *= shadow_clarity;
		vec2 shadow_ctr = vec2(p.x, p.z) + sun_shadow_offset * clamp(rel_h, 0.0, 1.0);
		vec2 heading = dl.xy;
		float half_len = dl.z;
		float cap = soft_shadow_ellipse(xz, shadow_ctr, heading, half_len, radius, softness);
		float local = strength * cap;
		if (!have) {
			occ = local;
			have = true;
		} else {
			occ = soft_shadow_union(occ, local, UNION_K);
		}
	}
	return clamp(1.0 - occ, 0.0, 1.0);
}

// Discrete pebble palette for Tank-A-style gravel (cream/tan/slate/rust/black/quartz).
float substrate_water_line_y() {
	return wet_line_y < 98.0 ? wet_line_y : water_surface_y;
}

// VISUAL_TRUTH #093 — curved glass focuses the beam into a bright stripe beside the axis.
float iaq_curved_lens_caustic(vec3 world_pos, float shape_id, float beam_k) {
	if (shape_id < 0.5) {
		return 0.0;
	}
	vec2 beam_tan = vec2(1.0, 0.0);
	if (iaq_beam_axis.w > 0.5) {
		vec3 ax = iaq_beam_axis.xyz;
		float ax_len = length(ax);
		if (ax_len > 1e-4) {
			beam_tan = normalize(vec2(ax.x, ax.z));
		}
	} else {
		vec2 bd = vec2(iaq_beam_dir.x, iaq_beam_dir.z);
		if (length(bd) > 0.02) {
			beam_tan = normalize(bd);
		}
	}
	vec2 bitan = vec2(-beam_tan.y, beam_tan.x);
	float along = dot(world_pos.xz, beam_tan);
	float radial = length(world_pos.xz);
	float lens_shift = (shape_id < 1.5 ? 0.26 : 0.18)
		* sin(radial * 0.42 + along * 0.11 + 0.7);
	float across = dot(world_pos.xz, bitan) - lens_shift;
	float w_across = shape_id < 1.5 ? 0.16 : 0.12;
	float stripe = exp(-(across * across) / (w_across * w_across));
	stripe *= smoothstep(0.28, 0.88, beam_k);
	float chop = 0.68 + 0.32 * sin(along * 6.2 - TIME * 1.35 + radial * 0.55);
	return stripe * chop;
}

// Wet-dry boundary on emersed substrate — darker gloss below, pale matte above (#162).
vec3 apply_wet_dry_line(vec3 col, vec3 world_pos, float soil_blend) {
	float wl = substrate_water_line_y();
	if (wl > 98.0) {
		return col;
	}
	float band = 1.0 - smoothstep(0.0, 0.11, abs(world_pos.y - wl));
	float below = 1.0 - smoothstep(wl - 0.14, wl + 0.05, world_pos.y);
	float above = smoothstep(wl - 0.06, wl + 0.15, world_pos.y);
	float k = (1.0 - soil_blend * 0.50);
	col = mix(col, col * 0.52 + vec3(0.02, 0.025, 0.03), band * below * 0.68 * k);
	col += vec3(0.045, 0.050, 0.060) * band * below * k * 0.38;
	col = mix(col, col * 1.26 + vec3(0.09, 0.08, 0.05), above * 0.72 * k);
	col *= mix(1.0, 0.88, above * 0.32 * k);
	return col;
}

vec3 grain_palette_sample(float h) {
	if (h < 0.14) {
		return vec3(0.86, 0.80, 0.68);
	} else if (h < 0.30) {
		return vec3(0.72, 0.62, 0.48);
	} else if (h < 0.48) {
		return vec3(0.42, 0.44, 0.48);
	} else if (h < 0.62) {
		return vec3(0.58, 0.38, 0.28);
	} else if (h < 0.78) {
		return vec3(0.18, 0.16, 0.15);
	} else if (h < 0.90) {
		return vec3(0.78, 0.82, 0.86);
	}
	return vec3(0.55, 0.52, 0.46);
}

vec3 stratified_bed_color(vec3 world_pos, vec3 n, vec3 base_col, float grain_dist) {
	float nominal_bed_h = max(bed_top_y - bed_bottom_y, 0.05);
	// Local surface height hint from slope — banks higher at back/left.
	float local_top = bed_top_y + slope_hint * (
		(world_pos.z * -0.08) + (world_pos.x * -0.04)
		+ sg_vnoise(world_pos.x * 0.65 + world_pos.z * 0.45) * 0.08);
	// VISUAL_TRUTH #166 — strata depth follows this column, not the tank-wide span.
	float column_h = max(local_top - bed_bottom_y, 0.05);
	float bed_h = column_h;
	float depth_frac = clamp((local_top - world_pos.y) / bed_h, 0.0, 1.0);
	float strata_k = clamp(column_h / nominal_bed_h, 0.08, 1.0);

	// Wavy soil/cap boundary: smooth noise along the glass, so it wanders
	// instead of stepping every 1.2 units (substrate_grain.gdshaderinc).
	float wave = sg_boundary_wave(world_pos) * 1.6 * strata_k;
	float cap_split = cap_fraction + wave * boundary_wave * cap_fraction;
	cap_split = clamp(cap_split, 0.08, 0.92);

	float mix_w = mix_band * cap_fraction * strata_k;
	float soil_w = smoothstep(cap_split - mix_w, cap_split + mix_w, depth_frac);
	soil_w *= smoothstep(0.08, 0.44, column_h);

	vec3 soil = soil_color.rgb;
	// Mostly the cap's own tone: at 0.35 each 0.4-unit terrain voxel's own
	// albedo showed through as a block.
	vec3 cap = mix(cap_color.rgb, base_col, 0.12);

	// VISUAL_TRUTH #159 — oolite / bright aragonite: patchy pockets via #139 mask.
	float cap_luma = dot(cap_color.rgb, vec3(0.299, 0.587, 0.114));
	if (cap_luma > 0.58) {
		float oolite_patch = sg_grain_neighborhood(world_pos.xz);
		float bright_pocket = smoothstep(0.50, 0.82, oolite_patch);
		float dull_zone = 1.0 - smoothstep(0.20, 0.46, oolite_patch);
		cap *= mix(1.0, 1.10, bright_pocket * 0.34);
		cap *= mix(1.0, 0.90, dull_zone * 0.20);
	}

	// Age olives the cap and enriches the lower layer toward a warm dark brown.
	// Bright aragonite sand (material_id == 3) shell-stains warm cream instead of
	// olive-greening into the reef palette's gray ramp.
	bool aragonite_sand = (material_id == 3 && cap_luma > 0.58);
	if (aragonite_sand) {
		cap = mix(cap, cap * vec3(0.96, 0.94, 0.88), bed_age * 0.35);
		float cap_patina = clamp(tank_age_months / 24.0, 0.0, 1.0);
		cap = mix(cap, cap * vec3(0.96, 0.93, 0.88) + vec3(0.015, 0.010, 0.0), cap_patina * 0.25);
	} else {
		cap = mix(cap, cap * vec3(0.78, 0.82, 0.68), bed_age * 0.55);
		float cap_patina = clamp(tank_age_months / 24.0, 0.0, 1.0);
		cap = mix(cap, cap * vec3(0.86, 0.82, 0.76) + vec3(0.025, 0.012, 0.0), cap_patina * 0.48);
	}
	vec3 rich = vec3(0.18, 0.10, 0.05);
	soil = mix(soil, mix(soil * 0.58, rich, 0.62), bed_age * smoothstep(0.22, 0.85, depth_frac));

	// Anoxic patches: dark grey pockets deep in a thick bed, not a flat shade.
	// VISUAL_TRUTH #171 — shallow columns (< 3 cells ~0.96 world units) stay aerobic.
	float column_deep = smoothstep(0.90, 0.98, column_h);
	float anoxic_n = sg_vnoise(world_pos.x * 0.55 + world_pos.z * 0.4) * 0.5 + 0.5;
	float anoxic_patch = smoothstep(0.58, 0.84, anoxic_n);
	soil *= mix(1.0, 0.36, anoxic_darken * anoxic_patch * smoothstep(0.48, 0.95, depth_frac) * column_deep);

	vec3 col = mix(cap, soil, soil_w);
	float slope_facing = clamp(dot(n, normalize(vec3(0.4, 0.82, 0.28))), 0.0, 1.0);
	float hollow = smoothstep(0.08, 0.62, depth_frac);
	float slope_k = clamp(slope_hint, 0.0, 1.0);
	col *= mix(1.0, mix(0.74, 1.18, slope_facing) * mix(1.0, 0.78, hollow), slope_k);

	// Grains on vertical faces at the glass: packed rounded gravel in the
	// cap, scattered down into the soil through the mixing band and
	// thinning with depth (snails and roots working the layers together),
	// sand specks in the soil below.
	bool side = abs(n.y) < 0.55;
	// Face-aligned coordinates: the bed at the glass is stair-stepped, and a
	// sheared x + z mix smeared grains diagonally across the steps.
	vec2 q = abs(n.z) >= abs(n.x) ? vec2(world_pos.x, world_pos.y)
		: vec2(world_pos.z, world_pos.y);
	if (side && grain_population > 0.01) {
		float coarse_base = mix(0.15, 0.09, smoothstep(0.0, cap_split, depth_frac));
		// Vary the blend of fixed grain scales. Dividing a long face by
		// a changing pitch shears the gravel into stripes toward both ends.
		float pitch_hint = sg_grain_patch_size(coarse_base, world_pos.xz, grain_variation);
		float fine_mix = mix(0.46, 0.14, smoothstep(0.08, 0.16, pitch_hint));
		float coarse = 0.15;
		vec3 gap = aragonite_sand ? mix(soil, cap * 0.78, 0.65) : mix(soil, cap * 0.32, 0.5);
		vec3 g_mid = aragonite_sand ? vec3(0.88, 0.84, 0.75) : grain_palette_sample(0.25);
		vec3 g_dark = aragonite_sand ? vec3(0.80, 0.75, 0.66) : grain_palette_sample(0.40);
		vec3 f_mid = aragonite_sand ? vec3(0.92, 0.88, 0.80) : grain_palette_sample(0.55);
		vec3 f_dark = aragonite_sand ? vec3(0.83, 0.78, 0.69) : grain_palette_sample(0.70);
		vec3 gravel = sg_gravel(q, gap, cap_color.rgb * 1.08, g_mid, g_dark, coarse);
		// HOLISTIC #062 — third fine pass breaks dual-scale periodicity at glass.
		vec3 fine = sg_gravel(q + vec2(0.19, -0.07), gap, cap_color.rgb * 0.95,
			f_mid, f_dark, coarse * 0.52);
		gravel = mix(gravel, fine, fine_mix);
		// Keep gravel within the local cap's colour family in wide shots.
		float distant = smoothstep(5.0, 16.0, grain_dist);
		gravel = mix(gravel, cap, 0.32 * distant);
		// Below the boundary, grains survive in proportion to how far the
		// mixing has reached.
		float below = clamp((depth_frac - cap_split) / max(mix_w * 2.2, 0.05), 0.0, 1.0);
		float keep = 1.0 - smoothstep(0.0, 1.0, below);
		float scatter = step(1.0 - keep * 0.85, sg_hash(floor(q / coarse) + 21.0));
		float gravel_w = mix(1.0, scatter, step(0.001, below)) * min(grain_population, 0.92);
		col = mix(col, gravel, gravel_w * (1.0 - soil_w * 0.15));
		// Fine sand specks in the soil.
		float spk = step(0.93, sg_hash(floor(q * 26.0)));
		col = mix(col, cap_color.rgb * (aragonite_sand ? 0.92 : 0.7),
			spk * soil_w * mix(0.55, 0.18, distant));
		// Rounded river pebbles pressed against the glass (jittered ellipse, not a square tile).
		vec2 p_uv = q * 2.1 + vec2(4.0, 1.7);
		vec2 p_cell = floor(p_uv);
		vec2 p_f = fract(p_uv);
		float p_present = step(0.91, sg_hash(p_cell + 4.0));
		vec2 p_ctr = vec2(0.30 + sg_hash(p_cell + 11.3) * 0.40, 0.30 + sg_hash(p_cell + 17.9) * 0.40);
		vec2 p_d = (p_f - p_ctr) * vec2(1.0, 1.38);
		float p_dist = length(p_d);
		float p_rad = 0.22 + sg_hash(p_cell + 23.1) * 0.14;
		float pebble = p_present * (1.0 - smoothstep(p_rad * 0.65, p_rad, p_dist));
		vec3 pebble_col = aragonite_sand ? vec3(0.91, 0.87, 0.79)
			: grain_palette_sample(sg_hash(p_cell));
		pebble_col *= mix(1.06, 0.82, clamp(p_dist / max(p_rad, 0.01), 0.0, 1.0));
		col = mix(col, pebble_col, pebble * grain_population * (aragonite_sand ? 0.50 : 0.78));
		// Wet-dark contact where grains press the glass.
		float contact_floor = aragonite_sand ? 0.88 : 0.62;
		col *= mix(1.0, contact_floor, glass_contact * 0.85 * (1.0 - soil_w));
	}

	// Roots against the glass: delicate earthy filaments wandering down through
	// the soil — muted tan-ochre so they read as organic roots, not bright streaks.
	if (side && root_density > 0.01 && soil_w > 0.25) {
		float base_lane = floor(q.x * 5.2);
		float wander = sin(q.y * 2.9 + base_lane * 1.7) * 0.38
			+ sin(q.y * 6.3 + base_lane * 4.1) * 0.14;
		float rx = q.x * 5.2 + wander;
		float lane = floor(rx);
		float present = step(sg_hash(vec2(lane, 3.3)), root_density * 0.52);
		float thin = 1.0 - smoothstep(0.018, 0.052, abs(fract(rx) - 0.5));
		float run = smoothstep(0.05, 0.28, sg_vnoise(q.y * 1.6 + lane * 3.1));
		float depth_fade = 1.0 - smoothstep(0.75, 0.98, depth_frac);
		vec3 root_col = vec3(0.46, 0.39, 0.28);
		col = mix(col, root_col, present * thin * run * depth_fade * soil_w * 0.56);
	}

	// MTS tunnels — pale voids in soil.
	if (side && tunnel_strength > 0.01 && soil_w > 0.4) {
		float lane_z = floor(world_pos.z * 1.6);
		float along = fract(world_pos.x * 0.85 + lane_z * 0.31);
		float tube = 1.0 - smoothstep(0.0, 0.07, abs(fract(world_pos.y * 2.8 + lane_z * 0.2) - 0.5));
		float run = step(0.42, hash31(floor(vec3(world_pos.x * 0.35, world_pos.y, lane_z))));
		float tunnel = tube * run * step(0.18, along) * step(along, 0.82);
		col = mix(col, col * 1.55 + vec3(0.10, 0.08, 0.05), tunnel * tunnel_strength * 0.8);
	}

	// Detritus in grain interstices, plus a thin dark line along the bed top.
	if (detritus_amount > 0.01) {
		float det = step(0.91, hash21(floor(world_pos.xz * 8.0 + world_pos.y * 3.0)));
		col = mix(col, col * 0.45, det * detritus_amount * (1.0 - soil_w * 0.3));
		if (side) {
			float det_line = 1.0 - smoothstep(0.0, 0.045, depth_frac);
			col = mix(col, col * vec3(0.28, 0.24, 0.18), det_line * detritus_amount);
		}
	}

	// Gas pockets — small pale bubbles trapped against the glass.
	if (side && gas_pocket > 0.01 && soil_w > 0.55) {
		vec3 cell = floor(world_pos * 1.7);
		float gp = step(0.972 - gas_pocket * 0.04, hash31(cell));
		float round = 1.0 - smoothstep(0.08, 0.22, length(fract(world_pos * 1.7) - 0.5));
		col = mix(col, vec3(0.84, 0.88, 0.80), gp * round * gas_pocket);
	}

	col = apply_wet_dry_line(col, world_pos, soil_w);

	return col;
}

// World position for the water-column extinction below — the substrate is
// the deepest surface in the tank and has to recede with everything else,
// or the floor stays bright while the water above it goes blue.
varying vec3 v_wpos;

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Classify the bed in world space so orbiting keeps the same top,
	// cross-section, grain axis and contact shadows.
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	bool aragonite_face = (material_id == 3 && dot(cap_color.rgb, vec3(0.299, 0.587, 0.114)) > 0.58);
	float f;
	if (n.y > 0.7) {
		f = 1.00;
	} else if (n.y < -0.7) {
		f = 0.50;
	} else if (abs(n.x) > 0.7) {
		f = aragonite_face ? 0.94 : 0.82;
	} else {
		f = aragonite_face ? 0.90 : 0.68;
	}
	vec3 world_pos = v_wpos;
	vec3 col = albedo.rgb * f;
	if (n.y > 0.7) {
		vec2 bed_cell = floor(world_pos.xz * 9.0);
		float bed_hash = hash21(bed_cell + floor(world_pos.y * 14.0));
		col *= mix(0.94, 1.06, bed_hash);
	}
	col = apply_category_palette_tint(col, iaq_palette_substrate,
		palette_hue_shift, palette_saturation, palette_warmth, palette_value);
	float grain_dist = length(CAMERA_POSITION_WORLD - world_pos);
	float grain_far = grain_variation * mix(1.0, 0.28, smoothstep(6.0, 18.0, grain_dist));
	col = apply_material_grain(col, n, material_id, world_pos, grain_far);

	// Stratified cross-section — strongest on vertical faces at the glass.
	col = stratified_bed_color(world_pos, n, col, grain_dist);

	if (n.y > 0.7) {
		float cap_luma = dot(cap_color.rgb, vec3(0.299, 0.587, 0.114));
		if (cap_luma > 0.58 && material_id == 3) {
			float oolite_patch = sg_grain_neighborhood(world_pos.xz);
			float bright_pocket = smoothstep(0.48, 0.80, oolite_patch);
			float dull_zone = 1.0 - smoothstep(0.22, 0.48, oolite_patch);
			col *= mix(1.0, 1.08, bright_pocket * 0.30);
			col *= mix(1.0, 0.91, dull_zone * 0.16);
		}
		float depth_z = clamp((world_pos.z + 8.0) / 16.0, 0.0, 1.0);
		float patch = sg_grain_neighborhood(world_pos.xz);
		float coarse = mix(1.35, 0.75, depth_z) * mix(0.76, 1.28, patch * grain_variation + (1.0 - grain_variation));
		vec2 xz_c = world_pos.xz * (3.5 * coarse);
		float speck = step(0.88, hash21(floor(xz_c * 6.0)));
		col = mix(col, col * 1.16, speck * 0.28);
		// Recess the narrow perimeter at the glass, keeping the centre lit.
		vec2 bounds = iaq_tank_box.x > 0.001 ? iaq_tank_box.xy : vec2(8.0, 4.0);
		vec2 edge = smoothstep(bounds - vec2(1.0, 0.8), bounds, abs(world_pos.xz));
		col *= 1.0 - max(edge.x, edge.y) * 0.16;
		col = sg_sand_path(col, world_pos, path_strength);
		col *= compute_hardscape_footprint_ao(world_pos);
		float blob_shade = compute_substrate_fish_blob_shadow(world_pos);
		col *= blob_shade;
		col = mix(col, col * vec3(1.15, 0.86, 0.62), (1.0 - blob_shade) * shadow_dusk);
		col *= substrate_noon_perimeter_band(world_pos);
	}
	col *= tank_corner_ao(world_pos, n);
	if (abs(n.y) < 0.72) {
		// Along the face and up it: keyed on xz alone this drew vertical
		// stripes down the front glass.
		vec2 bcell = floor(vec2(world_pos.x + world_pos.z, world_pos.y) * 10.0);
		float bayer = fract(sin(dot(bcell, vec2(12.9898, 78.233))) * 43758.5453);
		col = mix(col * 0.86, col * 1.07, step(0.5, bayer));
	}
	// Water column — deepest surface in the tank, so it recedes the most.
	col = apply_water_column_ws(col, v_wpos, CAMERA_POSITION_WORLD);
	// Analytic fixture cone — the only light model an unshaded pipeline has.
	// See shaders/beam_cone.gdshaderinc (VISUAL_DIRECTIONS #1).
	vec3 pre_beam = col;
	vec4 beam_sample = iaq_beam_at(v_wpos);
	col = iaq_beam_light_n_sampled(v_wpos, n, col, beam_sample);
	float direct = beam_sample.w * max(iaq_beam_cone.w, 0.0);
	{
		float albedo_luma = dot(pre_beam, vec3(0.299, 0.587, 0.114));
		float profile = beam_response
			* mix(0.94, 1.08, smoothstep(0.16, 0.70, albedo_luma));
		vec3 beam_delta = col - pre_beam;
		col = pre_beam + beam_delta * mix(1.0, profile, clamp(direct * 1.35, 0.0, 1.0));
	}
	// VISUAL_TRUTH #091 — bright sand: rare specular winks on caustic peaks (#021 / #054).
	if (curved_vessel_shape > 0.5 && n.y > 0.7 && direct > 0.35) {
		float lens_hot = iaq_curved_lens_caustic(world_pos, curved_vessel_shape, direct);
		vec3 lamp_stripe = mix(pre_beam, vec3(0.92, 0.96, 1.0), 0.42);
		col += lamp_stripe * lens_hot * direct * 0.22;
	}
	if (material_id == 3 && n.y > 0.7 && direct > 0.52) {
		float sand_luma = dot(pre_beam, vec3(0.299, 0.587, 0.114));
		if (sand_luma > 0.44) {
			vec4 caust_field = iaq_surface_caustic_field(world_pos.xz);
			float peak = smoothstep(1.05, 1.42, caust_field.b) * caust_field.a;
			vec2 glint_cell = floor(world_pos.xz * 22.0 + vec2(caust_field.b * 0.18));
			float gh = hash21(glint_cell);
			float rare = step(IAQ_OPEN_GLINT_THRESHOLD, gh);
			float twinkle = 0.38 + 0.62 * sin(TIME * 4.6 + gh * 13.0);
			col += vec3(0.90, 0.95, 1.0) * rare * twinkle * peak * direct * 0.38;
		}
	}
	if (canopy_shade > 0.001) {
		vec2 canopy_uv = (v_wpos.xz - canopy_bounds.xy) / max(canopy_bounds.zw, vec2(0.01));
		float canopy = texture(canopy_density_tex,
			clamp(canopy_uv, vec2(0.0), vec2(1.0))).r;
		col *= 1.0 - canopy * canopy_shade;
	}
	col = iaq_backlight_light(col, v_wpos, n, CAMERA_POSITION_WORLD);
	ALBEDO = col;
}
