// Voxel-aquarium water volume — depth tint, dual ripples, meniscus, caustics, fog.

shader_type spatial;
// depth_draw_opaque matches the shipped look. Floaters are placed above the
// water mesh so depth doesn't eat them (see world.gd).
render_mode blend_mix, cull_disabled, depth_draw_opaque, unshaded;

uniform vec4 shallow_color : source_color = vec4(0.42, 0.62, 0.66, 0.12);
uniform vec4 deep_color : source_color = vec4(0.04, 0.10, 0.14, 0.22);
uniform vec4 tint_color : source_color = vec4(0.83, 0.55, 0.25, 1.0);
uniform float tint_strength : hint_range(0.0, 1.0) = 0.0;
uniform float bloom_haze : hint_range(0.0, 1.0) = 0.0;
uniform float wave_amplitude : hint_range(0.0, 0.12) = 0.028;
uniform float wave2_amplitude : hint_range(0.0, 0.08) = 0.012;
uniform float wave_speed = 0.85;
uniform float wave_scale = 0.42;
uniform float caustic_intensity : hint_range(0.0, 1.0) = 0.55;
uniform float caustic_pixel : hint_range(0.0, 1.0) = 0.0;
uniform float sparkle_pixels : hint_range(0.0, 1.0) = 0.0;
uniform float caustic_step : hint_range(0.0, 1.0) = 0.0;
// Adaptive quality is driven by Main's existing shader-cost ladder.  The
// default (0) preserves the full three-scale water-light pattern.  Lower
// tiers remove only high-frequency layers first, so stressed hardware still
// reads as moving water rather than a flat tinted box.
uniform int aquatic_detail : hint_range(0, 3) = 0;
uniform vec3 light_color : source_color = vec3(0.55, 0.75, 0.95);
uniform float water_floor_y = 1.0;
uniform float water_surface_y = 6.5;
uniform float depth_fog : hint_range(0.0, 1.0) = 0.45;
// Share of the volume's own alpha kept on its VERTICAL faces - the ones seen
// through the front and back glass. Solids already pay for the water between
// them and the eye (apply_water_column_ws in palette_tint.gdshaderinc), so a
// full-strength veil on the box faces counted that haze twice: two faces at
// 0.12-0.22 alpha each laid a lit teal sheet over the whole scape, lifted
// every shadow to mid-grey and was most of why the tank read as flat. The
// surface cap keeps its full alpha. 1 = legacy.
uniform float side_veil : hint_range(0.0, 1.0) = 0.42;
// Legacy pixel knobs (render panel / #053): continuous exponential fog is
// always used now; bands only bias dither strength when > 0.
uniform float depth_fog_bands : hint_range(0.0, 1.0) = 0.0;
uniform int depth_fog_band_count : hint_range(2, 12) = 6;
uniform float depth_fog_band_soft : hint_range(0.0, 1.0) = 0.0;
uniform float day_phase_offset = 0.0;
uniform float ice_lens : hint_range(0.0, 1.0) = 0.0;
uniform float moonlight : hint_range(0.0, 1.0) = 0.0;
uniform float sunset_warmth : hint_range(0.0, 1.0) = 0.0;
uniform float tank_shape_id : hint_range(0.0, 3.0) = 0.0;
uniform float vessel_style : hint_range(0.0, 6.0) = 0.0;
// Bacterial bloom — milky pale cast during the early cycling phase.
// Real tanks during ammonia-spike cycles look hazy white as
// heterotrophic bacteria explode and fail to colonize substrate. Clears
// once the cycle establishes and ammonia drops.
uniform float bacterial_bloom : hint_range(0.0, 1.0) = 0.0;
uniform vec3 bloom_color : source_color = vec3(0.86, 0.88, 0.84);
uniform float palette_hue_shift : hint_range(-0.5, 0.5) = 0.0;
uniform float palette_saturation : hint_range(0.5, 1.5) = 1.0;
uniform float palette_warmth : hint_range(-1.0, 1.0) = 0.0;
uniform float palette_value : hint_range(0.7, 1.3) = 1.0;
// Screen-space refraction — the single biggest "this is real water" lever.
// The scene behind the glass is sampled with a UV offset driven by the
// surface wave slope, so plants/fish/substrate seen through the water gently
// wobble. Kept subtle by default so the chunky pixel look survives.
// SCREEN-SPACE REFRACTION WAS REMOVED HERE (VISUAL_DIRECTIONS #12).
//
// It never ran. world_atmosphere.gd enabled it only when
// `OS.get_name() != "macOS" and RenderingServer.get_current_rendering_method()
// == "forward_plus"`, and project.godot ships `renderer/rendering_method="mobile"`
// (with the web override also mobile), so the second half of that condition was
// false in every build on every platform. The uniform, the branch and the
// screen-texture sampler had been carried, and described in this header as
// "the single biggest 'this is real water' lever", for as long as they had
// existed without once executing.
//
// Deleted rather than switched on: the reason macOS was excluded — Metal
// returning black for hint_screen_texture and painting a dark slab over the
// tank — is real and is the platform this is developed on, so enabling the
// path would mean shipping an effect nobody here can see fail. The wobble
// itself is worth having; the mobile-safe way to get it is to displace the
// surface's own terms rather than sample the screen, and that is a deliberate
// piece of work rather than a flag flip.
// Depth absorption — warm wavelengths (red, then green) fade with depth, the
// way real water swallows red light first. Gives the column a sense of volume.
uniform float depth_absorption : hint_range(0.0, 1.0) = 0.4;
// Shader depth haze for Metal/macOS where volumetric fog is off (#11, #20).
uniform float aerial_haze : hint_range(0.0, 1.0) = 0.0;
uniform float camera_radius = 15.5;
uniform float surface_reflection : hint_range(0.0, 1.0) = 0.24;
uniform float underside_mirror : hint_range(0.0, 1.0) = 0.24;
uniform vec3 room_sky_color : source_color = vec3(0.55, 0.48, 0.42);
// Top-down / pond mode: calm glass (#17) + health sheen (#20).
uniform float pond_calm : hint_range(0.0, 1.0) = 0.0;
uniform float pond_health_gloss : hint_range(0.0, 1.0) = 1.0;
uniform float pond_wind : hint_range(0.0, 1.0) = 0.0;
uniform float pond_wake_activity : hint_range(0.0, 1.0) = 0.0;
uniform vec3 pond_color_spill : source_color = vec3(0.0);
uniform float pond_color_spill_gain : hint_range(0.0, 1.0) = 0.0;
uniform vec4 pond_dimple_points[12];
uniform int dimple_count = -1;
uniform vec4 surface_fish[8];
uniform int surface_fish_count = -1;
uniform vec4 surface_food[6];
uniform int surface_food_count = -1;
// Specular glint band — tracks fixture position along tank width (#52).
uniform float fixture_glint_center : hint_range(-24.0, 24.0) = 0.0;
uniform float fixture_glint_width : hint_range(0.5, 16.0) = 7.0;
uniform vec2 outflow_xz = vec2(999.0, 999.0);
uniform float outflow_gain : hint_range(0.0, 1.0) = 0.0;
// VISUAL_TRUTH #031 — shader-local defaults when world does not push outflow_xz.
uniform vec2 outflow_pos_xz = vec2(-2.2, -0.8);
uniform float outflow_strength : hint_range(0.0, 1.0) = 0.0;
// VISUAL_TRUTH #028 — unit jet heading for wave-direction bias (0 = derive from flow).
uniform vec2 outflow_dir = vec2(0.0, 0.0);
// VISUAL_TRUTH #049 — rolling boil dome + agitation above an active airstone.
uniform vec2 airstone_pos_xz = vec2(0.0, 0.0);
uniform float airstone_boil : hint_range(0.0, 1.0) = 0.0;
// VISUAL_TRUTH #058 — film/dust vs crisp fixture glare (1 = skimmed & agitated).
uniform float surface_cleanliness : hint_range(0.0, 1.0) = 0.75;
uniform float tank_half_depth : hint_range(1.0, 24.0) = 4.0;
uniform float tank_half_width : hint_range(1.0, 24.0) = 4.0;
uniform float flow_distortion : hint_range(0.0, 1.0) = 0.0;
uniform float turbidity_haze : hint_range(0.0, 1.0) = 0.0;
// VISUAL_TRUTH #036 — fine in-volume micro-bubble scatter after a water change.
uniform float water_change_haze : hint_range(0.0, 1.0) = 0.0;
uniform float floor_bounce : hint_range(0.0, 1.0) = 0.0;
uniform vec3 floor_bounce_tint = vec3(1.08, 1.03, 0.94);
// REAL_TANK_FIDELITY water-as-medium leftovers.
uniform float tannin_depth_ramp : hint_range(0.0, 1.0) = 0.0;
uniform float protein_film : hint_range(0.0, 1.0) = 0.0;
uniform vec2 film_break_xz = vec2(999.0, 999.0);
uniform float film_break : hint_range(0.0, 1.0) = 0.0;
uniform vec2 botanical_xz = vec2(999.0, 999.0);
uniform float botanical_tint : hint_range(0.0, 1.0) = 0.0;
uniform float thermal_seam : hint_range(0.0, 1.0) = 0.0;
uniform float thermal_seam_y = 4.5;
// VISUAL_TRUTH #050 — faint mid-height band while a cold tank stratifies.
uniform float thermocline_shimmer : hint_range(0.0, 1.0) = 0.0;
uniform vec3 heater_pos = vec3(0.0, -999.0, 0.0);
uniform float heater_shimmer : hint_range(0.0, 1.0) = 0.0;
uniform vec3 bubble_column_pos = vec3(0.0);
uniform float bubble_column_glow : hint_range(0.0, 1.0) = 0.0;
uniform float column_own_color : hint_range(0.0, 1.0) = 0.0;
uniform vec3 column_tint_rgb : source_color = vec3(0.55, 0.72, 0.42);
uniform float bed_attenuation : hint_range(0.0, 1.0) = 0.35;
uniform float turbidity_cone : hint_range(0.0, 1.0) = 0.0;
uniform vec3 fixture_world_pos = vec3(0.0, 8.0, 0.0);
// ---- Surface specular (VISUAL_DIRECTIONS #3) ----
// The one place a real aquarium photograph is blown out is the water surface
// directly under the fixture, and this render had nothing like it: a capture
// measured p99 at 158/255, with the palette's own `ffffff` and `f8f4e0` rungs
// never selected anywhere in the frame. The existing glint and glass-rim terms
// are 0.16-0.22 additive washes on a translucent surface — they tint, they do
// not blow out.
//
// A tight Blinn lobe against the fixture position does. Deliberately narrow:
// the point is a small hot band the eye reads as wet, not a brighter tank.
// gain 0 is off; world_atmosphere.gd drives it.
uniform float surface_spec_gain : hint_range(0.0, 3.0) = 0.0;
// 190 was a mirror. A rippled surface is not a mirror — its glitter path is
// broad and multi-lobed, and at a 512x288 internal render a lobe that tight
// falls between pixels: the first version of this moved the frame's p99 by
// nothing at all.
uniform float surface_spec_power : hint_range(8.0, 400.0) = 56.0;
// ---- Real-water surface (2026-09-23) ----
// The vertex waves lift the cap but never touched its NORMAL, so every
// surface term — fresnel, the fixture specular, the underside — saw a flat
// sheet: the specular under the lamp rendered as one smooth white oval.
// surface_ripple_slope perturbs the cap's normal with an analytic capillary
// ripple (three directional sines, no texture), which breaks that oval into a
// glitter path and makes the fresnel shimmer. 0 = the old flat sheet.
uniform float surface_ripple_slope : hint_range(0.0, 0.5) = 0.26;
// Total internal reflection. Seen from below (the camera under the waterline,
// looking up through the front glass), a real surface is a silver mirror
// outside Snell's window (~48.6 deg from vertical) and a bright window onto
// the room inside it. The old underside branch lived inside a view-space
// "faces up" test, so from below — where the cap faces down — it never ran.
uniform float tir_strength : hint_range(0.0, 1.0) = 1.0;
// Baked two-layer caustic tile (scripts/baked_caustics.gd). 1 = two texture
// reads per web instead of a 3x3 Worley search; the water volume evaluated
// up to five of those per fragment over most of the screen.
uniform sampler2D baked_caustics_tex : filter_linear, repeat_enable;
uniform float caustic_baked = 0.0;
// ---- Underside mirror (alive pass, 2026-09-29) ----
// Photographed from below, a planted tank's surface is the BRIGHTEST thing in
// the frame: a lamp-coloured mirror carrying an upside-down copy of the fish
// packed under it, peppered with trapped bubbles and film. The old mirror was
// a constant grey-blue at <= 65% alpha over the dark lid, which is exactly the
// dull grey plane the captures showed.
//
// under_glow scales the mirror sheet. under_reflect mixes in the reflected
// tank, read from the screen copy the glass shader already forces (so the
// sample costs no extra pass). It is sampled with filter_linear and LOD 0:
// the Mobile renderer builds no mip chain for the screen copy, and a
// mipmapped sampler there reads undefined levels - the black slab that got
// screen reads banned on macOS in the first place. 0 = sheet only.
uniform float under_glow : hint_range(0.0, 2.0) = 1.0;
// Outside Snell's window the surface is a total-internal-reflection mirror:
// what it shows IS the tank, upside down, not a bright sheet. At 0.55 with the
// sheet added back on top, the copy washed out to the grey-white plane the
// close captures showed; 0.9 keeps it a mirror, the sheet only filling where
// the reflected sample falls off screen (REAL_TANK top-10 #5).
uniform float under_reflect : hint_range(0.0, 1.0) = 0.9;
// How far below the surface the reflected ray is assumed to land before it
// meets something. A constant is wrong in general and right where it matters:
// the fish crowd and the valli runs live in the top couple of units.
uniform float under_reach : hint_range(0.2, 8.0) = 2.4;
uniform sampler2D under_screen_tex : hint_screen_texture, filter_linear, repeat_disable;
// Surface film + trapped bubbles. Real ones gather where the surface is
// still: under and between floaters and along the glass.
uniform float surface_film : hint_range(0.0, 1.0) = 0.55;
// xz = world centre, z = canopy radius, w = 1 while the floater is live.
// Pushed by AquariumVisuals.sync_floater_shadows at the cosmetic tick.
uniform vec4 floater_pts[32];
uniform int floater_count = 0;
// Radial fallback for curved tanks: > 0 means UV.x is not the cap's radial
// coordinate and the edge band is measured as length(xz) / edge_radius.
uniform float edge_radius = 0.0;
global uniform vec4 iaq_backlight;
global uniform vec4 iaq_backlight_tint;

