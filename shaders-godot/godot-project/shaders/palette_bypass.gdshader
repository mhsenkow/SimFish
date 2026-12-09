shader_type canvas_item;
// True palette-bypass post pass (VISUAL_TRUTH_500 #003): preserves full-colour
// photo grading (tint, health grade, vignette, CVD) with zero palette search.

#include "res://shaders/look_common.gdshaderinc"

uniform vec3 palette_tint = vec3(1.0, 1.0, 1.0);
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.0;
uniform float film_grain_strength : hint_range(0.0, 0.25) = 0.0;
uniform float look_time = 0.0;
// VISUAL_TRUTH #095 — brief overexposure after lights-on (CPU eases over ~2 s).
uniform float lights_on_adapt : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 src = texture(TEXTURE, UV);
	vec3 col = clamp(src.rgb * palette_tint, vec3(0.0), vec3(1.0));
	if (lights_on_adapt > 0.001) {
		col *= 1.0 + 0.14 * lights_on_adapt;
	}
	if (vignette_strength > 0.001) {
		vec2 d = UV - vec2(0.5);
		float vig = clamp(1.0 - dot(d, d) * 2.2 * vignette_strength, 0.0, 1.0);
		col *= vig;
	}
	if (film_grain_strength > 0.001) {
		float n = fract(sin(dot(UV * 1024.0 + vec2(look_time * 7.13, look_time * 3.71), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
		col = clamp(col + vec3(n * film_grain_strength), vec3(0.0), vec3(1.0));
	}
	col = clamp(vec3(dot(col, cvd_row0), dot(col, cvd_row1), dot(col, cvd_row2)), vec3(0.0), vec3(1.0));
	COLOR = vec4(col, src.a);
}
