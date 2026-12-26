// Faceted voxel shading + optional underwater caustics / shimmer.

shader_type spatial;
render_mode unshaded, cull_back;

#include "res://shaders/look_globals.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float backdrop_height = 0.0;
uniform float color_vibrancy : hint_range(0.5, 2.0) = 1.0;
uniform float aquatic_caustic_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float water_surface_y = 99.0;
uniform vec3 aquatic_light_color : source_color = vec3(0.55, 0.75, 0.95);
uniform float aquatic_shimmer : hint_range(0.0, 1.0) = 0.0;
uniform float day_phase_offset = 0.0;
// Fixture wash — unshaded voxels don't receive SpotLights; cone coverage from
// iaq_beam_* (VISUAL_TRUTH #072) replaces the old vertical depth gradient.
uniform float tank_fixture_glow : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tank_fixture_color : source_color = vec3(1.0, 0.94, 0.82);
uniform float belly_flash : hint_range(0.0, 1.0) = 0.0;
// Bioluminescence — fish.gd raises this at night for is_bioluminescent
// individuals. 0 = no glow (day or non-bioluminescent), up to 1 = soft
// halo. Reads as direct emission against the unshaded voxel face.
uniform float bioluminescence : hint_range(0.0, 1.0) = 0.0;
uniform vec3 biolum_color : source_color = vec3(0.65, 0.85, 1.0);
// Room haze — view-distance fog that fades the voxel's color toward a
// warm tint. Default 0 (no fog) keeps in-tank voxels crisp; room
// materials set this to ~0.6 so the desk/wall geometry recedes behind
// the tank visually. Tuned in view-space metres.
uniform float room_haze_strength : hint_range(0.0, 1.0) = 0.0;
// Aerial-perspective target for room geometry. Dark on purpose: distance
// pushes a surface toward the ambient it sits in, and in a room whose
// brightest object is meant to be the tank that ambient is dark. A warm
// near-white here is what erased the room value ladder (VISUAL_DIRECTIONS #2)
// — VoxelMat.update_room_haze now caps whatever is written.
uniform vec3 room_haze_color : source_color = vec3(0.20, 0.18, 0.17);
uniform float room_haze_near : hint_range(0.0, 40.0) = 8.0;
uniform float room_haze_far : hint_range(2.0, 80.0) = 28.0;
// REAL_TANK_FIDELITY #183 — orange-peel / plaster grain on room props.
// Default 0 keeps in-tank voxels flat; make_room() raises this.
uniform float grain_variation : hint_range(0.0, 1.0) = 0.0;
uniform float palette_hue_shift : hint_range(-0.5, 0.5) = 0.0;
uniform float palette_saturation : hint_range(0.5, 1.5) = 1.0;
uniform float palette_warmth : hint_range(-1.0, 1.0) = 0.0;
uniform float palette_value : hint_range(0.7, 1.3) = 1.0;
// 0 = hardscape global, 1 = fauna global (#47). Music-sync overlays still use palette_* above.
uniform int palette_category = 0;
// Room props use 0.5 so desk/wall tint is gentler than in-tank hardscape.
uniform float palette_global_scale = 1.0;
// Fauna-only structural colour (experimental). Default 0 = no-op, so non-fauna
// voxels and the legacy look are unchanged; VoxelMat.make_fauna raises these
// when TankConfig.experimental_visuals is on.
uniform float sss_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec3 sss_color : source_color = vec3(1.0, 0.85, 0.62);
uniform float irid_strength : hint_range(0.0, 1.0) = 0.0;
// Silver/gold/pearl scale flash — distinct from irid thin-film (#35).
uniform float metallic_strength : hint_range(0.0, 1.0) = 0.0;
// Fry fin translucency + age fin wear (#55, #68, #69).
uniform float fin_translucency : hint_range(0.0, 1.0) = 0.0;
// Fauna silhouette ink — dark view-edge rim so creatures stay readable
// through glass reflections and the palette watercolor pass.
uniform float fauna_rim : hint_range(0.0, 1.0) = 0.0;
// 1 = this surface emits its own light and must not be shaped by the fixture
// cone. Set by VoxelMat.make_emissive (VISUAL_DIRECTIONS #1/#3).
uniform float light_exempt : hint_range(0.0, 1.0) = 0.0;
uniform vec3 fluoro_color : source_color = vec3(0.0);
uniform float fluoro_amount : hint_range(0.0, 2.0) = 0.0;

#include "res://shaders/palette_tint.gdshaderinc"
#include "res://shaders/beam_cone.gdshaderinc"
#include "res://shaders/backlight.gdshaderinc"
#include "res://shaders/fauna_reflection.gdshaderinc"

