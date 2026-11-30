// BEAUTY_2000 pastel. Chalk on toned paper, hatched, with a little dust.
// Worst-case taps: centre, two highlight samples, one dust sample, flow. Under 12.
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
uniform float paper_kind : hint_range(0.0, 3.0) = 2.0;
uniform float dust : hint_range(0.0, 1.0) = 0.6;
uniform float edge_sharp : hint_range(0.0, 1.0) = 0.0;
uniform float day_phase = 0.25;
uniform float motion_scale : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D flow_tex : filter_linear, repeat_disable;

void fragment() {
	vec2 px = 1.0 / max(internal_resolution, vec2(1.0));
	vec3 src = texture(TEXTURE, UV).rgb * palette_tint;
	float l = luma_of(src);
	float sat = (max(max(src.r, src.g), src.b) - min(min(src.r, src.g), src.b)) / max(max(max(src.r, src.g), src.b), 0.001);
	float water_like;
	float glass_like;
	float plant_like;
	float fauna_like;
	float room_like;
	region_weights(src, l, sat, water_like, glass_like, plant_like, fauna_like, room_like);

	vec3 paper = vec3(0.55, 0.54, 0.52);
	if (paper_kind > 0.5) {
		paper = vec3(0.78, 0.70, 0.55);
	}
	if (paper_kind > 1.5) {
		paper = vec3(0.45, 0.52, 0.60);
	}
	if (paper_kind > 2.5) {
		paper = vec3(0.10, 0.10, 0.11);
	}
	float night = 0.0;
	if (day_phase < 0.18) {
		night = (0.18 - day_phase) / 0.18;
	}
	if (day_phase > 0.78) {
		night = (day_phase - 0.78) / 0.22;
	}
	paper = mix(paper, vec3(0.08, 0.08, 0.09), clamp(night, 0.0, 1.0));

	vec2 dir = vec2(0.707, 0.707);
	vec2 flow = texture(flow_tex, UV).rg * 2.0 - 1.0;
	if (water_like > 0.45 && dot(flow, flow) > 0.01) {
		dir = normalize(flow);
	}
	if (plant_like > 0.45) {
		dir = vec2(0.0, 1.0);
	}
	float bed = (1.0 - smoothstep(0.12, 0.4, sat)) * (1.0 - water_like) * (1.0 - plant_like);
	if (bed > 0.45) {
		dir = vec2(1.0, 0.0);
	}
	float boil = floor(look_time * 4.0);
	if (motion_scale < 0.5) {
		boil = 0.0;
	}
	float along = dot(FRAGCOORD.xy, dir);
	float hatch = value_noise(vec2(along * 0.18, boil));
	float tooth = fbm4(FRAGCOORD.xy * 0.03);
	float diff = length(src - paper);
	float cover_lo = mix(0.05, 0.1, edge_sharp);
	float cover_hi = mix(0.2, 0.11, edge_sharp);
	float cover = smoothstep(cover_lo, cover_hi, diff) * mix(0.25, 1.0, hatch) * mix(0.35, 1.0, tooth);
	vec3 chalk = mix(paper, src, cover);

	vec3 hi_a = texture(TEXTURE, UV + px * 3.0).rgb;
	vec3 hi_b = texture(TEXTURE, UV - px * 3.0).rgb;
	vec3 smudge = (src + hi_a + hi_b) / 3.0;
	chalk = mix(chalk, smudge, smoothstep(0.7, 0.9, l));

	float dark = 1.0 - smoothstep(0.0, 0.1, l);
	float breakup = value_noise(FRAGCOORD.xy * 0.22 + boil);
	chalk = mix(chalk, vec3(0.07, 0.06, 0.05), dark * mix(0.25, 1.0, breakup));

	vec3 far = texture(TEXTURE, UV + px * 5.0).rgb;
	float far_mx = max(max(far.r, far.g), far.b);
	float far_mn = min(min(far.r, far.g), far.b);
	float far_sat = (far_mx - far_mn) / max(far_mx, 0.001);
	chalk = mix(chalk, mix(paper, far, 0.45), far_sat * dust * (1.0 - cover) * 0.55);

	COLOR = vec4(apply_cvd(mix(src, chalk, strength)), 1.0);
}
