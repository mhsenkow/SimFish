// Shared helpers for look passes (BEAUTY_2000 #0023).
// Include once per shader. Do not include from palette_quantize — that
// shader has its own luma_of and must stay byte-stable.
// cvd rows default to identity, so a look is unchanged until a colour-blind mode is chosen.

uniform vec3 cvd_row0 = vec3(1.0, 0.0, 0.0);
uniform vec3 cvd_row1 = vec3(0.0, 1.0, 0.0);
uniform vec3 cvd_row2 = vec3(0.0, 0.0, 1.0);

vec3 apply_cvd(vec3 c) {
	return vec3(dot(cvd_row0, c), dot(cvd_row1, c), dot(cvd_row2, c));
}

float luma_of(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm4(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * value_noise(p);
		p = p * 2.02 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

// VISUAL_TRUTH_500 #074 — hue-preserving highlight shoulder (linear tonemap).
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

// Shared post-grade hooks (highlight shoulder today; more can land here).
vec3 apply_shared_post_grade(vec3 col, float highlight_rolloff) {
	return apply_highlight_rolloff(col, highlight_rolloff);
}
