// Faint pixel grid for photo framing (BEAUTY_2000 #0538).
shader_type canvas_item;
render_mode unshaded;

uniform vec2 src_size = vec2(256.0, 144.0);
uniform vec2 dst_size = vec2(1280.0, 720.0);

void fragment() {
	vec2 texel = UV * src_size;
	vec2 cell = dst_size / max(src_size, vec2(1.0));
	vec2 edge = min(fract(texel), vec2(1.0) - fract(texel)) * cell;
	float line = 1.0 - smoothstep(0.35, 0.95, min(edge.x, edge.y));
	COLOR = vec4(0.86, 0.93, 0.90, line * 0.28);
}
