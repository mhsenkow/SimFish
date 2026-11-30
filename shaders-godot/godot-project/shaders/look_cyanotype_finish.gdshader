// Cyanotype coating, at window resolution (BEAUTY_2000 #0464).
shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/look_common.gdshaderinc"
#include "res://shaders/display_sharp.gdshaderinc"

uniform vec2 display_resolution = vec2(1280.0, 720.0);

void fragment() {
	vec3 col = texture(TEXTURE, sharp_uv(UV)).rgb;
	float brush = value_noise(vec2(FRAGCOORD.x * 0.02, FRAGCOORD.y * 0.18));
	col *= mix(0.9, 1.02, brush);
	float rim = smoothstep(0.1, 0.0, min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y)));
	col = mix(col, col * vec3(0.55, 0.68, 0.9), rim * 0.7);
	COLOR = vec4(col, 1.0);
}
