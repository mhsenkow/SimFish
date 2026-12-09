// VISUAL_TRUTH #026 + #053 — volume fog amount and pixel-look banding.
// Include after look_globals (for iaq_look_id). Caller supplies Beer-Lambert
// fog_amt before palette tinting so steps land on palette terms in pixel look.

#include "res://shaders/look_globals.gdshaderinc"

float iaq_water_fog_amount(float depth_wu, float depth_span, float fog_strength,
		float fog_ign, float fog_bands, int fog_band_count,
		float fog_band_soft) {
	float fog_density = max(fog_strength, 0.001) * 2.65 / max(depth_span, 0.15);
	float fog_amt = 1.0 - exp(-depth_wu * fog_density);
	float dither_gain = 0.013 + fog_bands * 0.85 / max(float(fog_band_count), 2.0);
	fog_amt = clamp(fog_amt + (fog_ign - 0.5) * dither_gain * fog_strength, 0.0, 1.0);

	// Pixel look (iaq_look_id < 0.5): hard bands like leaf_hold; other looks stay smooth.
	if (iaq_look_id < 0.5) {
		float steps = clamp(float(fog_band_count), 6.0, 8.0);
		float step_u = 1.0 / steps;
		float banded = floor(fog_amt / step_u + 0.5) * step_u;
		if (fog_band_soft > 0.001) {
			float t = fract(fog_amt / step_u);
			float soft_edge = smoothstep(0.5 - fog_band_soft * 0.35,
				0.5 + fog_band_soft * 0.35, t);
			banded = mix(banded - step_u * 0.5 * soft_edge,
				banded + step_u * 0.5 * soft_edge, t);
			banded = clamp(banded, 0.0, 1.0);
		}
		float band_mix = max(depth_fog_bands, 0.92);
		fog_amt = mix(fog_amt, banded, band_mix);
	}
	return fog_amt;
}