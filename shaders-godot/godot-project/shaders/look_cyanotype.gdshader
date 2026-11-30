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
	vec3 blue = mix(vec3(0.04, 0.1, 0.28), vec3(0.86, 0.9, 0.8), l);
	float edge = abs(l - luma_of(texture(TEXTURE, UV + vec2(1.0 / max(internal_resolution.x, 1.0), 0.0)).rgb));
	blue = mix(blue, vec3(0.93, 0.95, 0.9), smoothstep(0.06, 0.2, edge) * 0.7);
	COLOR = vec4(mix(src, blue, strength), 1.0);
}
