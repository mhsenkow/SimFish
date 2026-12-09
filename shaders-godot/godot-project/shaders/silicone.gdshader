// VISUAL_TRUTH_500 #101 — wet silicone seam bead at glass joins.
shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded;

uniform vec4 bead_color : source_color = vec4(0.58, 0.60, 0.56, 0.58);

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 view_dir = normalize(VIEW);
	float fresnel = pow(1.0 - abs(dot(n, view_dir)), 2.8);

	vec3 col = mix(bead_color.rgb, vec3(0.74, 0.76, 0.72), 0.28);
	// Crisp wet catch on the curved bead.
	col += vec3(0.96, 0.99, 0.95) * pow(fresnel, 1.35) * 0.62;
	// Warm subsurface bleed at grazing angles (clear silicone reads slightly milky).
	float rim_sss = pow(fresnel, 1.1) * smoothstep(0.35, 0.92, fresnel);
	col += vec3(0.90, 0.78, 0.66) * rim_sss * 0.22;

	float alpha = bead_color.a + fresnel * 0.14 + rim_sss * 0.06;
	ALBEDO = col;
	ALPHA = clamp(alpha, 0.32, 0.78);
}