#include "res://shaders/palette_tint.gdshaderinc"
#include "res://shaders/beam_cone.gdshaderinc"
#include "res://shaders/flow_field.gdshaderinc"
#include "res://shaders/surface_field.gdshaderinc"
#include "res://shaders/water_fog.gdshaderinc"

varying vec3 world_pos;
varying float surface_lift;
// The current just under the surface here (REAL_TANK top-10 #4).
varying vec3 v_surface_flow;

// Incident light is shared with the solid tank surfaces. A dim lamp must
// produce a dim reflection; normalising its RGB alone made a nearly-off LED
// paint the same luminous water ceiling as a fully powered one.
vec4 water_point_source(vec3 wpos, vec4 source, vec4 tint) {
	if (source.w <= 0.0) {
		return vec4(0.0);
	}
	vec3 delta = source.xyz - wpos;
	float distance2 = dot(delta, delta);
	float attenuation = max(source.w, 0.0) / (1.0 + max(tint.w, 0.0) * distance2);
	return vec4(delta * inversesqrt(max(distance2, 0.0001)), attenuation);
}

vec3 water_incident_rgb(vec4 fixture, vec4 accent1, vec4 accent2) {
	vec3 direct = iaq_beam_tint.rgb * max(iaq_beam_cone.w, 0.0)
		* fixture.w * 2.0;
	direct += iaq_sun_tint.rgb * max(iaq_sun_light.w, 0.0);
	direct += iaq_moon_tint.rgb * max(iaq_moon_light.w, 0.0);
	direct += iaq_accent1_tint.rgb * accent1.w * 0.65;
	direct += iaq_accent2_tint.rgb * accent2.w * 0.65;
	return max(direct, vec3(0.0));
}

vec3 water_light_response(vec3 incident, vec3 wpos) {
	float ambient = max(iaq_beam_tint.w * iaq_room_light * iaq_tank_ambient_mul(wpos), 0.0);
	// The rear lamp has its own local wash below. Keep that wash readable
	// when it is the only lamp without inventing a globally bright ceiling.
	float rear = 0.0;
	if (iaq_backlight.w > 0.0) {
		vec3 delta = wpos - iaq_backlight.xyz;
		rear = iaq_backlight.w
			/ (1.0 + max(iaq_backlight_tint.a, 0.0) * dot(delta, delta));
	}
	return clamp(max(max(vec3(ambient), incident), rear * max(iaq_backlight_tint.rgb, vec3(0.0)))
		* iaq_tank_depth_gain(wpos), vec3(0.0), vec3(1.5));
}

// Spectrum and amplitude stay separate. The shared continuous light response
// below controls brightness; this hue is only for reflected/scattered color.
vec3 lamp_rgb(vec3 fallback, vec3 incident) {
	vec3 lamp = incident;
	if (max(max(lamp.r, lamp.g), lamp.b) <= 0.001) {
		lamp = fallback;
	}
	return lamp / max(max(lamp.r, lamp.g), max(lamp.b, 0.001));
}

// Floater proximity at a surface point: x = inside a canopy (0..1),
// y = the still-water ring around it where film and bubbles pile up.
vec2 floater_cover(vec2 p) {
	if (floater_count <= 0) {
		return vec2(0.0);
	}
	float inside = 0.0;
	float ring = 0.0;
	for (int i = 0; i < 32; i++) {
		if (i >= floater_count) {
			break;
		}
		vec4 f = floater_pts[i];
		if (f.w < 0.5) {
			continue;
		}
		float d = length(p - f.xy);
		float r = max(f.z, 0.05);
		inside = max(inside, 1.0 - smoothstep(r * 0.62, r, d));
		ring = max(ring, smoothstep(r * 0.5, r * 0.95, d) * (1.0 - smoothstep(r * 1.1, r * 2.2, d)));
	}
	return vec2(inside, ring);
}

// VISUAL_TRUTH #029 — same floor as SurfaceField.FLOATER_DAMP_FLOOR (0.18).
float floater_ripple_damp(vec2 xz) {
	if (floater_count <= 0) {
		return 1.0;
	}
	float cover = floater_cover(xz).x;
	return mix(1.0, 0.18, cover);
}

vec2 iaq_resolve_outflow_xz() {
	if (outflow_gain > 0.0001) {
		return outflow_xz;
	}
	return outflow_pos_xz;
}

float iaq_resolve_outflow_strength() {
	return max(outflow_gain, outflow_strength);
}

vec2 iaq_outflow_wave_bias_dir(vec2 flow_xz) {
	if (length(outflow_dir) > 0.02) {
		return normalize(outflow_dir);
	}
	float str = iaq_resolve_outflow_strength();
	if (str > 0.0001 && length(flow_xz) > 0.02) {
		return normalize(flow_xz);
	}
	if (length(flow_xz) > 0.02) {
		return normalize(flow_xz);
	}
	return vec2(0.83, 0.56);
}

// One 2D ripple term; spectrum weight scales amplitude (−1/f style across four terms).
float iaq_wave_spectrum_term(vec2 xz, vec2 dir, float k_mul, float spec_w, float tt, float spd,
		float scl) {
	vec2 perp = vec2(-dir.y, dir.x);
	float along = dot(xz, dir) * scl * k_mul;
	float across = dot(xz, perp) * scl * k_mul * 0.91;
	float t_along = tt * spd * mix(1.05, 2.1, k_mul * 0.34);
	float t_cross = tt * spd * mix(0.74, 1.9, k_mul * 0.28);
	return sin(along + t_along) * cos(across - t_cross) * spec_w;
}

// VISUAL_TRUTH #028 — four-term analytic spectrum, headings biased toward the return jet.
float iaq_wave_spectrum_sum(vec2 xz, vec2 flow_xz, float tt, float spd, float scl, float amp_a,
		float amp_b) {
	vec2 bias = iaq_outflow_wave_bias_dir(flow_xz);
	vec2 d0 = normalize(mix(vec2(0.83, 0.56), bias, 0.44));
	vec2 d1 = normalize(mix(vec2(-0.47, 0.88), bias, 0.38));
	vec2 d2 = normalize(mix(vec2(0.21, -0.98), bias, 0.34));
	vec2 d3 = normalize(mix(vec2(-0.62, -0.78), bias, 0.40));
	float low = iaq_wave_spectrum_term(xz, d0, 1.00, 0.52, tt, spd, scl)
		+ iaq_wave_spectrum_term(xz, d1, 1.55, 0.33, tt, spd, scl);
	float high = iaq_wave_spectrum_term(xz, d2, 3.20, 0.55, tt, spd, scl)
		+ iaq_wave_spectrum_term(xz, d3, 2.10, 0.28, tt, spd, scl);
	return amp_a * low + amp_b * high;
}

float iaq_surface_film_dust() {
	return 1.0 - surface_cleanliness;
}

float iaq_surface_glare_sharpness() {
	return mix(0.70, 1.24, surface_cleanliness);
}

