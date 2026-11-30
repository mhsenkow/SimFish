// Low-res solid mask for the pigment step (BEAUTY_2000 #0227).
// Substrate and hardscape weights come from the same classifier the looks use.
// R is 1 where pigment should stop (rocks, wood, substrate) and 0 in open water.

shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/region_classify.gdshaderinc"

void fragment() {
	vec3 src = texture(TEXTURE, UV).rgb;
	float luma = dot(src, vec3(0.299, 0.587, 0.114));
	float maxc = max(max(src.r, src.g), src.b);
	float minc = min(min(src.r, src.g), src.b);
	float sat = (maxc - minc) / max(maxc, 0.001);
	int bank = classify_bank(src);
	float substrate = float(bank == 1 && sat < 0.55 && luma < 0.62);
	float water_like;
	float glass_like;
	float plant_like;
	float fauna_like;
	float room_like;
	region_weights(src, luma, sat, water_like, glass_like, plant_like, fauna_like, room_like);
	float hardscape = float(bank == 1) * (1.0 - room_like) * (1.0 - substrate)
		* (1.0 - smoothstep(0.55, 0.82, luma));
	float solid = clamp(substrate + hardscape, 0.0, 1.0);
	solid *= (1.0 - water_like) * (1.0 - plant_like) * (1.0 - fauna_like) * (1.0 - glass_like);
	COLOR = vec4(clamp(solid, 0.0, 1.0), 0.0, 0.0, 1.0);
}
