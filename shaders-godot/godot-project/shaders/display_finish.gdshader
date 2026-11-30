// Glass in front of the picture. Off until a display effect is chosen.
shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/display_sharp.gdshaderinc"

uniform float crt_mode = 0.0;
uniform float crt_curve = 0.0;
uniform float phosphor_bloom = 0.0;
uniform float bezel = 0.0;
uniform float display_mode = 0.0;
uniform vec2 display_resolution = vec2(1280.0, 720.0);

void fragment() {
	vec2 centered = UV * 2.0 - 1.0;
	float r2 = dot(centered, centered);
	vec2 uv = UV + centered * r2 * crt_curve * 0.12;
	float inside = 1.0;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		inside = 0.0;
	}
	uv = clamp(uv, vec2(0.0), vec2(1.0));
	uv = sharp_uv(uv);
	vec2 px = 1.0 / max(display_resolution, vec2(1.0));
	vec3 col = texture(TEXTURE, uv).rgb;
	vec3 side = texture(TEXTURE, clamp(uv + vec2(px.x * 2.0, 0.0), vec2(0.0), vec2(1.0))).rgb;
	float side_l = dot(side, vec3(0.299, 0.587, 0.114));
	col += side * phosphor_bloom * 0.35 * smoothstep(0.55, 0.9, side_l);

	if (crt_mode > 2.5 && crt_mode < 3.5) {
		float stripe = mod(floor(FRAGCOORD.x), 3.0);
		vec3 mask = vec3(1.0, 0.22, 0.22);
		if (stripe > 0.5) {
			mask = vec3(0.22, 1.0, 0.22);
		}
		if (stripe > 1.5) {
			mask = vec3(0.28, 0.32, 1.0);
		}
		col *= mask * 1.9;
	}
	if (crt_mode > 3.5) {
		float row = mod(floor(FRAGCOORD.y), 2.0);
		float slot = mod(floor(FRAGCOORD.x) + row, 3.0);
		col *= mix(0.42, 1.32, step(0.5, slot));
	}
	if (display_mode > 0.5 && display_mode < 1.5) {
		vec2 cell = fract(FRAGCOORD.xy);
		float grid = step(0.14, cell.x) * step(0.14, cell.y);
		col *= mix(0.7, 1.0, grid);
		col.r = texture(TEXTURE, clamp(uv + vec2(px.x, 0.0), vec2(0.0), vec2(1.0))).r;
	}
	if (display_mode > 1.5) {
		float g = dot(col, vec3(0.299, 0.587, 0.114));
		g = floor(g * 4.0) / 3.0;
		float paper = fract(sin(dot(floor(FRAGCOORD.xy * 0.5), vec2(12.9898, 78.233))) * 43758.5453);
		col = vec3(g) * (0.9 + paper * 0.1);
	}
	float margin = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	col = mix(col, vec3(0.04, 0.04, 0.05), smoothstep(0.05, 0.02, margin) * bezel);
	float round_box = smoothstep(1.04, 0.88, max(abs(centered.x), abs(centered.y)) + r2 * crt_curve * 0.25);
	col *= mix(1.0, round_box, step(0.001, crt_curve));
	col *= inside;
	COLOR = vec4(col, 1.0);
}
