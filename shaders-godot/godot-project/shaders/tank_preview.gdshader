// Animated "living tank" placeholder for menu cards that have no saved
// thumbnail yet. A drifting water gradient + caustic shimmer + a couple of
// slow silhouettes, so the gallery feels alive instead of showing flat rects.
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
	float ray = smoothstep(0.45, 0.0, abs(fract(uv.x * 1.5 - t * 0.04) - 0.5));
	col += vec3(0.5, 0.7, 0.85) * ray * (1.0 - uv.y) * 0.05;

	// A couple of drifting fish silhouettes.
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float phase = t * (0.25 + fi * 0.07) + fi * 2.1 + seed * 3.0;
		vec2 fp = vec2(fract(phase) , 0.3 + 0.18 * fi + 0.05 * sin(phase * 3.0));
		// Swim direction flips each lap; squash the body into a fish ellipse.
		vec2 d = (uv - fp);
		d.x *= 3.2;
		float body = smoothstep(0.05, 0.0, length(d));
		// Tail wag wedge behind the body.
		float tail = smoothstep(0.035, 0.0, length(vec2((d.x + 0.10) * 1.4, d.y * 1.6)))
			* (0.6 + 0.4 * sin(phase * 12.0));
		col = mix(col, fish_color.rgb * (0.7 + 0.3 * fi), clamp(body + tail * 0.5, 0.0, 0.9));
	}

	// Soft vignette.
	vec2 vc = uv - 0.5;
	col *= 1.0 - dot(vc, vc) * 0.6;
	float use_photo = clamp(photo_mix, 0.0, 1.0);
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