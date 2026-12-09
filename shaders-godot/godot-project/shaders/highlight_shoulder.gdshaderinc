// VISUAL_TRUTH_500 #074 — mirror of look_common.gdshaderinc (palette_quantize
// cannot include look_common). Keep in sync with filmic_shoulder there.

vec3 filmic_shoulder(vec3 col, float knee, float strength) {
	float peak = max(max(col.r, col.g), col.b);
	if (peak <= knee) {
		return col;
	}
	float excess = peak - knee;
	float a = mix(0.14, 0.32, clamp(strength, 0.0, 1.0));
	float soft_peak = knee + a * excess / (excess + a);
	return col * (soft_peak / max(peak, 1e-5));
}

vec3 apply_highlight_rolloff(vec3 col, float highlight_rolloff) {
	if (highlight_rolloff <= 0.001) {
		return col;
	}
	vec3 shaped = filmic_shoulder(col, 0.78, highlight_rolloff);
	float peak = max(max(col.r, col.g), col.b);
	float warm_w = smoothstep(0.78, 1.05, peak) * highlight_rolloff;
	vec3 warm = shaped * vec3(1.04, 0.99, 0.91);
	return mix(shaped, warm, warm_w * 0.35);
}