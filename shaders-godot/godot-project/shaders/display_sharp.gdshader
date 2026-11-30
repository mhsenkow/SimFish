// Optional sharp upscale for the pixel look (BEAUTY_2000 #0532).
shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/display_sharp.gdshaderinc"

void fragment() {
	COLOR = vec4(texture(TEXTURE, sharp_uv(UV)).rgb, 1.0);
}
