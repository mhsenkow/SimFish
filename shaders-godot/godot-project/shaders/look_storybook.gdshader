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
	float l = luma_of(src);
	float n = luma_of(texture(TEXTURE, UV + vec2(px.x, 0.0)).rgb);
	vec3 shadow = src * vec3(0.62, 0.58, 0.78);
	vec3 cel = mix(shadow, src, step(0.42, l));
	float line = smoothstep(0.02, 0.14, abs(l - n));
	cel = mix(cel, cel * 0.25, line);
	COLOR = vec4(mix(src, cel, strength), 1.0);
}
