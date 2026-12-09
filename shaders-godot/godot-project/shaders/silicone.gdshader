// VISUAL_TRUTH_500 #101 — wet silicone seam bead at glass joins.
// #103 — squeeze-out: bead width ±15 % along the run (hand-applied read).
shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded;

uniform vec4 bead_color : source_color = vec4(0.58, 0.60, 0.56, 0.58);

varying float v_run;
varying vec2 v_cross_norm;

float bead_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float bead_noise(float t) {
	float i = floor(t);
	float f = fract(t);
	float a = bead_hash(vec2(i, 7.3));
	float b = bead_hash(vec2(i + 1.0, 7.3));
	f = f * f * (3.0 - 2.0 * f);
	return mix(a, b, f);
}

void vertex() {
	vec3 al = abs(VERTEX);
	if (al.x >= al.y - 0.0001 && al.x >= al.z - 0.0001) {
		v_run = VERTEX.x;
		v_cross_norm = VERTEX.yz / max(vec2(al.y, al.z), vec2(0.001));
	} else if (al.y >= al.z - 0.0001) {
		v_run = VERTEX.y;
		v_cross_norm = VERTEX.xz / max(vec2(al.x, al.z), vec2(0.001));
	} else {
		v_run = VERTEX.z;
		v_cross_norm = VERTEX.xy / max(vec2(al.x, al.y), vec2(0.001));
	}
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 view_dir = normalize(VIEW);
	float fresnel = pow(1.0 - abs(dot(n, view_dir)), 2.8);

	float seed_off = dot(MODEL_MATRIX[3].xyz, vec3(0.17, 0.31, 0.09));
	float run_n = bead_noise(v_run * 7.0 + seed_off * 40.0);
	// ±15 % bead width along the seam run.
	float width_scale = mix(0.85, 1.15, run_n);
	float cross_d = max(abs(v_cross_norm.x), abs(v_cross_norm.y));
	float bead_mask = smoothstep(width_scale + 0.06, width_scale * 0.70, cross_d);

	vec3 col = mix(bead_color.rgb, vec3(0.74, 0.76, 0.72), 0.28);
	col += vec3(0.96, 0.99, 0.95) * pow(fresnel, 1.35) * 0.62 * (0.92 + run_n * 0.16);
	float rim_sss = pow(fresnel, 1.1) * smoothstep(0.35, 0.92, fresnel);
	col += vec3(0.90, 0.78, 0.66) * rim_sss * 0.22;

	float alpha = bead_color.a + fresnel * 0.14 + rim_sss * 0.06;
	alpha *= bead_mask;
	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 0.78);
}