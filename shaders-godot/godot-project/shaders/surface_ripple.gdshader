// Meniscus ripple — flat pale square that expands and fades. Unshaded so
// palette quantize keeps the voxel surface read.
// VISUAL_TRUTH #030 — ring center follows feed/tap world origin; floaters damp.
// VISUAL_TRUTH #034 — surfacing wake clears a trailing gap in the surface film.

shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded;

uniform vec4 ripple_color : source_color = vec4(0.86, 0.92, 0.96, 0.55);
uniform float ring_strength : hint_range(0.0, 1.0) = 0.65;
uniform float floater_damp : hint_range(0.0, 1.0) = 0.0;
// World XZ landing point; set xy below -500 and rings use mesh UV center.
uniform vec3 ring_origin = vec3(-999.0, 0.0, -999.0);
uniform float ring_extent : hint_range(0.05, 8.0) = 0.275;
// VISUAL_TRUTH #034 — trailing film gap behind a surfacing swimmer.
uniform vec3 wake_origin = vec3(-999.0, 0.0, -999.0);
uniform vec2 wake_dir = vec2(0.0, 1.0);
uniform float wake_strength : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_wpos;

float wake_trail_gap(vec2 wpos_xz, vec3 wake_orig, vec2 wdir, float strength) {
	if (strength < 0.001 || wake_orig.x < -500.0) {
		return 1.0;
	}
	vec2 rel = wpos_xz - wake_orig.xz;
	float dir_len_sq = dot(wdir, wdir);
	vec2 dir_n = dir_len_sq > 1e-6 ? wdir * inversesqrt(dir_len_sq) : vec2(0.0, 1.0);
	float along = dot(rel, dir_n);
	vec2 lateral = vec2(-dir_n.y, dir_n.x);
	float across = dot(rel, lateral);
	float behind = smoothstep(0.05, -0.10, along);
	float trail_len = (1.0 - smoothstep(-1.75, -0.15, along)) * behind;
	float lane = 1.0 - smoothstep(0.035, 0.16 + strength * 0.09, abs(across));
	float open = strength * trail_len * lane;
	return clamp(1.0 - open, 0.0, 1.0);
}

float ripple_ring_radius(vec2 uv, vec3 wpos) {
	if (ring_origin.x > -500.0) {
		vec2 rel = wpos.xz - ring_origin.xz;
		float cell = 0.04;
		rel = floor(rel / cell + 0.5) * cell;
		return length(rel) / max(ring_extent, 0.001);
	}
	return length(uv);
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = ripple_ring_radius(uv, v_wpos);
	float crest = smoothstep(0.62, 0.74, r) * (1.0 - smoothstep(0.74, 0.92, r));
	float trough = smoothstep(0.40, 0.52, r) * (1.0 - smoothstep(0.52, 0.66, r));
	vec3 col = mix(ripple_color.rgb * 0.45, ripple_color.rgb, crest);
	col = mix(col, ripple_color.rgb * 0.28, trough);
	float damp = 1.0 - clamp(floater_damp, 0.0, 1.0);
	float film_keep = wake_trail_gap(v_wpos.xz, wake_origin, wake_dir, wake_strength);
	col *= mix(0.42, 1.0, film_keep);
	float alpha = ripple_color.a * max(crest, trough * 0.55) * ring_strength * damp * film_keep;
	ALBEDO = col;
	ALPHA = alpha;
}