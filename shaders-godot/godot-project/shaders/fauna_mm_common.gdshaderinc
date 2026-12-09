// Shared body of the fauna MultiMesh shaders. Two front files include this:
//   voxel_fauna_mm.gdshader      — per-pivot batches; the pivot node moves the
//                                  whole MultiMesh, MODEL_MATRIX is the voxel's
//                                  world transform.
//   voxel_fauna_skinned.gdshader — shared species batches (GPU bone palette);
//                                  instances are STATIC in bone-local space and
//                                  the vertex stage composes the bone matrix
//                                  fetched from fauna_bone_tex.
#include "res://shaders/look_globals.gdshaderinc"

// Both share every uniform, the INSTANCE_CUSTOM contract, the vertex wave
// displacement, and the whole fragment stage, so a fish looks identical
// whichever batch path admitted it.

uniform float color_vibrancy : hint_range(0.5, 2.0) = 1.24;
uniform float aquatic_caustic_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float water_surface_y = 99.0;
uniform vec3 aquatic_light_color : source_color = vec3(0.55, 0.75, 0.95);
uniform float aquatic_shimmer : hint_range(0.0, 1.0) = 0.0;
uniform float day_phase_offset = 0.0;
uniform float plant_bounce : hint_range(0.0, 1.0) = 0.0;
uniform float spectrum_bias : hint_range(0.0, 1.0) = 0.5;
uniform float dawn_top : hint_range(0.0, 1.0) = 0.0;
uniform float tank_fixture_glow : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tank_fixture_color : source_color = vec3(1.0, 0.94, 0.82);
uniform float fixture_water_floor = 0.0;
uniform float belly_flash : hint_range(0.0, 1.0) = 0.0;
uniform float bioluminescence : hint_range(0.0, 1.0) = 0.0;
uniform vec3 biolum_color : source_color = vec3(0.65, 0.85, 1.0);
uniform vec3 fluoro_color : source_color = vec3(0.0);
uniform float fluoro_amount : hint_range(0.0, 2.0) = 0.0;
uniform float room_haze_strength : hint_range(0.0, 1.0) = 0.0;
// Aerial-perspective target for room geometry. Dark on purpose: distance
// pushes a surface toward the ambient it sits in, and in a room whose
// brightest object is meant to be the tank that ambient is dark. A warm
// near-white here is what erased the room value ladder (VISUAL_DIRECTIONS #2)
// — VoxelMat.update_room_haze now caps whatever is written.
uniform vec3 room_haze_color : source_color = vec3(0.20, 0.18, 0.17);
uniform float room_haze_near : hint_range(0.0, 40.0) = 8.0;
uniform float room_haze_far : hint_range(2.0, 80.0) = 28.0;
uniform float palette_hue_shift : hint_range(-0.5, 0.5) = 0.0;
uniform float palette_saturation : hint_range(0.5, 1.5) = 1.0;
uniform float palette_warmth : hint_range(-1.0, 1.0) = 0.0;
uniform float palette_value : hint_range(0.7, 1.3) = 1.0;
uniform float sss_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec3 sss_color : source_color = vec3(1.0, 0.85, 0.62);
uniform float irid_strength : hint_range(0.0, 1.0) = 0.0;
uniform float metallic_strength : hint_range(0.0, 1.0) = 0.0;
uniform float fin_translucency : hint_range(0.0, 1.0) = 0.0;
uniform float fauna_rim : hint_range(0.0, 1.0) = 0.0;
uniform float fauna_vertex_bend : hint_range(0.0, 1.0) = 1.0;
// Per-draw swim phase (fish.gd sets it on each pivot's MultiMesh), so the
// flank ripple is the same wave as the pivots' tail beat. Negative means
// unset: shared species batches and other fauna keep the global clock.
instance uniform float fauna_wave_phase = -1.0;

#include "res://shaders/palette_tint.gdshaderinc"
#include "res://shaders/beam_cone.gdshaderinc"
#include "res://shaders/fauna_reflection.gdshaderinc"
#include "res://shaders/look_common.gdshaderinc"
#include "res://shaders/health_grade.gdshaderinc"

