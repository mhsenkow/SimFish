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
	vec2 f = fract(FRAGCOORD.xy / 14.0);
	float lead = 1.0 - smoothstep(0.0, 0.08, min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)));
	vec3 fill = texture(TEXTURE, UV).rgb;
	fill = mix(vec3(luma_of(fill)), fill, 1.35);
	vec3 painted = mix(fill, vec3(0.05, 0.04, 0.06), lead);
	COLOR = vec4(mix(src, painted, strength), 1.0);
}
