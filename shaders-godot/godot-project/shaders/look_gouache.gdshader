// BEAUTY_2000 gouache. Opaque paint, no glints, water in flat bands.
// Worst-case taps: centre, two edge samples, flow. Under 12.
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
uniform float gouache_steps : hint_range(3.0, 8.0) = 5.0;
uniform float edge_highlight : hint_range(0.0, 2.0) = 1.0;
uniform float vignette_amt : hint_range(0.0, 1.0) = 0.0;
uniform float soft_edges : hint_range(0.0, 1.0) = 0.0;
uniform float deckle : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D flow_tex : filter_linear, repeat_disable;

vec3 hue_rgb(float h) {
	vec3 p = abs(fract(vec3(h) + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return clamp(p - 1.0, 0.0, 1.0);
}

void fragment() {
	vec3 raw = texture(TEXTURE, UV).rgb * palette_tint;
	vec3 src = max(raw, vec3(0.10));
	float peak = max(max(src.r, src.g), src.b);
	float held = mix(peak, 0.85, smoothstep(0.85, 1.0, peak));
	src *= held / max(peak, 0.001);

	float mx = max(max(src.r, src.g), src.b);
	float mn = min(min(src.r, src.g), src.b);
	float delta = mx - mn;
	float sat = delta / max(mx, 0.001);
	float hue = 0.0;
	if (delta > 0.001 && mx == src.r) {
		hue = (src.g - src.b) / delta;
	}
	if (delta > 0.001 && mx == src.g && mx != src.r) {
		hue = 2.0 + (src.b - src.r) / delta;
	}
	if (delta > 0.001 && mx == src.b && mx != src.r && mx != src.g) {
		hue = 4.0 + (src.r - src.g) / delta;
	}
	hue = fract(hue / 6.0);
	hue = floor(hue * 12.0 + 0.5) / 12.0;
	float l = luma_of(src);
	float steps = max(gouache_steps, 2.0);
	float v = floor(clamp(l, 0.0, 0.999) * steps) / (steps - 1.0);
	vec3 painted = mix(vec3(v), hue_rgb(hue) * v, clamp(sat, 0.0, 1.0));

	float water_like;
	float glass_like;
	float plant_like;
	float fauna_like;
	float room_like;
	region_weights(src, l, sat, water_like, glass_like, plant_like, fauna_like, room_like);
	vec3 flow = texture(flow_tex, UV).rgb;
	float wobble = (flow.r - 0.5) * 0.05 + (value_noise(vec2(UV.x * 7.0, look_time * 0.12)) - 0.5) * 0.012;
	float band_y = clamp(UV.y + wobble, 0.0, 0.999);
	float band = floor(band_y * 4.0) / 3.0;
	vec3 water_col = mix(vec3(0.12, 0.28, 0.40), vec3(0.64, 0.78, 0.72), band);
	painted = mix(painted, water_col, clamp(water_like, 0.0, 1.0));
	float caustic = step(0.78, l) * water_like;
	painted = mix(painted, vec3(0.86, 0.91, 0.84), caustic);

	vec2 px = 1.0 / max(internal_resolution, vec2(1.0));
	float l_ul = luma_of(texture(TEXTURE, UV + vec2(-px.x, -px.y)).rgb);
	float l_lr = luma_of(texture(TEXTURE, UV + vec2(px.x, px.y)).rgb);
	float edge = abs(l_ul - l_lr);
	float edge_k = smoothstep(0.06, 0.2, edge) * (1.0 - soft_edges * 0.75);
	painted += vec3(0.07) * edge_k * step(l_lr, l_ul) * edge_highlight;
	painted -= vec3(0.06) * edge_k * step(l_ul, l_lr) * edge_highlight;

	float vig = length((UV - vec2(0.5, 0.46)) * vec2(1.15, 1.35));
	painted = mix(painted, vec3(0.20, 0.16, 0.12), smoothstep(0.45, 0.92, vig) * vignette_amt);
	float margin = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	painted = mix(painted, vec3(0.93, 0.88, 0.78), smoothstep(0.045, 0.0, margin) * deckle);

	painted = mix(raw, painted, strength);
	COLOR = vec4(apply_cvd(painted), 1.0);
}
