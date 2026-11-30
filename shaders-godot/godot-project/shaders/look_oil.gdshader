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
	vec2 px = 3.0 / max(internal_resolution, vec2(1.0));
	vec3 src = texture(TEXTURE, UV).rgb * palette_tint;
	vec3 blur = src * 0.28;
	blur += texture(TEXTURE, UV + vec2(px.x, px.y)).rgb * 0.18;
	blur += texture(TEXTURE, UV + vec2(-px.x, px.y)).rgb * 0.18;
	blur += texture(TEXTURE, UV + vec2(px.x, -px.y)).rgb * 0.18;
	blur += texture(TEXTURE, UV + vec2(-px.x, -px.y)).rgb * 0.18;
	float l = luma_of(blur);
	blur = mix(vec3(l), blur, 1.35);
	blur = max(blur, vec3(0.06));
	COLOR = vec4(mix(src, blur, strength), 1.0);
}
