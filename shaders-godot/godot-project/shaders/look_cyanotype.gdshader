// BEAUTY_2000 cyanotype. A sun print: white plants, pale fish, blue water.
// Worst-case taps: centre, one edge, pigment. Under 12.
shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/look_common.gdshaderinc"
#include "res://shaders/region_classify.gdshaderinc"
#include "res://shaders/look_stamp.gdshaderinc"

uniform vec2 internal_resolution = vec2(512.0, 288.0);
uniform vec3 palette_tint = vec3(1.0);
uniform float health_grade : hint_range(0.0, 1.0) = 1.0;
uniform float seasonal_warmth : hint_range(-0.15, 0.15) = 0.0;
uniform float look_time = 0.0;
uniform float strength : hint_range(0.0, 1.0) = 0.85;
uniform float tone : hint_range(0.0, 2.0) = 0.0;
uniform float day_phase = 0.25;
uniform sampler2D pigment_tex : filter_linear, repeat_disable;
uniform float pigment_gain : hint_range(0.0, 2.0) = 0.7;

void fragment() {
	vec3 src = texture(TEXTURE, UV).rgb * palette_tint;
	float l = luma_of(src);
	float sat = (max(max(src.r, src.g), src.b) - min(min(src.r, src.g), src.b)) / max(max(max(src.r, src.g), src.b), 0.001);
	float water_like;
	float glass_like;
	float plant_like;
	float fauna_like;
	float room_like;
	region_weights(src, l, sat, water_like, glass_like, plant_like, fauna_like, room_like);

	vec3 deep = vec3(0.04, 0.10, 0.28);
	vec3 sheet = vec3(0.86, 0.90, 0.80);
	if (tone > 0.5) {
		deep = vec3(0.28, 0.16, 0.08);
		sheet = vec3(0.92, 0.84, 0.70);
	}
	if (tone > 1.5) {
		deep = vec3(0.06, 0.20, 0.10);
		sheet = vec3(0.82, 0.90, 0.78);
	}
	vec3 blue = mix(deep, sheet, l);

	vec2 px = 1.0 / max(internal_resolution, vec2(1.0));
	float edge = abs(l - luma_of(texture(TEXTURE, UV + vec2(px.x, 0.0)).rgb));
	blue = mix(blue, sheet, smoothstep(0.06, 0.2, edge) * 0.7);

	blue = mix(blue, sheet, clamp(plant_like, 0.0, 1.0));
	float vein = smoothstep(0.42, 0.58, fract(FRAGCOORD.y * 0.12 + sin(FRAGCOORD.x * 0.04)));
	blue = mix(blue, deep * 1.4 + sheet * 0.2, plant_like * vein * 0.4);

	float eye = clamp(fauna_like, 0.0, 1.0) * (1.0 - smoothstep(0.04, 0.2, l));
	blue = mix(blue, sheet, clamp(fauna_like, 0.0, 1.0) * (1.0 - eye));
	blue = mix(blue, deep, eye);

	float tide = luma_of(texture(pigment_tex, UV).rgb);
	blue = mix(blue, sheet, tide * pigment_gain * water_like * 0.65);

	float night = 0.0;
	if (day_phase < 0.18) {
		night = (0.18 - day_phase) / 0.18;
	}
	if (day_phase > 0.78) {
		night = (day_phase - 0.78) / 0.22;
	}
	night = clamp(night, 0.0, 1.0);
	blue = mix(blue, blue * 0.5, night);
	float speck = step(0.93, value_noise(FRAGCOORD.xy * 0.7));
	blue = mix(blue, sheet, speck * night);

	vec3 painted = apply_cvd(mix(src, blue, strength));
	painted = measure_marks(painted, UV, stamp_resolution);
	COLOR = vec4(painted, 1.0);
}
