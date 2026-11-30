// BEAUTY_2000 lantern. The tank lit from inside, even at noon.
// Worst-case taps: centre, four neighbours, pigment. Under 12.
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
uniform float lantern_frame : hint_range(0.0, 1.0) = 0.0;
uniform float day_phase = 0.25;
uniform float motion_scale : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D pigment_tex : filter_linear, repeat_disable;

void fragment() {
	vec2 px = 2.0 / max(internal_resolution, vec2(1.0));
	vec3 src = texture(TEXTURE, UV).rgb * palette_tint;
	float l = luma_of(src);
	float sat = (max(max(src.r, src.g), src.b) - min(min(src.r, src.g), src.b)) / max(max(max(src.r, src.g), src.b), 0.001);
	float water_like;
	float glass_like;
	float plant_like;
	float fauna_like;
	float room_like;
	region_weights(src, l, sat, water_like, glass_like, plant_like, fauna_like, room_like);

	vec3 blur = src * 0.4;
	vec3 n_r = texture(TEXTURE, UV + vec2(px.x, 0.0)).rgb;
	vec3 n_l = texture(TEXTURE, UV + vec2(-px.x, 0.0)).rgb;
	vec3 n_u = texture(TEXTURE, UV + vec2(0.0, px.y)).rgb;
	vec3 n_d = texture(TEXTURE, UV + vec2(0.0, -px.y)).rgb;
	blur += n_r * 0.15 + n_l * 0.15 + n_u * 0.15 + n_d * 0.15;

	float night = 0.0;
	if (day_phase < 0.18) {
		night = (0.18 - day_phase) / 0.18;
	}
	if (day_phase > 0.78) {
		night = (day_phase - 0.78) / 0.22;
	}
	float crush = mix(0.5, 0.18, clamp(night, 0.0, 1.0));
	crush *= mix(1.0, 0.45, clamp(room_like, 0.0, 1.0));
	vec3 painted = src * crush;

	float glow = smoothstep(0.35, 0.9, l);
	float breathe = 1.0 + sin(look_time * 1.047) * 0.05 * motion_scale;
	glow *= breathe;
	float fixture = 1.0 - smoothstep(0.0, 0.42, UV.y);
	vec3 glow_col = mix(vec3(0.62, 0.78, 1.0), vec3(1.0, 0.78, 0.48), fixture);
	painted += blur * glow_col * (0.35 + glow);

	float alive = clamp(max(fauna_like, plant_like), 0.0, 1.0);
	vec3 own = src / max(luma_of(src), 0.08);
	painted += own * blur * alive * 0.28;

	float trail = smoothstep(0.05, 0.45, luma_of(texture(pigment_tex, UV).rgb));
	painted += glow_col * trail * 0.55;

	float mote = smoothstep(0.72, 0.92, l);
	painted += vec3(1.0, 0.94, 0.7) * mote * breathe * 0.35;

	float lace = water_like * smoothstep(0.06, 0.18, abs(l - luma_of(n_r)));
	painted += vec3(0.75, 0.92, 1.0) * lace * 0.7;

	float margin = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	float frame = smoothstep(0.04, 0.015, margin) * lantern_frame;
	float paper = value_noise(FRAGCOORD.xy * 0.08);
	painted = mix(painted, vec3(0.14, 0.08, 0.04) * (0.65 + paper * 0.35), frame);

	COLOR = vec4(apply_cvd(mix(src, painted, strength)), 1.0);
}