// Tank stress grade (VISUAL_TRUTH #243); pushed from main via VoxelMat.
uniform float health_grade : hint_range(0.0, 1.0) = 1.0;

// Rear backlight, published by world.gd (project.godot declares both):
//   iaq_backlight      = (x, y, z, energy)       energy 0 = off
//   iaq_backlight_tint = (r, g, b, falloff k)    att = energy / (1 + k d^2)
// Declared here rather than by including backlight.gdshaderinc: a global
// uniform may be declared once per shader, so if that include is ever added
// to this file these two lines must go.
global uniform vec4 iaq_backlight;
global uniform vec4 iaq_backlight_tint;

// READABILITY AT PIXEL SCALE. A fish is seen by its flank - 15-30 render
// pixels, nearly all of them the one face turned to the camera. That face is
// vertical, so the top-down fixture key gives it ndl ~ 0 and the key floor
// (IAQ_KEY_FLOOR 0.62); it also used to take the 0.76 "other face" value,
// which put every flank at ~0.50 of its albedo. The palette quantizer maps a
// half-bright tangerine or yellow to the same mid brown (#95714e), which is
// why the fauna read as brown boxes. Real fish flanks are guanine mirrors
// that throw the top light sideways; FAUNA_FLANK stands in for that and
// lands a lit flank at ~0.80 of albedo, where orange stays orange.
const float FAUNA_FLANK = 1.22;
const float FAUNA_TOP = 1.00;
const float FAUNA_BELLY = 0.60;
// Fauna take half the water column. Its in-scatter is additive cyan-grey
// (~0.15, 0.31, 0.35 at mid-depth at 0.8), which lifted every orange flank
// into the palette's tan (#b18f6a, measured on a rendered ember tetra);
// at 0.5 orange holds #d97e2c and the depth cue still reads. They are the
// subject of the frame - a fish 20 cm behind clear glass keeps its colour.
const float FAUNA_WATER_MIX = 0.50;
// The fixture's wash and hot core are ADDITIVE lamp colour: on a saturated
// fish they read as pale tan (a lit ember tetra rendered the colour of a
// biscuit). Fauna keep the brightness the lamp gives but take most of the
// hue back from their own colour. Gain is capped so a near-black marking
// is not promoted to a bright colour.
const float FAUNA_CHROMA_KEEP = 0.65;
const float FAUNA_CHROMA_GAIN_MAX = 3.0;

// Direct (unshadowed) cone coverage at a point and the direction to the
// lamp, mirroring iaq_beam_light_n's cone term. Used for the rim catch and
// the iridescent flash, which need the light's direction, not just its sum.
float fauna_beam_direct(vec3 wpos, out vec3 to_lamp) {
	vec4 sample_light = iaq_beam_at(wpos);
	to_lamp = sample_light.xyz;
	return sample_light.w * clamp(iaq_beam_cone.w * 2.0, 0.0, 1.0);
}

// Backlight on a fish: a silhouette rim in the lamp colour on edges lying
// between camera and lamp, plus transmission through thin fins (their own
// colour, lit from behind - the way a guppy tail glows against a backlit
// tank). `fin` is 0 for the body, 1 for fin/tail voxels.
vec3 fauna_backlight(vec3 col, vec3 wpos, vec3 n, vec3 v, float fin) {
	float e = iaq_backlight.w;
	if (e <= 0.001) {
		return col;
	}
	vec3 to_l = iaq_backlight.xyz - wpos;
	float d2 = dot(to_l, to_l);
	vec3 l = to_l * inversesqrt(max(d2, 1e-4));
	float att = e / (1.0 + max(iaq_backlight_tint.a, 0.0) * d2);
	float behind = max(dot(-v, l), 0.0);
	float rim_pow = iaq_look_id < 0.5 ? 8.0 : 2.0;
	float edge = pow(1.0 - clamp(abs(dot(n, v)), 0.0, 1.0), rim_pow);
	vec3 tint = iaq_backlight_tint.rgb;
	vec3 rim = mix(col, tint, 0.18) * edge * (0.30 + 0.70 * behind)
		* att * 0.45 * FAUNA_CATCH_OPACITY;
	vec3 trans = col * tint * fin * behind * behind * att * 0.60;
	return col + rim + trans;
}

