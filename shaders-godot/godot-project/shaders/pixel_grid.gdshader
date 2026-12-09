// Faint pixel grid for photo framing (BEAUTY_2000 #0538).
// VISUAL_TRUTH_500 #389 — 0 pixel grid, 1 rule of thirds, 2 golden ratio.
shader_type canvas_item;
render_mode unshaded;

uniform vec2 src_size = vec2(256.0, 144.0);
uniform vec2 dst_size = vec2(1280.0, 720.0);
uniform int grid_mode = 0;

float _screen_line(float coord, float pos, float axis_px) {
	return 1.0 - smoothstep(0.45, 1.35, abs(coord - pos) * axis_px);
}

void fragment() {
	vec4 col = vec4(0.86, 0.93, 0.90, 0.0);
	if (grid_mode == 0) {
		vec2 texel = UV * src_size;
		vec2 cell = dst_size / max(src_size, vec2(1.0));
		vec2 edge = min(fract(texel), vec2(1.0) - fract(texel)) * cell;
		float line = 1.0 - smoothstep(0.35, 0.95, min(edge.x, edge.y));
		col.a = line * 0.28;
	} else if (grid_mode == 1) {
		float ax = max(dst_size.x, 1.0);
		float ay = max(dst_size.y, 1.0);
		float thirds = 0.0;
		thirds = max(thirds, _screen_line(UV.x, 1.0 / 3.0, ax));
		thirds = max(thirds, _screen_line(UV.x, 2.0 / 3.0, ax));
		thirds = max(thirds, _screen_line(UV.y, 1.0 / 3.0, ay));
		thirds = max(thirds, _screen_line(UV.y, 2.0 / 3.0, ay));
		col.a = thirds * 0.34;
	} else {
		const float phi = 0.61803398875;
		float ax = max(dst_size.x, 1.0);
		float ay = max(dst_size.y, 1.0);
		float golden = 0.0;
		golden = max(golden, _screen_line(UV.x, phi, ax));
		golden = max(golden, _screen_line(UV.x, 1.0 - phi, ax));
		golden = max(golden, _screen_line(UV.y, phi, ay));
		golden = max(golden, _screen_line(UV.y, 1.0 - phi, ay));
		col = vec4(1.0, 0.84, 0.38, golden * 0.36);
	}
	COLOR = col;
}