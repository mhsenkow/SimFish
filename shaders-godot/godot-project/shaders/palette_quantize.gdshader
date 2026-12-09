// Vivarium — palette quantize + Bayer dither + region awareness + outline + CRT
// Applied to the Display TextureRect that shows the SubViewport's render.
//
// Sequence per fragment:
//   1) Sample source from the SubViewport.
//   2) Apply seasonal warmth + time-of-day palette tint (palette_swap mode).
//   3) Region heuristic: low-saturation pixels (water / fog) get heavy dither;
//      high-saturation pixels (fauna, plants, coral) get light dither. The
//      switch is driven by `region_aware_dither` so the legacy single-strength
//      mode is one uniform flip.
//   4) Palette-bank lock: classify the source hue into a bank and only
//      consider the bank's nearest indices when picking the two candidates
//      for dithering. Enforces a ~16-color "active palette" feel.
//   5) Ordered-dither between the two nearest palette colors.
//   6) Edge outline: dark stroke where the unquantized source has a strong
//      luminance discontinuity vs. UV neighbors. Gated by `outline_strength`.
//   7) CRT/scanline overlay: subtle horizontal striping + tiny vignette.
//      Gated by `crt_strength`.

shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/highlight_shoulder.gdshaderinc"

uniform sampler2D palette_tex : source_color, filter_nearest, repeat_disable;
// Night palette LUT. Same 48 indices, same hue banks; just darker/cooler
// per slot so the quantize result at night is a true moonlit palette
// instead of the day palette darkened uniformly via palette_tint. Main.gd
// drives palette_night_blend from SimDriver.daylight() inverted so the
// transition is smooth across dawn / dusk.
uniform sampler2D palette_tex_night : source_color, filter_nearest, repeat_disable;
uniform float palette_night_blend : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D pigment_tex : filter_linear, repeat_disable;
uniform float pixel_pigment : hint_range(0.0, 1.0) = 0.0;
// Highlight burnthrough — when source luma is well above the threshold
// AND it is night, the chosen palette color is lerped back toward the
// DAY palette so emissive content (coral biolum, biofilm shimmer, light
// fixtures) reads as a bright island against the moonlit field. This is
// the "bioluminescent bloom" feel without a full bloom post pass.
uniform float bloom_threshold : hint_range(0.0, 1.0) = 0.68;
uniform float bloom_strength : hint_range(0.0, 1.0) = 0.85;
uniform float bloom_spread : hint_range(0.5, 2.5) = 1.0;
uniform float tilt_shift : hint_range(0.0, 1.0) = 0.0;
uniform float photo_fringe : hint_range(0.0, 2.0) = 0.0;
// Standalone vignette — runs independently of the CRT overlay so the
// frame always has a soft dark corner that pulls the eye to the tank.
// 0 = off, 1 = full corner darkening.
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.35;
// How tightly the vignette falls off. Higher = darker corners earlier.
uniform float vignette_falloff : hint_range(0.5, 4.0) = 1.6;
uniform int palette_size : hint_range(1, 64) = 48;
uniform float dither_strength : hint_range(0.0, 1.0) = 0.85;
uniform float seasonal_warmth : hint_range(-0.15, 0.15) = 0.0;
// Common look contract (BEAUTY_2000 #0017). Unused by the pixel math.
uniform float look_time = 0.0;
uniform vec2 internal_resolution = vec2(384.0, 216.0);

// 0 = single global dither strength (legacy). 1 = saturation-driven region
// switching: heavy dither on low-sat (water/fog), light on saturated (fauna).
uniform float region_aware_dither : hint_range(0.0, 1.0) = 1.0;
// 1 = anchor dither pattern to world XZ (stops crawl on camera pans). #26
uniform float dither_world_lock : hint_range(0.0, 1.0) = 0.0;
uniform vec2 dither_world_origin = vec2(0.0, 0.0);
// 0 = full 48-color palette searched. 1 = restrict each fragment's candidate
// set to the 16-color hue bank closest to the source color.
uniform float palette_bank_lock : hint_range(0.0, 1.0) = 1.0;
// 0 = no edge outline. 1 = strong dark line on every silhouette.
uniform float outline_strength : hint_range(0.0, 1.0) = 0.0;
uniform float outline_exterior : hint_range(0.0, 1.0) = 0.0;
uniform float outline_haze : hint_range(0.0, 1.0) = 0.0;
uniform float glow_outline : hint_range(0.0, 1.0) = 1.0;
uniform float day_phase = 0.25;
uniform float outline_color_mode : hint_range(0.0, 2.0) = 0.0;
uniform float outline_selout : hint_range(0.0, 1.0) = 0.0;
uniform float plant_outline_strength : hint_range(0.0, 1.0) = 0.0;
uniform float hardscape_outline_strength : hint_range(0.0, 1.0) = 0.0;
uniform float outline_px : hint_range(1.0, 2.0) = 1.0;
uniform float outline_drop : hint_range(0.0, 1.0) = 0.0;
uniform float outline_debug : hint_range(0.0, 1.0) = 0.0;
// Extra ink on saturated life (fauna, plants, coral) — reads as a second
// outline pass on top of the watercolor quantize without outlining water.
uniform float creature_outline_strength : hint_range(0.0, 1.0) = 0.0;
// 0 = no CRT overlay. 1 = full scanlines + vignette.
uniform float crt_strength : hint_range(0.0, 1.0) = 0.0;
// Multiplicative tint applied to the source BEFORE quantization. main.gd
// drives this from SimDriver.day_phase so the same palette breathes between
// dawn / day / dusk / night without needing distinct PNGs.
uniform vec3 palette_tint = vec3(1.0, 1.0, 1.0);
uniform float material_hue_shift : hint_range(-0.5, 0.5) = 0.0;
uniform float material_saturation : hint_range(0.5, 1.5) = 1.0;
uniform float material_warmth : hint_range(-1.0, 1.0) = 0.0;
uniform float material_value : hint_range(0.7, 1.3) = 1.0;
// VISUAL_TRUTH #095 — brief overexposure after lights-on (CPU eases over ~2 s).
uniform float lights_on_adapt : hint_range(0.0, 1.0) = 0.0;
// Tank health read — 1 = crisp/thriving, 0 = stressed/murky (#66).
uniform float health_grade : hint_range(0.0, 1.0) = 1.0;
// Palette-locked paper grain (#77).
uniform float film_grain_strength : hint_range(0.0, 1.0) = 0.0;
uniform float film_grain_size : hint_range(1.0, 2.0) = 1.0;
uniform float dither_shadows_only : hint_range(0.0, 1.0) = 0.0;
uniform float display_scale = 4.0;
uniform float vignette_letterbox : hint_range(0.0, 1.0) = 0.0;
// VISUAL_TRUTH #128 — sphere-vessel lens in post (region = ellipse in UV).
uniform vec4 bowl_bounds = vec4(0.0);
uniform float bowl_bend_strength : hint_range(0.0, 0.12) = 0.0;
// REAL_TANK_FIDELITY #191–192 — warm highlight rolloff + shadow sensor noise.
uniform float highlight_rolloff : hint_range(0.0, 1.0) = 0.0;
uniform float sensor_noise : hint_range(0.0, 1.0) = 0.0;
// Soft display AA + banding break — runs after quantize so MultiMesh stays
// untouched. Defaults off; Mac quality preset enables a light dose.
uniform float fxaa_strength : hint_range(0.0, 1.0) = 0.0;
uniform float deband_strength : hint_range(0.0, 1.0) = 0.0;
// Extra emissive bloom shoulder on hot pixels (#73).
uniform float selective_glow : hint_range(0.0, 1.0) = 0.55;
// Suppress outlines on low-sat water/substrate (#72).
uniform float outline_subject_bias : hint_range(0.0, 1.0) = 0.65;
// Coarser cluster-dot dither on earth-tone substrate (#8).
uniform float dither_substrate_coarse : hint_range(0.0, 1.0) = 0.35;
// Room/background dither as a fraction of tank dither (VISUAL_POLISH #15/#141).
uniform float room_dither_scale : hint_range(0.0, 1.0) = 0.35;
// Resolution-independent dither cell — keeps stipple size stable at 4K (#144).
uniform float dither_cell_scale : hint_range(0.5, 4.0) = 1.0;
uniform float palette_count_debug : hint_range(0.0, 1.0) = 0.0;
// 0 = cosine scanline, 1 = aperture grille, 2 = shadow mask (#74).
uniform float crt_mode : hint_range(0.0, 2.0) = 0.0;

