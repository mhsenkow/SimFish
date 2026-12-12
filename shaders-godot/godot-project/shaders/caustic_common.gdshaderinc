// Shared Worley caustic web and floater shadow cutout helpers.
vec2 iaq_caustic_hash(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

vec2 caustic_hash(vec2 p) {
	return iaq_caustic_hash(p);
}

// Returns ~[0,1] caustic brightness for a UV; animated by `t`.
float worley_caustic(vec2 uv, float t) {
	vec2 g = floor(uv);
	vec2 f = fract(uv);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 cell = vec2(float(x), float(y));
			vec2 fp = iaq_caustic_hash(g + cell);
			vec2 pt = cell + 0.5 + 0.42 * sin(t + 6.2831 * fp);
			float d = length(pt - f);
			if (d < d1) {
				d2 = d1;
				d1 = d;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	float web = clamp(d2 - d1, 0.0, 1.0);
	return pow(web, 1.6);
}

float iaq_floater_cut(vec2 xz, vec4 holes[8], int hole_count) {
	float keep = 1.0;
	for (int i = 0; i < 8; i++) {
		if (i >= hole_count) {
			break;
		}
		vec4 h = holes[i];
		float d = length(xz - h.xy);
		float hole = 1.0 - smoothstep(h.z * 0.28, max(h.z, 0.05), d);
		keep *= 1.0 - hole * 0.88;
	}
	return keep;
}
