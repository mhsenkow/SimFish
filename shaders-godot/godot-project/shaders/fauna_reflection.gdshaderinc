// A faint, broad reflection over pigment. Derivative filtering softens a
// catch that spans less than a render pixel without blurring body markings.
const float FAUNA_CATCH_OPACITY = 0.22;

float fauna_scale_catch(float cosine) {
	float footprint = clamp(abs(fwidth(cosine)) * 1.5, 0.0, 0.15);
	return smoothstep(0.35 - footprint, 1.0 + footprint, clamp(cosine, 0.0, 1.0));
}

// A fish mirrored in the side pane is dimmer and a little grey.
vec3 fauna_pane_notice(vec3 col, vec3 pane_n) {
	float near_pane = smoothstep(0.45, 0.9, abs(pane_n.x));
	float luma = dot(col, vec3(0.30, 0.59, 0.11));
	return mix(col, vec3(luma) * 0.8, near_pane * 0.45);
}