vec3 apply_vibrancy(vec3 col, float vib) {
	if (vib <= 1.001) {
		return col;
	}
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	float sat = 1.0 + (vib - 1.0) * 0.75;
	col = mix(vec3(luma), col, sat);
	return col * (1.0 + (vib - 1.0) * 0.10);
}

varying vec3 v_inst_color;
varying float v_tissue_density;
varying vec3 v_world_pos;
varying vec2 v_voxel_uv;
varying vec4 v_inst_custom;
varying float v_bend;
varying float v_biolum;

// INSTANCE_CUSTOM contract (writers: FaunaVoxelBuilder.pack_custom_r,
// fish.gd _push_fauna_inst_custom, fauna_species_batch.gd):
//   r  fract = bone bend weight (static; head 0.08 .. tail ~1)
//      floor / 32 = bioluminescence (per fish)
//   g  fract = belly flash (writers clamp to 0.68)
//      floor = bone palette slot (skinned species batches only; 0 elsewhere,
//              and slot 0 of the palette is pinned to identity)
//   b  fract = display vibrancy; floor = 16 marks eye voxels (#215/#213)
//      sick fish add +1.0 to fract via fish.gd (sheen_keep)
//   a  fract = iridescence (static)
//      floor = motion quiet level (per fish, fish.gd _set_motion_quiet):
//              0..7 quiets the body ripple, +8 stills the fin flutter.
//              0 = full motion, so writers that never set it keep the wave.
// r used to carry bend OR glow depending on which writer ran last, so every
// tail glowed pale blue at rest and lost its wag once a fish flashed.

// Body wave + fin flutter displacement, in the voxel's local space. `wm` is
// the voxel's FULL world transform (MODEL_MATRIX on the per-pivot path,
// bone * MODEL_MATRIX on the skinned path), so the phase travels along the
// body axis in world space and voxels further back lag the ones ahead of
// them — the flank reads as one S-curve rather than every voxel wagging in
// unison. Amplitudes are in world units (a fraction of the voxel's own
// length or height), converted back to the voxel's local x.
// (PERFORMANCE #68: pivots carry the macro bend, this is the ripple on top.)
vec3 fauna_wave_displace(mat4 wm, vec3 vtx, float bend_raw, float quiet_q,
		float wave_phase, float t) {
	float fin_still = step(7.5, quiet_q);
	float body_act = 1.0 - (quiet_q - fin_still * 8.0) / 7.0;
	float bend_w = bend_raw * fauna_vertex_bend * body_act;
	vec3 ax_z = wm[2].xyz;
	float sz = max(length(ax_z), 1e-4);
	float sx = max(length(wm[0].xyz), 1e-4);
	float s_ref = max(sz, length(wm[1].xyz));
	float along = dot(wm[3].xyz, ax_z / sz);
	float wave_t = wave_phase >= 0.0 ? wave_phase : t * 6.2;
	float wave_k = 5.0;
	float wave = sin(wave_t - along * wave_k);
	vtx.x += wave * bend_w * bend_w * 0.30 * s_ref / sx;
	// Volume-preserving flank stretch (#121): curvature × lateral offset
	// lengthens the convex side and shortens the concave, so a bend keeps
	// its volume instead of shearing like a cardboard cutout.
	float curv = cos(wave_t - along * wave_k) * wave_k;
	float stretch = clamp(curv * vtx.x * bend_w * 0.035, -0.08, 0.08);
	vtx.z += stretch * s_ref / max(sz, 1e-4);
	vtx.x *= 1.0 - stretch * 0.45;
	// Fin flutter: fins (weight ~0.72) shear at a higher rate, trailing edge
	// most, so pectorals and the dorsal visibly scull while hovering.
	// Cap the shear (#375) so fins bend, not smear.
	float fin = 1.0 - smoothstep(0.06, 0.14, abs(bend_raw - 0.72));
	float fin_shear = sin(t * 10.5 - along * 7.0) * fin * fauna_vertex_bend * (1.0 - fin_still)
		* (vtx.z + 0.5) * 0.30 * s_ref / sx;
	vtx.x += clamp(fin_shear, -0.08, 0.08);
	vtx.y += cos(t * 5.3 - along * 5.0) * bend_w * 0.03;
	return vtx;
}

