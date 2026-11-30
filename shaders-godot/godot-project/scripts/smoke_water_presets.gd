extends SceneTree

# BEAUTY_2000 #0601 #0610. Every water preset resolves, and its colours stay printable.


func _luma(c: Color) -> float:
	return c.r * 0.299 + c.g * 0.587 + c.b * 0.114


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_water_presets")
	var presets: Dictionary = WorldAtmosphere.WATER_PRESETS
	t.check(presets.size() >= 9, "nine water presets are registered")
	t.check(TankConfig.WATER_PRESETS == presets, "TankConfig exposes the same preset table")
	var keys: Array = [
		"shallow_color", "deep_color", "tint_strength", "depth_absorption",
		"aerial_haze", "turbidity_haze", "tannin_depth_ramp",
	]
	for id in presets.keys():
		var spec: Dictionary = presets[id]
		t.has_keys(spec, keys, "%s has the water bundle" % id)
		t.in_range(_luma(spec["shallow_color"]), 0.05, 0.95, "%s shallow luma" % id)
		t.in_range(_luma(spec["deep_color"]), 0.05, 0.95, "%s deep luma" % id)
	var tea: Dictionary = presets["tea"]
	var clear: Dictionary = WorldAtmosphere.water_column_bundle(
		0.0, 0.0, 0.0, null, tea["shallow_color"], tea["deep_color"])
	var stained: Dictionary = WorldAtmosphere.water_column_bundle(
		0.4, 0.0, 0.0, null, tea["shallow_color"], tea["deep_color"])
	t.check(float(stained["tint_strength"]) > float(clear["tint_strength"]),
		"tannin still stains a tea preset that has no botanicals")
	var host: Node = load("res://scripts/tank_config.gd").new()
	host.set("water_preset", "")
	var plain: Array = WorldAtmosphere.clean_water_colors(host, Color(0.2, 0.3, 0.4), Color(0.1, 0.1, 0.2))
	t.check(plain[0] == Color(0.2, 0.3, 0.4), "an empty preset keeps the tank colour")
	host.set("water_preset", "spring")
	var spring: Array = WorldAtmosphere.clean_water_colors(host, Color(0.2, 0.3, 0.4), Color(0.1, 0.1, 0.2))
	t.check(spring[0] == WorldAtmosphere.WATER_PRESETS["spring"]["shallow_color"],
		"a named preset replaces the clean shallow colour")
	host.free()
	quit(t.finish())
