extends SceneTree

# BEAUTY_2000 1887 — a new fish stays pale and back until it knows the tank.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_shy_season")
	var fish_src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	t.check(fish_src.contains("func _shy_k"), "new fish have a shy amount")
	t.check(fish_src.contains("shy * 0.48"), "shyness shows in the colour")
	t.check(fish_src.contains("shy_pull"), "shy fish steer toward the back")
	t.check(fish_src.contains("place_memorial"), "a named fish can leave a stone")
	var atmo: String = FileAccess.get_file_as_string("res://scripts/world_atmosphere.gd")
	t.check(atmo.contains("SEASON_PALETTE_HUE"), "the year has four palette hues")
	t.approx(WorldAtmosphere.palette_hue("winter"), -0.06, "winter palette", 0.001)
	t.approx(WorldAtmosphere.palette_hue("summer"), 0.07, "summer palette", 0.001)
	t.approx(WorldAtmosphere.shadow_stretch(0.25), 0.0, "noon shadows are short", 0.001)
	t.check(WorldAtmosphere.shadow_stretch(0.5) > 0.8, "dusk shadows are long")
	var access: String = FileAccess.get_file_as_string("res://scripts/accessibility_runtime.gd")
	t.check(access.contains("func avoid_flashes"), "moments can refuse a flash")
	quit(t.finish())
