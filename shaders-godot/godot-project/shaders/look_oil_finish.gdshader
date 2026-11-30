// Oil impasto, at window resolution (BEAUTY_2000 #0482).
shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/look_common.gdshaderinc"
#include "res://shaders/display_sharp.gdshaderinc"

uniform vec2 display_resolution = vec2(1280.0, 720.0);

void fragment() {
	vec3 col = texture(TEXTURE, sharp_uv(UV)).rgb;
	float h = value_noise(FRAGCOORD.xy * 0.05) * 0.6 + luma_of(col) * 0.4;
	float hx = value_noise((FRAGCOORD.xy + vec2(1.0, 0.0)) * 0.05);
	float hy = value_noise((FRAGCOORD.xy + vec2(0.0, 1.0)) * 0.05);
	float shade = dot(vec2(h - hx, h - hy), vec2(-1.0, -1.0));
	col *= 1.0 + shade * 0.06;
	COLOR = vec4(col, 1.0);
}
