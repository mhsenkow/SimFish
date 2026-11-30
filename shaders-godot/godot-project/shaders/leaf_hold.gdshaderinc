// Hold a leaf's sway on whole pixels (BEAUTY_2000 #0575).
// Bias along the direction of travel so a one-pixel wobble does not flip back.

float leaf_hold(float motion, float pixel, float going) {
	if (pixel < 0.00005) {
		return motion;
	}
	float biased = motion + sign(going) * pixel * 0.22;
	return floor(biased / pixel + 0.5) * pixel;
}