// VISUAL_TRUTH #043 — tight meniscus ring at each live floater canopy edge.
float iaq_floater_dimple_ring(vec2 p) {
	if (floater_count <= 0) {
		return 0.0;
	}
	float ring = 0.0;
	for (int i = 0; i < 32; i++) {
		if (i >= floater_count) {
			break;
		}
		vec4 f = floater_pts[i];
		if (f.w < 0.5) {
			continue;
		}
		float d = length(p - f.xy);
		float r = max(f.z, 0.05);
		float edge = smoothstep(r * 0.86, r * 0.97, d)
			* (1.0 - smoothstep(r * 1.01, r * 1.12, d));
		ring = max(ring, edge);
	}
	return ring;
}

// VISUAL_TRUTH #031 — standing capillary ripples in a V downstream of the return.
// xy = dhdx/dhdz contribution, z = height bump.
vec3 iaq_outflow_v_wedge(vec2 xz, vec2 flow_xz, float tt) {
	float str = iaq_resolve_outflow_strength();
	if (str < 0.0001) {
		return vec3(0.0);
	}
	vec2 op = iaq_resolve_outflow_xz();
	vec2 rel = xz - op;
	vec2 axis = vec2(0.0, 1.0);
	if (length(flow_xz) > 0.02) {
		axis = normalize(flow_xz);
	}
	vec2 bitan = vec2(-axis.y, axis.x);
	float along = dot(rel, axis);
	float across = dot(rel, bitan);
	float envelope = exp(-dot(rel, rel) * 1.55) * str;
	float in_v = (1.0 - smoothstep(-0.04, 0.16, abs(across) - along * 0.38))
		* smoothstep(-0.25, 0.10, along) * smoothstep(2.6, 0.35, along);
	float ripple = sin(along * 10.5 - tt * wave_speed * 2.4)
		+ sin(abs(across) * 14.0 + along * 3.6 - tt * wave_speed * 1.9) * 0.52;
	float h = ripple * 0.015 * envelope * in_v;
	float dh = cos(along * 10.5 - tt * wave_speed * 2.4) * 10.5 * 0.015 * envelope * in_v;
	vec2 grad = axis * dh;
	return vec3(grad.x, h, grad.y);
}

// VISUAL_TRUTH #049 — persistent dome + local ripple gain above the column.
vec2 iaq_airstone_boil_field(vec2 xz, float tt) {
	if (airstone_boil < 0.0001) {
		return vec2(0.0);
	}
	vec2 rel = xz - airstone_pos_xz;
	float r2 = dot(rel, rel);
	float dome = exp(-r2 * 3.4) * airstone_boil;
	float h = dome * (0.020 + sin(tt * wave_speed * 3.8 + length(rel) * 9.0) * 0.004);
	float agit = dome * (0.42 + 0.35 * sin(tt * wave_speed * 4.6 - rel.x * 5.0 + rel.y * 4.0));
	return vec2(h, agit);
}

// VISUAL_TRUTH #087 — fixture reflection reads as a bar at high / top-down views.
float iaq_topdown_cam(vec3 wpos, vec3 cam_pos) {
	vec3 v = normalize(cam_pos - wpos);
	return smoothstep(0.40, 0.82, dot(v, vec3(0.0, 1.0, 0.0)));
}

float iaq_fixture_bar_mirror(vec2 xz, float top_cam) {
	if (top_cam < 0.02) {
		return 0.0;
	}
	vec2 rel = xz - fixture_world_pos.xz;
	vec2 tan = vec2(1.0, 0.0);
	float half_len = fixture_glint_width;
	if (iaq_beam_axis.w > 0.5) {
		vec3 ax = iaq_beam_axis.xyz;
		float ax_len = length(ax);
		if (ax_len > 1e-4) {
			tan = normalize(vec2(ax.x, ax.z));
			half_len = ax_len * 0.5;
		}
	}
	vec2 bitan = vec2(-tan.y, tan.x);
	float along = dot(rel, tan);
	float across = dot(rel, bitan);
	float w_across = max(fixture_glint_width * 0.38, 0.12);
	float bar = (1.0 - smoothstep(half_len * 0.90, half_len * 1.02, abs(along)))
		* exp(-(across * across) / (w_across * w_across));
	return bar * top_cam;
}

// VISUAL_TRUTH #044 — analytic underside mirror when screen read is black.
vec3 iaq_under_mirror_fallback(vec3 wpos, vec3 fixture_pos, vec3 lamp, vec3 sheet,
		vec2 rgrad, float glint_w, float top_cam, vec4 beam_sample) {
	vec3 mpos = wpos;
	mpos.x = fixture_pos.x + (fixture_pos.x - wpos.x);
	mpos.z = fixture_pos.z + (fixture_pos.z - wpos.z);
	vec2 lamp_rel = mpos.xz - fixture_pos.xz;
	float gw = max(glint_w * 0.65, 0.14);
	float fixture_ellipse = exp(-dot(lamp_rel, lamp_rel) / (gw * gw));
	float bar = iaq_fixture_bar_mirror(mpos.xz, top_cam);
	float beam_hot = clamp(beam_sample.w * iaq_beam_cone.w * 2.0, 0.0, 1.0);
	vec4 beam_m = iaq_beam_at(mpos);
	beam_hot = max(beam_hot, clamp(beam_m.w * iaq_beam_cone.w * 2.0, 0.0, 1.0));
	vec3 copy = sheet;
	float hot = fixture_ellipse * 0.92 + bar * 0.58;
	copy += lamp * hot * (0.38 + beam_hot * 0.45);
	copy += mix(vec3(0.92, 0.96, 1.0), lamp, 0.35) * beam_hot * fixture_ellipse * 0.22;
	return copy;
}

// Organic caustics web (matches caustics.gdshader) — drifting Worley cells.
#include "res://shaders/caustic_common.gdshaderinc"

// One caustic web sample: baked tile when bound, live Worley otherwise.
float water_web(vec2 uv, float tt) {
	if (caustic_baked > 0.5) {
		float a = texture(baked_caustics_tex, uv * 0.25 + vec2(tt * 0.031, -tt * 0.019)).r;
		float b = texture(baked_caustics_tex, uv * 0.31 + vec2(-tt * 0.022, -tt * 0.027)).g;
		float tight = min(a, b);
		return clamp(tight * 0.75 + a * b * 0.8, 0.0, 1.0);
	}
	return worley_caustic(uv, tt);
}

// Analytic capillary-ripple slope (d height / d xz) at a world XZ. Three
// directional waves at unrelated wavelengths so the glitter never grids.
vec2 ripple_slope(vec2 p, float tt) {
	const vec2 D1 = vec2(0.83, 0.56);
	const vec2 D2 = vec2(-0.47, 0.88);
	const vec2 D3 = vec2(0.21, -0.98);
	float p1 = dot(p, D1) * 2.3 + tt * 1.7;
	float p2 = dot(p, D2) * 3.1 - tt * 2.1;
	float p3 = dot(p, D3) * 4.7 + tt * 2.9;
	return D1 * cos(p1) * 0.55 + D2 * cos(p2) * 0.30 + D3 * cos(p3) * 0.15;
}

// VISUAL_TRUTH #047 — dominant ripple axis from the published surface field.
vec2 iaq_wave_tangent_xz(vec2 xz, vec2 flow_xz, vec2 slope_grad) {
	vec2 g = texture(iaq_surface_tex, iaq_surface_uv(xz)).rg;
	vec2 tan = vec2(0.83, 0.56);
	if (length(g) > 0.002) {
		tan = normalize(vec2(-g.y, g.x));
	} else if (length(flow_xz) > 0.02) {
		tan = normalize(flow_xz);
	} else if (length(slope_grad) > 0.01) {
		tan = normalize(vec2(-slope_grad.y, slope_grad.x));
	}
	return tan;
}

float iaq_wave_glare_stretch(vec2 xz, vec2 slope_grad) {
	vec2 g = texture(iaq_surface_tex, iaq_surface_uv(xz)).rg;
	return 1.0 + 3.2 * clamp(length(g) * 14.0 + length(slope_grad) * 5.0, 0.0, 1.0);
}

float iaq_aniso_glare(vec2 rel_xz, vec2 wave_tan, float width, float stretch) {
	vec2 bitan = vec2(-wave_tan.y, wave_tan.x);
	float along = dot(rel_xz, wave_tan);
	float across = dot(rel_xz, bitan);
	float w_across = max(width * 0.32, 0.07);
	float w_along = max(width * stretch, w_across * 1.6);
	return exp(-(across * across) / (w_across * w_across)
		- (along * along) / (w_along * w_along));
}

// VISUAL_TRUTH #352 — shared CPU cap is GlintBudget.MAX_GLINTS_PER_FRAME (12).
const float IAQ_OPEN_GLINT_THRESHOLD = 0.9962;

// VISUAL_TRUTH #033 — scum collects where the surface current is weakest.
float iaq_protein_quiet_mask(vec2 flow_xz) {
	return 1.0 - smoothstep(0.05, 0.38, length(flow_xz));
}

// VISUAL_TRUTH #046 — dirty water shows faint streaks along local flow.
float iaq_flow_lane_mod(vec3 wpos, vec2 flow_xz, float turb, float tt) {
	if (turb < 0.35) {
		return 0.0;
	}
	float flen = length(flow_xz);
	vec2 tan = vec2(1.0, 0.0);
	if (flen > 0.02) {
		tan = flow_xz / flen;
	}
	vec2 bitan = vec2(-tan.y, tan.x);
	float along = dot(wpos.xz, tan) + wpos.y * 0.08;
	float across = dot(wpos.xz, bitan);
	vec2 cell = floor(vec2(along * 5.5 - tt * 0.12, across * 22.0 + tt * 0.04));
	float h = caustic_hash(cell).x;
	float streak = smoothstep(0.72, 0.92, h)
		* (1.0 - smoothstep(0.0, 0.18, abs(fract(across * 8.0 + h * 0.3) - 0.5)));
	return streak * smoothstep(0.35, 0.72, turb) * (0.35 + flen * 0.55);
}

// VISUAL_TRUTH #050 — horizontal refractive shimmer at mid-depth.
float iaq_thermocline_band(vec3 wpos, float mid_y, float strength, float tt) {
	if (strength < 0.001) {
		return 0.0;
	}
	float band = 1.0 - smoothstep(0.0, 0.28, abs(wpos.y - mid_y));
	float shim = sin(wpos.x * 9.0 + wpos.z * 7.0 + tt * 2.2) * 0.5
		+ sin(wpos.x * 14.0 - tt * 3.1 + wpos.z * 5.0) * 0.5;
	return band * shim * strength;
}

