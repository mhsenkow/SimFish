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
	vec2 px = 2.0 / max(internal_resolution, vec2(1.0));
	vec3 src = texture(TEXTURE, UV).rgb * palette_tint;
	vec3 blur = src * 0.4;
	blur += texture(TEXTURE, UV + vec2(px.x, 0.0)).rgb * 0.15;
	blur += texture(TEXTURE, UV + vec2(-px.x, 0.0)).rgb * 0.15;
	blur += texture(TEXTURE, UV + vec2(0.0, px.y)).rgb * 0.15;
	blur += texture(TEXTURE, UV + vec2(0.0, -px.y)).rgb * 0.15;
	float glow = smoothstep(0.35, 0.9, luma_of(src));
	vec3 painted = src * 0.18 + blur * (0.35 + glow);
	COLOR = vec4(mix(src, painted, strength), 1.0);
}