#include "res://shaders/color_vibrancy.gdshaderinc"

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 n_ws = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fauna_weight = palette_category == 1 ? 1.0 : 0.0;
	float catch_opacity = mix(1.0, FAUNA_CATCH_OPACITY, fauna_weight);
	float f;
	if (palette_category == 1) {
		f = mix(1.22, 1.0, smoothstep(0.45, 0.85, n_ws.y));
		f = mix(f, 0.60 + belly_flash * 0.35, smoothstep(0.45, 0.85, -n_ws.y));
	} else if (n.y > 0.7) {
		f = 1.00;
	} else if (n.y < -0.7) {
		// HOLISTIC #050 — deeper wood/hardscape undersides so close views keep
		// readable dark steps without crushing to histogram black.
		f = 0.50 + belly_flash * 0.35;
	} else if (abs(n.x) > 0.7) {
		f = 0.84;
	} else {
		f = 0.70;
	}
	vec3 col = albedo.rgb * f;
	vec4 gpal = palette_category == 1 ? iaq_palette_fauna : iaq_palette_hardscape;
	gpal *= palette_global_scale;
	col = apply_category_palette_tint(col, gpal, palette_hue_shift, palette_saturation,
		palette_warmth, palette_value);
	col = apply_vibrancy(col, color_vibrancy);

	if (aquatic_caustic_intensity > 0.001 && v_world_pos.y < water_surface_y - 0.08) {
		float up_face = smoothstep(0.25, 0.75, n_ws.y);
		float side_face = 1.0 - smoothstep(0.2, 0.65, abs(n_ws.y));
		vec2 cuv = mix(vec2(v_world_pos.x * 0.38, v_world_pos.y * 2.6), v_world_pos.xz * 1.12, up_face);
		float t = TIME * 0.76 + day_phase_offset * 6.28318;
		float cwave = sin(cuv.x * 2.0 + t) * sin(cuv.y * 1.65 - t * 0.9)
			+ sin((cuv.x + cuv.y) * 1.3 + t);
		float caustics = smoothstep(0.08, 0.75, cwave) * aquatic_caustic_intensity;
		float catch = fauna_weight > 0.5 ? up_face : mix(side_face * 0.55, 1.0, up_face);
		caustics *= catch;
		col += mix(aquatic_light_color, col * aquatic_light_color, fauna_weight)
			* caustics * mix(0.22, 0.10, fauna_weight);
		float shim = sin(v_world_pos.x * 4.2 + t * 2.1) * aquatic_shimmer
			* mix(0.035, 0.012, fauna_weight) * catch;
		col += vec3(shim, shim * 0.6, -shim * 0.4);
	}

	if (tank_fixture_glow > 0.001 && v_world_pos.y < water_surface_y - 0.05) {
		vec4 beam = iaq_beam_at(v_world_pos);
		float wash = beam.w * tank_fixture_glow;
		float top_catch = smoothstep(0.25, 0.88, palette_category == 1 ? n_ws.y : n.y);
		vec3 lamp = tank_fixture_color;
		float beam_e = max(iaq_beam_cone.w, 0.0);
		if (beam_e > 0.001) {
			lamp = mix(tank_fixture_color, iaq_beam_tint.rgb, clamp(beam_e, 0.0, 1.0));
		}
		col += lamp * wash * mix(0.18, 0.34, top_catch) * catch_opacity;
		col *= 1.0 + wash * (0.30 + top_catch * 0.22);
	}

	// Bioluminescence — soft pulsing additive glow. Pulse phase keyed off
	// world_pos so different voxels on the same fish breathe slightly out
	// of sync, giving a living-organism feel rather than a uniform lamp.
	if (bioluminescence > 0.001) {
		float pulse = 0.65 + 0.35 * sin(TIME * 1.8
			+ v_world_pos.x * 0.7 + v_world_pos.z * 0.5);
		col += biolum_color * bioluminescence * pulse * 0.55;
	}

	// Room depth haze — lerp toward warm haze colour by view distance.
	// view_z is positive forward; smoothstep over [near, far] gives a
	// 0→1 fog factor scaled by room_haze_strength. Default strength 0
	// makes this a no-op for tank voxels.
	if (room_haze_strength > 0.001) {
		float view_z = -VERTEX.z;
		float fog = smoothstep(room_haze_near, room_haze_far, view_z) * room_haze_strength;
		col = mix(col, room_haze_color, fog);
	}

	// Subtle plaster / orange-peel grain for room surfaces (#183).
	if (grain_variation > 0.001 && room_haze_strength > 0.001) {
		vec3 gp = v_world_pos * 4.7;
		float g = fract(sin(dot(floor(gp), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		float g2 = fract(sin(dot(floor(gp * 2.3), vec3(39.346, 11.135, 83.155))) * 24634.857);
		float peel = (g * 0.65 + g2 * 0.35 - 0.5) * grain_variation * (1.0 - iaq_look_flat);
		float rake = pow(1.0 - abs(dot(n, normalize(VIEW))), 1.6);
		col *= 1.0 + peel * (0.10 + rake * 0.14);
	}

	// Subsurface rim — warm translucent edge at grazing view angles (ported from
	// foliage.gdshader). Reads as living flesh catching light. No-op at strength 0.
	if (sss_strength > 0.001) {
		float rim = pow(1.0 - clamp(dot(n, normalize(VIEW)), 0.0, 1.0), 3.0);
		col = mix(col, col * 0.75 + sss_color * 0.5, rim * sss_strength);
	}
	if (fin_translucency > 0.001) {
		float fin_rim = pow(1.0 - clamp(dot(n, normalize(VIEW)), 0.0, 1.0), 2.0);
		col = mix(col, col * 0.52 + sss_color * 0.42, fin_rim * fin_translucency);
		col *= 1.0 - fin_translucency * 0.10;
	}
	// Iridescent / structural colour — palette-quantized hue steps (#32).
	if (irid_strength > 0.001 && fauna_weight > 0.5) {
		float fres = pow(1.0 - abs(dot(n, normalize(VIEW))), 2.5);
		float lat = 1.0 - smoothstep(0.08, 0.42, abs(n.y));
		vec3 blue_band = vec3(0.15, 0.55, 0.95);
		vec3 green_band = vec3(0.2, 0.82, 0.38);
		vec3 sheen = mix(blue_band, green_band, fres);
		col = mix(col, sheen, irid_strength * lat * mix(0.35, 0.85, fres));
	}
	if (metallic_strength > 0.001 && fauna_weight > 0.5) {
		float fres_m = pow(1.0 - abs(dot(n, normalize(VIEW))), 3.0);
		vec3 vdir = normalize(VIEW);
		vec3 catch_l = normalize(vdir + vec3(vdir.x * 0.45, 0.55, vdir.z * 0.35));
		float spec = fauna_scale_catch(dot(n, catch_l));
		float night = clamp(iaq_moon_light.a, 0.0, 1.0);
		vec3 spec_col = mix(vec3(1.0, 0.95, 0.84), vec3(0.72, 0.82, 1.0), night);
		col += mix(col, spec_col, 0.18) * spec * 0.24 * metallic_strength * catch_opacity * (1.0 - night * 0.65);
		float flank = 1.0 - smoothstep(0.15, 0.7, abs(n.y));
		float back = smoothstep(0.45, 0.9, n.y);
		if (dot(iaq_water_body.rgb, vec3(1.0)) > 0.04) {
			col = mix(col, iaq_water_body.rgb, flank * metallic_strength * 0.28);
		}
		col = mix(col, tank_fixture_color, back * metallic_strength * 0.22);
		float ridge = smoothstep(0.78, 0.97, n.y);
		col += vec3(0.92, 0.96, 1.0) * ridge * 0.07 * (0.35 + tank_fixture_glow);
		if (night > 0.2) {
			float edge = pow(1.0 - abs(dot(n, vdir)), 2.2);
			col = mix(col, vec3(0.62, 0.74, 0.95), edge * night * metallic_strength * 0.45);
		}
	} else if (fauna_weight > 0.5) {
		float ridge = smoothstep(0.82, 0.98, n.y);
		col += vec3(0.9, 0.95, 1.0) * ridge * 0.045 * (0.25 + tank_fixture_glow);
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
	// See shaders/beam_cone.gdshaderinc (VISUAL_DIRECTIONS #1). Emissive
	// fixtures opt out: a lamp is not lit by itself, and dimming the one
	// genuinely bright object in the frame is how the highlight end of the
	// palette went missing.
	if (light_exempt < 0.5) {
		col = iaq_beam_light_surface_n(v_world_pos, n_ws, col, catch_opacity);
	}
	// Room dimming rides the beam's ambient term (iaq_room_light,
	// beam_cone.gdshaderinc). The rear lamp lights the tank, not the room.
	if (room_haze_strength <= 0.001 && light_exempt < 0.5) {
		col = mix(col, iaq_backlight_light(col, v_world_pos, n_ws, CAMERA_POSITION_WORLD),
			catch_opacity);
	}
	col = apply_water_column_ws(col, v_world_pos, CAMERA_POSITION_WORLD);
	// The backlit sheet has its own daylight tint. Retain some of the
	// column haze while keeping a dark band behind the roots.
	if (backdrop_height > 0.0) {
		// Roll the light off at both ends of the fixture, keeping the
		// brightest water above the school and the corners in shadow.
		float lateral = (UV.x - 0.5) * 2.0;
		float edge = lateral * lateral;
		// Break up long palette contours with grain fixed to the sheet.
		vec2 cell = floor(v_world_pos.xy * 12.0);
		float grain = fract(52.9829189 * fract(dot(cell, vec2(0.06711056, 0.00583715))));
		float level = v_world_pos.y / backdrop_height - edge * 0.16;
		level += (grain - 0.5) * 0.046 * (1.0 - iaq_look_flat);
		float elevation = smoothstep(0.32, 0.94, level);
		vec3 sheet = albedo.rgb * mix(vec3(0.03, 0.04, 0.08), vec3(0.74, 0.92, 0.88), elevation);
		col = mix(col, sheet * (1.0 - edge * 0.46), 0.78);
	}
	if (fluoro_amount > 0.001 && iaq_fluoro_gain > 0.001) {
		float night_lift = 1.0 + smoothstep(0.5, 1.05, iaq_fluoro_gain) * 0.28;
		col += fluoro_color * fluoro_amount * iaq_fluoro_gain * night_lift;
	}
	ALBEDO = col;
}
