// BEAUTY_2000 oil. Thick strokes, warm darks, a hard light on the brightest paint.
// Worst-case taps: centre, four stroke samples, flow. Under 12.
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
uniform float stroke_scale : hint_range(0.3, 1.6) = 1.0;
uniform float chroma : hint_range(0.6, 1.6) = 1.0;
uniform float broken : hint_range(0.0, 1.0) = 0.0;
uniform float photo_marks : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D flow_tex : filter_linear, repeat_disable;

void fragment() {
	vec3 src = texture(TEXTURE, UV).rgb * palette_tint;
	float l0 = luma_of(src);
	float sat = (max(max(src.r, src.g), src.b) - min(min(src.r, src.g), src.b)) / max(max(max(src.r, src.g), src.b), 0.001);
	float water_like;
	float glass_like;
	float plant_like;
	float fauna_like;
	float room_like;
	region_weights(src, l0, sat, water_like, glass_like, plant_like, fauna_like, room_like);

	float span = 3.0 * stroke_scale;
	span *= mix(1.0, 1.8, clamp(max(water_like, room_like), 0.0, 1.0));
	span *= mix(1.0, 0.45, clamp(fauna_like, 0.0, 1.0));
	vec2 flow = texture(flow_tex, UV).rg * 2.0 - 1.0;
	vec2 dir = vec2(0.707, 0.707);
	if (water_like > 0.4 && dot(flow, flow) > 0.01) {
		dir = normalize(flow);
	}
	vec2 side = vec2(-dir.y, dir.x);
	vec2 px = span / max(internal_resolution, vec2(1.0));
	vec3 blur = src * 0.28;
	blur += texture(TEXTURE, UV + dir * px).rgb * 0.18;
	blur += texture(TEXTURE, UV - dir * px).rgb * 0.18;
	blur += texture(TEXTURE, UV + side * px).rgb * 0.18;
	blur += texture(TEXTURE, UV - side * px).rgb * 0.18;

	float l = luma_of(blur);
	blur = mix(vec3(l), blur, chroma);
	float flip = step(0.5, fract(FRAGCOORD.x / max(span, 1.0)));
	float ang = 0.175 * mix(-1.0, 1.0, flip) * broken;
	float cs = cos(ang);
	float sn = sin(ang);
	float y = dot(blur, vec3(0.299, 0.587, 0.114));
	vec2 iq = vec2(dot(blur, vec3(0.596, -0.274, -0.322)), dot(blur, vec3(0.211, -0.523, 0.312)));
	float i2 = iq.x * cs - iq.y * sn;
	float q2 = iq.x * sn + iq.y * cs;
	blur = vec3(y + 0.956 * i2 + 0.621 * q2, y - 0.272 * i2 - 0.647 * q2, y - 1.106 * i2 + 1.703 * q2);

	vec3 glaze = mix(vec3(0.28, 0.14, 0.06), blur, 0.62);
	blur = mix(glaze, blur, smoothstep(0.0, 0.32, l));
	float thin = (1.0 - smoothstep(0.04, 0.32, l)) * (1.0 - smoothstep(0.04, 0.28, sat));
	float weave = step(0.5, fract(FRAGCOORD.x * 0.22)) * step(0.5, fract(FRAGCOORD.y * 0.22));
	blur = mix(blur, blur * 0.78, thin * weave);
	blur = mix(blur, vec3(0.96, 0.93, 0.86), step(0.92, l));
	float gloss = smoothstep(0.32, 0.48, UV.y) * (1.0 - smoothstep(0.55, 0.72, UV.y));
	blur += vec3(0.04) * gloss * photo_marks;

	COLOR = vec4(apply_cvd(mix(src, blur, strength)), 1.0);
}
