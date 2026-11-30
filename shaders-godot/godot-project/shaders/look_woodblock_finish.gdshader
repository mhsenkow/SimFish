// Woodblock grain, at window resolution (BEAUTY_2000 #0423).
shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/look_common.gdshaderinc"
#include "res://shaders/display_sharp.gdshaderinc"
#include "res://shaders/look_stamp.gdshaderinc"

uniform vec2 display_resolution = vec2(1280.0, 720.0);

void fragment() {
	vec3 col = texture(TEXTURE, sharp_uv(UV)).rgb;
	vec2 px = 1.0 / max(display_resolution, vec2(1.0));
	float here = luma_of(col);
	float beside = luma_of(texture(TEXTURE, UV + vec2(px.x * 3.0, 0.0)).rgb);
	float quiet = 1.0 - smoothstep(0.02, 0.08, abs(here - beside));
	float grain = value_noise(vec2(FRAGCOORD.x * 0.015, FRAGCOORD.y * 0.45));
	col *= 1.0 + (grain - 0.5) * 0.04 * quiet;
	col = stamp_marks(col, FRAGCOORD.xy, display_resolution);
	COLOR = vec4(col, 1.0);
}
