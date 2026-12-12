extends SceneTree

# Every lighting preset must apply as a complete look and stay inside the
# energy ranges the sliders actually allow.

func _initialize() -> void:
	var failed: Array[String] = []
	var cfg = load("res://scripts/tank_config.gd").new()
	var slugs: Array = cfg.LIGHTING_PRESETS.keys()
	TestSupport.check(failed, slugs.size() >= 8, "preset list is populated")
	for slug in slugs:
		cfg.apply_lighting_preset(String(slug))
		TestSupport.check(failed, String(cfg.lighting_preset) == String(slug),
			"%s applies" % slug)
		TestSupport.check(failed, float(cfg.global_intensity) >= 0.0 and float(cfg.global_intensity) <= 1.5,
			"%s global intensity in range" % slug)
		TestSupport.check(failed, float(cfg.tank_fixture_intensity) >= 0.0 and float(cfg.tank_fixture_intensity) <= 1.5,
			"%s fixture intensity in range" % slug)
		TestSupport.check(failed, float(cfg.global_warmth) >= 0.0 and float(cfg.global_warmth) <= 1.0,
			"%s warmth in range" % slug)
		TestSupport.check(failed, float(cfg.room_darkness) >= 0.0 and float(cfg.room_darkness) <= 1.0,
			"%s room darkness in range" % slug)
	cfg.free()
	quit(TestSupport.report("smoke_lighting_presets", failed))