// VISUAL_TRUTH #024 — emersed voxels shift laterally at the waterline so the
// body reads "bent" at the surface without refraction tech.
vec3 fauna_waterline_shear(mat4 wm, vec3 vtx) {
	if (iaq_tank_box.x <= 0.001) {
		return vtx;
	}
	vec3 wp = (wm * vec4(vtx, 1.0)).xyz;
	float surface_y = iaq_tank_box.w;
	float above = smoothstep(surface_y - 0.03, surface_y + 0.04, wp.y);
	if (above < 0.001) {
		return vtx;
	}
	vec3 ax_x = wm[0].xyz;
	float sx = max(length(ax_x), 1e-4);
	return vtx + (ax_x / sx) * (0.08 * above);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 n_ws = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 v_ws = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float belly_local = max(belly_flash, v_inst_custom.g);
	// Face values in WORLD space (they were view-space, so the face turned
	// to the camera - the flank - always took the dim "other" bucket).
	// Banked faces change light smoothly; hard normal buckets popped between
	// flank and belly brightness when a fish crossed the old 0.7 threshold.
	float flank = mix(FAUNA_FLANK, 1.10, iaq_look_flat);
	float belly = mix(FAUNA_BELLY, 0.78, iaq_look_flat);
	float f = mix(flank, FAUNA_TOP, smoothstep(0.45, 0.85, n_ws.y));
	float ventral_m = smoothstep(0.45, 0.85, -n_ws.y);
	f = mix(f, belly + belly_local * 0.35, ventral_m);
	// VISUAL_TRUTH #090 — counter-shading: lift ventral ramp under a strong
	// overhead key so bellies stay readable when the tank is brightly lit.
	{
		vec3 to_lp;
		float top_key = fauna_beam_direct(v_world_pos, to_lp);
		float cs = ventral_m * clamp(top_key, 0.0, 1.0);
		f = mix(f, max(f, mix(belly, flank, 0.62) + belly_local * 0.28), cs * 0.58);
	}
	vec3 biolum_glow = vec3(0.0);
	float fin_w = smoothstep(0.60, 0.72, v_bend);
	// COLOR.a retains the source fin material's density. Keep the batch
	// opaque (no alpha sorting or extra passes), but avoid treating delicate
	// membranes as shiny body scales. Body voxels with alpha 1 stay identical.
	float membrane = 1.0 - smoothstep(0.78, 0.98, v_tissue_density);
	// VISUAL_TRUTH #220 — operculum breathing: tiny brightness pulse on cheek
	// cells (phase per fish via wave_phase or a coarse world hash).
	{
		float head_w = 1.0 - smoothstep(0.16, 0.44, v_bend);
		float cheek_side = smoothstep(0.38, 0.90, abs(n_ws.x));
		float cheek_band = smoothstep(-0.14, 0.18, n_ws.y) * (1.0 - smoothstep(0.26, 0.52, n_ws.y));
		float cheek_w = head_w * cheek_side * cheek_band * (1.0 - fin_w) * (1.0 - membrane);
		vec3 fish_anchor = floor(v_world_pos * 1.35);
		float breathe_ph = fauna_wave_phase >= 0.0 ? fauna_wave_phase
			: dot(fish_anchor, vec3(1.71, 2.33, 1.19));
		float breathe = sin(TIME * 1.85 + breathe_ph) * 0.5 + 0.5;
		f *= 1.0 + (breathe - 0.5) * cheek_w * 0.038;
	}
	float sheen_keep = v_inst_custom.b >= 0.8 ? 0.3 : 1.0;
	float tissue_light = mix(0.76, 0.94, abs(dot(n_ws, v_ws)));
	vec3 col = v_inst_color * mix(f, tissue_light, membrane);
	float shadow_k = clamp(1.0 - f, 0.0, 1.0);
	if (dot(iaq_water_body.rgb, vec3(1.0)) > 0.04) {
		col = mix(col, iaq_water_body.rgb * v_inst_color, shadow_k * 0.42);
	}
	float under = smoothstep(0.22, 0.78, -n_ws.y);
	col += iaq_scatter_light.rgb * under * iaq_scatter_light.a * 0.07;
	col += vec3(0.28, 0.58, 0.24) * under * plant_bounce * 0.2;
	float spec = spectrum_bias - 0.5;
	col.r *= 1.0 + spec * 0.32;
	col.b *= 1.0 - spec * 0.14;
	if (dawn_top > 0.001) {
		float low = smoothstep(water_surface_y * 0.70, water_surface_y * 0.28, v_world_pos.y);
		col *= 1.0 - dawn_top * low * 0.7;
	}
	col = apply_category_palette_tint(col, iaq_palette_fauna,
		palette_hue_shift, palette_saturation, palette_warmth, palette_value);
	col = apply_vibrancy(col, mix(color_vibrancy, 1.0, membrane)
		+ fract(v_inst_custom.b) * 0.32);
	// Far fish take on the water, but their light and dark stay apart so a
	// school still reads as a band. A slow wave and a rare glint cross it.
	float view_d = length(CAMERA_POSITION_WORLD - v_world_pos);
	float far_k = smoothstep(24.0, 42.0, view_d);
	if (far_k > 0.001) {
		vec3 water = iaq_water_body.rgb;
		if (dot(water, vec3(1.0)) > 0.04) {
			float luma = dot(col, vec3(0.299, 0.587, 0.114));
			vec3 hazed = mix(col, water, far_k * 0.34);
			float hazed_l = max(dot(hazed, vec3(0.299, 0.587, 0.114)), 0.02);
			col = hazed * (luma / hazed_l);
		}
		float band = 0.5 + 0.5 * sin(TIME * 1.6 + v_world_pos.x * 2.4);
		float glint = smoothstep(0.86, 0.98, fract(sin(floor(TIME * 1.7) * 13.1 + v_world_pos.z * 4.0) * 43758.5));
		col += vec3(0.85, 0.92, 1.0) * far_k * (band * 0.045 + glint * 0.16);
	}

	if (aquatic_caustic_intensity > 0.001 && v_world_pos.y < water_surface_y - 0.08) {
		vec2 cuv = v_world_pos.xz * 1.12;
		float t = TIME * 0.76 + day_phase_offset * 6.28318;
		float cwave = sin(cuv.x * 2.0 + t) * sin(cuv.y * 1.65 - t * 0.9)
			+ sin((cuv.x + cuv.y) * 1.3 + t);
		float caustics = smoothstep(0.08, 0.75, cwave) * aquatic_caustic_intensity;
		float back = smoothstep(0.12, 0.62, n_ws.y);
		caustics *= back;
		col += col * aquatic_light_color * caustics * 0.10;
		float shim = sin(v_world_pos.x * 4.2 + t * 2.1) * aquatic_shimmer * 0.012 * back;
		col += vec3(shim, shim * 0.6, -shim * 0.4);
	}

	if (tank_fixture_glow > 0.001 && v_world_pos.y < water_surface_y - 0.05) {
		float span = max(water_surface_y - fixture_water_floor, 0.5);
		float depth = clamp((water_surface_y - v_world_pos.y) / span, 0.0, 1.0);
		float wash = (1.0 - depth * 0.40) * tank_fixture_glow;
		float top_catch = smoothstep(0.25, 0.88, n_ws.y);
		col += tank_fixture_color * wash * mix(0.18, 0.34, top_catch) * FAUNA_CATCH_OPACITY;
		col *= 1.0 + wash * (0.30 + top_catch * 0.22);
	}

	if (bioluminescence > 0.001 || v_biolum > 0.001) {
		float biolum_local = max(bioluminescence, v_biolum);
		float pulse = 0.65 + 0.35 * sin(TIME * 1.8
			+ v_world_pos.x * 0.7 + v_world_pos.z * 0.5);
		vec3 glow_tint = biolum_color;
		if (length(biolum_color) < 0.01) {
			glow_tint = v_inst_color;
		}
		biolum_glow = glow_tint * biolum_local * pulse * 0.55;
	}

	if (room_haze_strength > 0.001) {
		float view_z = -VERTEX.z;
		float fog = smoothstep(room_haze_near, room_haze_far, view_z) * room_haze_strength;
		col = mix(col, room_haze_color, fog);
	}

	if (sss_strength > 0.001) {
		float rim = pow(1.0 - clamp(dot(n, normalize(VIEW)), 0.0, 1.0), 3.0);
		col = mix(col, col * 0.75 + sss_color * 0.5, rim * sss_strength);
	}
	if (fin_translucency > 0.001) {
		float fin_rim = pow(1.0 - clamp(dot(n, normalize(VIEW)), 0.0, 1.0), 2.0);
		// VISUAL_TRUTH #229 — denser pigment at the fin root, washier toward the trailing edge.
		float from_root = smoothstep(-0.48, 0.52, v_voxel_uv.y);
		float fin_t = fin_translucency * mix(0.32, 1.0, from_root * membrane);
		col = mix(col, col * 0.52 + sss_color * 0.42, fin_rim * fin_t);
		col *= 1.0 - fin_t * 0.10;
	}
	// VISUAL_TRUTH #226 — ray striping on fin membranes (UV-aligned darkening).
	{
		float fin_mask = fin_w * membrane * max(fin_translucency, 0.001);
		float rays = sin(v_voxel_uv.y * 31.0 + v_voxel_uv.x * 4.0) * 0.5 + 0.5;
		float ray_dark = smoothstep(0.48, 0.68, rays) * fin_mask;
		col *= 1.0 - ray_dark * 0.16;
	}
	if (irid_strength > 0.001 || v_inst_custom.a > 0.001) {
		float irid_local = max(irid_strength, v_inst_custom.a);
		float fres = pow(1.0 - abs(dot(n, normalize(VIEW))), 2.5);
		float step_f = fres; // continuous sheen; palette quantization supplies the pixel style
		float band = step_f * 6.28318;
		vec3 sheen = vec3(0.5 + 0.5 * sin(band),
			0.5 + 0.5 * sin(band + 2.094),
			0.5 + 0.5 * sin(band + 4.188));
		col = mix(col, col * (0.65 + 0.7 * sheen), irid_local * step_f);
	}
	if (metallic_strength > 0.001) {
		float fres_m = pow(1.0 - abs(dot(n, normalize(VIEW))), 3.0);
		vec3 vdir = normalize(VIEW);
		float spec = fauna_scale_catch(dot(n, normalize(vdir + vec3(0.25, 0.55, 0.18))));
		float band_m = fres_m;
		col += mix(col, vec3(1.0, 0.95, 0.84), 0.18) * spec * 0.24 * metallic_strength * sheen_keep
			* FAUNA_CATCH_OPACITY;
		col = mix(col, col * vec3(1.12, 1.10, 1.06), band_m * metallic_strength * sheen_keep * 0.35);
	}
	if (fauna_rim > 0.001) {
		float view_edge = pow(1.0 - clamp(dot(n, normalize(VIEW)), 0.0, 1.0), 1.75);
		float side_edge = 1.0 - abs(n.y);
		float ink = view_edge * mix(0.48, 1.0, side_edge);
		col = mix(col, col * 0.26, ink * fauna_rim);
	}

	// Water column — red dies first with depth and distance. Global uniform, so
	// it costs one compare on anything above the waterline or out of the tank.

	// Analytic fixture cone — the only light model an unshaded pipeline has.
	// See shaders/beam_cone.gdshaderinc (VISUAL_DIRECTIONS #1).
	vec3 base_lit = col;
	vec3 lit = iaq_beam_light_surface_n(v_world_pos, n_ws, col, FAUNA_CATCH_OPACITY);
	const vec3 LUMA = vec3(0.299, 0.587, 0.114);
	float l_in = max(dot(base_lit, LUMA), 1e-3);
	float gain = min(dot(lit, LUMA) / l_in, FAUNA_CHROMA_GAIN_MAX);
	col = mix(lit, base_lit * gain, FAUNA_CHROMA_KEEP);
	// VISUAL_TRUTH #215 / #243 — wet-eye gloss + body mucous sheen (view fresnel).
	// #213 — pupils respond to beam intensity (albedo contract/brighten, no geometry).
	{
		float eye_mask = step(15.5, floor(v_inst_custom.b));
		float ndv_wet = clamp(dot(n_ws, v_ws), 0.0, 1.0);
		float wet_fres = pow(1.0 - ndv_wet, 3.2);
		float eye_luma = dot(col, LUMA);
		float spec_cell = smoothstep(0.38, 0.74, eye_luma);
		float eye_gloss = eye_mask * wet_fres * (0.42 + spec_cell * 0.55);
		col += vec3(0.84, 0.92, 0.98) * eye_gloss * 0.28 * FAUNA_CATCH_OPACITY;
		vec3 to_eye_lp;
		float beam_at_eye = fauna_beam_direct(v_world_pos, to_eye_lp);
		float light_resp = smoothstep(0.20, 0.90, clamp(beam_at_eye * iaq_beam_cone.w, 0.0, 1.2));
		float pupil_dark = eye_mask * smoothstep(0.50, 0.16, eye_luma);
		float pupil_ring = eye_mask * smoothstep(0.14, 0.30, eye_luma) * (1.0 - smoothstep(0.30, 0.48, eye_luma));
		col = mix(col, col + vec3(0.05, 0.06, 0.07), pupil_ring * light_resp * 0.58);
		col *= 1.0 - pupil_dark * (1.0 - light_resp) * 0.065;
		float mucous = wet_fres * (1.0 - eye_mask) * (1.0 - fin_w * 0.72);
		mucous *= smoothstep(0.08, 0.62, abs(n_ws.y));
		float muc_health = mix(0.55, 1.0, clamp(health_grade, 0.0, 1.0));
		col += mix(col, vec3(0.90, 0.96, 1.0), 0.24) * mucous * muc_health * 0.12
			* FAUNA_CATCH_OPACITY;
	}
	vec3 to_lamp;
	float direct = fauna_beam_direct(v_world_pos, to_lamp);
	if (direct > 0.001) {
		float energy = iaq_beam_cone.w;
		float ndv = clamp(abs(dot(n_ws, v_ws)), 0.0, 1.0);
		// Beam rim: the top edge of a fish catching the fixture, one bright
		// pixel row that separates it from the plants behind.
		float edge = pow(1.0 - ndv, 2.0) * max(n_ws.y, 0.0);
		col += mix(base_lit, iaq_beam_tint.rgb, 0.18) * edge * direct * energy * 0.35
			* FAUNA_CATCH_OPACITY;
		// Iridescent turn flash — metallic / iridophore species only.
		// Non-metallic schoolers (cardinal tetras under Iwagumi sun) used to
		// strobe every bank via this path even with belly/silver flash off.
		float irid_f = max(irid_strength, fract(v_inst_custom.a)) * sheen_keep;
		float flank = 1.0 - smoothstep(0.55, 0.75, abs(n_ws.y));
		if (metallic_strength > 0.001 && irid_f > 0.001 && flank > 0.001) {
			vec3 half_sum = to_lamp + v_ws;
			vec3 h = half_sum * inversesqrt(max(dot(half_sum, half_sum), 0.0001));
			float flash = fauna_scale_catch(dot(n_ws, h));
			vec3 sheen = base_lit * 1.35 + vec3(0.10, 0.16, 0.18);
			col = mix(col, max(col, sheen), flash * flank * direct
				* clamp(irid_f * 1.6, 0.0, 1.0) * FAUNA_CATCH_OPACITY);
		}
	}
	// VISUAL_TRUTH #242 — scale-lattice shimmer inside macro viewing radius.
	{
		float macro_k = 1.0 - smoothstep(4.8, 11.5, view_d);
		if (macro_k > 0.001) {
			vec2 sc_p = v_voxel_uv * 52.0 + v_world_pos.xz * 3.2;
			vec2 sc_q = vec2(sc_p.x + sc_p.y, sc_p.x - sc_p.y);
			float cell = max(abs(fract(sc_q.x) - 0.5), abs(fract(sc_q.y) - 0.5));
			float lattice = (1.0 - smoothstep(0.34, 0.46, cell)) * macro_k;
			float flank_body = (1.0 - smoothstep(0.52, 0.82, abs(n_ws.y))) * (1.0 - fin_w) * (1.0 - membrane);
			float scale_catch = fauna_scale_catch(dot(n_ws, v_ws));
			float beam_k = max(direct * iaq_beam_cone.w, 0.22);
			col += vec3(1.0, 0.96, 0.90) * lattice * flank_body * scale_catch * beam_k
				* 0.10 * FAUNA_CATCH_OPACITY;
		}
	}
	// VISUAL_TRUTH #252 — staggered scute-row shading (mid/close flank read).
	{
		float mid_k = smoothstep(16.0, 9.5, view_d) * (1.0 - smoothstep(5.0, 2.6, view_d));
		if (mid_k > 0.001) {
			float along = v_voxel_uv.y * 20.0 + dot(floor(v_world_pos * 1.2), vec3(0.11, 0.0, 0.19));
			float row_a = smoothstep(0.44, 0.49, abs(fract(along) - 0.5));
			float row_b = smoothstep(0.44, 0.49, abs(fract(along + 0.5) - 0.5));
			float scute = max(row_a, row_b * 0.88);
			float flank_armor = (1.0 - smoothstep(0.48, 0.84, abs(n_ws.y))) * (1.0 - fin_w) * (1.0 - membrane);
			flank_armor *= mix(1.0, smoothstep(-0.42, 0.12, n_ws.y), 0.45);
			col *= 1.0 - scute * flank_armor * mid_k * 0.11;
		}
	}
	col = fauna_backlight(col, v_world_pos, n_ws, v_ws, fin_w);
	if (floor(v_inst_custom.a) >= 13.5) {
		float sleep_l = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, vec3(sleep_l), 0.15);
	}
	// Reflected light is not an emitter. Several independent rim/cone/wash
	// terms previously pushed scales into the post pass's white HDR bloom.
	// A continuous hue-preserving shoulder keeps pigment and highlight detail
	// as the fish turns. True bioluminescence is added after the shoulder.
	float peak = max(max(col.r, col.g), col.b);
	float excess = max(peak - 0.72, 0.0);
	float soft_peak = min(peak, 0.72) + 0.22 * excess / (excess + 0.22);
	col *= soft_peak / max(peak, 0.0001);
	col += biolum_glow;
	if (iaq_moon_light.w > 0.2) {
		float star_l = dot(col, vec3(0.299, 0.587, 0.114));
		if (star_l > 0.88) {
			col += vec3(0.1, 0.12, 0.16) * iaq_moon_light.w;
		}
	}
	col = mix(col, apply_water_column_ws(col, v_world_pos, CAMERA_POSITION_WORLD),
		FAUNA_WATER_MIX);
	if (fluoro_amount > 0.001 && iaq_fluoro_gain > 0.001) {
		float night_lift = 1.0 + smoothstep(0.5, 1.05, iaq_fluoro_gain) * 0.28;
		col += fluoro_color * fluoro_amount * iaq_fluoro_gain * night_lift;
	}
	ALBEDO = col;
}
