extends SceneTree

# VISUAL_TRUTH_500 #135 — vessel trim / silicone / fixture mount table.

const CfgScript := preload("res://scripts/tank_config.gd")

const FIXTURE_TYPES: Array[String] = ["bar", "spotlight", "gooseneck"]


func _init() -> void:
	var t := TestSupport.Suite.new("smoke_vessel_trim_kit")
	var presets: Dictionary = CfgScript.VESSEL_PRESETS

	t.equals(presets.size(), 17, "VESSEL_PRESETS has seventeen entries")

	var cfg := CfgScript.new()
	for slug in presets.keys():
		var trim: String = cfg.resolve_vessel_trim_profile(String(slug))
		t.check(trim != "", "%s trim profile is non-empty" % slug)
		t.check(trim in CfgScript.VESSEL_TRIM_PROFILES,
			"%s trim '%s' is a known profile" % [slug, trim])

		var silicone: String = cfg.resolve_vessel_silicone_style(String(slug))
		t.check(silicone != "", "%s silicone style is non-empty" % slug)
		t.check(silicone in CfgScript.VESSEL_SILICONE_STYLES,
			"%s silicone '%s' is a known style" % [slug, silicone])

		var preset: Dictionary = presets[slug]
		var tank_h: float = float(preset.get("tank_height", 8.0))
		for fix in FIXTURE_TYPES:
			var mount_y: float = LightingRig.fixture_mount_above(fix, tank_h + 0.5)
			t.check(is_finite(mount_y) and mount_y > 0.0,
				"%s + %s mount_above resolves (%.2f)" % [slug, fix, mount_y])
			var rim_y: float = LightingRig.fixture_rim_y(tank_h, fix)
			t.check(is_finite(rim_y), "%s + %s rim mount resolves" % [slug, fix])

	cfg.free()
	quit(t.finish())