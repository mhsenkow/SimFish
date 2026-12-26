// Animated "living tank" placeholder for menu cards that have no saved
// thumbnail yet. The middle stays open for the cold-start title.
shader_type canvas_item;

uniform vec4 top_color : source_color = vec4(0.16, 0.34, 0.42, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.05, 0.10, 0.16, 1.0);
uniform vec4 fish_color : source_color = vec4(0.85, 0.62, 0.30, 1.0);
uniform float seed = 0.0;
uniform float shimmer_speed = 1.0;
uniform float photo_mix = 0.0;
// VISUAL_TRUTH #122 — 0=box, 1=cylinder/column, 2=bowl/sphere, 3=hex.
uniform int vessel_shape = 0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float preview_box_mask(vec2 p) {
	vec2 q = abs(p * 2.0);
	return 1.0 - smoothstep(0.96, 1.02, max(q.x, q.y));
}

float preview_cylinder_mask(vec2 p) {
	float cap = 0.22;
	vec2 q = vec2(max(abs(p.x * 2.0) - (1.0 - cap), 0.0), p.y * 2.0);
	float d = length(q);
	return 1.0 - smoothstep(0.0, 0.03, d - cap);
}

float preview_bowl_mask(vec2 p) {
	vec2 c = vec2(p.x * 2.0, (p.y + 0.06) * 2.15);
	float rad = length(c);
	float dome = 1.0 - smoothstep(0.90, 1.02, rad);
	float base = smoothstep(0.72, 0.66, p.y + 0.5);
	return dome * base;
}

float preview_hex_mask(vec2 p) {
	vec2 q = p * 2.0;
	float a = abs(atan(q.y, q.x));
	float sect = 1.047197551;
	a = min(a, sect - a);
	float bound = 0.90 * cos(sect * 0.5) / max(cos(a), 0.08);
	float rad = length(q);
	return 1.0 - smoothstep(bound - 0.04, bound + 0.025, rad);
}

float preview_vessel_mask(vec2 uv, int shape_id) {
	vec2 p = uv - 0.5;
	if (shape_id == 1) {
		return preview_cylinder_mask(p);
	}
	if (shape_id == 2) {
		return preview_bowl_mask(p);
	}
	if (shape_id == 3) {
		return preview_hex_mask(p);
	}
	return preview_box_mask(p);
}

// A column of paired leaves per cell, on a sloping bed at each side.
float preview_plants(vec2 p, float count, float bed, float layer) {
	float cell = p.x * count + layer;
	float variation = hash(vec2(floor(cell), seed + layer));
	float bank = smoothstep(0.07, 0.49, abs(p.x - 0.52));
	float h = (bed - p.y) / ((0.12 + 0.59 * bank) * (0.48 + 0.52 * variation));
	float x = fract(cell) - 0.5 + (variation - 0.5) * h * 0.35;
	float pair = fract(h * 5.0 + step(0.0, x) * 0.37);
	float blade = abs(pair - 0.25 - abs(x)) + abs(x) * 0.43;
	return step(0.0, h) * step(h, 1.0) *
		max(step(abs(x), 0.055), step(blade, 0.25 - 0.1 * h));
}

void fragment() {
	vec2 uv = UV;
	float vessel_mask = preview_vessel_mask(uv, vessel_shape);
	// Depth gradient.
	vec3 col = mix(top_color.rgb, bottom_color.rgb, smoothstep(0.0, 1.0, uv.y));
	float t = TIME * 0.6 * max(shimmer_speed, 0.0) + seed * 7.0;

	// Caustic shimmer (cheap sine web) brighter near the top.
	float c = sin(uv.x * 18.0 + t) * cos(uv.y * 14.0 - t * 0.8)
		+ sin((uv.x + uv.y) * 11.0 + t * 1.2);
	float caust = smoothstep(0.6, 1.8, c + 1.2) * (1.0 - uv.y) * 0.18;
	col += vec3(0.6, 0.8, 0.9) * caust;

	// God-ray slabs drifting slowly across.
	float ray = 1.0 - smoothstep(0.0, 0.45, abs(fract(uv.x * 1.5 - t * 0.04) - 0.5));
	col += vec3(0.5, 0.7, 0.85) * ray * (1.0 - uv.y) * 0.05;

	// Square pixels on both narrow vessel cards and wide title screens.
	vec2 pixel = max(fwidth(uv), vec2(0.00001));
	float use_photo = clamp(photo_mix, 0.0, 1.0);
	if (use_photo < 1.0) {
		vec2 grid = vec2(clamp(pixel.y / pixel.x, 0.8, 4.0), 1.0) * 80.0;
		vec2 p = (floor(uv * grid) + 0.5) / grid;
		float bed = (vessel_shape == 2 ? 0.67 : 0.90) - 0.29 * abs(p.x - 0.52);
		float shade = preview_plants(p, 21.0, bed + 0.05, 0.55);
		float leaves = preview_plants(p, 13.0, bed, 0.0);
		col = mix(col, vec3(0.07, 0.23, 0.26), shade * 0.74);
		col = mix(col, mix(vec3(0.09, 0.31, 0.28), vec3(0.47, 0.76, 0.48),
			smoothstep(0.0, 0.45, bed - p.y)), leaves);
		col = mix(col, vec3(0.08, 0.15, 0.18), step(bed, p.y));
		if (abs(p.y - bed) < 0.028) {
			col = mix(col, vec3(0.52, 0.48, 0.33), hash(p) * 0.82);
		}

		// Keep the tail attached, and turn the middle fish against the shoal.
		for (int i = 0; i < 3; i++) {
			float fi = float(i);
			float dir = i == 1 ? -1.0 : 1.0;
			float phase = fract(t * (0.12 + fi * 0.025) + fi * 0.36 + seed);
			vec2 fp = vec2(0.5 + dir * (phase - 0.5) * 1.32,
				0.24 + fi * 0.10 + step(1.5, fi) * 0.18 + 0.035 * sin(t + fi));
			vec2 d = (p - fp) * grid * vec2(dir, 1.0);
			float back = -d.x;
			if (back > 4.0 && back < 9.0 && abs(d.y) < (back - 3.0) * 0.64) {
				col = fish_color.rgb * 0.83;
			}
			if (d.x * d.x + 4.0 * d.y * d.y < 30.0) {
				col = fish_color.rgb * (0.86 + fi * 0.1);
				if (d.y < -1.0) { col = mix(col, vec3(1.0, 0.96, 0.78), 0.58); }
				if (abs(d.x - 3.0) < 0.72 && abs(d.y + 0.5) < 0.72) { col *= 0.12; }
			}
		}
	}

	// Soft vignette.
	vec2 vc = uv - 0.5;
	col *= 1.0 - dot(vc, vc) * 0.6;
	vec3 photo = texture(TEXTURE, UV).rgb;
	col = mix(col, photo, use_photo);
	col += vec3(0.72, 0.86, 0.95) * caust * use_photo * 0.45;

	// Thin glass rim at the silhouette edge.
	float rim = smoothstep(0.72, 0.95, vessel_mask) * (1.0 - smoothstep(0.95, 1.01, vessel_mask));
	col += vec3(0.78, 0.90, 0.98) * rim * mix(0.14, 0.08, use_photo);

	col *= vessel_mask;
	float out_a = vessel_mask * mix(1.0, 0.96, use_photo);
	COLOR = vec4(col, out_a);
}
