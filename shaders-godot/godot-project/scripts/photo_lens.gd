extends RefCounted

# Photo-lens math. Wider apertures blur more. Wider fields vignette more.
# Noise rises as the tank gets dark. Pixel photos stay sharp.


static func aperture_blur(fstop: float) -> float:
	var t: float = clampf((fstop - 1.4) / (16.0 - 1.4), 0.0, 1.0)
	return lerpf(0.28, 0.02, t)


static func fstop_label(fstop: float) -> String:
	return "f/%.1f" % fstop


static func vignette_for_fov(base: float, fov_deg: float) -> float:
	var k: float = clampf((fov_deg - 32.0) / 40.0, 0.0, 1.0)
	return clampf(base * lerpf(0.82, 1.4, k), 0.0, 1.0)


static func noise_for_dark(amount: float, darkness: float) -> float:
	return clampf(amount * lerpf(0.35, 1.4, clampf(darkness, 0.0, 1.0)), 0.0, 1.0)


static func is_wide(fstop: float) -> bool:
	return fstop <= 5.6
