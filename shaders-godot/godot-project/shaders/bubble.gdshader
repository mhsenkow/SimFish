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
	vec3 p = VERTEX;
	vec3 n = normalize(p);
	// VISUAL_TRUTH #334 — jelly wobble scales with radius; pinhead bubbles stay round.
	float wobble_amp = smoothstep(0.01, 0.045, bubble_radius) * bubble_radius * 2.8;
	float ph = TIME * 2.35 + dot(MODEL_MATRIX[3].xyz, vec3(1.9, 2.7, 1.1));
	vec3 tang = normalize(cross(n, vec3(0.0, 1.0, 0.12)));
	vec3 bitan = cross(n, tang);
	p += tang * sin(ph * 1.17 + dot(p, vec3(9.0, 7.0, 11.0))) * wobble_amp;
	p += bitan * cos(ph * 0.93 + dot(p, vec3(8.0, 10.0, 6.0))) * wobble_amp * 0.82;
	p += n * sin(ph * 0.71) * wobble_amp * 0.35;
	VERTEX = p;
	bubble_world = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 view_dir = normalize(VIEW);
	float ndv = clamp(dot(n, view_dir), 0.0, 1.0);

	// VISUAL_TRUTH #037 — sphere normals fake a water lens: bright center,
	// dark refractive rim, one crisp catchlight opposite the fixture key.
	vec3 o2_col = mix(bubble_color.rgb, vec3(1.05, 0.92, 0.72), o2_tint * 0.55);
	float lens_core = pow(ndv, 1.65);
	float rim_dark = pow(1.0 - ndv, 2.85);
	vec3 col = o2_col * (0.22 + lens_core * 0.92);
	col *= 1.0 - rim_dark * 0.52;

	vec4 beam = iaq_beam_at(bubble_world);
	vec3 to_key = beam.xyz;
	if (dot(to_key, to_key) < 1e-4) {
		to_key = vec3(0.12, 0.92, 0.18);
	}
	vec3 key_dir = normalize(-to_key);
	vec3 catch_h = normalize(view_dir + key_dir);
	float catch = pow(max(dot(n, catch_h), 0.0), 72.0);
	col += vec3(0.98, 1.0, 1.0) * catch * highlight * 1.25;
	col += vec3(0.9, 0.96, 1.0) * catch * clamp(beam.w, 0.0, 1.0) * 0.55;

	if (bubble_radius >= 0.035) {
		col *= 1.0 - shadow_strength * smoothstep(-0.15, -0.65, n.y) * 0.45;
	}

	float alpha = bubble_color.a * (0.06 + lens_core * 0.42 + rim_dark * 0.18 + catch * 0.28);
	col *= emissive_boost;
	ALBEDO = col;
	ALPHA = clamp(alpha, 0.08, 0.72);
}
