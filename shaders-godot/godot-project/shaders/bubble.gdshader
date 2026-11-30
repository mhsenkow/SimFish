// Rising air bubble — rim highlight, O₂ tint, soft shadow read.

shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded;

#include "res://shaders/beam_cone.gdshaderinc"

uniform vec4 bubble_color : source_color = vec4(0.78, 0.92, 0.96, 0.42);
uniform float highlight : hint_range(0.0, 1.5) = 1.0;
uniform float o2_tint : hint_range(0.0, 1.0) = 0.5;
uniform float shadow_strength : hint_range(0.0, 1.0) = 0.35;
// HDR shoulder for palette-quantize night burnthrough (pearling, filter bubbles).
uniform float emissive_boost : hint_range(1.0, 1.6) = 1.0;
uniform float bubble_radius = 0.02;

varying vec3 bubble_world;

void vertex() {
	bubble_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 view_dir = normalize(VIEW);
	float ndv = clamp(dot(n, view_dir), 0.0, 1.0);
	float rim = pow(1.0 - ndv, 2.4);

	vec3 o2_col = mix(bubble_color.rgb, vec3(1.05, 0.92, 0.72), o2_tint * 0.55);
	vec3 core = o2_col * 0.15;
	float lower = smoothstep(0.15, -0.55, n.y);
	vec3 edge = o2_col * mix(1.15, 0.35, lower) + vec3(0.08, 0.1, 0.12) * highlight * (1.0 - lower);
	vec3 col = mix(core, edge, rim);
	vec3 hv = normalize(view_dir + vec3(-0.45, 0.55, 0.15));
	float dot_hl = pow(max(dot(n, hv), 0.0), 28.0);
	col += vec3(1.0) * dot_hl * highlight * 1.15;
	if (o2_tint > 0.45) {
		float beam = clamp(iaq_beam_at(bubble_world).w, 0.0, 1.0);
		col += vec3(1.0) * beam * dot_hl * 0.8;
	}
	if (bubble_radius >= 0.035) {
		float crescent = pow(max(-n.y, 0.0), 2.0) * rim;
		col += vec3(0.9, 0.96, 1.0) * crescent * 0.85;
		col *= 1.0 - shadow_strength * smoothstep(-0.15, -0.65, n.y) * 0.55;
	}

	float alpha = bubble_color.a * (0.05 + rim * 0.72 + dot_hl * 0.2);
	col *= emissive_boost;
	ALBEDO = col;
	ALPHA = clamp(alpha, 0.08, 0.72);
}
