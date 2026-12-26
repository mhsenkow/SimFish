// Tank glass — faint tint, shape highlights, room reflection, sparkle read.
shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded;

#include "res://shaders/look_globals.gdshaderinc"
global uniform vec4 iaq_sun_light;
#include "res://shaders/fauna_reflection.gdshaderinc"

global uniform float iaq_room_light;

uniform vec4 glass_color : source_color = vec4(0.7, 0.85, 0.9, 0.045);
uniform float rim_brightness : hint_range(0.0, 1.0) = 0.35;
// Share of the glass's alpha kept where a pane is seen FACE-ON (REAL_TANK
// top-10 #1). Every pane is drawn on both faces, so a line of sight through
// the front and back glass crosses four layers of bright cyan at 5-15% alpha
// each - a measured +26 luma on the substrate front and +30 in mid-water, a
// milky sheet over the whole scape that was most of why the tank read flat.
// Low-iron glass is almost invisible face-on; it reads at its edges, its rim
// and where it turns to a grazing angle, and all of those keep full alpha.
// 1 = legacy.
// HOLISTIC #055 — prism tanks stack 4 panes; keep face-on thinner than curved.
uniform float face_veil : hint_range(0.0, 1.0) = 0.08;
// Reflection of the room's warm wall colour, blended in by fresnel +
// vertical gradient inside the fragment. Bumped from 0.22 → 0.42 so the
// room is visibly ghosted in the glass instead of being a faint hint —
// part of the "this aquarium is in a real room" framing.
uniform float reflection_strength : hint_range(0.0, 1.0) = 0.42;
uniform float sparkle : hint_range(0.0, 1.0) = 0.0;
uniform float shape_band : hint_range(0.0, 1.0) = 0.0;
uniform float tank_shape_id : hint_range(0.0, 3.0) = 0.0;
uniform float biofilm : hint_range(0.0, 1.0) = 0.0;
uniform float condensation : hint_range(0.0, 1.0) = 0.0;
uniform float water_surface_y = 6.5;
// Chrome rim — concentrated specular highlight at the very top edge of
// the tank. Defaults at 0.55 because the previous rim_brightness alone
// reads more like ambient sheen; this stacks a tight high-intensity
// band on top so the lip catches light like polished aluminum.
uniform float rim_chrome : hint_range(0.0, 1.0) = 0.55;
// Iridescent biofilm shimmer — thin-film interference hue shift on the
// glass-side biofilm areas. Default 0.5 keeps the warm green tint of
// the existing biofilm but adds a subtle pink/cyan view-angle shift
// where the corner creep concentrates.
uniform float biofilm_iridescence : hint_range(0.0, 1.0) = 0.5;
// Screen-space reflection. The front pane ghosts a horizontally-mirrored,
// fresnel-weighted sample of the scene, so the room and the tank's own
// contents shimmer in the glass at grazing angles — the "real glass in a real
// room" read. Subtle by default to preserve the pixel-art palette.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float screen_reflection : hint_range(0.0, 1.0) = 0.0;
// Faint travelling caustic band on vertical panes (SENTIENCE_THE_SPARK #53).
uniform float caustic_band : hint_range(0.0, 1.0) = 0.0;
uniform float plant_back_shade : hint_range(0.0, 1.0) = 0.0;
uniform float fingerprint_strength : hint_range(0.0, 1.0) = 0.0;
// REAL_TANK_FIDELITY #21–24 — green dust algae film + snail grazing tracks.
uniform float green_dust : hint_range(0.0, 1.0) = 0.0;
uniform float dust_panel_bias : hint_range(0.0, 1.0) = 0.55;
uniform vec4 graze_tracks[24];
// #25 — low-iron edge glow (cyan emission at pane edges).
uniform float edge_glow : hint_range(0.0, 1.0) = 0.55;
// #32 — salt creep / hard-water spots above waterline.
uniform float salt_creep : hint_range(0.0, 1.0) = 0.0;
// #35 — chromatic fringe on high-contrast glass edges.
uniform float chroma_fringe : hint_range(0.0, 1.0) = 0.35;
// #28–31 — room reflection flip, corner double-image, waterline refract.
uniform float room_reflection_flip : hint_range(0.0, 1.0) = 0.55;
uniform float corner_ghost : hint_range(0.0, 1.0) = 0.22;
uniform float waterline_refract : hint_range(0.0, 1.0) = 0.45;
// #37 — cool-room condensation on lower third of outside glass.
uniform float condensation_lower : hint_range(0.0, 1.0) = 0.0;
// #61 — scum / biofilm line where floating mat meets the glass.
uniform float scum_line : hint_range(0.0, 1.0) = 0.0;
uniform float mineral_line : hint_range(0.0, 1.0) = 0.0;
// #176 — fixture ghost reflection on front glass.
uniform vec3 fixture_ghost_pos = vec3(0.0, 8.0, 0.0);
uniform float fixture_ghost : hint_range(0.0, 1.0) = 0.0;
uniform float camera_yaw = 0.0;
uniform float perf_tier = 0.0;
uniform float low_iron = 0.0;
uniform float acrylic = 0.0;
uniform float scratch_strength : hint_range(0.0, 1.0) = 0.0;
uniform float topdown_glass : hint_range(0.0, 1.0) = 0.0;
uniform float room_lit = 1.0;
uniform float tank_lit = 1.0;
uniform float window_reflect = 0.0;
uniform float window_sun = 0.0;
uniform float keeper_reflect = 0.0;
uniform vec3 wipe_center = vec3(0.0);
uniform float wipe_radius = 0.0;
// VISUAL_TRUTH #042 — old waterline ghost after evaporation (distinct from scum/mineral).
uniform float evap_ghost_y = 0.0;
uniform float evap_ghost_strength : hint_range(0.0, 1.0) = 0.0;
// VISUAL_TRUTH #125 — squeegee sweep clears dust arcs, ghost line, and film patches.
uniform float wipe_sweep_x = 0.0;
uniform float wipe_clear_strength : hint_range(0.0, 1.0) = 0.0;
uniform float clean_sparkle = 0.0;
uniform float spot_algae = 0.0;

