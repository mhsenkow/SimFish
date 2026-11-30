// Print style paper (BEAUTY_2000 #0587). Attached only when paper_finish is on.
shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/look_common.gdshaderinc"
#include "res://shaders/paper.gdshaderinc"

uniform vec2 display_resolution = vec2(1280.0, 720.0);

void fragment() {
	vec3 col = texture(TEXTURE, UV).rgb;
	float h = paper_height(FRAGCOORD.xy, 1.15);
	vec2 tooth = paper_normal(FRAGCOORD.xy, 1.15);
	col *= 1.0 + (tooth.x + tooth.y) * -0.045;
	col *= 1.0 + (h - 0.5) * 0.12;
	COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
