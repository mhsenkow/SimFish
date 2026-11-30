// BEAUTY_2000 look pass. Worst-case taps under 12.
shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/look_common.gdshaderinc"

uniform vec2 internal_resolution = vec2(512.0, 288.0);
uniform vec3 palette_tint = vec3(1.0);
uniform float health_grade : hint_range(0.0, 1.0) = 1.0;
uniform float seasonal_warmth : hint_range(-0.15, 0.15) = 0.0;
uniform float look_time = 0.0;
uniform float strength : hint_range(0.0, 1.0) = 0.85;


void fragment() {
	vec3 src = texture(TEXTURE, UV).rgb * palette_tint;
	float l = luma_of(src);
	float sat = (max(max(src.r, src.g), src.b) - min(min(src.r, src.g), src.b)) / max(max(max(src.r, src.g), src.b), 0.001);
	float steps = floor(clamp(l, 0.0, 1.0) * 5.0) / 4.0;
	vec3 paper = vec3(0.93, 0.90, 0.82);
	vec3 ink = vec3(0.16, 0.13, 0.10) * (1.05 - steps);
	vec3 painted = mix(paper, ink, 0.55);
	float accent = smoothstep(0.5, 0.82, sat) * smoothstep(0.15, 0.7, l);
	painted = mix(painted, vec3(0.55, 0.36, 0.18), accent * 0.35);
	painted = mix(src, painted, strength);
	COLOR = vec4(painted, 1.0);
}