#include "res://shaders/palette_tint.gdshaderinc"

const float bayer4[16] = float[16](
	 0.0/16.0,  8.0/16.0,  2.0/16.0, 10.0/16.0,
	12.0/16.0,  4.0/16.0, 14.0/16.0,  6.0/16.0,
	 3.0/16.0, 11.0/16.0,  1.0/16.0,  9.0/16.0,
	15.0/16.0,  7.0/16.0, 13.0/16.0,  5.0/16.0
);

float bayer_at(vec2 pixel_xy) {
	ivec2 p = ivec2(mod(pixel_xy, 4.0));
	return bayer4[p.y * 4 + p.x] - 0.5;
}

// Interleaved-gradient noise — a cheap, texture-free stand-in for blue noise.
// Its energy spectrum is far more isotropic than the ordered Bayer matrix, so
// smooth low-saturation gradients (water, fog, deep substrate) dissolve into
// organic stipple instead of showing the tell-tale 4x4 grid the style guide
// warns about for murk/detritus.
float ign(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))) - 0.5;
}

// 0 = pure Bayer (legacy). 1 = full blue-noise on low-saturation regions.
uniform float blue_noise_amount : hint_range(0.0, 1.0) = 0.6;
// 0 keeps the Bayer/IGN mix. 1..8 are the extra pixel patterns (BEAUTY_2000 #0511).
uniform int dither_pattern = 0;
uniform int dither_pattern_water = -1;
uniform int dither_pattern_substrate = -1;
uniform int dither_pattern_room = -1;
// -1 off. 0, 1, 2 rotate water slots 0–2 (BEAUTY_2000 #0577).
uniform float water_cycle = -1.0;
uniform float dither_angle : hint_range(0.0, 180.0) = 0.0;
uniform float dither_flow : hint_range(0.0, 1.0) = 0.0;
uniform float dither_animate : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D flow_tex : filter_linear, repeat_disable;
uniform float dither_fauna : hint_range(0.0, 1.0) = 1.0;
uniform float dither_gradient_only : hint_range(0.0, 1.0) = 0.0;
// 0=full palette search, 1=32-cap, 2=24-cap (#19–20).
uniform float shader_perf_tier : hint_range(0.0, 2.0) = 0.0;
// ---- Duotone mode ----
// 0 = normal biotope palette. 1 = pure duotone: the frame is projected onto
// the ramp between palette index 0 and palette_size-1 by luma, quantized
// against the (duotone) palette texture main.gd uploads, and projected once
// more at the end so bloom / outline / FXAA / grain cannot smuggle a third
// hue back in. Partial values give a "tinted" grade rather than a hard duotone.
uniform float duotone_amount : hint_range(0.0, 1.0) = 0.0;
// Previous quantized frame, used only for the handheld LCD trail (BEAUTY_2000 #0558).
uniform sampler2D ghost_tex : filter_linear, repeat_disable;
uniform float ghost_mix : hint_range(0.0, 1.0) = 0.0;
// ---- Palette lock (VISUAL_DIRECTIONS #5) ----
// The quantize above picks a palette colour. Everything after it — outline
// darkening, creature ink, vignette, CRT, film grain, highlight rolloff,
// sensor noise, the FXAA neighbourhood blend, deband — then moves that colour
// off the palette, and FXAA in particular interpolates BETWEEN neighbours. A
// reproducible capture (dev/visual_capture.tscn, beginner_sandbox, hero angle)
// measured 15,535 distinct colours coming out of a 48-entry palette — 324x —
// and a crashed-reef save measured 19,618. The palette was a suggestion, not a
// contract. With this on, the same capture measures 39.
//
// So the frame is re-snapped to the palette as the genuine last word, using
// the same ordered-dither cell the first pass used — a darkened outline lands
// on a real darker rung, a vignette gradient dithers between two rungs instead
// of terracing, and grain/FXAA keep doing useful work by perturbing the INPUT
// to that final choice rather than its output.
//
// 0 = off (the pre-2026-09-13 behaviour). 1 = every output pixel is a palette
// entry. Fractional values mix toward the snapped colour.
uniform float palette_lock : hint_range(0.0, 1.0) = 0.0;
// ---- Hue-keeping quantize (2026-09-23 visual pass) ----
// The raw SubViewport frame is a harmonious LOW-saturation picture: slate-teal
// water (~#60747a), a taupe wall (~#867b6f), sage plants (~#83987e) seen
// through a water wash. The palette's rungs sit much further out in chroma.
// Picked by plain RGB distance inside a hard bank, those pixels landed on
// whichever rung was closest in VALUE: the water became two lavender greys
// (67% of the tank on the hero angle), the sage plants flickered grey/green
// per pixel across the neutral/cool bank boundary, and the wall dithered
// orange against lavender. Measured on a captured raw frame and re-quantized
// offline, all three came from the same three causes, fixed here:
//
//   quantize_vibrance      lifts low/mid chroma before the search so a
//                          washed-out plant still reads as a plant; already
//                          saturated fauna are left alone.
//   quantize_chroma_weight the main search uses pal_dist (hue error weighted
//                          over value error) instead of RGB distance, so
//                          dither walks along value, not across hue.
//   bank_soft_penalty      the bank lock becomes a cost, not a wall: a pixel
//                          can take an out-of-bank rung when it is much the
//                          better hue match, and there is no hard seam for a
//                          surface straddling two banks to flicker across.
// 0 / 0 / (any, with palette_bank_lock off) returns the old behaviour.
uniform float quantize_vibrance : hint_range(0.0, 1.5) = 0.5;
uniform float quantize_chroma_weight : hint_range(0.0, 8.0) = 5.0;
uniform float bank_soft_penalty : hint_range(0.0, 0.1) = 0.01;
uniform float tint_water_keep : hint_range(0.0, 1.0) = 0.6;

