extends SceneTree

# BEAUTY_2000 1651–1660 — aperture, vignette, noise, and a sharp pixel photo.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_photo_lens")
	var lib: GDScript = load("res://scripts/photo_lens.gd") as GDScript
	t.check(lib != null, "photo_lens.gd loads")
	if lib == null:
		quit(t.finish())
		return
	t.check(lib.aperture_blur(1.8) > lib.aperture_blur(11.0), "a wide aperture blurs more")
	t.equals(lib.fstop_label(2.8), "f/2.8", "the slider speaks in f-stops")
	t.check(lib.vignette_for_fov(0.24, 70.0) > lib.vignette_for_fov(0.24, 30.0),
		"a wider lens vignettes more")
	t.check(lib.noise_for_dark(0.2, 0.9) > lib.noise_for_dark(0.2, 0.1),
		"noise rises in the dark")
	t.check(lib.is_wide(4.0) and not lib.is_wide(8.0), "wide stops are the shallow ones")
	var src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(src.contains("_photo_pick_focus"), "a click sets the focus distance")
	t.check(src.contains("photo_horizon_roll_deg"), "the horizon can roll")
	t.check(src.contains("blur_strength = 0.0"), "the pixel look keeps the photo sharp")
	t.check(lib.grade("vivid")["palette_lock"] == 1.0, "grades keep the palette lock")
	t.check(lib.grade("soft")["outline_strength"] < lib.grade("vivid")["outline_strength"],
		"soft is gentler than vivid")
	t.approx(lib.exposure_sensitivity(1.0), 200.0, "one stop doubles the exposure")
	quit(t.finish())
