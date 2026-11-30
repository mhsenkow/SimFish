// BEAUTY_2000 storybook. Flat colour, a coloured shadow, and a clean line.
// Worst-case taps: centre, two edge samples, flow, star cell, wide glow. Under 12.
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
uniform float line_boil : hint_range(0.0, 1.0) = 0.0;
uniform float motion_scale : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D flow_tex : filter_linear, repeat_disable;

void fragment() {
	vec2 px = 1.0 / max(internal_resolution, vec2(1.0));
	float wob = 0.0;
	if (line_boil > 0.5 && motion_scale > 0.5) {
		wob = fract(floor(look_time * 8.0) * 0.37) - 0.5;
	}
	vec3 src = texture(TEXTURE, UV).rgb * palette_tint;
	float l = luma_of(src);
	float sat = (max(max(src.r, src.g), src.b) - min(min(src.r, src.g), src.b)) / max(max(max(src.r, src.g), src.b), 0.001);
	float water_like;
	float glass_like;
	float plant_like;
	float fauna_like;
	float room_like;
	region_weights(src, l, sat, water_like, glass_like, plant_like, fauna_like, room_like);

	float ang = -0.349;
	float cs = cos(ang);
	float sn = sin(ang);
	float y = dot(src, vec3(0.299, 0.587, 0.114));
	vec2 iq = vec2(
		dot(src, vec3(0.596, -0.274, -0.322)),
		dot(src, vec3(0.211, -0.523, 0.312)));
	float i2 = iq.x * cs - iq.y * sn;
	float q2 = iq.x * sn + iq.y * cs;
	vec3 shadow = vec3(
		y + 0.956 * i2 + 0.621 * q2,
		y - 0.272 * i2 - 0.647 * q2,
		y - 1.106 * i2 + 1.703 * q2) * 0.75;
	vec3 cel = mix(shadow, src, step(0.42, l));

	vec2 flow = texture(flow_tex, UV).rg;
	float gy = clamp(UV.y, 0.0, 1.0);
	vec3 water = mix(vec3(0.18, 0.42, 0.58), vec3(0.74, 0.88, 0.86), gy);
	vec2 blob_uv = UV * vec2(3.0, 2.0) + flow * look_time * 0.12;
	float blob = smoothstep(0.62, 0.86, value_noise(blob_uv));
	water = mix(water, vec3(0.88, 0.94, 0.90), blob);
	cel = mix(cel, water, clamp(water_like, 0.0, 1.0));

	float steps = floor(clamp(l, 0.0, 0.999) * 5.0) / 4.0;
	vec3 gouache = max(mix(vec3(steps), src, 0.75), vec3(0.12));
	cel = mix(cel, gouache, clamp(room_like, 0.0, 1.0) * (1.0 - water_like));

	float n = luma_of(texture(TEXTURE, UV + vec2(px.x * (1.0 + wob), 0.0)).rgb);
	float v = luma_of(texture(TEXTURE, UV + vec2(0.0, px.y)).rgb);
	float edge = abs(l - n) + abs(l - v);
	float line = smoothstep(0.04, 0.16, edge);
	if (water_like > 0.5) {
		line = 0.0;
	}
	vec3 line_col = vec3(0.28, 0.16, 0.08);
	if (fauna_like > 0.45) {
		line_col = cel * 0.35;
	}
	cel = mix(cel, line_col, line);

	vec2 cell_c = (floor(FRAGCOORD.xy / 10.0) + 0.5) * 10.0;
	float cell_l = luma_of(texture(TEXTURE, clamp(cell_c / internal_resolution, vec2(0.0), vec2(1.0))).rgb);
	vec2 local = fract(FRAGCOORD.xy / 10.0) - 0.5;
	float cross = 1.0 - smoothstep(0.03, 0.14, min(abs(local.x), abs(local.y)));
	float diamond = 1.0 - smoothstep(0.08, 0.42, abs(local.x) + abs(local.y));
	float star = max(cross * 0.85, diamond * 0.45) * step(0.86, cell_l);
	cel = mix(cel, vec3(0.98, 0.97, 0.92), star);

	float wide = luma_of(texture(TEXTURE, UV + px * 8.0).rgb);
	cel += vec3(0.045) * smoothstep(0.55, 0.88, wide) * (1.0 - line);

	COLOR = vec4(apply_cvd(mix(src, cel, strength)), 1.0);
}