vec3 palette_color(int idx) {
	float u = (float(idx) + 0.5) / float(palette_size);
	vec3 day_c = texture(palette_tex, vec2(u, 0.5)).rgb;
	vec3 night_c = texture(palette_tex_night, vec2(u, 0.5)).rgb;
	return mix(day_c, night_c, palette_night_blend);
}

// Pure day-palette lookup. Used by the highlight burnthrough path so the
// bright pixels of a glowing coral can punch out of the night palette in
// the same warm colors they had during the day.
vec3 palette_color_day(int idx) {
	float u = (float(idx) + 0.5) / float(palette_size);
	return texture(palette_tex, vec2(u, 0.5)).rgb;
}

float luma_of(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

// How much harder a hue error is punished than a value error when choosing
// palette candidates. Plain RGB distance is hue-blind, and a 48-colour palette
// with six hue banks has large gaps: the nearest RGB neighbour of a tan wall
// pixel that sits between two browns can be a bright GREEN, because the
// palette has no tan rung above it. The first run of the palette lock rendered
// a beige plaster wall as 74% tan and 12.6% chartreuse for exactly that reason.
//
// Dither is supposed to walk along VALUE, not across hue, so chroma error is
// weighted well above luma error.
const float PAL_CHROMA_WEIGHT = 3.0;

// Perceptual-ish palette distance: luma error plus chroma error, the latter
// weighted by PAL_CHROMA_WEIGHT. Chroma is the colour minus its own luma, so
// two rungs of the same hue at different brightness read as close and two
// rungs of different hue at the same brightness read as far.
float pal_dist(vec3 a, vec3 b) {
	float la = luma_of(a);
	float lb = luma_of(b);
	float dl = la - lb;
	vec3 dc = (a - vec3(la)) - (b - vec3(lb));
	return dl * dl + dot(dc, dc) * PAL_CHROMA_WEIGHT;
}

// Same metric with a caller-chosen chroma weight, for the main quantize.
float pal_dist_w(vec3 a, vec3 b, float chroma_w) {
	float la = luma_of(a);
	float lb = luma_of(b);
	float dl = la - lb;
	vec3 dc = (a - vec3(la)) - (b - vec3(lb));
	return dl * dl + dot(dc, dc) * chroma_w;
}

// Nearest two palette entries to `c`, ordered-dithered between them by
// `dpat` (the same signed -0.5..0.5 cell the main quantize uses).
//
// Deliberately searches the WHOLE palette rather than honouring
// palette_bank_lock: the post chain legitimately moves a pixel across banks
// (an inked fauna edge belongs in the neutral dark rungs, not in the fauna
// bank it started in), and confining the snap to the source bank would turn
// every outline into a saturated smear. pal_dist does the hue-keeping job the
// bank lock does in the main pass, without the hard boundary.
//
// `neutral_bias` (0..1) pushes the choice away from saturated rungs. Driven by
// the existing `room_like` heuristic so room geometry cannot borrow the fauna
// accent bank — VISUAL_POLISH #28 / VISUAL_DIRECTIONS #6. The accents are what
// make a living thing read as a living thing; a wall that can reach them
// spends the palette's only loud colours on plaster.
//
// `dpat` must already be scaled by the region-aware dither strength. The first
// version of this function used the raw Bayer/IGN cell, so the final snap
// dithered at full amplitude everywhere and undid every region policy above it
// — the quiet room (room_dither_scale 0.35), the light touch on saturated
// fauna, the flat-area clustering. The result was a frame that was correctly
// 48 colours and looked like static.
vec3 snap_to_palette(vec3 c, float dpat, float neutral_bias) {
	int ai = 0;
	int bi = 0;
	float best = 1e9;
	float best2 = 1e9;
	int snap_cap = palette_size;
	if (shader_perf_tier >= 1.5) {
		snap_cap = min(palette_size, 24);
	} else if (shader_perf_tier >= 0.5) {
		snap_cap = min(palette_size, 32);
	}
	for (int i = 0; i < 64; i++) {
		if (i >= snap_cap) break;
		vec3 p = palette_color(i);
		float d = pal_dist(c, p);
		if (neutral_bias > 0.001) {
			float pmax = max(max(p.r, p.g), p.b);
			float pmin = min(min(p.r, p.g), p.b);
			float psat = (pmax - pmin) / max(pmax, 0.001);
			// Hard exclusion above the accent threshold, not just a penalty
			// (VISUAL_POLISH #28 / VISUAL_DIRECTIONS #6). The palette's loud
			// rungs are what make a living thing read as a living thing; a
			// wall that can reach them spends them on plaster.
			//
			// Safe to make hard because `room_like` only fires on
			// LOW-SATURATION neutral-bank pixels in the first place — a red
			// book or a warm mug is never flagged as room, so this cannot
			// grey out the props, only the flat surfaces behind them.
			if (psat > 0.35 && neutral_bias > 0.5) {
				continue;
			}
			d += (pmax - pmin) * neutral_bias * 0.35;
		}
		if (d < best) {
			best2 = best; bi = ai;
			best = d;     ai = i;
		} else if (d < best2) {
			best2 = d; bi = i;
		}
	}
	// Stay on one ramp when the runner-up is a different family but a
	// neighbour on this ramp is nearly as close (BEAUTY_2000 #0526).
	int ramp = int(floor(float(ai) / 8.0));
	if (int(floor(float(bi) / 8.0)) != ramp) {
		int ramp_i = ramp * 8;
		int ramp_end = min(ramp_i + 8, palette_size);
		int same = ai;
		float same_d = 1e9;
		for (int j = ramp_i; j < ramp_end; j++) {
			if (j == ai) {
				continue;
			}
			float dj = pal_dist(c, palette_color(j));
			if (dj < same_d) {
				same_d = dj;
				same = j;
			}
		}
		if (same != ai && same_d < best2 * 1.35) {
			bi = same;
		}
	}
	vec3 a2 = palette_color(ai);
	vec3 b2 = palette_color(bi);
	vec3 ab = b2 - a2;
	float denom = max(dot(ab, ab), 1e-6);
	float t = clamp(dot(c - a2, ab) / denom, 0.0, 1.0);
	return (t > 0.5 + dpat) ? b2 : a2;
}

// Map a color onto the duotone segment by luminance. The endpoints are read
// straight out of the palette texture, so the line the source lands on is the
// same line the palette rungs sit on — the two nearest rungs stay adjacent and
// the ordered dither keeps working exactly as it does for a 48-color palette.
vec3 duotone_project(vec3 c) {
	float l = clamp(luma_of(c), 0.0, 1.0);
	return mix(palette_color(0), palette_color(palette_size - 1), l);
}

#include "res://shaders/region_classify.gdshaderinc"

// Subtle radial edge-stretch inside an ellipse (fishbowl silhouette). No-op when
// disabled or outside the mask; main.gd will drive bounds + strength per vessel.
vec2 iaq_bowl_radial_uv(vec2 uv, vec4 bounds, float strength) {
	if (strength <= 0.001 || bounds.z <= 0.001) {
		return uv;
	}
	vec2 center = bounds.xy;
	float rx = bounds.z;
	float ry = max(bounds.w, 0.001);
	vec2 delta = uv - center;
	vec2 norm = vec2(delta.x / rx, delta.y / ry);
	float er = length(norm);
	if (er >= 1.0) {
		return uv;
	}
	float t = er * er;
	float edge_stretch = 1.0 + strength * t;
	vec2 bent = center + delta * edge_stretch;
	float mask = 1.0 - smoothstep(0.92, 1.0, er);
	return mix(uv, bent, mask);
}

void fragment() {
	vec3 src = texture(TEXTURE, iaq_bowl_radial_uv(UV, bowl_bounds, bowl_bend_strength)).rgb;
	if (pixel_pigment > 0.001) {
		src += texture(pigment_tex, iaq_bowl_radial_uv(UV, bowl_bounds, bowl_bend_strength)).rgb * pixel_pigment;
		src = clamp(src, vec3(0.0), vec3(1.0));
	}
	if (lights_on_adapt > 0.001) {
		src *= 1.0 + 0.14 * lights_on_adapt;
	}
	src = apply_global_palette_tint(src, material_hue_shift, material_saturation,
		material_warmth, material_value);
	src = mix(src, src * vec3(1.06, 1.0, 0.94), max(seasonal_warmth, 0.0));
	src = mix(src, src * vec3(0.94, 0.98, 1.06), max(-seasonal_warmth, 0.0));
	// Time-of-day tint. Multiplicative so values that were already darkened
	// by night lighting in 3D don't double-darken; the tint just shifts hue.
	// The time-of-day tint is light colour. Light that reaches the eye through
	// water has lost its red on the way, so an amber dusk warms what the lamp
	// and the room touch but does not turn the water itself to tea: on cool
	// (blue-green dominant) pixels the tint keeps its brightness change and
	// sheds `tint_water_keep` of its hue shift. Without it the dusk grade took
	// the whole tank to one sepia (measured: raw water #7d9699 -> taupe).
	float tw_cool = clamp(((src.g + src.b) * 0.5 - src.r) / 0.08, 0.0, 1.0);
	vec3 tint_eff = mix(palette_tint, vec3(luma_of(palette_tint)), tw_cool * tint_water_keep);
	src *= tint_eff;
	// Vibrance: widen low/mid chroma before any heuristic reads it. Before the
	// health grade so a stressed tank still loses its colour on top of this.
	if (quantize_vibrance > 0.001) {
		float v_l = luma_of(src);
		float v_mx = max(max(src.r, src.g), src.b);
		float v_mn = min(min(src.r, src.g), src.b);
		float v_sat = (v_mx - v_mn) / max(v_mx, 0.001);
		float v_k = 1.0 + quantize_vibrance * (1.0 - smoothstep(0.10, 0.60, v_sat));
		src = max(vec3(v_l) + (src - vec3(v_l)) * v_k, vec3(0.0));
	}
	// ---- Health-driven mood grade (VISUAL_DIRECTIONS #14) ----
	//
	// This used to be a 4% cool shift and at most a 38% desaturation, driven by
	// water clarity alone. A tank that had lost every fish and every shrimp
	// rendered identically to a thriving one; the only way to know was the
	// toast. On a frame whose median saturation is already ~0.13, 38% of nearly
	// nothing is nothing.
	//
	// A sick tank does three things a healthy one does not, and all three are
	// value-and-hue changes the eye reads across the room:
	//   1. it loses its highlights — light stops coming back off surfaces,
	//   2. it loses its blacks — suspended matter fills the shadows,
	//   3. it goes green-grey, not blue-grey; algal and bacterial murk is warm
	//      green, and the cool shift that was here read as "evening", which is
	//      the opposite of alarming.
	//
	// Together those are a contrast collapse toward a sick midtone, which is
	// exactly what a struggling tank looks like through glass.
	float stress = 1.0 - health_grade;
	if (stress > 0.001) {
		float sick_luma = luma_of(src);
		// 1 + 2: compress toward the frame's own midtone, lifting blacks and
		// pulling highlights down at the same time.
		float pivot = mix(sick_luma, 0.42, 0.5);
		src = mix(src, vec3(pivot) + (src - vec3(sick_luma)) * 0.55, stress * 0.62);
		// 3: green-grey cast, strongest in the shadows where murk settles.
		vec3 murk = vec3(0.74, 0.86, 0.66);
		float shadow_w = 1.0 - smoothstep(0.15, 0.72, sick_luma);
		src = mix(src, src * murk, stress * (0.30 + shadow_w * 0.34));
		// …and the colour goes out of everything, harder than before.
		src = mix(vec3(luma_of(src)), src, 1.0 - stress * 0.55);
	}
	float luma = luma_of(src);
	float maxc2 = max(max(src.r, src.g), src.b);
	float minc2 = min(min(src.r, src.g), src.b);
	float sat_post = (maxc2 - minc2) / max(maxc2, 0.001);
	float sat_lift = mix(1.08, 1.0, smoothstep(0.38, 0.72, sat_post));
	src = mix(vec3(luma), src, sat_lift);
	src *= mix(1.04, 1.0, smoothstep(0.42, 0.78, sat_post));
	// ---- Region-aware dither strength (HOLISTIC #044 material budgets) ----
	float maxc = max(max(src.r, src.g), src.b);
	float minc = min(min(src.r, src.g), src.b);
	float sat = (maxc - minc) / max(maxc, 0.001);
	// Pixels with low saturation (water blues, gray fog, brown substrate)
	// get heavier dither — they read as smooth gradients in a real 8-bit
	// game. Saturated pixels (fauna, coral, plants) get light dither so
	// silhouettes stay clean.
	float region_d = mix(dither_strength * 1.10, dither_strength * 0.35, smoothstep(0.18, 0.55, sat));
	// Luma-aware suppression: as a low-sat region brightens past ~0.55
	// luma, adjacent palette entries land further apart and the dither
	// pattern reads as a visible "grid" of chunks instead of smooth noise.
	// Scale dither toward 0.45× at full bright so the substrate at noon
	// stops grid-aliasing while dark scenes keep the smooth-gradient
	// benefit they need. Only applied to LOW-saturation pixels — saturated
	// fauna/plants already drop to 0.35× via region_d above.
	float bright_suppress = mix(1.0, 0.45, smoothstep(0.55, 0.95, luma));
	float low_sat_factor = 1.0 - smoothstep(0.18, 0.55, sat);
	region_d *= mix(1.0, bright_suppress, low_sat_factor);
	float eff_dither = mix(dither_strength, region_d, region_aware_dither);
	// Flat-area clustering (#6): when neighbours share luma, keep terraces flat.
	vec2 step_uv_cluster = 1.0 / internal_resolution;
	float lc_pre = luma;
	float ln_c = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(0.0, -step_uv_cluster.y), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
	float ls_c = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(0.0,  step_uv_cluster.y), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
	float le_c = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2( step_uv_cluster.x, 0.0), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
	float lw_c = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(-step_uv_cluster.x, 0.0), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
	float lvar = abs(lc_pre - ln_c) + abs(lc_pre - ls_c) + abs(lc_pre - le_c) + abs(lc_pre - lw_c);
	float flat_factor = 1.0 - smoothstep(0.02, 0.14, lvar);
	eff_dither *= mix(1.0, 0.38, flat_factor * low_sat_factor);
	// Substrate gets a coarser stipple than water (#8).
	// Weights live in region_classify.gdshaderinc (#0021). Same tests.
	int bank_hint = classify_bank(src);
	bool is_substrate = (bank_hint == 1 && sat < 0.55 && luma < 0.62);
	float coarse = is_substrate ? dither_substrate_coarse : 0.0;
	float room_like = 0.0;
	float water_like = 0.0;
	float glass_like = 0.0;
	float plant_like = 0.0;
	float fauna_like = 0.0;
	region_weights(src, luma, sat, water_like, glass_like, plant_like, fauna_like, room_like);
	eff_dither *= mix(1.0, clamp(room_dither_scale, 0.0, 1.0), room_like);
	eff_dither *= mix(1.0, 1.10, water_like);
	eff_dither *= mix(1.0, 0.20, glass_like);
	eff_dither *= mix(1.0, 0.58, plant_like);
	eff_dither *= mix(1.0, 0.30, fauna_like);

	// Duotone: collapse chroma onto the ramp before quantizing, so the nearest
	// rungs are picked by tone rather than by an arbitrary RGB distance from a
	// saturated source to a two-color palette. Deliberately after the dither
	// heuristics above — those still read the real chroma, so fauna keep their
	// crisp silhouettes and water keeps its smooth stipple.
	if (duotone_amount > 0.001) {
		src = mix(src, duotone_project(src), duotone_amount);
	}

	// ---- Palette-bank candidate selection ----
	int bank = classify_bank(src);
	int bank_size = palette_size / 3;
	int bank_start = bank * bank_size;
	int bank_end = bank_start + bank_size;

	// Find two nearest palette colors. When palette_bank_lock is on, restrict
	// to [bank_start, bank_end). When off, scan the full palette.
	int ai = 0;
	int bi = 0;
	float best = 1e9;
	float best2 = 1e9;
	// Bank lock would confine the search to a third of the ramp — every
	// duotone rung has to stay reachable, so the lock is off in duotone.
	bool locked = palette_bank_lock > 0.5 && duotone_amount < 0.5;
	int search_cap = palette_size;
	if (shader_perf_tier >= 1.5) {
		search_cap = min(palette_size, 24);
	} else if (shader_perf_tier >= 0.5) {
		search_cap = min(palette_size, 32);
	}
	// Soft lock: out-of-bank rungs pay a penalty instead of being skipped.
	// With the penalty at 0 the hard lock (plus its bridge below) still applies.
	bool soft_lock = locked && bank_soft_penalty > 0.0001;
	for (int i = 0; i < 64; i++) {
		if (i >= search_cap) break;
		bool out_of_bank = locked && (i < bank_start || i >= bank_end);
		if (out_of_bank && !soft_lock) continue;
		vec3 p = palette_color(i);
		float d = (quantize_chroma_weight > 0.001)
			? pal_dist_w(src, p, quantize_chroma_weight)
			: dot(src - p, src - p);
		if (out_of_bank) d += bank_soft_penalty;
		if (d < best) {
			best2 = best; bi = ai;
			best  = d;    ai = i;
		} else if (d < best2) {
			best2 = d; bi = i;
		}
	}
	// Adjacent-bank bridge when runner-up is a poor match (#18). Hard lock only
	// — the soft lock has already weighed every rung.
	if (locked && !soft_lock && best2 > best * 1.06) {
		int lo = max(bank_start - bank_size, 0);
		int hi = min(bank_end + bank_size, palette_size);
		for (int j = lo; j < hi; j++) {
			if (j >= bank_start && j < bank_end) continue;
			vec3 p = palette_color(j);
			float d = (quantize_chroma_weight > 0.001)
				? pal_dist_w(src, p, quantize_chroma_weight)
				: dot(src - p, src - p);
			if (d < best2) {
				best2 = d; bi = j;
			}
		}
	}
	// Rare: still no runner-up — scan full palette once.
	if (locked && !soft_lock && best2 > 1e8) {
		for (int j = 0; j < 64; j++) {
			if (j >= palette_size) break;
			if (j == ai) continue;
			vec3 p = palette_color(j);
			float d = (quantize_chroma_weight > 0.001)
				? pal_dist_w(src, p, quantize_chroma_weight)
				: dot(src - p, src - p);
			if (d < best2) {
				best2 = d; bi = j;
			}
		}
	}

	vec3 a = palette_color(ai);
	vec3 b = palette_color(bi);
	vec3 ab = b - a;
	float denom = max(dot(ab, ab), 1e-6);
	float t = clamp(dot(src - a, ab) / denom, 0.0, 1.0);

	vec2 screen_px = UV * internal_resolution / max(dither_cell_scale, 0.5);
	vec2 world_px = dither_world_origin + (UV - 0.5) * internal_resolution;
	vec2 px = mix(screen_px, world_px, dither_world_lock);
	vec2 anim = vec2(0.0);
	if (dither_animate > 0.5) {
		anim = vec2(floor(TIME * 8.0), 0.0);
	}
	float dpat_coarse = mix(bayer_at(px * 0.5), ign(px * 1.7 + anim), 0.55);
	// Blend the dither kernel toward blue-noise on low-saturation pixels (the
	// smooth water/fog/substrate gradients) where Bayer's grid is most visible;
	// keep Bayer on saturated fauna/plants so their silhouettes stay crisp.
	float bn_region = low_sat_factor * blue_noise_amount;
	int pat = dither_pattern;
	float bed = (1.0 - smoothstep(0.2, 0.45, sat)) * (1.0 - water_like) * (1.0 - fauna_like);
	if (water_like > 0.5 && dither_pattern_water >= 0) {
		pat = dither_pattern_water;
	}
	if (bed > 0.55 && dither_pattern_substrate >= 0) {
		pat = dither_pattern_substrate;
	}
	if (room_like > 0.5 && dither_pattern_room >= 0) {
		pat = dither_pattern_room;
	}
	float ang = radians(dither_angle);
	float cs = cos(ang);
	float sn = sin(ang);
	vec2 spun = vec2(px.x * cs - px.y * sn, px.x * sn + px.y * cs);
	vec2 flow = texture(flow_tex, UV).rg;
	spun += flow * dither_flow * 8.0 * water_like;
	float dpat = mix(bayer_at(px), ign(px + anim), bn_region);
	if (pat == 1) {
		vec2 q2 = mod(floor(px), vec2(2.0));
		dpat = (q2.x + q2.y * 2.0) / 4.0 - 0.5;
	}
	if (pat == 2) {
		dpat = bayer_at(px * 0.5);
	}
	if (pat == 3) {
		vec2 cell = fract(px / 4.0) - vec2(0.5);
		dpat = length(cell) - 0.35;
	}
	if (pat == 4) {
		dpat = fract(spun.y * 0.25) - 0.5;
	}
	if (pat == 5) {
		dpat = fract((spun.x + spun.y) * 0.2) - 0.5;
	}
	if (pat == 6) {
		dpat = mod(floor(px.x) + floor(px.y), 2.0) * 0.5 - 0.25;
	}
	if (pat == 7) {
		vec2 rot = vec2(px.x + px.y, px.y - px.x) * 0.15;
		vec2 cell7 = fract(rot) - vec2(0.5);
		dpat = length(cell7) - 0.32;
	}
	if (pat == 8) {
		dpat = ign(px * 0.35 + anim);
	}
	dpat = mix(dpat, dpat_coarse, coarse);
	eff_dither *= mix(1.0, dither_fauna, fauna_like);
	if (dither_gradient_only > 0.5) {
		eff_dither *= smoothstep(0.02, 0.14, lvar);
	}
	if (dither_shadows_only > 0.5) {
		eff_dither *= 1.0 - smoothstep(0.42, 0.68, luma);
	}
	float threshold = 0.5 + dpat * eff_dither;
	int chosen = (t > threshold) ? bi : ai;
	if (water_cycle >= 0.0 && water_like > 0.5 && chosen >= 0 && chosen <= 2) {
		int phase = int(floor(water_cycle + 0.5));
		chosen = int(mod(float(chosen + phase), 3.0));
	}
	vec3 result = palette_color(chosen);

	// ---- Bioluminescent bloom (HDR-ish highlight handling) ----
	// Two paths combined:
	//   1. Night burnthrough — bright source pixels at night get lerped
	//      back toward the DAY palette so emissive content (coral biolum,
	//      biofilm shimmer, light fixtures) reads as warm islands against
	//      the moonlit field. Same idea as the previous version, but
	//      slightly stronger.
	//   2. Always-on overbright lift — when source luma is well above
	//      1.0 (set by emissive coral via .lightened(>0)), additively
	//      push the result toward warm white. This is the "HDR-ish"
	//      shoulder: pixels that the sim labelled as emitting more than
	//      diffuse-white intensity actually punch out of the palette
	//      instead of being clamped to the nearest 8-bit slot.
	float src_luma = luma_of(src);
	if (palette_night_blend > 0.01) {
		float bloom = smoothstep(bloom_threshold, 0.92, src_luma)
		            * palette_night_blend
		            * bloom_strength;
		if (bloom > 0.001) {
			vec3 day_c = palette_color_day(chosen);
			result = mix(result, day_c, bloom);
		}
	}
	// HDR shoulder — input luma over ~0.85 lifts the output toward a
	// warm white. Strength scales with how far above the shoulder the
	// source sits, so a gentle 0.92 reads as "a bit hot" while a 1.4
	// (very emissive coral or fixture) actually saturates to bloom.
	float over = max(src_luma - 0.85, 0.0);
	float hdr_lift = clamp(over * 1.35, 0.0, 0.55);
	if (hdr_lift > 0.001) {
		vec3 hot_hue = normalize(max(src, vec3(0.001)));
		// Keep hue in the bloom shoulder (#76) — less cream washout.
		vec3 hot_white = mix(hot_hue, vec3(1.0, 0.94, 0.82), 0.18);
		result = mix(result, hot_white, hdr_lift);
	}
	// Selective glow on emissives — pearling, biolum, fixtures (#73).
	if (selective_glow > 0.001 && bloom_strength > 0.001 && src_luma > bloom_threshold) {
		float glow = smoothstep(bloom_threshold, 1.05, src_luma) * selective_glow;
		result = mix(result, src, glow * 0.4);
		result = mix(result, palette_color_day(chosen), glow * 0.22);
	}
	if (bloom_strength > 0.001) {
		vec2 px = 1.0 / internal_resolution;
		float ring = 0.0;
		ring += luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(px.x, px.y) * 1.7 * bloom_spread, bowl_bounds, bowl_bend_strength)).rgb);
		ring += luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(-px.x, px.y) * 1.7 * bloom_spread, bowl_bounds, bowl_bend_strength)).rgb);
		ring += luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(px.x, -px.y) * 1.7 * bloom_spread, bowl_bounds, bowl_bend_strength)).rgb);
		ring += luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(-px.x, -px.y) * 1.7 * bloom_spread, bowl_bounds, bowl_bend_strength)).rgb);
		ring += luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(px.x, 0.0) * 3.3 * bloom_spread, bowl_bounds, bowl_bend_strength)).rgb);
		ring += luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(-px.x, 0.0) * 3.3 * bloom_spread, bowl_bounds, bowl_bend_strength)).rgb);
		ring += luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(0.0, px.y) * 3.3 * bloom_spread, bowl_bounds, bowl_bend_strength)).rgb);
		ring += luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(0.0, -px.y) * 3.3 * bloom_spread, bowl_bounds, bowl_bend_strength)).rgb);
		float halo = max(ring * 0.125 - bloom_threshold, 0.0) * bloom_strength * 0.28;
		float chroma = max(src.r, max(src.g, src.b)) - min(src.r, min(src.g, src.b));
		if (src_luma > 0.72 && chroma < 0.08) {
			halo = 0.0;
		}
		result += src * halo;
	}

	// ---- Edge outline with depth-aware thickness ----
	// Two-band detector: a 1-px neighborhood for the standard thin stroke
	// AND a 2-px neighborhood to catch high-contrast silhouettes (closer
	// fish, foreground plants) where the gradient persists over a wider
	// span. Closer objects fire BOTH bands → a 2-px thick outline; flat
	// gradients in the water column or distant geometry fire only the
	// thin band → a 1-px stroke. The result reads as "closer = thicker"
	// without needing the SubViewport's depth texture wired through.
	float outline_mask = 0.0;
	if (shader_perf_tier < 1.95 && outline_strength > 0.001) {
		vec2 step_uv = 1.0 / internal_resolution;
		float lc = luma_of(src);
		float ln1 = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(0.0, -step_uv.y), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
		float ls1 = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(0.0,  step_uv.y), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
		vec3 ce1 = texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(step_uv.x, 0.0), bowl_bounds, bowl_bend_strength)).rgb * palette_tint;
		float le1 = luma_of(ce1);
		float lw1 = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(-step_uv.x, 0.0), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
		float dmax_near = max(max(abs(lc - ln1), abs(lc - ls1)),
		                     max(abs(lc - le1), abs(lc - lw1)));
		// Threshold raised from 0.10 → 0.18 so dither-pattern luma jitter
		// (typically 0.03–0.12) stops triggering false outlines on
		// otherwise-smooth surfaces (substrate, water, fog). Real
		// silhouettes have a 0.2+ luma jump and still trigger cleanly.
		float edge_near = smoothstep(0.18, 0.38, dmax_near);

		// Wider-baseline tap to catch silhouettes that survive 2 px out.
		float ln2 = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(0.0, -step_uv.y * 2.0), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
		float ls2 = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(0.0,  step_uv.y * 2.0), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
		float le2 = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2( step_uv.x * 2.0, 0.0), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
		float lw2 = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(-step_uv.x * 2.0, 0.0), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
		float dmax_far = max(max(abs(lc - ln2), abs(lc - ls2)),
		                    max(abs(lc - le2), abs(lc - lw2)));
		// Far tap threshold also raised (0.18 → 0.26) — only strong
		// silhouettes promote to the thick band; small ornamental detail
		// stays at the 1-px line.
		float edge_far = smoothstep(0.26, 0.48, dmax_far);

		// Thick band: both fire (close, high-contrast). Thin band: only
		// near fires. mix() blends darkening factor between the two so
		// the transition is graded rather than stepwise.
		// Selective outline — fauna/hardscape bold, water/substrate whisper (#72).
		float subject_w = mix(1.0, smoothstep(0.12, 0.50, sat), outline_subject_bias);
		float east_max = max(max(ce1.r, ce1.g), ce1.b);
		float east_min = min(min(ce1.r, ce1.g), ce1.b);
		float east_sat = (east_max - east_min) / max(east_max, 0.001);
		float interior = 0.0;
		if (outline_exterior > 0.5 && fauna_like > 0.5) {
			interior = smoothstep(0.45, 0.75, east_sat);
		}
		float haze = 1.0 - water_like * outline_haze;
		float k_thin = outline_strength * edge_near * (1.0 - edge_far * 0.6) * subject_w * (1.0 - interior) * haze;
		float k_thick = outline_strength * edge_near * edge_far * subject_w * (1.0 - interior) * haze;
		float caustic_false = smoothstep(0.04, 0.18, lvar) * (1.0 - smoothstep(0.14, 0.42, sat));
		k_thin *= 1.0 - caustic_false * 0.78;
		k_thick *= 1.0 - caustic_false * 0.78;
		float darken = mix(1.0, 0.35, k_thin) * mix(1.0, 0.22, k_thick);
		if (outline_px > 1.5) {
			darken = mix(1.0, 0.22, max(k_thin, k_thick));
		}
		if (outline_selout > 0.001) {
			float face = smoothstep(0.0, 0.12, max(ln1 - lc, lw1 - lc));
			float away = smoothstep(0.0, 0.12, max(lc - ls1, lc - le1));
			darken = mix(darken, min(darken + 0.22, 1.0), face * outline_selout);
			darken = mix(darken, darken * 0.72, away * outline_selout);
		}
		outline_mask = max(outline_mask, clamp(1.0 - darken, 0.0, 1.0));
		if (outline_color_mode < 0.5) {
			result *= darken;
		}
		if (outline_color_mode >= 0.5 && outline_color_mode < 1.5) {
			float ink_amt = clamp(1.0 - darken, 0.0, 1.0);
			result = mix(result, result * vec3(0.55, 0.48, 0.42), ink_amt);
		}
		if (outline_color_mode >= 1.5) {
			float ink_amt2 = clamp(1.0 - darken, 0.0, 1.0);
			result = mix(result, vec3(0.16, 0.12, 0.10), ink_amt2);
		}
	}
	float night_k = 0.0;
	if (day_phase < 0.18) {
		night_k = (0.18 - day_phase) / 0.18;
	}
	if (day_phase > 0.78) {
		night_k = (day_phase - 0.78) / 0.22;
	}
	float side_l = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(1.0 / max(internal_resolution.x, 1.0), 0.0), bowl_bounds, bowl_bend_strength)).rgb);
	float glow_edge = fauna_like * smoothstep(0.55, 0.85, luma) * smoothstep(0.08, 0.22, abs(luma - side_l));
	glow_edge *= clamp(night_k, 0.0, 1.0) * glow_outline;
	result += vec3(0.45, 0.92, 0.62) * glow_edge;

	// Creature ink — second outline pass on saturated subjects only. Keeps
	// fish/plants readable when the glass + blue-noise watercolor is strong.
	if (creature_outline_strength > 0.001) {
		vec2 step_uv = 1.0 / internal_resolution;
		float lc = luma_of(src);
		float ln1 = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(0.0, -step_uv.y), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
		float ls1 = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(0.0,  step_uv.y), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
		float le1 = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2( step_uv.x, 0.0), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
		float lw1 = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(-step_uv.x, 0.0), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
		float dmax_near = max(max(abs(lc - ln1), abs(lc - ls1)),
		                     max(abs(lc - le1), abs(lc - lw1)));
		float edge_creature = smoothstep(0.10, 0.28, dmax_near);
		float ln2 = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(0.0, -step_uv.y * 2.0), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
		float ls2 = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(0.0,  step_uv.y * 2.0), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
		float le2 = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2( step_uv.x * 2.0, 0.0), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
		float lw2 = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(-step_uv.x * 2.0, 0.0), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
		float dmax_far = max(max(abs(lc - ln2), abs(lc - ls2)),
		                    max(abs(lc - le2), abs(lc - lw2)));
		float edge_creature_thick = smoothstep(0.18, 0.38, dmax_far);
		float life_sat = smoothstep(0.20, 0.55, sat);
		float k_creature = creature_outline_strength * life_sat * edge_creature;
		float k_creature_thick = creature_outline_strength * life_sat * edge_creature * edge_creature_thick;
		result *= mix(1.0, 0.28, k_creature) * mix(1.0, 0.14, k_creature_thick * 0.85);
		outline_mask = max(outline_mask, clamp(k_creature, 0.0, 1.0));
	}
	if (plant_outline_strength > 0.001 || hardscape_outline_strength > 0.001) {
		vec2 step_p = 1.0 / internal_resolution;
		float lp = luma_of(src);
		float lpn = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(0.0, -step_p.y), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
		float lps = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(0.0, step_p.y), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
		float lpe = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(step_p.x, 0.0), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
		float lpw = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(-step_p.x, 0.0), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
		float dmax_p = max(max(abs(lp - lpn), abs(lp - lps)), max(abs(lp - lpe), abs(lp - lpw)));
		float edge_p = smoothstep(0.18, 0.38, dmax_p);
		float hard_w = is_substrate ? 1.0 : 0.0;
		float amt = plant_outline_strength * plant_like + hardscape_outline_strength * hard_w;
		result *= mix(1.0, 0.45, clamp(amt, 0.0, 1.0) * edge_p);
		outline_mask = max(outline_mask, amt * edge_p);
	}
	if (outline_drop > 0.001) {
		vec2 step_d = 1.0 / internal_resolution;
		float ld = luma_of(src);
		float up_l = luma_of(texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(-step_d.x, -step_d.y), bowl_bounds, bowl_bend_strength)).rgb * palette_tint);
		float drop_e = smoothstep(0.18, 0.4, abs(ld - up_l));
		result *= mix(1.0, 0.62, outline_drop * drop_e);
		outline_mask = max(outline_mask, outline_drop * drop_e);
	}

	// ---- Standalone vignette ----
	// Tank-centred when possible: bias toward optical centre slightly above
	// frame mid so off-centre tanks still get served (#8).
	if (vignette_strength > 0.001) {
		vec2 vc = UV - vec2(0.5, 0.46);
		float r2 = dot(vc, vc) * 4.0;
		float v = pow(clamp(r2, 0.0, 1.0), vignette_falloff);
		if (vignette_letterbox > 0.5) {
			v = smoothstep(0.28, 0.5, abs(UV.y - 0.46));
		}
		result *= mix(1.0, 1.0 - vignette_strength * 0.55, v);
	}

	// ---- CRT scanline + vignette overlay ----
	if (shader_perf_tier < 1.95 && crt_strength > 0.001) {
		float sl = 0.5 + 0.5 * cos(FRAGCOORD.y * 3.1415926 * 0.5);
		float scan = 1.0;
		if (crt_mode < 0.5) {
			// Classic horizontal scanlines.
			scan = mix(1.0, 0.82 + sl * 0.18, crt_strength);
		} else if (crt_mode < 1.5) {
			// Aperture grille — RGB column triads.
			float col = mod(FRAGCOORD.x, 3.0);
			vec3 grille = vec3(
				col < 1.0 ? 0.92 : 1.0,
				col >= 1.0 && col < 2.0 ? 0.92 : 1.0,
				col >= 2.0 ? 0.92 : 1.0);
			result *= mix(vec3(1.0), grille, crt_strength * 0.55);
			scan = mix(1.0, 0.88 + sl * 0.10, crt_strength * 0.45);
		} else if (crt_mode < 2.5) {
			// Shadow mask — offset dot triad.
			float mx = mod(FRAGCOORD.x + FRAGCOORD.y * 0.5, 3.0);
			float mask = 0.90 + 0.10 * step(0.5, abs(sin(mx * 2.094)));
			scan = mix(1.0, mask, crt_strength);
		}
		if (display_scale < 3.0 && crt_mode < 0.5) {
			scan = 1.0;
		}
		result *= scan;
		// Gentle barrel curvature (opt-in retro flavor).
		vec2 vc = UV - 0.5;
		float r2 = dot(vc, vc);
		vec2 barrel = vc * (1.0 + r2 * 0.08 * crt_strength);
		result *= mix(1.0, 1.0 - smoothstep(0.15, 0.55, r2) * 0.12, crt_strength);
		float vig = 1.0 - r2 * 0.8;
		result *= mix(1.0, clamp(vig, 0.55, 1.0), crt_strength * 0.65);
	}

	// Palette-locked film grain (#77).
	if (film_grain_strength > 0.001) {
		vec2 grain_px = px;
		if (film_grain_size > 1.5) {
			grain_px = floor(px * 0.5) * 2.0;
		}
		float grain = ign(grain_px * 1.3 + vec2(17.0, 31.0)) * film_grain_strength * 0.08;
		result = clamp(result + vec3(grain), 0.0, 1.0);
	}
	// #191 / VISUAL_TRUTH #074 — filmic shoulder instead of a hard ceiling.
	result = apply_highlight_rolloff(result, highlight_rolloff);
	// #192 — sensor noise in the shadows (phone-camera scaled).
	if (sensor_noise > 0.001) {
		float luma = dot(result, vec3(0.299, 0.587, 0.114));
		float shadow = 1.0 - smoothstep(0.08, 0.42, luma);
		float n = (ign(px + vec2(TIME * 0.7, 9.0)) - 0.5) * sensor_noise * shadow * 0.14;
		result = clamp(result + vec3(n), 0.0, 1.0);
	}

	// Cheap FXAA-lite — blend toward a 4-tap neighborhood on high-contrast edges.
	// Softens stair-steps when SubViewport MSAA is Off (Mac Metal path).
	if (fxaa_strength > 0.001) {
		vec2 step_uv = 1.0 / internal_resolution;
		vec3 c_n = texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(0.0, -step_uv.y), bowl_bounds, bowl_bend_strength)).rgb;
		vec3 c_s = texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(0.0,  step_uv.y), bowl_bounds, bowl_bend_strength)).rgb;
		vec3 c_e = texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2( step_uv.x, 0.0), bowl_bounds, bowl_bend_strength)).rgb;
		vec3 c_w = texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(-step_uv.x, 0.0), bowl_bounds, bowl_bend_strength)).rgb;
		vec3 blur = (c_n + c_s + c_e + c_w) * 0.25;
		float lc = luma_of(result);
		float edge = max(max(abs(lc - luma_of(c_n)), abs(lc - luma_of(c_s))),
			max(abs(lc - luma_of(c_e)), abs(lc - luma_of(c_w))));
		float k = smoothstep(0.04, 0.18, edge) * fxaa_strength * 0.72;
		result = mix(result, blur, k);
	}

	// Triangular deband noise — breaks flat posterize terraces without soft blur.
	if (deband_strength > 0.001) {
		float n1 = ign(px);
		float n2 = ign(px + vec2(19.0, 47.0));
		float tri = n1 + n2; // approx [-1, 1] triangular
		result = clamp(result + vec3(tri * deband_strength * 0.012), 0.0, 1.0);
	}

	// Duotone re-projection — last word on hue. Outline/vignette/CRT darkening,
	// grain and FXAA all survive as tone changes; the warm bloom shoulder and
	// the neighborhood blur cannot reintroduce off-ramp color.
	if (duotone_amount > 0.001) {
		result = mix(result, duotone_project(result), duotone_amount);
	}

	// ---- Palette lock: the last word on colour (#5) ----
	// After duotone re-projection so the two agree, and skipped on the potato
	// tier where a second full-palette search is not worth the taps (that tier
	// already runs the reduced palette_quantize_potato shader for most of the
	// chain, and caps the search at 24).
	if (palette_lock > 0.001 && shader_perf_tier < 1.95) {
		// The neutral bias is a room-vs-fauna palette policy and has no meaning
		// against a two-colour ramp, where "less saturated" just means "one end
		// of the ramp" — it would drag every room pixel toward an endpoint.
		float snap_bias = room_like * (1.0 - step(0.5, duotone_amount));
		result = mix(result, snap_to_palette(result, dpat * eff_dither, snap_bias),
			palette_lock);
	}

	// Palette-count debug stripe — STYLE_GUIDE §8 (#154).
	if (palette_count_debug > 0.5 && UV.x < 0.18 && UV.y > 0.88) {
		result = mix(result, vec3(0.12, 0.18, 0.10), 0.72);
	}

	if (outline_debug > 0.5) {
		result = vec3(clamp(outline_mask, 0.0, 1.0));
	}
	if (tilt_shift > 0.001 && shader_perf_tier < 1.5) {
		float band = smoothstep(0.16, 0.34, abs(UV.y - 0.5));
		vec3 soft = texture(TEXTURE, iaq_bowl_radial_uv(UV + vec2(0.0, 0.012), bowl_bounds, bowl_bend_strength)).rgb;
		soft += texture(TEXTURE, iaq_bowl_radial_uv(UV - vec2(0.0, 0.012), bowl_bounds, bowl_bend_strength)).rgb;
		result = mix(result, soft * 0.5, band * tilt_shift);
	}
	if (photo_fringe > 0.001 && shader_perf_tier < 0.5) {
		vec2 from_mid = UV - vec2(0.5);
		float corner = smoothstep(0.28, 0.5, length(from_mid));
		vec2 px = 1.0 / max(internal_resolution, vec2(1.0));
		float fringe_r = texture(TEXTURE, iaq_bowl_radial_uv(UV + px, bowl_bounds, bowl_bend_strength)).r;
		float fringe_b = texture(TEXTURE, iaq_bowl_radial_uv(UV - px, bowl_bounds, bowl_bend_strength)).b;
		result.r = mix(result.r, fringe_r, corner * photo_fringe);
		result.b = mix(result.b, fringe_b, corner * photo_fringe);
	}
	if (ghost_mix > 0.001) {
		result = mix(result, texture(ghost_tex, UV).rgb, ghost_mix);
	}
	COLOR = vec4(result, 1.0);
}
