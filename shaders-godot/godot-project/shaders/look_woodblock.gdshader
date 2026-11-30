// BEAUTY_2000 woodblock. Eight inks, a bokashi in the water, a key line.
// Worst-case taps: plate, misregistered plate, flow. Under 12.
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
uniform float paper_age : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D flow_tex : filter_linear, repeat_disable;

void fragment() {
	vec2 px = 1.0 / max(internal_resolution, vec2(1.0));
	vec3 src = texture(TEXTURE, UV).rgb * palette_tint;
	vec3 shifted = texture(TEXTURE, UV + px).rgb * palette_tint;
	float l = luma_of(src);
	float sat = (max(max(src.r, src.g), src.b) - min(min(src.r, src.g), src.b)) / max(max(max(src.r, src.g), src.b), 0.001);
	float water_like;
	float glass_like;
	float plant_like;
	float fauna_like;
	float room_like;
	region_weights(src, l, sat, water_like, glass_like, plant_like, fauna_like, room_like);

	float q = floor(clamp(l, 0.0, 0.999) * 6.0) / 5.0;
	vec3 plate = vec3(shifted.r, src.g, src.b) * vec3(0.85, 1.0, 1.15);
	plate = mix(vec3(q * 0.15, q * 0.25, q * 0.55), plate, 0.65);

	vec3 ink_indigo = vec3(0.08, 0.10, 0.28);
	vec3 ink_prussian = vec3(0.05, 0.16, 0.38);
	vec3 ink_vermilion = vec3(0.72, 0.16, 0.12);
	vec3 ink_ochre = vec3(0.72, 0.48, 0.18);
	vec3 ink_sap = vec3(0.22, 0.42, 0.18);
	vec3 ink_grey = vec3(0.45, 0.44, 0.42);
	vec3 ink_pink = vec3(0.78, 0.45, 0.48);
	vec3 ink_black = vec3(0.08, 0.07, 0.06);
	vec3 nearest = ink_indigo;
	float best = dot(plate - ink_indigo, plate - ink_indigo);
	float d_prussian = dot(plate - ink_prussian, plate - ink_prussian);
	if (d_prussian < best) { best = d_prussian; nearest = ink_prussian; }
	float d_vermilion = dot(plate - ink_vermilion, plate - ink_vermilion);
	if (d_vermilion < best) { best = d_vermilion; nearest = ink_vermilion; }
	float d_ochre = dot(plate - ink_ochre, plate - ink_ochre);
	if (d_ochre < best) { best = d_ochre; nearest = ink_ochre; }
	float d_sap = dot(plate - ink_sap, plate - ink_sap);
	if (d_sap < best) { best = d_sap; nearest = ink_sap; }
	float d_grey = dot(plate - ink_grey, plate - ink_grey);
	if (d_grey < best) { best = d_grey; nearest = ink_grey; }
	float d_pink = dot(plate - ink_pink, plate - ink_pink);
	if (d_pink < best) { best = d_pink; nearest = ink_pink; }
	float d_black = dot(plate - ink_black, plate - ink_black);
	if (d_black < best) { best = d_black; nearest = ink_black; }
	plate = nearest;

	float depth = clamp(UV.y * 2.2, 0.0, 1.0);
	vec3 bokashi = mix(ink_prussian, vec3(0.78, 0.86, 0.88), depth);
	float in_water = water_like * (1.0 - smoothstep(0.42, 0.62, UV.y));
	plate = mix(plate, bokashi, in_water);

	vec2 flow = texture(flow_tex, UV).rg * 2.0 - 1.0;
	if (dot(flow, flow) < 0.01) {
		flow = vec2(1.0, 0.18);
	}
	flow = normalize(flow);
	float along = dot(FRAGCOORD.xy, flow);
	float across = dot(FRAGCOORD.xy, vec2(-flow.y, flow.x)) + sin(along * 0.04) * 2.5;
	float line = 1.0 - smoothstep(0.0, 0.45, abs(fract(across / 10.0) - 0.5) * 2.0);
	plate = mix(plate, plate * 0.7, line * water_like * 0.6);

	float surface = water_like * smoothstep(0.12, 0.28, UV.y) * (1.0 - smoothstep(0.36, 0.5, UV.y));
	float slope = abs(l - luma_of(shifted));
	float hook = step(0.55, fract(FRAGCOORD.x * 0.07 + sin(FRAGCOORD.y * 0.15)));
	plate = mix(plate, vec3(0.95, 0.96, 0.93), step(0.1, slope) * surface * hook);

	float col_f = fract(FRAGCOORD.x / 6.0);
	float row_f = fract(FRAGCOORD.y / 6.0);
	float arc = length(vec2(col_f - 0.5, row_f - 0.15));
	float scallop = 1.0 - smoothstep(0.28, 0.42, arc);
	plate = mix(plate, plate * vec3(0.9, 0.88, 0.86), scallop * fauna_like * 0.4);

	float edge = abs(l - luma_of(shifted));
	plate = mix(plate, ink_indigo, smoothstep(0.08, 0.25, edge));

	float fox = smoothstep(0.84, 0.94, value_noise(UV * vec2(40.0, 28.0)));
	plate = mix(plate, vec3(0.55, 0.36, 0.16), fox * paper_age * 0.4);
	float rim = smoothstep(0.12, 0.0, min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y)));
	plate = mix(plate, plate * vec3(1.08, 0.98, 0.82), rim * paper_age);

	COLOR = vec4(apply_cvd(mix(src, plate, strength)), 1.0);
}
