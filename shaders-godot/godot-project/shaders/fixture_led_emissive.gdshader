// Fixture emissive panel — flat hot albedo at normal distance; discrete LED
// lattice when the macro lens is close (VISUAL_TRUTH #071).

shader_type spatial;
render_mode unshaded, cull_back;

#include "res://shaders/look_globals.gdshaderinc"
#include "res://shaders/palette_tint.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0, 0.94, 0.82, 1.0);
uniform float palette_value : hint_range(0.7, 1.3) = 1.18;
uniform float light_exempt : hint_range(0.0, 1.0) = 1.0;
uniform vec2 led_grid = vec2(20.0, 6.0);
uniform float macro_led_near = 2.4;
uniform float macro_led_far = 6.0;

varying vec3 v_world_pos;

float led_dot_mask(vec2 uv, vec2 grid) {
	vec2 cell = fract(uv * grid) - 0.5;
	float d = max(abs(cell.x), abs(cell.y));
	return 1.0 - smoothstep(0.12, 0.36, d);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base = albedo.rgb;
	vec3 col = apply_category_palette_tint(base, iaq_palette_hardscape, 0.0, 1.0, 0.0, palette_value);
	float view_d = length(CAMERA_POSITION_WORLD - v_world_pos);
	float macro_k = 1.0 - smoothstep(macro_led_near, macro_led_far, view_d);
	if (macro_k > 0.001) {
		float dots = led_dot_mask(UV, led_grid);
		vec3 dim = col * 0.20;
		vec3 dotted = mix(dim, col, dots);
		col = mix(col, dotted, macro_k);
	}
	ALBEDO = col;
}