// BEAUTY_2000 ink look. Sumi wash, one vermilion, most of the sheet empty.
// Worst-case taps: centre, four neighbours, two stroke samples, pigment. Under 12.
shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/look_common.gdshaderinc"
#include "res://shaders/region_classify.gdshaderinc"

uniform vec2 internal_resolution = vec2(512.0, 288.0);
uniform vec3 palette_tint = vec3(1.0);
uniform float health_grade : hint_range(0.0, 1.0) = 1.0;
uniform float seasonal_warmth : hint_range(-0.15, 0.15) = 0.0;
uniform float look_time = 0.0;
uniform float strength : hint_range(0.0, 1.0) = 0.85;
uniform vec3 ink_accent = vec3(0.72, 0.16, 0.13);
uniform sampler2D pigment_tex : filter_linear, repeat_disable;
uniform float pigment_gain : hint_range(0.0, 2.0) = 0.45;
uniform float ink_night_invert : hint_range(0.0, 1.0) = 1.0;
uniform float day_phase = 0.25;

void fragment() {
	vec3 src = texture(TEXTURE, UV).rgb * palette_tint;
	float l = luma_of(src);
	float maxc = max(max(src.r, src.g), src.b);
	float minc = min(min(src.r, src.g), src.b);
	float sat = (maxc - minc) / max(maxc, 0.001);
	float water_like;
	float glass_like;
	float plant_like;
	float fauna_like;
	float room_like;
	region_weights(src, l, sat, water_like, glass_like, plant_like, fauna_like, room_like);

	vec2 px = 1.0 / max(internal_resolution, vec2(1.0));
	float l_r = luma_of(texture(TEXTURE, UV + vec2(px.x, 0.0)).rgb);
	float l_lft = luma_of(texture(TEXTURE, UV - vec2(px.x, 0.0)).rgb);
	float l_u = luma_of(texture(TEXTURE, UV + vec2(0.0, px.y)).rgb);
	float l_d = luma_of(texture(TEXTURE, UV - vec2(0.0, px.y)).rgb);
	float gx = l_r - l_lft;
	float gy = l_u - l_d;
	float edge = clamp(length(vec2(gx, gy)) * 3.5, 0.0, 1.0);
	vec2 dir = vec2(gx, gy);
	float dir_len = max(length(dir), 0.001);
	dir /= dir_len;
	float e2 = abs(luma_of(texture(TEXTURE, UV + dir * px * 2.0).rgb) - l);
	float e3 = abs(luma_of(texture(TEXTURE, UV + dir * px * 3.0).rgb) - l);
	float reach = max(edge, max(e2, e3) * 4.0);
	float width = mix(1.0, 4.0, clamp(reach, 0.0, 1.0));
	float dry = smoothstep(0.25, 0.72, value_noise(UV * internal_resolution * 0.4));
	float stroke = smoothstep(0.18 / width, 0.02, reach) * dry;

	float steps = floor(clamp(l, 0.0, 1.0) * 5.0) / 4.0;
	vec3 paper = vec3(0.96, 0.93, 0.86);
	vec3 ink = vec3(0.10, 0.08, 0.07) * (1.15 - steps * 0.35);
	vec3 painted = mix(ink, paper, clamp(steps, 0.0, 1.0) * 0.92);

	float empty_water = smoothstep(0.5, 0.8, water_like) * (1.0 - smoothstep(0.05, 0.2, edge));
	painted = mix(painted, paper, empty_water);

	float plant_steps = step(0.42, l);
	vec3 leaf = mix(ink * 1.25, paper, plant_steps);
	leaf = mix(leaf, ink, smoothstep(0.4, 0.08, l));
	painted = mix(painted, leaf, clamp(plant_like, 0.0, 1.0));

	float pigment_l = luma_of(texture(pigment_tex, UV).rgb);
	painted = mix(painted, vec3(0.55, 0.52, 0.48), pigment_l * pigment_gain * water_like);

	painted = mix(painted, vec3(0.08, 0.06, 0.05), stroke * 0.9);

	float far_mist = room_like * (1.0 - smoothstep(0.22, 0.62, l));
	painted = mix(painted, paper, far_mist * 0.8);

	float accent = smoothstep(0.6, 0.82, sat) * smoothstep(0.45, 0.8, fauna_like);
	painted = mix(painted, ink_accent, accent);

	float night = 0.0;
	if (day_phase < 0.18) {
		night = (0.18 - day_phase) / 0.18;
	}
	if (day_phase > 0.78) {
		night = (day_phase - 0.78) / 0.22;
	}
	night = clamp(night, 0.0, 1.0) * ink_night_invert;
	vec3 night_paper = vec3(0.07, 0.09, 0.20);
	vec3 night_ink = vec3(0.88, 0.90, 0.94);
	float ink_amt = 1.0 - luma_of(painted);
	painted = mix(painted, mix(night_paper, night_ink, ink_amt), night);

	painted = mix(src, painted, strength);
	COLOR = vec4(apply_cvd(painted), 1.0);
}
