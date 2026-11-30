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


static func grade(id: String) -> Dictionary:
	var base := {
		"outline_strength": 0.18,
		"pp_bloom_strength": 0.90,
		"pp_bloom_threshold": 0.66,
		"pp_vignette_strength": 0.32,
		"selective_glow_strength": 0.72,
		"film_grain_strength": 0.05,
		"dither_strength": 0.82,
		"palette_lock": 1.0,
	}
	match id:
		"vivid":
			base["pp_bloom_strength"] = 1.05
			base["selective_glow_strength"] = 0.95
			base["dither_strength"] = 0.7
			base["outline_strength"] = 0.22
		"soft":
			base["pp_bloom_strength"] = 0.72
			base["pp_vignette_strength"] = 0.4
			base["dither_strength"] = 0.55
			base["outline_strength"] = 0.08
			base["film_grain_strength"] = 0.1
		"mono":
			base["pp_bloom_strength"] = 0.45
			base["selective_glow_strength"] = 0.15
			base["dither_strength"] = 0.95
			base["film_grain_strength"] = 0.12
		"warm":
			base["pp_bloom_strength"] = 0.86
			base["pp_vignette_strength"] = 0.36
			base["selective_glow_strength"] = 0.8
	return base


static func exposure_sensitivity(stops: float) -> float:
	return 100.0 * pow(2.0, clampf(stops, -1.0, 1.0))