float fp_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float iaq_wipe_sweep_clear(vec3 wp, float sweep_x, float clear_str, float surf_y) {
	if (clear_str < 0.001) {
		return 0.0;
	}
	float passed = 1.0 - smoothstep(sweep_x - 0.20, sweep_x + 0.03, wp.x);
	float vert = smoothstep(-0.06, 0.14, wp.y);
	vert *= 1.0 - smoothstep(surf_y + 0.92, surf_y + 1.38, wp.y);
	return passed * clear_str * vert;
}

varying vec3 world_pos;

void vertex() {
	vec3 pane = VERTEX;
	if (acrylic > 0.5) {
		float y01 = clamp(VERTEX.y / 7.0, 0.0, 1.0);
		pane += NORMAL * sin(y01 * 3.14159) * 0.045;
	}
	VERTEX = pane;
	world_pos = (MODEL_MATRIX * vec4(pane, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 view_dir = normalize(VIEW);
	float fresnel = pow(1.0 - abs(dot(n, view_dir)), 2.5);
	vec3 col = glass_color.rgb;
	float sweep_clear = iaq_wipe_sweep_clear(world_pos, wipe_sweep_x, wipe_clear_strength, water_surface_y);
	float is_acrylic = step(0.5, acrylic);
	// VISUAL_TRUTH #111 — cast acrylic reads warmer than float glass overall.
	col = mix(col, col * vec3(1.05, 1.01, 0.93) + vec3(0.03, 0.01, 0.0), is_acrylic * 0.62);

	// Top rim catch-light (bevel read).
	float top_rim = smoothstep(0.55, 0.95, n.y) * rim_brightness;
	col += vec3(0.92, 0.97, 1.0) * top_rim;

	// Shape-specific band highlight (HOLISTIC #055 — curved tanks need less
	// additive band; prism tanks already stack panes).
	float band = 0.0;
	float band_w = 0.45;
	vec3 pane_n = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	if (tank_shape_id < 0.5) {
		band = smoothstep(0.35, 0.65, abs(sin(world_pos.y * 0.55 + world_pos.x * 0.08)));
		band_w = 0.32;
	} else if (tank_shape_id < 1.5) {
		vec3 stripe = normalize(vec3(sin(camera_yaw), 0.06, cos(camera_yaw)));
		band = smoothstep(0.55, 0.94, abs(dot(pane_n, stripe)));
		band_w = 0.42;
	} else {
		vec3 stripe = normalize(vec3(sin(camera_yaw), 0.2, cos(camera_yaw)));
		band = smoothstep(0.62, 0.96, abs(dot(pane_n, stripe)));
		band_w = 0.34;
	}
	col += glass_color.rgb * band * shape_band * band_w;

	// VISUAL_TRUTH #114 — column wrap seam (cylinder mesh joins at +X meridian).
	if (tank_shape_id > 0.45 && tank_shape_id < 1.55) {
		float cyl_wall = smoothstep(0.38, 0.78, length(n.xz));
		float seam_ang = atan(world_pos.z, world_pos.x);
		float seam_line = (1.0 - smoothstep(0.0, 0.065, abs(seam_ang)))
			* cyl_wall * smoothstep(0.28, 0.78, fresnel);
		col += vec3(0.93, 0.97, 1.0) * seam_line * 0.20;
	}

	// Faint room reflection (vertical gradient + horizontal band).
	float room_ref = smoothstep(0.15, 0.85, world_pos.y / max(water_surface_y, 0.1));
	room_ref *= 0.35 + 0.65 * fresnel;
	float frontish = pow(max(dot(n, view_dir), 0.0), 0.8);
	float room_show = mix(1.0, room_lit * (1.0 - tank_lit * 0.92), frontish);
	col = mix(col, vec3(0.55, 0.48, 0.42), room_ref * reflection_strength * room_show);
	// The room lamp fills the pane that faces the camera.
	float side_fill = frontish * clamp(iaq_room_light, 0.0, 1.5);
	col += vec3(1.0, 0.78, 0.52) * side_fill * 0.06;
	float sun_side = smoothstep(0.4, -1.2, world_pos.z);
	col += vec3(1.0, 0.72, 0.38) * sun_side * window_sun * 0.14;
	if (window_reflect > 0.01 && frontish > 0.4) {
		float rx = smoothstep(-1.4, -0.35, world_pos.x) * (1.0 - smoothstep(0.55, 1.5, world_pos.x));
		float y_n = world_pos.y / max(water_surface_y, 0.1);
		float ry = smoothstep(0.42, 0.58, y_n) * (1.0 - smoothstep(0.86, 1.02, y_n));
		col += vec3(0.95, 0.97, 0.88) * rx * ry * window_reflect * frontish * 0.28;
	}
	if (keeper_reflect > 0.01 && room_lit > 0.35 && frontish > 0.5) {
		float body = exp(-world_pos.x * world_pos.x * 2.25);
		float tall = smoothstep(0.12, 0.4, world_pos.y / max(water_surface_y, 0.1));
		col = mix(col, col * 0.5, body * tall * keeper_reflect * 0.16);
	}

	// Travelling caustic shimmer on the back pane, just under the surface.
	vec3 n_ws = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float back_pane = smoothstep(0.45, 0.82, n_ws.z);
	col = mix(col, col * vec3(0.78, 0.86, 1.08), back_pane * 0.28);
	if (plant_back_shade > 0.01 && back_pane > 0.4) {
		float tall = smoothstep(water_surface_y * 0.2, water_surface_y * 0.78, world_pos.y);
		col *= 1.0 - plant_back_shade * tall * back_pane * 0.32;
	}
	float near_surface = (1.0 - smoothstep(0.0, 1.15, water_surface_y - world_pos.y))
		* step(world_pos.y, water_surface_y + 0.02);
	if (caustic_band > 0.001 && abs(n.y) < 0.42 && back_pane * near_surface > 0.02) {
		float band_y = fract(world_pos.y * 0.22 - TIME * 0.14 + world_pos.x * 0.05);
		float band = smoothstep(0.42, 0.5, band_y) * (1.0 - smoothstep(0.54, 0.62, band_y));
		col += vec3(0.55, 0.82, 0.95) * band * caustic_band * fresnel * 0.35 * back_pane * near_surface;
	}
	// Waterline caustic concentration (#64).
	if (abs(n.y) < 0.38) {
		float wl = abs(world_pos.y - water_surface_y);
		float wl_band = (1.0 - smoothstep(0.0, 0.14, wl))
			* step(0.0, world_pos.y - water_surface_y);
		col += vec3(0.78, 0.94, 1.0) * wl_band * caustic_band * 0.55;
	}

	// Faint static fingerprints on the front pane (#59).
	if (fingerprint_strength > 0.001) {
		float front_face = pow(max(dot(n, view_dir), 0.0), 0.55);
		vec2 fp_cell = floor(world_pos.xz * 7.5 + world_pos.y * 4.2);
		float fp = smoothstep(0.86, 0.98, fp_hash(fp_cell + vec2(3.1, 9.7)));
		col = mix(col, col * 0.90 + vec3(0.04, 0.03, 0.02), fp * fingerprint_strength * front_face * 0.32);
	}

	// Screen-space reflection: mirror the framebuffer horizontally and nudge
	// by the surface normal so the room + tank contents ghost across the pane.
	// Weighted by fresnel so it only blooms at grazing angles, like real glass.
	if (screen_reflection > 0.001) {
		// #28 — vertically flipped room reflection (strongest where water is dark).
		vec2 refl_uv = vec2(1.0 - SCREEN_UV.x,
			mix(SCREEN_UV.y, 1.0 - SCREEN_UV.y, room_reflection_flip * 0.65))
			+ n.xy * 0.028;
		vec3 refl = textureLod(screen_tex, clamp(refl_uv, vec2(0.001), vec2(0.999)), 1.5).rgb;
		refl = fauna_pane_notice(refl, pane_n);
		float side = smoothstep(0.22, 0.78, abs(pane_n.x));
		float cam_up = smoothstep(0.25, 0.82, abs(view_dir.y));
		float dark_water = 1.0 - smoothstep(0.35, 0.85, world_pos.y / max(water_surface_y, 0.1));
		float refl_w = fresnel * screen_reflection * mix(0.28, 1.0, side) * mix(0.38, 1.0, cam_up)
			* mix(0.55, 1.15, dark_water * room_reflection_flip);
		col = mix(col, refl, clamp(refl_w, 0.0, 0.20));
		// #31 — faint double-image ghost at corners (looking through two panes).
		if (corner_ghost > 0.01) {
			vec2 ghost_uv = refl_uv + vec2(0.004, -0.003);
			vec3 ghost = textureLod(screen_tex, clamp(ghost_uv, vec2(0.001), vec2(0.999)), 2.0).rgb;
			float corner = smoothstep(0.55, 1.0, fresnel);
			col = mix(col, ghost, corner * corner_ghost * 0.18);
		}
	}

	// #30 — waterline refraction offset (objects crossing the line break sideways).
	if (waterline_refract > 0.01 && abs(world_pos.y - water_surface_y) < 0.35) {
		float band = 1.0 - smoothstep(0.0, 0.28, abs(world_pos.y - water_surface_y));
		col += vec3(0.08, 0.12, 0.16) * band * waterline_refract * fresnel * 0.35;
		col.r += band * waterline_refract * 0.04;
		col.b -= band * waterline_refract * 0.03;
	}

	// Waterline meniscus brightening on interior glass. The real meniscus
	// is a tiny curved ring where surface tension pulls the water up
	// against the glass. We sell it as:
	//   - a bright thin ring centered just above the water line
	//   - a faint dark hairline just below (the curvature throws a
	//     shadow on real meniscus, a classic faux-3D trick)
	//   - a small horizontal undulation along x/z so the ring has
	//     visible per-pixel variation, not a flat band
	float wl_signed = world_pos.y - water_surface_y;
	float wl = abs(wl_signed);
	float undulate = 0.5 + 0.5 * sin(world_pos.x * 4.2 + world_pos.z * 3.6 + TIME * 0.3);
	float ring_w = mix(0.05, 0.10, undulate);
	float ring_above = smoothstep(ring_w * 1.6, 0.0, abs(wl_signed - 0.025))
		* step(abs(n.y), 0.35) * step(0.0, wl_signed);
	float ring_below = smoothstep(0.025, 0.0, abs(wl_signed + 0.018))
		* step(abs(n.y), 0.35) * step(wl_signed, 0.0);
	col += vec3(0.92, 0.99, 1.0) * ring_above * 0.28;
	col -= vec3(0.10, 0.14, 0.18) * ring_below * 0.22;
	// Broader falloff so the original soft glow still reads.
	float meniscus = (1.0 - smoothstep(0.0, 0.18, wl)) * step(abs(n.y), 0.35);
	col += vec3(0.88, 0.96, 1.0) * meniscus * 0.08;
	// REAL_TANK_FIDELITY #61 — dark/green scum band at mat × glass waterline.
	if (scum_line > 0.01 && abs(n.y) < 0.45) {
		float band = 1.0 - smoothstep(0.0, 0.14, abs(world_pos.y - water_surface_y + 0.02));
		float grit = mix(0.55, 1.0, fp_hash(floor(world_pos.xz * 22.0)));
		col = mix(col, col * vec3(0.55, 0.62, 0.42) + vec3(0.04, 0.06, 0.02),
			band * scum_line * grit * 0.72);
	}
	if (mineral_line > 0.01 && abs(n.y) < 0.45) {
		float mineral = 1.0 - smoothstep(0.0, 0.035, abs(world_pos.y - water_surface_y - 0.07));
		float chalk = mix(0.6, 1.0, fp_hash(floor(world_pos.xz * 18.0)));
		col = mix(col, vec3(0.74, 0.71, 0.62), mineral * mineral_line * chalk);
	}
	// VISUAL_TRUTH #042 — faint mineral/waterline ghost at the pre-evaporation level.
	float evap_ghost_live = evap_ghost_strength * (1.0 - sweep_clear * 0.96);
	if (evap_ghost_live > 0.01 && abs(n.y) < 0.48) {
		float wl_ghost = 1.0 - smoothstep(0.0, 0.022, abs(world_pos.y - evap_ghost_y));
		float mineral_grit = mix(0.58, 1.0, fp_hash(floor(world_pos.xz * 24.0 + evap_ghost_y * 3.1)));
		col = mix(col, col * 0.90 + vec3(0.10, 0.09, 0.07),
			wl_ghost * evap_ghost_live * mineral_grit * 0.48);
	}

	// Biofilm + condensation green/brown creep from corners. The biofilm
	// here gets a thin-film iridescent shimmer — real glass-side biofilm
	// shows a faint oily rainbow at grazing angles where the bacterial
	// film thickness varies, especially in established tanks.
	if (biofilm > 0.01) {
		// Base green-brown creep (preserved from the original).
		vec3 biofilm_base = vec3(0.42, 0.52, 0.38);
		// Iridescent hue rotation: cycle through pink → green → cyan based
		// on a view-angle parameter modulated by world position. Real
		// thin-film interference shifts hue with viewing angle and film
		// thickness; this approximates both at a fragment cost of one
		// sin and one dot.
		float iri_phase = world_pos.y * 0.6 + world_pos.x * 0.4 + dot(n, view_dir) * 2.0;
		vec3 iri_hue = vec3(
			0.5 + 0.5 * sin(iri_phase),
			0.5 + 0.5 * sin(iri_phase + 2.094),  // +120°
			0.5 + 0.5 * sin(iri_phase + 4.189)); // +240°
		// Lift toward iri_hue only where the biofilm is THICK (corner +
		// biofilm uniform both high) so the rainbow only shows where the
		// player would expect a film build-up.
		float iri_gate = smoothstep(0.72, 0.96, fresnel) * biofilm_iridescence;
		vec3 biofilm_col = mix(biofilm_base, iri_hue, iri_gate);
		float film_patch = smoothstep(0.42, 0.78, fp_hash(floor(world_pos.xz * 1.5)));
		float film_edge = smoothstep(0.45, 1.5, max(abs(world_pos.x), abs(world_pos.z)));
		float film_line = 1.0 - smoothstep(0.0, 0.9, abs(world_pos.y - water_surface_y));
		float film_mask = biofilm * max(film_edge, film_line) * mix(0.3, 1.0, film_patch);
		film_mask *= 1.0 - sweep_clear * 0.94;
		col = mix(col, biofilm_col, film_mask * 0.55);
	}
	col = mix(col, vec3(0.78, 0.84, 0.92), condensation * top_rim * 0.65);
	if (condensation > 0.05 && world_pos.y > water_surface_y + 0.04) {
		float bead = smoothstep(0.84, 0.97, fp_hash(floor(world_pos.xz * 14.0)));
		float run = 1.0 - smoothstep(0.0, 0.08, abs(fract(world_pos.x * 2.4) - 0.5));
		run *= smoothstep(0.15, 0.85, fract(world_pos.y * 0.22 - TIME * 0.03));
		col = mix(col, vec3(0.84, 0.91, 0.96), bead * condensation * 0.75);
		col = mix(col, vec3(0.72, 0.82, 0.9), run * condensation * 0.4);
	}
	// #37 — soft low-frequency condensation on the lower third (cool room).
	if (condensation_lower > 0.01) {
		float low = 1.0 - smoothstep(0.0, water_surface_y * 0.38, world_pos.y);
		float blotch = smoothstep(0.35, 0.85, fp_hash(floor(world_pos.xz * 2.2 + world_pos.y * 1.1)));
		col = mix(col, col * 0.92 + vec3(0.10, 0.12, 0.14), low * blotch * condensation_lower * 0.55);
	}
	// #176 — fixture ghost on the front glass, offset by glass thickness.
	if (fixture_ghost > 0.01) {
		vec2 d = world_pos.xz - fixture_ghost_pos.xz;
		float gd = length(d);
		float spot = exp(-gd * gd * 0.08) * fixture_ghost * fresnel;
		col += vec3(1.0, 0.95, 0.82) * spot * 0.35;
	}

	// Chrome rim — a tight high-intensity highlight at the very top
	// edge of the glass, where the polished aluminum or trim catches
	// the light. Narrower than rim_brightness (n.y > 0.85) and brighter
	// (multiplier 1.4) so the lip reads as "this is the rim of the
	// tank, not just a top-facing surface."
	float chrome_band = smoothstep(0.85, 0.99, n.y);
	// Also lift on the OUTSIDE silhouette via fresnel so the rim shines
	// when viewed from below the lip line.
	float chrome_outside = smoothstep(0.78, 1.0, fresnel) * smoothstep(0.45, 0.92, n.y);
	float chrome = max(chrome_band, chrome_outside) * rim_chrome;
	float lamp_near = 0.0;
	if (fixture_ghost > 0.01) {
		lamp_near = exp(-length(world_pos.xz - fixture_ghost_pos.xz) * 0.42);
	}
	chrome *= 1.0 + lamp_near * 0.9;
	col += vec3(1.0, 0.97, 0.92) * chrome * 0.45;
	// VISUAL_DIRECTIONS #3 — let the rim actually blow out.
	//
	// The rim is a polished horizontal lip sitting directly under the light
	// bar: in every photograph of a lit aquarium it is the hardest specular in
	// the frame. Here it could not be, because the glass writes ALPHA capped
	// at 0.30 — however white `col` went, a rim fragment contributed at most
	// 30% of it over whatever was behind. A capture measured the whole hero
	// frame topping out at luma 180 with the palette's own white rungs never
	// selected anywhere.
	//
	// The narrow band only: chrome_outside is the soft silhouette lift, which
	// should stay soft. This is the lip.
	float rim_spec = smoothstep(0.93, 0.995, n.y) * rim_chrome;
	col += vec3(1.0, 0.99, 0.96) * rim_spec * 0.85;
	// VISUAL_TRUTH #076 — thin fixture catch on top pane edges after dark.
	float tank_top_y = water_surface_y + 0.52;
	float night_amb = (1.0 - smoothstep(0.26, 0.78, iaq_room_light))
		* (1.0 - smoothstep(0.40, 0.92, room_lit));
	float fixture_on = smoothstep(0.38, 0.62, tank_lit);
	if (night_amb * fixture_on > 0.02) {
		float vert_top = step(abs(n.y), 0.44)
			* (1.0 - smoothstep(0.0, 0.09, tank_top_y - world_pos.y));
		float lip_line = vert_top
			* (1.0 - smoothstep(0.0, 0.016, abs(world_pos.y - tank_top_y)));
		float fix_x = mix(world_pos.x, fixture_ghost_pos.x, step(0.01, fixture_ghost));
		float bar_fall = exp(-pow((world_pos.x - fix_x) * 0.32, 2.0))
			* exp(-abs(world_pos.z - fixture_ghost_pos.z) * 0.38);
		col += vec3(1.0, 0.95, 0.82) * lip_line * night_amb * fixture_on
			* (0.42 + lamp_near * 0.48) * bar_fall * 0.55;
	}
	// VISUAL_TRUTH #131 — dark molded corner caps where top trim runs meet.
	if (rim_chrome > 0.2) {
		float cap_cx = abs(world_pos.x);
		float cap_cz = abs(world_pos.z);
		float cap_corner = smoothstep(0.70, 0.92, min(cap_cx, cap_cz))
			* smoothstep(0.52, 0.86, max(cap_cx, cap_cz));
		float cap_top = smoothstep(tank_top_y - 0.40, tank_top_y - 0.06, world_pos.y);
		float cap_vert = smoothstep(0.38, 0.84, n.y) + smoothstep(0.58, 0.94, fresnel) * 0.32;
		float cap_mold = cap_corner * cap_top * cap_vert * rim_chrome;
		col = mix(col, col * 0.68 + vec3(0.03, 0.03, 0.04), cap_mold * 0.46);
		float cap_glint = cap_corner * smoothstep(0.90, 0.995, n.y) * cap_top;
		col += vec3(0.90, 0.88, 0.84) * cap_glint * rim_chrome * 0.09;
	}

	// Rare sparkle pixels when light grazes.
	float sp = pow(max(dot(n, normalize(view_dir + vec3(0.2, 0.8, 0.1))), 0.0), 48.0);
	col += vec3(1.0) * sp * sparkle * 0.85;
	float rim_travel = sin(world_pos.x * 9.0 + camera_yaw * 5.0 + world_pos.z * 3.5);
	float rim_glint = smoothstep(0.8, 0.97, rim_travel) * smoothstep(0.9, 0.995, n.y);
	col += vec3(1.0) * rim_glint * max(sparkle, 0.2) * 0.5;
	if (clean_sparkle > 0.01) {
		float clean = step(0.82, fp_hash(floor(world_pos.xy * 18.0 + camera_yaw)));
		col += vec3(1.0) * clean * clean_sparkle * fresnel * 0.45;
	}

	// Front-pane specular streak (#57). Reflect a single window edge in
	// the upper glass so it travels with the view and leaves the soil clear.
	vec3 room_ray = reflect(normalize(world_pos - CAMERA_POSITION_WORLD), pane_n);
	float window_edge = abs(room_ray.x - 0.32 * room_ray.y - 0.48);
	float streak = 1.0 - smoothstep(0.012, 0.090, window_edge);
	float upper_pane = smoothstep(0.24, 0.72, world_pos.y / max(water_surface_y, 0.1));
	streak *= upper_pane * (1.0 - abs(pane_n.y)) * room_lit;
	col += vec3(0.96, 0.99, 1.0) * streak * frontish * mix(0.22, 0.42, fresnel);

	// VISUAL_TRUTH #130 — bottom-pane lip + base silicone from low camera angles.
	if (view_dir.y < 0.25) {
		float low_cam = 1.0 - smoothstep(-0.02, 0.25, view_dir.y);
		float floor_base = 0.06;
		if (abs(n.y) < 0.42) {
			float front_face_lo = pow(max(dot(n, view_dir), 0.0), 0.48);
			float bottom_lip = 1.0 - smoothstep(0.0, 0.11, abs(world_pos.y - floor_base));
			col += vec3(0.90, 0.95, 1.0) * bottom_lip * front_face_lo * low_cam
				* mix(0.22, 0.42, fresnel) * 0.36;
			float silicone = (1.0 - smoothstep(0.0, 0.030, abs(world_pos.y - (floor_base - 0.05))))
				* front_face_lo * low_cam;
			col = mix(col, col * 0.76 + vec3(0.05, 0.06, 0.08), silicone * 0.40);
		}
		if (n.y > 0.62 && world_pos.y < floor_base + 0.14) {
			float pane_front = pow(max(abs(n.z), abs(n.x)), 0.35);
			float edge_run = (1.0 - smoothstep(0.0, 0.09, abs(world_pos.y - floor_base)))
				* smoothstep(0.35, 0.82, pane_front) * low_cam;
			col += vec3(0.86, 0.93, 0.98) * edge_run * mix(0.14, 0.32, fresnel);
		}
	}

	// Grazing / end-face edge read — pane section and silhouette.
	float edge_section = smoothstep(0.62, 0.94, fresnel) * (1.0 - smoothstep(0.72, 0.98, abs(n.y)));
	float iron = 1.0 - low_iron;
	// VISUAL_TRUTH #110 — float glass greens on edge (acrylic skips).
	if (acrylic < 0.5) {
		float float_edge = edge_section * iron;
		col = mix(col, vec3(0.72, 0.94, 0.84), float_edge * 0.50);
	}
	// Low-iron edge glow — blue-green luminous rim (REAL_TANK_FIDELITY #25).
	col += vec3(0.35, 0.85, 0.78) * edge_section * edge_glow * 0.42 * mix(1.0, 0.12, low_iron)
		* (1.0 - is_acrylic);
	float top_edge = smoothstep(0.78, 0.97, n.y) * smoothstep(0.15, 0.7, fresnel);
	col += vec3(0.28, 0.72, 0.48) * top_edge * edge_glow * 0.4 * iron * (1.0 - is_acrylic);
	// VISUAL_TRUTH #109 — inner + outer face edges (≈0.1 pane thickness) at the
	// waterline and along the visible pane top so glass reads as a sheet.
	if (acrylic < 0.5 && abs(n.y) < 0.42) {
		float pane_face = pow(max(dot(n, view_dir), 0.0), 0.52);
		float thick_hi = edge_glow * iron * pane_face;
		float inner_off = 0.024;
		float outer_off = 0.056;
		float pane_top = water_surface_y + 0.15;
		float top_in = smoothstep(0.011, 0.0, abs(world_pos.y - (pane_top - inner_off)));
		float top_out = smoothstep(0.011, 0.0, abs(world_pos.y - (pane_top - outer_off)));
		col += vec3(0.94, 0.98, 1.0) * (top_in + top_out * 0.9) * thick_hi * 0.46;
		float wl_in = smoothstep(0.011, 0.0, abs(world_pos.y - (water_surface_y - inner_off)));
		float wl_out = smoothstep(0.011, 0.0, abs(world_pos.y - (water_surface_y - outer_off)));
		col += vec3(0.91, 0.97, 1.0) * (wl_in + wl_out * 0.88) * thick_hi * 0.38;
	}
	if (acrylic > 0.5) {
		float inner_face = pow(max(dot(n, view_dir), 0.0), 0.48);
		float inner_glow = edge_section * (0.32 + 0.68 * (1.0 - fresnel)) * inner_face;
		col += vec3(0.90, 0.74, 0.50) * inner_glow * edge_glow * 0.42;
		col += vec3(0.62, 0.4, 0.18) * edge_section * edge_glow * 0.38;
	}

	// Green dust algae film (#21–24). Heavier on light-facing / back panels;
	// grazing tracks carve clean radiating paths through the dust.
	float dust_keep = 0.0;
	if (green_dust > 0.01 && abs(n.y) < 0.55) {
		float panel = mix(0.35, 1.0, dust_panel_bias);
		// Back glass (facing -Z) and light-facing get more dust.
		float face_w = mix(0.55, 1.15, smoothstep(-0.2, 0.85, -n.z));
		float dust_n = fp_hash(floor(world_pos.xy * 6.0 + world_pos.z * 2.0));
		float from_edge = smoothstep(0.4, 1.6, max(abs(world_pos.x), abs(world_pos.z)));
		float from_line = 1.0 - smoothstep(0.05, 1.15, abs(world_pos.y - water_surface_y));
		float patch = smoothstep(0.38, 0.72, dust_n);
		float dust_cov = green_dust * panel * face_w * mix(0.12, 1.0, max(from_edge, from_line) * patch);
		vec3 dust_col = vec3(0.28, 0.48, 0.22);
		float clear = 0.0;
		if (dust_cov > 0.005) {
			for (int i = 0; i < 24; i++) {
				vec4 t = graze_tracks[i];
				if (t.w < 0.01) {
					continue;
				}
				vec3 wander = vec3(-t.z, 0.15, t.x);
				float wander_len = length(wander);
				if (wander_len > 0.001) {
					wander /= wander_len;
				}
				wander *= sin(float(i) * 1.7 + t.y * 3.0) * t.w * 0.45;
				float d = length(world_pos - (t.xyz + wander));
				clear = max(clear, (1.0 - smoothstep(0.0, t.w, d)) * clamp(t.w * 2.5, 0.0, 1.0));
				if (clear >= 0.99) {
					break;
				}
			}
		}
		dust_cov *= 1.0 - clear * 0.92;
		dust_cov *= 1.0 - sweep_clear * 0.95;
		if (wipe_radius > 0.02) {
			float wd = length(world_pos - wipe_center);
			float cleared = 1.0 - smoothstep(wipe_radius * 0.7, wipe_radius, wd);
			float wet = smoothstep(wipe_radius * 0.78, wipe_radius * 0.94, wd)
				* (1.0 - smoothstep(wipe_radius * 0.94, wipe_radius * 1.12, wd));
			dust_cov *= 1.0 - cleared * 0.96;
			col += vec3(0.82, 0.93, 1.0) * wet * 0.4;
		}
		if (spot_algae > 0.01) {
			float gsa = step(0.972, fp_hash(floor(world_pos.xy * 26.0 + world_pos.z)));
			col = mix(col, vec3(0.1, 0.38, 0.08), gsa * spot_algae);
		}
		col = mix(col, mix(col, dust_col, 0.72), clamp(dust_cov, 0.0, 0.78));
		dust_keep = clamp(dust_cov * 1.4, 0.0, 1.0);
	}

	// Salt creep / hard-water spots above the waterline (#32).
	if (salt_creep > 0.01 && world_pos.y > water_surface_y) {
		float rim_band = 1.0 - smoothstep(0.0, 0.55, world_pos.y - water_surface_y);
		float spot = step(0.9, fp_hash(floor(world_pos.xz * 18.0 + world_pos.y * 9.0)));
		col = mix(col, col * 1.2 + vec3(0.16, 0.15, 0.12), spot * rim_band * salt_creep * 0.7);
	}
	// VISUAL_TRUTH #115 — faint dust arcs on outer glass above the waterline.
	if (world_pos.y > water_surface_y + 0.02 && abs(n.y) < 0.52) {
		float outer_face = pow(max(dot(n, view_dir), 0.0), 0.48);
		float above_wl = smoothstep(water_surface_y + 0.03, water_surface_y + 0.28, world_pos.y);
		above_wl *= 1.0 - smoothstep(water_surface_y + 0.45, water_surface_y + 1.25, world_pos.y);
		vec2 to_wipe = world_pos.xz - wipe_center.xz;
		float wipe_ang = atan(to_wipe.y, to_wipe.x);
		float wipe_rad = length(to_wipe);
		float arc_a = atan(world_pos.z - wipe_center.z + 0.55, world_pos.x - wipe_center.x - 0.35);
		float arc_b = atan(world_pos.z + 0.9, world_pos.x + 1.15);
		float arc_cov = smoothstep(0.58, 0.84, fp_hash(floor(vec2(wipe_ang * 2.9, wipe_rad * 2.4))));
		arc_cov = max(arc_cov, smoothstep(0.54, 0.80, fp_hash(floor(vec2(arc_a * 3.2, world_pos.y * 4.8)))));
		arc_cov = max(arc_cov, smoothstep(0.56, 0.82, fp_hash(floor(vec2(arc_b * 2.6 - 1.7, world_pos.y * 3.6)))));
		float dust_above = arc_cov * above_wl * outer_face * clamp(green_dust * 0.92 + 0.12, 0.08, 1.0);
		dust_above *= 1.0 - sweep_clear * 0.94;
		if (wipe_radius > 0.02) {
			float wd3 = length(world_pos - wipe_center);
			float cleared = 1.0 - smoothstep(wipe_radius * 0.62, wipe_radius * 1.02, wd3);
			float sweep = abs(atan(to_wipe.y, to_wipe.x) - atan(wipe_center.z - world_pos.z,
				wipe_center.x - world_pos.x + 0.08));
			sweep = min(sweep, 6.28318 - sweep);
			cleared = max(cleared, (1.0 - smoothstep(0.05, 0.42, sweep))
				* (1.0 - smoothstep(wipe_radius * 0.55, wipe_radius * 1.18, wd3)) * 0.9);
			dust_above *= 1.0 - cleared * 0.93;
		}
		col = mix(col, col * 0.91 + vec3(0.07, 0.06, 0.05), dust_above * 0.36);
	}
	if (wipe_clear_strength > 0.01) {
		float edge_w = 1.0 - smoothstep(0.0, 0.07, abs(world_pos.x - wipe_sweep_x));
		float pane_face_w = pow(max(dot(n, view_dir), 0.0), 0.5);
		col += vec3(0.84, 0.94, 1.0) * edge_w * wipe_clear_strength * pane_face_w * 0.38;
	}

	// Chromatic fringe on high-contrast glass edges (#35).
	if (chroma_fringe > 0.01 && perf_tier < 0.5) {
		float fringe = pow(fresnel, 8.0) * chroma_fringe;
		col.r += fringe * 0.06;
		col.b -= fringe * 0.05;
	}
	if (scratch_strength > 0.01) {
		float hair = step(0.988, fp_hash(floor(vec2(world_pos.y * 46.0, world_pos.x * 2.2 + world_pos.z))));
		col += vec3(0.86, 0.9, 0.93) * hair * scratch_strength * fresnel * 0.4;
	}
	// VISUAL_TRUTH #127 — one tiny bright rim chip (world.gd scratch_strength > ~45 d).
	if (scratch_strength > 0.05) {
		vec2 chip_xy = vec2(
			mix(-1.05, 1.05, fp_hash(vec2(8.2, 31.5))),
			mix(-0.82, 0.82, fp_hash(vec2(19.1, 4.7))));
		float chip_d = length(world_pos.xz - chip_xy);
		float chip = (1.0 - smoothstep(0.005, 0.026, chip_d))
			* smoothstep(0.90, 0.996, n.y)
			* (1.0 - smoothstep(0.0, 0.04, tank_top_y - world_pos.y));
		col += vec3(1.0, 0.97, 0.92) * chip * scratch_strength * 0.95;
	}

	// VISUAL_TRUTH #126 — darker vertical corner joint (double-pane edge-on).
	float corner_x = abs(world_pos.x);
	float corner_z = abs(world_pos.z);
	float corner_in = smoothstep(0.48, 0.90, min(corner_x, corner_z))
		* smoothstep(0.42, 0.86, max(corner_x, corner_z));
	float corner_seam = 1.0 - is_acrylic * 0.82;
	if (corner_in > 0.02 && abs(n.y) < 0.48) {
		float edge_on = smoothstep(0.40, 0.78, abs(abs(n.x) - abs(n.z)));
		float corner_line = corner_in * (0.38 + edge_on * 0.62)
			* smoothstep(0.52, 0.90, fresnel) * pow(max(dot(n, view_dir), 0.0), 0.42);
		float horiz_join = max(
			(1.0 - smoothstep(0.0, 0.10, abs(world_pos.y - water_surface_y))) * 0.55,
			(1.0 - smoothstep(0.0, 0.11, abs(world_pos.y - tank_top_y))) * 0.45);
		corner_line *= horiz_join + 0.42;
		col = mix(col, col * 0.70 + vec3(0.02, 0.04, 0.07), corner_line * 0.38 * corner_seam);
	}
	// VISUAL_TRUTH #133 — corner grazing doubles glass tint + faint edge pair.
	float two_pane = smoothstep(0.62, 0.94, fresnel) * corner_in
		* step(abs(n.y), 0.46) * smoothstep(0.22, 0.68, 1.0 - abs(dot(n, view_dir)));
	two_pane *= corner_seam;
	if (two_pane > 0.02) {
		col = mix(col, mix(col, glass_color.rgb * 1.75, 0.42), two_pane * 0.26);
		float edge_double = two_pane * smoothstep(0.70, 0.94, fresnel);
		float pair_off = sin(world_pos.y * 118.0 + corner_x * 40.0) * 0.5 + 0.5;
		col += vec3(0.10, 0.14, 0.17) * edge_double * mix(0.14, 0.22, pair_off);
		col -= vec3(0.05, 0.06, 0.08) * edge_double * mix(0.22, 0.10, pair_off);
	}

	// Dark silhouette frame (#58) — thin ink line at grazing tank edges so
	// the aquarium reads as a contained volume, not an open box.
	float silhouette = smoothstep(0.68, 0.94, fresnel);
	float edge_ink = silhouette * (1.0 - smoothstep(0.82, 0.98, abs(dot(n, view_dir))));
	col = mix(col, col * 0.28 + vec3(0.02, 0.05, 0.08), edge_ink * 0.62);

	// Fresnel rim bloom (#60) — glass brightens as you orbit to grazing angles.
	float fresnel_rim = pow(fresnel, 1.65);
	// VISUAL_TRUTH_500 #388 — fade face-on haze when the camera hugs a pane.
	float cam_dist = length(CAMERA_POSITION_WORLD - world_pos);
	float face_veil_near = smoothstep(0.35, 1.2, cam_dist);
	float face_veil_live = face_veil * face_veil_near;
	// What a grazing pane mirrors is the room, and a room lit by the tank is
	// dim: a white wash here turned both side panes into bright sheets either
	// side of the scape.
	col += vec3(0.90, 0.96, 1.0) * fresnel_rim * 0.38 * mix(1.0, 0.45, 1.0 - face_veil_live);

	float alpha = glass_color.a + fresnel * 0.04 + top_rim * 0.03 + meniscus * 0.02 + ring_above * 0.05;
	alpha += chrome * 0.08;
	alpha += fresnel_rim * 0.07 + edge_ink * 0.04;
	// Face-on panes thin out; edges, rim, waterline, grazing angles and the
	// algae dust (a real deposit) keep their full weight.
	float glass_keep = clamp(max(max(fresnel_rim * 0.7, edge_section * 0.8),
		max(max(chrome, edge_ink), max(top_rim, dust_keep)))
		+ meniscus + ring_above, 0.0, 1.0);
	float veil = mix(face_veil_live, face_veil_live * 0.15, iaq_look_flat);
	alpha *= mix(veil, 1.0, glass_keep);
	// Prism stacks four panes — hold the translucency ceiling a hair lower so
	// common front views never milk into opaque walls (#055).
	float alpha_cap = tank_shape_id < 0.5 ? 0.26 : 0.30;
	if (topdown_glass > 0.5) {
		float lip = smoothstep(0.5, 0.9, max(abs(n.y), fresnel));
		col += vec3(0.92, 0.97, 1.0) * lip * 0.7;
		alpha = lip * 0.5;
	}
	ALBEDO = col;
	// Several panes overlap in the main view. Keep the opacity floor on
	// seams and reflections without erasing the face-on veil adjustment.
	float pane_floor = mix(0.003, 0.02, glass_keep);
	ALPHA = max(clamp(alpha, pane_floor, alpha_cap), rim_spec * 0.94);
}
