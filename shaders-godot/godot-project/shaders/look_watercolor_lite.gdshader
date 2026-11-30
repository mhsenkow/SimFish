// Watercolor lite (BEAUTY_2000 #0108). Five taps, paper tint, no bleed.
// Worst-case taps: 5.

shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/look_common.gdshaderinc"
#include "res://shaders/health_grade.gdshaderinc"

uniform vec2 internal_resolution = vec2(512.0, 288.0);
uniform vec3 palette_tint = vec3(1.0);
uniform float health_grade : hint_range(0.0, 1.0) = 1.0;
uniform float seasonal_warmth : hint_range(-0.15, 0.15) = 0.0;
uniform float look_time = 0.0;
uniform float tint_water_keep : hint_range(0.0, 1.0) = 0.6;
uniform vec3 paper_tint = vec3(0.965, 0.945, 0.905);
uniform float pigment_load : hint_range(0.6, 1.4) = 1.0;
uniform float wash_radius : hint_range(1.0, 4.0) = 2.0;
uniform float wet_edge : hint_range(0.0, 1.5) = 0.0;
uniform float granulation : hint_range(0.0, 0.6) = 0.0;
uniform float reserve_white : hint_range(0.7, 0.98) = 0.86;
uniform float paper_strength : hint_range(0.0, 0.2) = 0.06;

void fragment() {
	vec2 px = 1.0 / max(internal_resolution, vec2(1.0)) * max(wash_radius, 1.0);
	vec3 src = texture(TEXTURE, UV).rgb * 0.4;
	src += texture(TEXTURE, UV + vec2(px.x, 0.0)).rgb * 0.15;
	src += texture(TEXTURE, UV + vec2(-px.x, 0.0)).rgb * 0.15;
	src += texture(TEXTURE, UV + vec2(0.0, px.y)).rgb * 0.15;
	src += texture(TEXTURE, UV + vec2(0.0, -px.y)).rgb * 0.15;
	float tw_cool = clamp(((src.g + src.b) * 0.5 - src.r) / 0.08, 0.0, 1.0);
	vec3 tint_eff = mix(palette_tint, vec3(luma_of(palette_tint)), tw_cool * tint_water_keep);
	src *= tint_eff;
	src = apply_health_grade(src, health_grade);
	vec3 density = -log(max(src, vec3(0.02)));
	vec3 paper = paper_tint;
	vec3 col = paper * exp(-density * pigment_load);
	float lift = smoothstep(reserve_white - 0.05, reserve_white + 0.02, luma_of(src));
	col = mix(col, paper, lift);
	COLOR = vec4(apply_cvd(max(col, vec3(0.0))), 1.0);
}
