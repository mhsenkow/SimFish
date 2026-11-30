// Shared region heuristics (BEAUTY_2000 #0021).
//
// Moved out of palette_quantize.gdshader. The formulas are unchanged: the
// pixel look must keep the same dither, so do not retune these thresholds
// here. Looks include this once and call region_weights.

int classify_bank(vec3 c) {
	float r = c.r;
	float g = c.g;
	float b = c.b;
	float maxc = max(max(r, g), b);
	float minc = min(min(r, g), b);
	float sat = (maxc - minc) / max(maxc, 0.001);
	float luma = dot(c, vec3(0.299, 0.587, 0.114));
	if (sat < 0.22) {
		return 1;
	}
	if (r > b && g > b * 0.92 && g < r * 1.08 && g >= r * 0.42 && sat < 0.82 && luma < 0.78) {
		return 1;
	}
	if (r > g && r > b && (r - g) < 0.18 && (g - b) > 0.02 && sat < 0.55 && luma < 0.70) {
		return 1;
	}
	if (b > r && b >= g * 0.85) {
		return 0;
	}
	if (r > b && r >= g * 0.92 && (r - g) > 0.12) {
		return 2;
	}
	if (g > b * 1.15) {
		if (sat >= 0.25 && g >= r * 0.92) {
			return 0;
		}
		return 1;
	}
	return 0;
}

// water, glass, plant, fauna, room — each 0..1. Same tests the pixel dither uses.
void region_weights(vec3 src, float luma, float sat,
		out float water_like, out float glass_like, out float plant_like,
		out float fauna_like, out float room_like) {
	int bank_hint = classify_bank(src);
	bool is_substrate = (bank_hint == 1 && sat < 0.55 && luma < 0.62);
	room_like = float(bank_hint == 1)
		* (1.0 - smoothstep(0.12, 0.42, sat))
		* smoothstep(0.08, 0.26, luma)
		* (1.0 - float(is_substrate));
	water_like = float(bank_hint == 0)
		* (1.0 - smoothstep(0.10, 0.42, sat))
		* smoothstep(0.06, 0.58, luma)
		* (1.0 - room_like);
	glass_like = (1.0 - smoothstep(0.04, 0.20, sat))
		* smoothstep(0.58, 0.94, luma)
		* (1.0 - room_like)
		* (1.0 - water_like);
	plant_like = float(bank_hint == 0)
		* smoothstep(0.20, 0.48, sat)
		* (1.0 - smoothstep(0.62, 0.92, sat));
	fauna_like = smoothstep(0.48, 0.82, sat);
}
