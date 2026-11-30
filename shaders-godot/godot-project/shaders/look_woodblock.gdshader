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
	vec2 px = 1.0 / max(internal_resolution, vec2(1.0));
	vec3 src = texture(TEXTURE, UV).rgb * palette_tint;
	vec3 shifted = texture(TEXTURE, UV + px).rgb * palette_tint;
	float l = luma_of(src);
	float q = floor(l * 6.0) / 5.0;
	vec3 plate = vec3(shifted.r, src.g, src.b) * vec3(0.85, 1.0, 1.15);
	plate = mix(vec3(q * 0.15, q * 0.25, q * 0.55), plate, 0.65);
	float edge = abs(luma_of(src) - luma_of(shifted));
	plate = mix(plate, vec3(0.08, 0.1, 0.22), smoothstep(0.08, 0.25, edge));
	COLOR = vec4(mix(src, plate, strength), 1.0);
}
