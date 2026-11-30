// Gouache brush streaks, at window resolution (BEAUTY_2000 #0413).
shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/look_common.gdshaderinc"
#include "res://shaders/display_sharp.gdshaderinc"

uniform vec2 display_resolution = vec2(1280.0, 720.0);

void fragment() {
	vec3 col = texture(TEXTURE, sharp_uv(UV)).rgb;
	float ang = value_noise(floor(UV * vec2(6.0, 3.0))) * 6.28318;
	vec2 dir = vec2(cos(ang), sin(ang));
	float along = dot(FRAGCOORD.xy, dir);
	float across = dot(FRAGCOORD.xy, vec2(-dir.y, dir.x));
	float streak = value_noise(vec2(along * 0.08, across * 0.015));
	col *= 1.0 + (streak - 0.5) * 0.06;
	COLOR = vec4(col, 1.0);
}
