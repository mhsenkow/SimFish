// Watercolor paper, at window resolution (BEAUTY_2000 #0121, #0122, #0141).

shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/look_common.gdshaderinc"
#include "res://shaders/display_sharp.gdshaderinc"
#include "res://shaders/paper.gdshaderinc"
#include "res://shaders/look_stamp.gdshaderinc"

uniform vec2 display_resolution = vec2(1280.0, 720.0);
uniform float paper_strength : hint_range(0.0, 0.2) = 0.06;
uniform float paper_scale : hint_range(0.4, 2.5) = 1.0;
uniform float granulation : hint_range(0.0, 0.6) = 0.18;
uniform vec3 paper_tint = vec3(0.965, 0.945, 0.905);
uniform float deckle : hint_range(0.0, 1.0) = 0.0;
uniform float paper_kind : hint_range(0.0, 3.0) = 1.0;

void fragment() {
	vec3 col = texture(TEXTURE, sharp_uv(UV)).rgb;
	float kind_scale = paper_scale;
	if (paper_kind < 0.5) {
		kind_scale *= 0.55;
	}
	if (paper_kind > 1.5) {
		kind_scale *= 1.6;
	}
	if (paper_kind > 2.5) {
		kind_scale *= 0.4;
	}
	float h = paper_height(FRAGCOORD.xy, kind_scale);
	vec2 tooth = paper_normal(FRAGCOORD.xy, kind_scale);
	col *= 1.0 + (tooth.x + tooth.y) * -0.03;
	col *= 1.0 + paper_strength * (h - 0.5) * 2.0;
	float luma = luma_of(col);
	float maxc = max(max(col.r, col.g), col.b);
	float minc = min(min(col.r, col.g), col.b);
	float gscale = 1.0;
	if (col.g > col.r && col.g > col.b) {
		gscale = 0.8;
	}
	if (col.r > col.b && (maxc - minc) > 0.12 && luma > 0.35) {
		gscale = 0.4;
	}
	if (col.b > col.r && (maxc - minc) > 0.12 && luma < 0.45) {
		gscale = 1.4;
	}
	float earth = (1.0 - smoothstep(0.05, 0.35, maxc - minc)) * smoothstep(0.12, 0.5, luma);
	gscale = mix(gscale, 1.6, earth);
	col *= 1.0 - granulation * gscale * (1.0 - h) * (1.0 - luma);
	if (h > 0.72 && luma > 0.62) {
		col = mix(col, paper_tint, smoothstep(0.72, 0.92, h) * 0.65);
	}
	col = min(col, paper_tint);
	float margin = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	float torn = smoothstep(0.0, 0.045, margin + (h - 0.5) * 0.02);
	col = mix(col, paper_tint, (1.0 - torn) * deckle);
	col = stamp_marks(col, FRAGCOORD.xy, display_resolution);
	COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