// VISUAL_TRUTH #054 — rare 1–2 px open-water specular cells under strong beam.
float iaq_open_water_glint(vec3 wpos, float beam_strength, float open_k, float tt) {
	if (beam_strength < 0.5 || open_k < 0.001) {
		return 0.0;
	}
	vec2 cell = floor(wpos.xz * 19.0 + wpos.y * 13.0);
	float h = fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
	float rare = step(IAQ_OPEN_GLINT_THRESHOLD, h);
	float twinkle = 0.35 + 0.65 * sin(tt * 4.1 + h * 12.0);
	return rare * twinkle * open_k;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_pos = wp;
	vec3 n = normalize((MODEL_NORMAL_MATRIX * NORMAL));
	surface_lift = 0.0;
	v_surface_flow = vec3(0.0);
	if (n.y > 0.45) {
		// The surface is the top of the same water the fish swim in: where
		// a plume or the outlet breaks it, it boils; where the water wells
		// up or churns it roughens; in the dead corner it lies flat.
		vec3 su = iaq_flow_at(vec3(wp.x, water_surface_y - 0.35, wp.z));
		v_surface_flow = su;
		float agitation = clamp(abs(su.y) * 1.4 + length(su.xz) * 0.55
			+ iaq_flow_turb(vec3(wp.x, water_surface_y - 0.35, wp.z)) * 0.10, 0.0, 1.6);
		float wind_w = sin(wp.x * wave_scale * 0.55 + TIME * wave_speed * 0.35 + wp.z * 0.08)
			* cos(wp.z * wave_scale * 0.48 - TIME * wave_speed * 0.28);
		float calm_waves = mix(1.0, 0.12, pond_calm);
		float wake_amp = 1.0 + pond_wake_activity * 0.55;
		surface_lift = (iaq_wave_spectrum_sum(wp.xz, su.xz, TIME, wave_speed, wave_scale,
					wave_amplitude, wave2_amplitude)
			+ pond_wind * wave_amplitude * 0.35 * wind_w
				* clamp(0.35 + 0.65 * sin(wp.x * 0.16 + TIME * 0.07) * cos(wp.z * 0.13 - TIME * 0.05), 0.0, 1.0)) * calm_waves * wake_amp;
		vec2 fdir = su.xz;
		float flen = length(fdir);
		vec2 faxis = vec2(0.83, 0.56);
		if (flen > 0.02) {
			faxis = fdir / flen;
		}
		float w_flow = sin(dot(wp.xz, faxis) * wave_scale * 0.7 + TIME * wave_speed * (0.35 + flen));
		surface_lift += wave_amplitude * 0.14 * w_flow * clamp(flen * 3.0, 0.0, 1.0);
		vec2 out_pos = iaq_resolve_outflow_xz();
		float out_str = iaq_resolve_outflow_strength();
		vec2 od = wp.xz - out_pos;
		float near_out = exp(-dot(od, od) * 1.8) * out_str;
		surface_lift += (wave_amplitude * 1.4 + sin(TIME * wave_speed * 3.0 + wp.x * 4.0) * 0.012) * near_out;
		vec3 out_wedge = iaq_outflow_v_wedge(wp.xz, su.xz, TIME);
		surface_lift += out_wedge.y;
		vec2 boil_v = iaq_airstone_boil_field(wp.xz, TIME);
		surface_lift += boil_v.x;
		if (floater_count > 0) {
			for (int fi = 0; fi < 32; fi++) {
				if (fi >= floater_count) {
					break;
				}
				vec4 ff = floater_pts[fi];
				if (ff.w < 0.5) {
					continue;
				}
				vec2 fd = wp.xz - ff.xy;
				float fr = max(ff.z, 0.05);
				surface_lift -= exp(-dot(fd, fd) / (fr * fr)) * 0.012;
			}
		}
		if (dimple_count != 0) {
			for (int i = 0; i < 12; i++) {
				if (dimple_count >= 0 && i >= dimple_count) {
					break;
				}
				vec4 pt = pond_dimple_points[i];
				if (pt.w < 0.01) {
					continue;
				}
				vec2 d = wp.xz - pt.xz;
				float r2 = dot(d, d);
				surface_lift -= pt.w * exp(-r2 * 7.5) * pt.z * 0.14;
				float ring = sin(length(d) * 8.0 - TIME * wave_speed * 2.2) * exp(-r2 * 1.6);
				surface_lift += pt.w * ring * pt.z * 0.045;
			}
		}
		surface_lift *= 1.0 + agitation + boil_v.y;
		if (vessel_style > 4.5 && vessel_style < 5.5) {
			surface_lift *= 1.35;
		}
		// VISUAL_TRUTH #029 — floaters shield the surface from wind ripples.
		surface_lift *= floater_ripple_damp(wp.xz);
		VERTEX.y += surface_lift;
	}
}

// Distance from the nearest glass wall (box edge or curved rim).
float iaq_glass_wall_dist(vec3 wp) {
	if (tank_shape_id < 0.5) {
		float ex = tank_half_width - abs(wp.x);
		float ez = tank_half_depth - abs(wp.z);
		return min(ex, ez);
	}
	if (edge_radius > 0.01) {
		return edge_radius - length(wp.xz);
	}
	return 0.0;
}

