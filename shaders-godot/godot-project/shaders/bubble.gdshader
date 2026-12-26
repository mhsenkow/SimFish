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
	// VISUAL_TRUTH #334 — jelly wobble scales with radius; pinhead bubbles stay round.
	// Squash around the centre instead of displacing sparse sphere vertices
	// along their tangents, which could fold the mesh by several radii.
	float wobble_amp = smoothstep(0.01, 0.045, bubble_radius) * 0.09;
	float ph = TIME * 2.35 + dot(MODEL_MATRIX[3].xyz, vec3(1.9, 2.7, 1.1));
	float width = 1.0 + sin(ph) * wobble_amp;
	vec3 stretch = vec3(width, 1.0 / (width * width), width);
	VERTEX *= stretch;
	NORMAL = normalize(NORMAL / stretch);
	bubble_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 view_dir = normalize(VIEW);
	float ndv = clamp(dot(n, view_dir), 0.0, 1.0);

	// VISUAL_TRUTH #037 — translucent lens, dark rim and a fixture glint.
	vec3 o2_col = mix(bubble_color.rgb, vec3(1.05, 0.92, 0.72), o2_tint * 0.55);
	float lens_core = pow(ndv, 1.65);
	float rim_dark = pow(1.0 - ndv, 2.85);
	vec3 col = o2_col * (0.22 + lens_core * 0.92);
	col *= 1.0 - rim_dark * 0.52;

	vec4 beam = iaq_beam_at(bubble_world);
	// The beam points toward the lamp in world space. Match NORMAL and VIEW.
	vec3 key_dir = (VIEW_MATRIX * vec4(beam.xyz, 0.0)).xyz;
	vec3 half_ray = view_dir + key_dir;
	vec3 catch_h = half_ray * inversesqrt(max(dot(half_ray, half_ray), 0.0001));
	float key = clamp(beam.w * iaq_beam_cone.w, 0.0, 1.0);
	float catch = pow(clamp(dot(n, catch_h), 0.0, 1.0), 32.0);
	catch *= highlight * mix(0.22, 1.0, key);
	col += vec3(0.98, 1.0, 1.0) * catch * 1.15;

	if (bubble_radius >= 0.035) {
		col *= 1.0 - shadow_strength * smoothstep(0.15, 0.65, -dot(n, key_dir)) * 0.45;
	}

	float alpha = bubble_color.a * (0.09 + lens_core * 0.23 + rim_dark * 0.32 + catch * 0.55);
	col *= emissive_boost;
	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 0.72);
}
