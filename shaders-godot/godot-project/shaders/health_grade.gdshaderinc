// Stress grade for look passes (BEAUTY_2000 #0028).
// The pixel shader keeps its own copy so a shared edit cannot drift it.
// Include look_common.gdshaderinc first (luma_of).

vec3 apply_health_grade(vec3 src, float health_grade) {
	float stress = 1.0 - clamp(health_grade, 0.0, 1.0);
	if (stress > 0.001) {
		float sick_luma = luma_of(src);
		float pivot = mix(sick_luma, 0.42, 0.5);
		src = mix(src, vec3(pivot) + (src - vec3(sick_luma)) * 0.55, stress * 0.62);
		vec3 murk = vec3(0.74, 0.86, 0.66);
		float shadow_w = 1.0 - smoothstep(0.15, 0.72, sick_luma);
		src = mix(src, src * murk, stress * (0.30 + shadow_w * 0.34));
		src = mix(vec3(luma_of(src)), src, 1.0 - stress * 0.55);
	}
	return src;
}
