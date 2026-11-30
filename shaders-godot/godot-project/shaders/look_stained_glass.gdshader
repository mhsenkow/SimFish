// BEAUTY_2000 stained glass. Cells follow edges and glow from the centre.
// Worst-case taps: centre, two neighbours, flow, seed. Under 12.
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
uniform float cell_size : hint_range(6.0, 28.0) = 14.0;
uniform float rose_window : hint_range(0.0, 1.0) = 0.0;
uniform float motion_scale : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D flow_tex : filter_linear, repeat_disable;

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

	vec2 px = 1.0 / max(internal_resolution, vec2(1.0));
	float l_r = luma_of(texture(TEXTURE, UV + vec2(px.x, 0.0)).rgb);
	float l_lft = luma_of(texture(TEXTURE, UV - vec2(px.x, 0.0)).rgb);
	float grad = abs(l_r - l_lft);
	float cell = cell_size * mix(1.0, 0.5, clamp(fauna_like, 0.0, 1.0));
	vec2 cell_id = floor(FRAGCOORD.xy / cell);
	vec2 jitter = vec2(l_lft < l_r ? -0.22 : 0.22, 0.0) * smoothstep(0.02, 0.14, grad);
	vec2 flow = texture(flow_tex, UV).rg;
	vec2 drift = flow * look_time * 6.0;
	if (dot(flow, flow) < 0.0004) {
		drift = vec2(look_time * 3.0, look_time * 1.2);
	}
	drift *= water_like * motion_scale;
	vec2 seed = (cell_id + 0.5 + jitter) * cell + drift;
	vec2 seed_uv = clamp(seed / max(internal_resolution, vec2(1.0)), vec2(0.0), vec2(1.0));
	vec3 fill = texture(TEXTURE, seed_uv).rgb * palette_tint;
	float fill_l = luma_of(fill);
	fill = mix(vec3(fill_l), fill, 1.3);

	vec2 local = fract((FRAGCOORD.xy - drift) / cell);
	float border = min(min(local.x, 1.0 - local.x), min(local.y, 1.0 - local.y));
	fill *= mix(0.88, 1.18, smoothstep(0.04, 0.32, border));
	float light_through = smoothstep(0.5, 0.9, l);
	fill *= mix(0.9, 1.28, light_through);

	float lead = 1.0 - smoothstep(0.0, 0.07, border);
	vec3 painted = mix(fill, vec3(0.05, 0.04, 0.06), lead);
	float upper = lead * step(local.y, 0.12);
	painted += vec3(0.28, 0.24, 0.16) * upper * 0.5;

	vec2 centered = UV - vec2(0.5, 0.48);
	float rad = length(centered);
	float ang = atan(centered.y, centered.x);
	float spoke = abs(fract(ang / 6.28318 * 12.0) - 0.5);
	float ring = abs(fract(rad * 10.0) - 0.5);
	float rose_lead = step(0.38, max(spoke, ring));
	vec3 rose = mix(vec3(0.55, 0.12, 0.16), vec3(0.06, 0.05, 0.05), rose_lead);
	painted = mix(painted, rose, smoothstep(0.4, 0.48, rad) * step(0.5, rose_window));

	COLOR = vec4(apply_cvd(mix(src, painted, strength)), 1.0);
}
