// Analytic soft shadows projected onto the tank floor (XZ).
// Capsules/ellipses for fish and foliage blobs; smooth union so overlaps
// darken without the harsh multiply stack of independent discs.

// Shadow strength in [0, 1] at p: 1 = darkest core, 0 = outside falloff.
float soft_shadow_ellipse(vec2 p, vec2 center, vec2 dir, float half_len, float radius, float softness) {
	vec2 rel = p - center;
	float r = max(radius, 1e-4);
	float pen = clamp(softness, 0.02, 1.0);
	float inner = 0.4 * pen;
	float outer = 1.0;
	float nd;
	if (half_len < 1e-4 || dot(dir, dir) < 1e-8) {
		nd = length(rel) / r;
	} else {
		vec2 axis = normalize(dir) * half_len;
		vec2 a = center - axis;
		vec2 b = center + axis;
		vec2 pa = rel + center - a;
		vec2 ba = b - a;
		float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
		nd = length(pa - ba * h) / r;
	}
	return 1.0 - smoothstep(inner, outer, nd);
}

// Smooth maximum — union of shadow strengths (VISUAL_TRUTH #002).
float soft_shadow_union(float a, float b, float k) {
	k = max(k, 1e-5);
	float h = max(k - abs(a - b), 0.0) / k;
	return max(a, b) + h * h * k * 0.25;
}

float soft_shadow_capsules(vec2 world_xz, vec4 pos_rad[32], vec4 dir_len[32], int count, float softness) {
	float occ = 0.0;
	const float UNION_K = 0.14;
	int n = clamp(count, 0, 32);
	bool have = false;
	for (int i = 0; i < 32; i++) {
		if (i >= n) {
			break;
		}
		vec4 pr = pos_rad[i];
		if (pr.w < 0.001) {
			continue;
		}
		vec4 dl = dir_len[i];
		float s = soft_shadow_ellipse(world_xz, pr.xy, dl.xy, dl.z, pr.w, softness);
		if (!have) {
			occ = s;
			have = true;
		} else {
			occ = soft_shadow_union(occ, s, UNION_K);
		}
	}
	return occ;
}