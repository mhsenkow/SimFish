// Meniscus ripple — flat pale square that expands and fades. Unshaded so
// palette quantize keeps the voxel surface read.
// VISUAL_TRUTH #030 — ring center follows feed/tap world origin; floaters damp.

shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded;

uniform vec4 ripple_color : source_color = vec4(0.86, 0.92, 0.96, 0.55);
uniform float ring_strength : hint_range(0.0, 1.0) = 0.65;
uniform float floater_damp : hint_range(0.0, 1.0) = 0.0;
// World XZ landing point; set xy below -500 and rings use mesh UV center.
uniform vec3 ring_origin = vec3(-999.0, 0.0, -999.0);
uniform float ring_extent : hint_range(0.05, 8.0) = 0.275;

varying vec3 v_wpos;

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
	float alpha = ripple_color.a * max(crest, trough * 0.55) * ring_strength * damp;
	ALBEDO = col;
	ALPHA = alpha;
}