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
	float tooth = fbm4(FRAGCOORD.xy * 0.03);
	vec3 paper = vec3(0.55, 0.54, 0.52);
	vec3 chalk = mix(paper, src, 0.35 + tooth * 0.65);
	COLOR = vec4(mix(src, chalk, strength), 1.0);
}