void fragment() {
	vec4 fixture_sample = iaq_beam_at(world_pos);
	vec4 accent1_sample = water_point_source(world_pos, iaq_accent1, iaq_accent1_tint);
	vec4 accent2_sample = water_point_source(world_pos, iaq_accent2, iaq_accent2_tint);
	vec3 incident_rgb = water_incident_rgb(fixture_sample, accent1_sample, accent2_sample);
	vec3 light_response_rgb = water_light_response(incident_rgb, world_pos);
	float light_response = max(max(light_response_rgb.r, light_response_rgb.g), light_response_rgb.b);
	float direct_response = clamp(max(max(incident_rgb.r, incident_rgb.g), incident_rgb.b), 0.0, 1.5);
	float direct_share = direct_response / max(light_response, 0.001);
	float depth_span = max(water_surface_y - water_floor_y, 0.15);
	float depth_norm = clamp((water_surface_y - world_pos.y) / depth_span, 0.0, 1.0);
	float depth_wu = depth_norm * depth_span;
	float fog_ign = fract(52.9829189 * fract(0.06711056 * world_pos.x + 0.00583715 * world_pos.z
		+ 0.02417 * world_pos.y));
	float fog_amt = iaq_water_fog_amount(depth_wu, depth_span, depth_fog, fog_ign,
		depth_fog_bands, depth_fog_band_count, depth_fog_band_soft);
	float fog_density = max(depth_fog, 0.001) * 2.65 / depth_span;
	vec3 fog_extinct = vec3(3.0, 1.0, 0.92);
	vec3 fog_transmit = exp(-depth_wu * fog_density * 0.52 * fog_extinct);
	fog_transmit = clamp(fog_transmit + (fog_ign - 0.5) * 0.011, 0.0, 1.0);
	if (water_change_haze > 0.001) {
		vec2 micro_p = world_pos.xz * 24.0 + world_pos.y * 19.0 + TIME * 0.035;
		float micro = caustic_hash(floor(micro_p)).x;
		micro = mix(micro, caustic_hash(floor(micro_p * 1.7 + 11.0)).x, 0.45);
		float up_col = clamp(1.0 - depth_norm, 0.0, 1.0);
		float bubble_d = water_change_haze * up_col * smoothstep(0.58, 0.9, micro);
		fog_transmit *= mix(1.0, 0.90, bubble_d * 0.55);
		fog_amt = clamp(fog_amt + bubble_d * 0.14, 0.0, 1.0);
	}
	float depth_used = clamp(depth_norm + (fog_ign - 0.5) * 0.006, 0.0, 1.0);
	vec3 col = mix(shallow_color.rgb, deep_color.rgb, fog_amt);
	col *= fog_transmit;
	col = apply_category_palette_tint(col, iaq_palette_water,
		palette_hue_shift, palette_saturation, palette_warmth, palette_value);

	col = mix(col, deep_color.rgb, fog_amt * depth_fog * 0.35);

	// Depth absorption: red goes first, then green, leaving the deep column
	// blue-shifted. Stronger than before so "this is water" reads at a glance (#32).
	col *= mix(vec3(1.0),
		vec3(1.0 - depth_used * 0.72, 1.0 - depth_used * 0.32, 1.0),
		depth_absorption);
	// Mid-column cyan shift — water as a medium, not tinted glass (#35).
	col = mix(col, col * vec3(0.92, 1.02, 1.08), depth_used * (1.0 - depth_used) * 0.28);

	// Aerial perspective — back of tank desaturates into the water tint (#11, #33).
	// Background plants live at −Z; the front glass is +Z (see world._spawn_z_band).
	// horiz_depth must rise toward the BACK so near subjects keep local contrast
	// while the far wall retains depth haze (HOLISTIC #041).
	col = mix(col, deep_color.rgb, depth_used * aerial_haze * 0.28);
	float horiz_depth = clamp((tank_half_depth - world_pos.z) / max(tank_half_depth * 2.0, 0.1), 0.0, 1.0);
	col = mix(col, deep_color.rgb, horiz_depth * aerial_haze * 0.48);
	// Depth-scaled contrast — distant subjects lose punch (#37). Weight the
	// back wall harder than vertical depth so mid-water fish near the glass
	// keep chroma.
	float through_water = clamp(depth_used * 0.35 + horiz_depth * 0.65, 0.0, 1.0);
	float col_luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(col_luma), col, 1.0 - through_water * 0.38);
	float far_l = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(far_l), col, 1.0 - horiz_depth * aerial_haze * 0.15);
	// In-scatter (alive pass). Everything above fogs toward deep_color, which
	// is why haze read as grey-blue murk. Real haze is lit matter: toward the
	// lamp it glows in the lamp's colour (a lavender/pink band under a pink
	// LED), and around a lamp behind the plants it glows in that lamp's.
	{
		vec3 lamp_s = lamp_rgb(light_color, incident_rgb);
		float up = clamp(1.0 - depth_used, 0.0, 1.0);
		float beam_on = clamp(fixture_sample.w * iaq_beam_cone.w * 2.0, 0.0, 1.0);
		float scat = (0.08 + aerial_haze * 0.26 + turbidity_haze * 0.36)
			* up * up * (0.55 + beam_on * 0.35) * (0.45 + horiz_depth * 0.55);
		col = mix(col, col * 0.55 + lamp_s * mix(shallow_color.rgb, vec3(0.95), 0.55),
			clamp(scat, 0.0, 0.26));
		if (iaq_backlight.w > 0.001) {
			vec3 bd = world_pos - iaq_backlight.xyz;
			float att = clamp(iaq_backlight.w / (1.0 + iaq_backlight_tint.a * dot(bd, bd)), 0.0, 1.0);
			col += iaq_backlight_tint.rgb * att * (0.06 + aerial_haze * 0.10 + turbidity_haze * 0.10);
		}
	}
	if (water_change_haze > 0.001) {
		vec3 lamp_m = lamp_rgb(light_color, incident_rgb);
		float up = clamp(1.0 - depth_used, 0.0, 1.0);
		vec2 micro_p = world_pos.xz * 26.0 + world_pos.y * 21.0 + TIME * 0.04;
		float micro = caustic_hash(floor(micro_p)).y;
		micro = mix(micro, caustic_hash(floor(micro_p * 1.9 + 5.0)).y, 0.5);
		float fine = smoothstep(0.55, 0.88, micro);
		float haze_k = water_change_haze * up * up * (0.42 + fine * 0.58);
		col = mix(col, col * 0.68 + lamp_m * 0.42 + vec3(0.96, 0.98, 1.0) * 0.14,
			clamp(haze_k * 0.36, 0.0, 0.32));
		col += lamp_m * haze_k * 0.07;
	}
	// Turbidity milky read (#40 / REAL_TANK_FIDELITY #39–47).
	if (turbidity_haze > 0.01) {
		col = mix(col, bloom_color, turbidity_haze * (0.22 + depth_used * 0.38));
		// Bacterial bloom scatters forward and washes contrast (milk, not grey fog).
		float milk = turbidity_haze * (0.55 + bacterial_bloom * 0.45);
		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, vec3(luma) * bloom_color * 1.08, milk * 0.42);
		col = mix(col, col * 0.92 + bloom_color * 0.18, milk * depth_used * 0.35);
		vec3 flow_v = iaq_flow_at(world_pos);
		float lanes = iaq_flow_lane_mod(world_pos, flow_v.xz, turbidity_haze, TIME);
		vec3 lane_lamp = lamp_rgb(light_color, incident_rgb);
		col = mix(col, col * 1.03 + lane_lamp * 0.05, lanes * 0.20);
		col += lane_lamp * lanes * 0.04 * direct_share;
	}
	if (bloom_haze > 0.02) {
		vec3 algae = vec3(0.28, 0.52, 0.24);
		col = mix(col, algae, bloom_haze * (0.16 + horiz_depth * 0.5));
		float sil = horiz_depth * bloom_haze;
		float green_l = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, vec3(green_l) * 0.45, sil * 0.7);
	}
	// Depth-dependent contrast falloff (#40) — back glass milkier; near glass
	// keeps punch so fish and leaf edges separate from the water body.
	float contrast_loss = clamp(horiz_depth * 0.72 + depth_used * 0.22, 0.0, 1.0)
		* (0.32 + turbidity_haze * 0.42);
	float cl = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(cl), col, 1.0 - contrast_loss * 0.58);
	// Warm substrate bounce in the lower column (#43).
	col = mix(col, col * floor_bounce_tint,
		floor_bounce * (1.0 - depth_used) * depth_used * 0.42);
	// Low-frequency flow warp (#39).
	if (flow_distortion > 0.001) {
		float flow_w = sin(world_pos.x * 0.07 + world_pos.y * 0.04 + TIME * 0.11)
			* cos(world_pos.z * 0.06 - TIME * 0.08);
		float turb = clamp(iaq_flow_turb(world_pos), 0.0, 1.0);
		col *= 1.0 + flow_w * flow_distortion * turb * 0.08 * (0.35 + depth_used * 0.65);
	}
	// Murky-water scatter glow around bright objects (#19 / #41).
	float murk_glow = bacterial_bloom * 0.42 + bloom_haze * 0.28;
	if (murk_glow > 0.01) {
		float bright = max(max(col.r, col.g), col.b);
		col += light_color * smoothstep(0.32, 0.88, bright) * murk_glow * 0.32;
	}

	// Organic caustics web instead of sine interference.
	vec2 cuv = world_pos.xz * 1.15;
	float ct = TIME;
	if (caustic_step > 0.5) {
		ct = floor(TIME * 8.0) / 8.0;
	}
	float t = ct * 0.78 + day_phase_offset * 6.28318;
	float cw1 = 0.0;
	float cw2 = 0.0;
	float cw3 = 0.0;
	if (aquatic_detail < 3) {
		if (caustic_baked > 0.5) {
			// The baked web already crosses two layers; one sample is the
			// whole cw1/cw2/cw3 stack, so the tiers collapse to on/off.
			cw1 = water_web(cuv * 0.7, t * 0.6);
		} else {
			cw1 = worley_caustic(cuv * 0.7, t * 0.6);
			if (aquatic_detail < 2) {
				cw2 = worley_caustic(cuv * 1.4 + vec2(9.0, 4.0), -t * 0.4 + 1.5);
				if (aquatic_detail < 1) {
					cw3 = worley_caustic(cuv * 2.6 + vec2(15.0, 8.0), t * 0.28 + 3.0);
				}
			}
		}
	}
	float caustic_web = cw1 * 0.5;
	if (aquatic_detail < 2) {
		caustic_web += cw1 * cw2 * 0.75;
	}
	if (aquatic_detail < 1) {
		caustic_web += cw2 * cw3 * 0.35;
	}
	float caustics = smoothstep(0.12, 0.85, caustic_web) * caustic_intensity;
	if (caustic_pixel > 0.5) {
		caustics = step(0.18, caustics);
	}
	caustics *= 1.0 - depth_used * 0.35;
	// Dampen caustic shimmer at the surface — thin stems flicker less (#28).
	float surf_dist = abs(world_pos.y - water_surface_y);
	caustics *= smoothstep(0.0, 0.22, surf_dist);
	vec3 caustic_absorb = mix(vec3(1.0),
		vec3(1.0 - depth_used * 0.55, 1.0 - depth_used * 0.22, 1.0),
		depth_absorption);
	col += light_color * caustics * 0.24 * caustic_absorb;
	vec3 near_water = mix(shallow_color.rgb, deep_color.rgb, 0.3);
	if (surface_fish_count != 0) {
		for (int fi = 0; fi < 8; fi++) {
			if (surface_fish_count >= 0 && fi >= surface_fish_count) {
				break;
			}
			vec4 sf = surface_fish[fi];
			if (sf.w < 0.01) {
				continue;
			}
			float fd = length(world_pos.xz - sf.xy);
			float halo = exp(-fd * fd * 3.5) * sf.w;
			col = mix(col, col * vec3(0.62, 0.7, 0.74), halo * 0.5);
			col = mix(col, near_water, halo * 0.22);
		}
	}
	float spark_h = fract(sin(dot(floor(world_pos.xz * 48.0), vec2(127.1, 311.7))) * 43758.5453);
	float spark_on = step(mod(floor(TIME * 12.0), 6.0), 1.5);
	col += vec3(0.95, 0.98, 1.0) * step(0.992, spark_h) * spark_on * sparkle_pixels * (1.0 - depth_used);
	// VISUAL_TRUTH #054 — metered open-volume glints when the beam is strong.
	{
		float open_mid = smoothstep(0.18, 0.42, depth_used)
			* (1.0 - smoothstep(0.58, 0.85, depth_used));
		float ow_glint = iaq_open_water_glint(world_pos, iaq_beam_cone.w, open_mid, TIME);
		col += lamp_rgb(light_color, incident_rgb) * ow_glint * 0.18 * direct_share;
	}

	vec3 n = normalize(NORMAL);
	float spec_alpha = 0.0;
	float under_alpha = 0.0;
	float tir_side_alpha = 0.0;
	// World-space facing. Godot flips NORMAL on back faces of a cull_disabled
	// mesh, so seen from below the cap faces DOWN; the view-space n.y tests
	// below were therefore blind to the underside.
	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float cap = smoothstep(0.55, 0.92, abs(nw.y))
		* step(water_surface_y - 0.35, world_pos.y);
	float cam_below = step(CAMERA_POSITION_WORLD.y, water_surface_y - 0.02);
	vec2 rgrad = vec2(0.0);
	float glare_sharp = iaq_surface_glare_sharpness();
	float film_dust = iaq_surface_film_dust();
	if (cap > 0.01 && surface_ripple_slope > 0.001) {
		// Ripples ride the surface current (flow-map advection).
		vec3 fph = iaq_flow_map_phase(TIME, 2.6);
		vec2 su_xz = v_surface_flow.xz;
		rgrad = mix(ripple_slope(world_pos.xz - su_xz * fph.x, TIME * wave_speed),
			ripple_slope(world_pos.xz - su_xz * fph.y, TIME * wave_speed), fph.z)
			* surface_ripple_slope * (1.0 + clamp(length(su_xz) * 1.2, 0.0, 0.8));
		vec3 out_wedge_f = iaq_outflow_v_wedge(world_pos.xz, su_xz, TIME);
		rgrad += out_wedge_f.xz * surface_ripple_slope * 1.35;
		vec2 boil_f = iaq_airstone_boil_field(world_pos.xz, TIME);
		rgrad *= 1.0 + boil_f.y * surface_ripple_slope * 1.8;
		float ripple_damp = floater_ripple_damp(world_pos.xz);
		ripple_damp = min(ripple_damp, texture(iaq_surface_tex, iaq_surface_uv(world_pos.xz)).a);
		rgrad *= ripple_damp;
	}
	vec3 n_rip_w = normalize(vec3(-rgrad.x, 1.0, -rgrad.y));
	vec3 n_rip = normalize((VIEW_MATRIX * vec4(n_rip_w, 0.0)).xyz);
	// Deep corners go genuinely dark (#38).
	float corner_dark = pow(depth_used, 1.35) * (1.0 - abs(n.y) * 0.35);
	col *= 1.0 - corner_dark * 0.28;
	// NORMAL is in view space. Its y component vanishes in a top-down camera,
	// which used to disable every surface reflection in the pond view.
	float surface = cap * (1.0 - cam_below);
	// Rippled normal on the cap, the mesh normal everywhere else.
	vec3 n_s = normalize(mix(n, n_rip, surface));
	// Air/water IOR ~1.333: normal-incidence reflection is ~2.04%.
	// Schlick's smooth approximation keeps grazing reflections without the
	// previous broad grey wash. Watercolour gains remain separate below.
	float ndv_water = clamp(abs(dot(n_s, VIEW)), 0.0, 1.0);
	float fresnel = 0.02037 + 0.97963 * pow(1.0 - ndv_water, 5.0);
	// Refractive shimmer: looking down through a rippled surface the floor
	// swims in bright and dark bands that follow the slope. A brightness
	// modulation on the cap, keyed to the slope toward the light.
	col *= 1.0 + dot(rgrad, vec2(0.55, 0.84)) * 1.6 * surface;
	// Looking down through the cap you see the water below it, not a paler
	// sheet: the old 1.18x lift turned the whole cap into a flat white band.
	col = mix(col, shallow_color.rgb, surface * 0.30);
	// Living ceiling: viewed from below, the surface fractures the light into a
	// drifting bright web. Reuses the caustic Worley so it matches the floor.
	if (surface > 0.01) {
		float surf_web = 0.0;
		if (aquatic_detail < 3) {
			surf_web = water_web(world_pos.xz * 0.9 + vec2(3.0, 1.0), TIME * 0.5);
		}
		col += light_color * surf_web * surface * 0.18;
		// Room/sky sheen on the top cap (#24). At a grazing angle the cap
		// mirrors what is above it, so it carries the ROOM's actual light
		// level: a room the lit tank has dimmed (iaq_tank_light) reflects
		// dim, and the lamp's hood is the bright part of that reflection.
		float refl = surface_reflection * pond_health_gloss;
		float room_level = clamp(iaq_beam_tint.w * iaq_room_light
			* (iaq_tank_box.x > 0.001 ? iaq_tank_light.x : 1.0), 0.12, 1.0);
		col = mix(col, room_sky_color * room_level,
			surface * fresnel * refl * (0.35 + sunset_warmth * 0.35));
		// The lamp in the mirror: a broad bright reflection where the ripples
		// tilt the cap toward the fixture. The tight specular below is the
		// glint inside it; this is the hood's glow the glint sits in.
		vec3 v_top = normalize(CAMERA_POSITION_WORLD - world_pos);
		vec3 r_top = reflect(-v_top, n_rip_w);
		vec3 to_lamp = normalize(fixture_world_pos - world_pos);
		float hood = smoothstep(0.80, 0.985, dot(r_top, to_lamp));
		vec2 wtan_top = iaq_wave_tangent_xz(world_pos.xz, v_surface_flow.xz, rgrad);
		float str_top = iaq_wave_glare_stretch(world_pos.xz, rgrad) / glare_sharp;
		float hood_aniso = iaq_aniso_glare(fixture_world_pos.xz - world_pos.xz, wtan_top,
			fixture_glint_width * 0.55, str_top);
		float top_cam = iaq_topdown_cam(world_pos, CAMERA_POSITION_WORLD);
		float bar_mirror = iaq_fixture_bar_mirror(world_pos.xz, top_cam);
		col += lamp_rgb(light_color, incident_rgb) * hood * surface
			* mix(0.55, 1.0, max(hood_aniso, bar_mirror * 1.15)) * (0.15 + fresnel * 0.65)
			* direct_share * mix(0.55, 0.38, top_cam * 0.65);
		col += lamp_rgb(light_color, incident_rgb) * bar_mirror * surface
			* (0.28 + fresnel * 0.42) * direct_share;
		col = mix(col, shallow_color.rgb * 1.08,
			surface * pond_calm * 0.22 * pond_health_gloss);
		col = mix(col, pond_color_spill,
			surface * min(pond_color_spill_gain, 0.35) * 0.22 * pond_health_gloss);
		col = mix(col, shallow_color.rgb, surface * (1.0 - fresnel) * 0.2);
	}
	// Underside: total internal reflection (#17), from the camera's real
	// position rather than a view-space guess.
	float under = cap * cam_below;
	if (under > 0.01 && tir_strength > 0.001) {
		vec3 v_w = normalize(CAMERA_POSITION_WORLD - world_pos);
		// VISUAL_TRUTH #023 — Snell's window (~97 deg full cone, half-angle
		// cos 48.6 deg from zenith). Bright disc overhead; outside it TIR
		// darkens to a mirror. Purely view-angle / grazing; no screen read.
		vec3 V_w = normalize((INV_VIEW_MATRIX * vec4(normalize(VIEW), 0.0)).xyz);
		float sky_aim = dot(V_w, vec3(0.0, -1.0, 0.0));
		const float SNELL_COS = 0.661; // cos(48.6 deg)
		float in_snell = smoothstep(SNELL_COS - 0.02, SNELL_COS + 0.045, sky_aim);
		float tir = 1.0 - in_snell;
		float ceil_web = 0.0;
		if (aquatic_detail < 2) {
			ceil_web = water_web(world_pos.xz * 1.05 + vec2(5.0, 2.0), TIME * 0.42);
		}
		vec3 lamp = lamp_rgb(light_color, incident_rgb);
		// The sheet: the lit upper water body seen in the mirror, silvered and
		// wearing the lamp's colour (a pink LED makes a pink ceiling). The
		// ripple slope swells it gently instead of striping it.
		// Let the water colour show between the fixture and ripple highlights.
		// In close views the surface often occupies only a narrow sliver.
		// Retain its silver glints as the camera moves inside the tank.
		// Use the live camera, since camera_radius holds the saved view.
		float wide_view = smoothstep(10.0, 17.0, length(CAMERA_POSITION_WORLD.xz));
		vec3 body = mix(shallow_color.rgb, vec3(0.92, 0.92, 0.94), mix(0.62, 0.32, wide_view));
		vec3 sheet = body * mix(vec3(1.0), lamp, 0.72) * under_glow * 1.12;
		sheet *= 1.0 + dot(rgrad, vec2(0.55, 0.84)) * 0.55 + ceil_web * 0.10;
		vec2 lamp_rel = world_pos.xz - fixture_world_pos.xz;
		vec2 wtan_under = iaq_wave_tangent_xz(world_pos.xz, v_surface_flow.xz, rgrad);
		float str_under = iaq_wave_glare_stretch(world_pos.xz, rgrad) / glare_sharp;
		float fixture_ellipse = iaq_aniso_glare(lamp_rel, wtan_under,
			fixture_glint_width * 0.65, str_under);
		sheet *= mix(mix(0.72, 0.34, wide_view), mix(1.18, 1.04, wide_view), fixture_ellipse);
		float ripple_line = smoothstep(0.015, 0.11, length(rgrad));
		sheet += vec3(0.88, 0.94, 1.0) * ripple_line * 0.18;
		// A lamp glowing behind the plants lights its own patch of ceiling.
		if (iaq_backlight.w > 0.001) {
			vec3 bd = world_pos - iaq_backlight.xyz;
			float att = iaq_backlight.w / (1.0 + iaq_backlight_tint.a * dot(bd, bd));
			sheet += iaq_backlight_tint.rgb * clamp(att, 0.0, 1.0) * 0.45;
		}
		// Reflected tank: follow the mirrored ray a short way back down and
		// read what the opaque pass drew there. Fish packed under the surface
		// meet their own upside-down copies at the waterline, which is the
		// single strongest "this is a real tank" cue in the reference photos.
		vec3 refl = sheet;
		if (under_reflect > 0.001 && aquatic_detail < 3) {
			vec3 r_w = reflect(-v_w, -n_rip_w);
			vec3 q = world_pos + r_w * under_reach;
			vec4 clip = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(q, 1.0));
			if (clip.w > 0.001) {
				vec2 suv = clip.xy / clip.w * 0.5 + 0.5;
				float inb = smoothstep(0.0, 0.05, suv.x) * smoothstep(1.0, 0.95, suv.x)
					* smoothstep(0.0, 0.05, suv.y) * smoothstep(1.0, 0.95, suv.y);
				vec3 scene = textureLod(under_screen_tex, clamp(suv, vec2(0.002), vec2(0.998)), 0.0).rgb;
				float scene_luma = max(max(scene.r, scene.g), scene.b);
				float tex_ok = smoothstep(0.018, 0.065, scene_luma);
				float top_under = iaq_topdown_cam(world_pos, CAMERA_POSITION_WORLD);
				vec3 analytic = iaq_under_mirror_fallback(world_pos, fixture_world_pos,
					lamp, sheet, rgrad, fixture_glint_width, top_under, fixture_sample);
				vec3 scene_use = mix(analytic, scene, tex_ok);
				// Seen through the same bright upper water, so the copy keeps
				// its silhouettes but sits inside the sheet's glow.
				vec3 copy_c = scene_use * mix(vec3(0.92, 0.98, 1.0), lamp, 0.25) * 1.05
					+ sheet * 0.06;
				float refl_mix = min(under_reflect, 0.25) * inb * tir;
				refl_mix = max(refl_mix, (1.0 - tex_ok) * tir * min(under_reflect, 0.42) * inb);
				refl = mix(sheet, copy_c, refl_mix);
			}
		}
		// Film and trapped bubbles, clustered where the surface is still.
		vec2 fc = floater_count > 0 ? floater_cover(world_pos.xz) : vec2(0.0);
		float radial = edge_radius > 0.0 ? length(world_pos.xz) / edge_radius : UV.x;
		float glass_band = smoothstep(0.80, 0.985, radial);
		float still = clamp(fc.y + glass_band * 0.85 + fc.x * 0.5, 0.0, 1.0);
		if (surface_film > 0.001) {
			// Film: slow low-frequency scum, warmer and duller where it is thick.
			float film_n = water_web(world_pos.xz * 0.35 + vec2(TIME * 0.01, 7.0), 0.0);
			float film = surface_film * film_dust * clamp(0.05 + still * 0.95, 0.0, 1.0) * film_n;
			refl = mix(refl, refl * vec3(0.95, 0.92, 0.87) + vec3(0.035, 0.028, 0.02), film * 0.5);
			// Bubbles: whole-pixel-sized cells so each one lands as a speck.
			vec2 cell = floor(world_pos.xz * 15.0);
			vec2 hb = caustic_hash(cell + vec2(17.0, 3.0));
			float density = surface_film * film_dust * (0.04 + still * 0.42);
			float bubble = step(1.0 - density, hb.x);
			refl = mix(refl, mix(vec3(1.0, 0.99, 0.97), lamp, 0.18) * 1.12, bubble * (0.55 + hb.y * 0.45));
		}
		// Inside Snell's window: analytic bright disc to the room/lamp.
		// HOLISTIC #047 — keep surface light while revealing leaf gaps/overlap.
		float disc = smoothstep(SNELL_COS, 1.0, sky_aim);
		vec3 window_c = mix(room_sky_color, lamp, 0.50) * (1.02 + disc * 0.38);
		window_c *= 1.0 + in_snell * 0.28;
		window_c = mix(window_c * 0.38, window_c, in_snell);
		if (surface_film > 0.001) {
			float film_block = surface_film * film_dust
				* water_web(world_pos.xz * 0.35 + vec2(TIME * 0.01, 7.0), 0.0);
			window_c = mix(window_c, window_c * vec3(0.62, 0.60, 0.55), film_block * 0.7);
		}
		window_c = mix(window_c, lamp * 0.55, clamp(moonlight, 0.0, 1.0) * 0.85);
		vec3 under_col = mix(window_c, refl, tir);
		if (floater_count > 0) {
			for (int li = 0; li < 8; li++) {
				if (li >= floater_count) {
					break;
				}
				vec4 leaf = floater_pts[li];
				if (leaf.w < 0.5) {
					continue;
				}
				float leaf_d = length(world_pos.xz - leaf.xy);
				float leaf_r = max(leaf.z, 0.08);
				float disc = 1.0 - smoothstep(leaf_r * 0.72, leaf_r, leaf_d);
				float rim = smoothstep(leaf_r * 0.78, leaf_r * 0.96, leaf_d) * (1.0 - smoothstep(leaf_r, leaf_r * 1.12, leaf_d));
				under_col = mix(under_col, under_col * vec3(0.22, 0.28, 0.2), disc);
				under_col += vec3(0.75, 0.9, 0.62) * rim;
			}
		}
		if (surface_food_count != 0) {
			for (int food_i = 0; food_i < 6; food_i++) {
				if (surface_food_count >= 0 && food_i >= surface_food_count) {
					break;
				}
				vec4 crumb = surface_food[food_i];
				if (crumb.w < 0.5) {
					continue;
				}
				float crumb_d = length(world_pos.xz - crumb.xy);
				float crumb_dot = 1.0 - smoothstep(0.02, 0.055, crumb_d);
				float crumb_ring = smoothstep(0.045, 0.07, crumb_d) * (1.0 - smoothstep(0.07, 0.11, crumb_d));
				under_col = mix(under_col, under_col * vec3(0.18, 0.2, 0.16), crumb_dot);
				under_col += vec3(0.92, 0.96, 0.88) * crumb_ring;
			}
		}
		// A floater's canopy sits just ABOVE the cap, so from below the cap
		// is the nearer surface and an opaque mirror would paint over every
		// leaf. Let the canopy through; the ring around it stays mirror.
		float k = under * tir_strength * mix(0.70, 0.90, tir) * (1.0 - fc.x * 0.88);
		col = mix(col, under_col, k);
		col += light_color * ceil_web * under * underside_mirror * 0.09;
		under_alpha = k;
	}

	float meniscus = surface * (0.65 + 0.35 * sin(world_pos.x * 2.4 + world_pos.z * 2.1 + TIME * 0.35));
	// 1px-class meniscus band — style guide §1; was a soft 0.25wu gradient (#45).
	float band = 0.07 * clamp(camera_radius / 15.5, 0.65, 2.2);
	float near_surface = 1.0 - smoothstep(0.0, band, abs(world_pos.y - water_surface_y));
	// Side tint belongs to the vessel and stays fixed as the camera orbits.
	float vertical = 1.0 - abs(nw.y);

	// VISUAL_TRUTH #057 — grazing views through side panes: TIR brightens the
	// column (surface field ties shimmer to the cap's waves, not flat air).
	{
		float side_face = (1.0 - smoothstep(0.50, 0.88, abs(nw.y))) * vertical;
		vec3 v_w_side = normalize(CAMERA_POSITION_WORLD - world_pos);
		float face_graze = pow(1.0 - clamp(abs(dot(nw, v_w_side)), 0.0, 1.0), 3.0);
		float tir_side = side_face * face_graze * fresnel * tir_strength;
		if (tir_side > 0.001) {
			vec4 sf_side = texture(iaq_surface_tex, iaq_surface_uv(world_pos.xz));
			float sf_pulse = 1.0
				+ clamp(length(sf_side.rg) * 10.0 + abs(sf_side.b) * 3.5, 0.0, 0.26);
			vec3 tir_rgb = mix(shallow_color.rgb,
				lamp_rgb(light_color, incident_rgb), 0.26) * sf_pulse;
			col = mix(col, col + tir_rgb * 0.32, clamp(tir_side * 0.62, 0.0, 0.45));
			col += vec3(0.90, 0.96, 1.0) * tir_side * 0.14 * direct_share;
			tir_side_alpha = tir_side * 0.035;
		}
	}

	// Meniscus bright ring — day side brighter than the water below (#46).
	col += vec3(1.0, 1.0, 0.98) * meniscus * max(0.0, n.y - 0.50) * 0.18;
	col = mix(col, col * vec3(1.08, 1.06, 1.02), near_surface * surface * 0.22);
	float wall_d = iaq_glass_wall_dist(world_pos);
	float at_glass = 1.0 - smoothstep(0.0, 0.14, wall_d);
	float front = smoothstep(tank_half_depth * 0.45, tank_half_depth * 0.9, world_pos.z);
	float glass_face = tank_shape_id < 0.5 ? front : at_glass;
	float bright_line = (1.0 - smoothstep(0.0, 0.035, abs(world_pos.y - water_surface_y))) * vertical * glass_face;
	float dark_line = (1.0 - smoothstep(0.0, 0.04, abs(world_pos.y - (water_surface_y - 0.07)))) * vertical * glass_face;
	col += vec3(0.96, 0.98, 1.0) * bright_line * 0.42;
	col *= 1.0 - dark_line * (1.0 - bright_line) * 0.28;
	if (floater_count > 0 && surface > 0.2) {
		vec2 dent = floater_cover(world_pos.xz);
		float dimple = iaq_floater_dimple_ring(world_pos.xz);
		col *= 1.0 - dent.y * 0.14 * (0.45 + film_dust * 0.55);
		col = mix(col, col * vec3(0.78, 0.84, 0.86) + vec3(0.02, 0.03, 0.04),
			dimple * surface * 0.42);
	}
	// Film and trapped bubbles seen from ABOVE (alive pass): the same still-
	// water clustering as the underside - a dull protein sheen and bright
	// bead-sized bubbles in the rings round floaters and along the glass,
	// clean moving water everywhere else.
	if (surface > 0.01 && surface_film > 0.001) {
		vec2 fc_t = floater_count > 0 ? floater_cover(world_pos.xz) : vec2(0.0);
		float radial_t = edge_radius > 0.0 ? length(world_pos.xz) / edge_radius : UV.x;
		float still_t = clamp(fc_t.y + smoothstep(0.80, 0.985, radial_t) * 0.85, 0.0, 1.0);
		float film_t = surface_film * still_t * film_dust
			* water_web(world_pos.xz * 0.35 + vec2(TIME * 0.01, 7.0), 0.0);
		col = mix(col, col * vec3(0.95, 0.93, 0.86) + vec3(0.05, 0.045, 0.03),
			film_t * 0.40 * surface);
		vec2 hb_t = caustic_hash(floor(world_pos.xz * 15.0) + vec2(17.0, 3.0));
		float bub_t = step(1.0 - surface_film * still_t * 0.30 * film_dust, hb_t.x);
		col = mix(col, vec3(0.93, 0.97, 0.99), bub_t * surface * 0.65);
	}

	// Above/below split — warm lighter air-side, cool submerged (#47).
	float above_line = smoothstep(water_surface_y - 0.05, water_surface_y + 0.02, world_pos.y);
	float below_line = 1.0 - smoothstep(water_surface_y - 0.02, water_surface_y + 0.08, world_pos.y);
	col = mix(col, col * vec3(1.07, 1.03, 0.96), above_line * 0.26);
	col = mix(col, col * vec3(0.93, 0.98, 1.06), below_line * 0.24);

	// Fixture specular glint on the surface cap (#52).
	if (surface > 0.01) {
		vec2 wtan_g = iaq_wave_tangent_xz(world_pos.xz, v_surface_flow.xz, rgrad);
		float str_g = iaq_wave_glare_stretch(world_pos.xz, rgrad) / glare_sharp;
		vec2 glint_rel = world_pos.xz - vec2(fixture_glint_center, fixture_world_pos.z);
		float glint = iaq_aniso_glare(glint_rel, wtan_g, fixture_glint_width, str_g);
		glint *= 0.55 + 0.45 * sin(dot(world_pos.xz, wtan_g) * 1.8 + TIME * 0.65);
		float top_g = iaq_topdown_cam(world_pos, CAMERA_POSITION_WORLD);
		glint = max(glint, iaq_fixture_bar_mirror(world_pos.xz, top_g) * 1.25);
		col += lamp_rgb(light_color, incident_rgb) * glint * surface
			* (0.22 + caustic_intensity * 0.28) * direct_share;
	}

	// Specular glint where the fixture reflects off the surface. Computed in
	// view space, which is where NORMAL and VIEW already live.
	if (surface_spec_gain > 0.001 && direct_response > 0.001) {
		vec3 incoming = fixture_sample.xyz * fixture_sample.w * max(iaq_beam_cone.w, 0.0) * 2.0
			+ iaq_sun_light.xyz * max(iaq_sun_light.w, 0.0)
			+ iaq_moon_light.xyz * max(iaq_moon_light.w, 0.0)
			+ accent1_sample.xyz * accent1_sample.w * 0.65
			+ accent2_sample.xyz * accent2_sample.w * 0.65;
		if (dot(incoming, incoming) < 0.0001) {
			incoming = vec3(0.0, 1.0, 0.0);
		}
		vec3 l_world = normalize(incoming);
		vec3 l_dir = normalize((VIEW_MATRIX * vec4(l_world, 0.0)).xyz);
		vec3 half_sum = l_dir + normalize(VIEW);
		vec3 h_dir = half_sum * inversesqrt(max(dot(half_sum, half_sum), 0.0001));
		// Only the up-facing surface, and only where the water is actually
		// lit — a shaded corner of the meniscus must not spark.
		float ndh = max(dot(n_s, h_dir), 0.0);
		// Broaden subpixel lobes before palette quantisation. Reflections can
		// move across ripples without repeatedly appearing as a single hot pixel.
		float footprint = clamp(fwidth(ndh), 0.0, 0.15);
		float filtered_power = surface_spec_power * glare_sharp
			/ (1.0 + surface_spec_power * footprint * footprint * 4.0);
		float spec = pow(ndh, filtered_power) * surface;
		vec2 wtan_s = iaq_wave_tangent_xz(world_pos.xz, v_surface_flow.xz, rgrad);
		float stretch_s = iaq_wave_glare_stretch(world_pos.xz, rgrad) / glare_sharp;
		vec3 v_w_s = normalize(CAMERA_POSITION_WORLD - world_pos);
		vec3 l_w_s = l_world;
		vec3 h_w_s = normalize(l_w_s + v_w_s);
		vec3 t_w = normalize(vec3(wtan_s.x, 0.0, wtan_s.y));
		vec3 b_w = normalize(cross(n_rip_w, t_w));
		float tdh = dot(t_w, h_w_s);
		float bdh = dot(b_w, h_w_s);
		float rough_t = 1.0 / sqrt(max(filtered_power, 8.0));
		float rough_b = rough_t / max(stretch_s, 1.0);
		float aniso_spec = exp(-(tdh * tdh) / (rough_b * rough_b)
			- (bdh * bdh) / (rough_t * rough_t)) * surface;
		spec = max(spec, aniso_spec * 0.92);
		spec *= mix(1.0, iaq_aniso_glare(world_pos.xz - fixture_world_pos.xz, wtan_s,
			fixture_glint_width * 0.48, stretch_s), 0.62);
		float top_spec = iaq_topdown_cam(world_pos, CAMERA_POSITION_WORLD);
		spec = max(spec, iaq_fixture_bar_mirror(world_pos.xz, top_spec) * surface * 0.85);
		// A specular carries the source spectrum, without introducing white
		// into a deeply colored fixture. The palette supplies its final steps.
		col += lamp_rgb(light_color, incident_rgb) * spec * surface_spec_gain * direct_share;
		float spark_cell = fract(sin(dot(floor(world_pos.xz * 14.0), vec2(12.9898, 78.233))) * 43758.5453);
		float crest = smoothstep(0.03, 0.1, length(rgrad));
		col += vec3(1.0, 0.98, 0.94) * step(0.993, spark_cell) * crest * surface * surface_spec_gain;
		// AND the surface must become opaque where it sparks. This is the step
		// that was missing first time round: the water is blend_mix with alpha
		// capped at 0.62, so however hot `col` gets a translucent fragment can
		// only contribute 62% of it and the highlight never blows out. A real
		// specular hides what is behind it.
		spec_alpha = clamp(spec * surface_spec_gain * direct_response, 0.0, 1.0);
	}

	// Glass-contact meniscus — box corners or curved wall ring (#052).
	float corner_meniscus = near_surface * vertical;
	if (tank_shape_id < 0.5) {
		col += vec3(0.92, 0.98, 1.0) * corner_meniscus * 0.09;
	} else if (edge_radius > 0.01) {
		float rim_glass = smoothstep(0.72, 0.98, length(world_pos.xz) / edge_radius) * at_glass;
		col += vec3(0.92, 0.98, 1.0) * corner_meniscus * rim_glass * 0.11;
	}
	// Bright rim where water meets vertical glass (#54).
	float glass_rim = (1.0 - smoothstep(0.0, 0.10, abs(world_pos.y - water_surface_y)))
		* step(0.32, abs(n.y));
	col += vec3(0.94, 0.99, 1.0) * glass_rim * 0.16;

	// Not on the underside: a mirror's grazing angle is where it is brightest,
	// and this fresnel wash is what used to grey it back down.
	col = mix(col, shallow_color.rgb * 0.82, fresnel * 0.28 * (1.0 - under));

	col = mix(col, tint_color.rgb, tint_strength);
	// #45 — tannin staining deepens with depth (tea ramp).
	if (tannin_depth_ramp > 0.01 && tint_strength > 0.01) {
		col = mix(col, tint_color.rgb * vec3(0.85, 0.55, 0.28),
			tint_strength * tannin_depth_ramp * depth_used * 0.85);
	}
	if (botanical_tint > 0.01) {
		vec2 from_wood = world_pos.xz - botanical_xz;
		float near_wood = exp(-dot(from_wood, from_wood) * 0.35);
		col = mix(col, tint_color.rgb * vec3(0.78, 0.48, 0.22), botanical_tint * near_wood * 0.45);
	}
	// #52 — water's own green-gold colour (valli jungle backlight).
	if (column_own_color > 0.01) {
		col = mix(col, column_tint_rgb, column_own_color * (0.25 + depth_used * 0.35)
			* (1.0 - under * 0.6));
	}
	// #46 — surface-to-substrate light attenuation darkens the bed.
	float bed = smoothstep(0.55, 1.0, depth_norm);
	col *= 1.0 - bed_attenuation * bed * bed * 0.55;
	// #50 / #035 — convection shimmer in a column above the heater rod.
	if (heater_shimmer > 0.01 && heater_pos.y > -100.0) {
		float hd = length(world_pos.xz - heater_pos.xz);
		float column = (1.0 - smoothstep(0.25, 0.9, hd)) * heater_shimmer;
		float shim = sin(world_pos.y * 11.0 - TIME * 2.8 + world_pos.x * 2.0) * 0.5 + 0.5;
		float shim2 = sin(world_pos.y * 17.0 + TIME * 3.6) * 0.5 + 0.5;
		float mix_s = mix(shim, shim2, 0.35);
		col *= 1.0 + column * mix_s * 0.12;
		col += light_color * column * mix_s * 0.10;
		// Slight warm shift in the rising plume (#50).
		col = mix(col, col * vec3(1.08, 1.02, 0.94), column * mix_s * 0.35);
	}
	// #51 — thermal layering seam.
	if (thermal_seam > 0.01) {
		float seam = 1.0 - smoothstep(0.0, 0.22, abs(world_pos.y - thermal_seam_y));
		col = mix(col, col * vec3(1.04, 1.02, 0.96), seam * thermal_seam * 0.45);
		col += vec3(0.9, 0.95, 1.0) * seam * thermal_seam * 0.06;
	}
	if (thermocline_shimmer > 0.001) {
		float thermo_mid = mix(water_floor_y, water_surface_y, 0.5);
		float thermo = iaq_thermocline_band(world_pos, thermo_mid, thermocline_shimmer, TIME);
		col *= 1.0 + thermo * 0.10;
		col += vec3(0.88, 0.94, 1.0) * abs(thermo) * thermocline_shimmer * 0.05;
	}
	// #44/#170 — soft glow around the bubble column.
	if (bubble_column_glow > 0.01) {
		float bd = length(world_pos.xz - bubble_column_pos.xz);
		float halo = exp(-bd * bd * 2.2) * bubble_column_glow;
		col += light_color * halo * (0.18 + turbidity_haze * 0.25);
	}
	// #62 — protein film sheen on open surface.
	if (protein_film > 0.01 && surface > 0.2) {
		float film = protein_film * film_dust * surface * (0.4 + 0.6 * fresnel);
		film *= iaq_protein_quiet_mask(v_surface_flow.xz);
		vec2 from_gulp = world_pos.xz - film_break_xz;
		float hole = film_break * exp(-dot(from_gulp, from_gulp) * 3.5);
		film *= 1.0 - hole;
		float iri = 0.5 + 0.5 * sin(world_pos.x * 3.0 + world_pos.z * 2.2 + TIME * 0.2);
		col = mix(col, col * vec3(1.05, 1.02, 0.95) + vec3(0.08, 0.06, 0.04) * iri,
			film * 0.35);
	}
	// #173 — turbidity cone from fixture to substrate.
	if (turbidity_cone > 0.01 && turbidity_haze > 0.05) {
		vec3 to_fix = normalize(fixture_world_pos - world_pos);
		float along = max(dot(to_fix, vec3(0.0, 1.0, 0.0)), 0.0);
		float cone = along * turbidity_haze * turbidity_cone;
		col += light_color * cone * 0.12;
		col = mix(col, bloom_color, cone * 0.18);
	}
	col = mix(col, col * vec3(1.08, 0.92, 0.82), sunset_warmth * 0.35);
	col = mix(col, col * vec3(0.72, 0.82, 1.05), moonlight * 0.28);
	// Bacterial bloom haze — push the whole column toward bloom_color
	// (warm-white). Adds opacity too so the haze visibly obscures the
	// far side of the tank during heavy blooms.
	col = mix(col, bloom_color, bacterial_bloom * 0.55);
	if (bacterial_bloom > 0.04) {
		float lamp_d = length(world_pos - fixture_world_pos);
		float lamp_halo = exp(-lamp_d * lamp_d * 0.06) * bacterial_bloom;
		col += vec3(0.94, 0.95, 0.92) * lamp_halo * 0.42;
	}

	// Ice lens — frosted rim at waterline in cold presets.
	float ice_rim = near_surface * (0.4 + vertical * 0.6) * ice_lens;
	col = mix(col, vec3(0.88, 0.94, 1.0), ice_rim * 0.45);

	float alpha = mix(shallow_color.a, deep_color.a, depth_norm);
	alpha += tir_side_alpha;
	alpha += bloom_haze * 0.16;
	alpha += surface * 0.05;
	alpha += fresnel * 0.05;
	alpha += caustics * 0.04;
	alpha += ice_rim * 0.06;
	alpha += bacterial_bloom * 0.18;
	// Murk is real scattering in the water, so it keeps its veil.
	float veil_keep = mix(side_veil, 1.0, clamp(bloom_haze + bacterial_bloom, 0.0, 1.0));
	alpha *= mix(1.0, veil_keep, clamp(vertical - surface, 0.0, 1.0));

	// This is reflected/scattered light, not emission. Keeping the material's
	// shape, film and optical alpha independent lets a darkened tank remain
	// clear while its artificial highlights follow the actual source power.
	float end_u = abs(world_pos.x) / max(tank_half_width, 0.1);
	float end_dark = smoothstep(0.72, 1.0, end_u) * side_veil * 0.18;
	col *= 1.0 - end_dark;
	if (vessel_style > 0.5 && vessel_style < 1.5) {
		float bowl_r = length(world_pos.xz) / max(edge_radius, 0.2);
		col *= mix(1.04, 0.9, smoothstep(0.15, 1.0, bowl_r));
		if (surface > 0.45) {
			float along = clamp(world_pos.z / max(edge_radius, 0.2) * 0.5 + 0.5, 0.0, 1.0);
			col *= mix(0.86, 1.1, along);
		}
	}
	if (vessel_style > 1.5 && vessel_style < 2.5) {
		float side_r = abs(world_pos.x) / max(tank_half_width, 0.2);
		col *= 1.0 - smoothstep(0.72, 1.0, side_r) * 0.22;
	}
	if (vessel_style > 2.5 && vessel_style < 3.5) {
		float face_id = floor((atan(world_pos.x, world_pos.z) / 6.2831853 + 0.5) * 6.0);
		col *= 0.94 + mod(face_id, 2.0) * 0.08;
	}
	if (vessel_style > 3.5 && vessel_style < 4.5) {
		float lip = (1.0 - smoothstep(0.0, 0.04, abs(world_pos.y - water_surface_y))) * vertical;
		col += vec3(0.95, 0.98, 1.0) * lip * 0.35;
	}
	if (vessel_style > 4.5 && vessel_style < 5.5) {
		col += vec3(0.94, 0.98, 1.0) * near_surface * vertical * 0.16;
	}
	if (vessel_style > 5.5 && vessel_style < 6.5) {
		float from_lamp = abs(world_pos.x - fixture_world_pos.x) / max(tank_half_width, 0.2);
		col = mix(col, col * vec3(0.96, 1.0, 1.05), clamp(from_lamp, 0.0, 1.0) * 0.14);
	}
	if (edge_radius > 0.2) {
		float rim = smoothstep(0.84, 0.99, length(world_pos.xz) / max(edge_radius, 0.01));
		col += vec3(0.9, 0.96, 1.0) * rim * vertical * 0.14;
	}
	// Preserve bloom and grazing reflections. Clear faces can transmit
	// more light than the old four-percent minimum per crossing allowed.
	float clear_face = vertical * smoothstep(0.25, 0.80, ndv_water)
		* (1.0 - clamp(bloom_haze + bacterial_bloom, 0.0, 1.0));
	// Carry the preset's tint into open water behind the plants.
	float far_water = clear_face * smoothstep(0.25, 0.95, horiz_depth);
	col = mix(col, deep_color.rgb, far_water * 0.58);
	float veil_floor = mix(0.04, 0.016, clear_face) + far_water * 0.045;
	ALBEDO = col * light_response_rgb;
	ALPHA = max(max(clamp(alpha, veil_floor, 0.62), spec_alpha * 0.96), under_alpha);
}
