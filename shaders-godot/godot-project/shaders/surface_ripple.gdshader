// Meniscus ripple — flat pale square that expands and fades. Unshaded so
// palette quantize keeps the voxel surface read.

shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded;

uniform vec4 ripple_color : source_color = vec4(0.86, 0.92, 0.96, 0.55);
uniform float ring_strength : hint_range(0.0, 1.0) = 0.65;

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	float crest = smoothstep(0.62, 0.74, r) * (1.0 - smoothstep(0.74, 0.92, r));
	float trough = smoothstep(0.40, 0.52, r) * (1.0 - smoothstep(0.52, 0.66, r));
	vec3 col = mix(ripple_color.rgb * 0.45, ripple_color.rgb, crest);
	col = mix(col, ripple_color.rgb * 0.28, trough);
	float alpha = ripple_color.a * max(crest, trough * 0.55) * ring_strength;
	ALBEDO = col;
	ALPHA = alpha;
}
