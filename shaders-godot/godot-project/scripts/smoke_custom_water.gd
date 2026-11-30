extends SceneTree

# BEAUTY_2000 0608 — the player can mix a shallow and a deep colour.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_custom_water")
	var src: String = FileAccess.get_file_as_string("res://scripts/world_atmosphere.gd")
	t.check(src.contains("id == \"custom\""), "a custom water preset exists")
	t.check(WorldAtmosphere.water_for_scenario("blackwater_biotope") == "peat",
		"blackwater starts as peat")
	t.check(WorldAtmosphere.water_for_scenario("nano_reef") == "lagoon",
		"a reef starts as a lagoon")
	t.check(WorldAtmosphere.water_for_scenario("hillstream_creek") == "glacier",
		"a hillstream starts pale")
	t.check(WorldAtmosphere.water_for_scenario("community") == "emerald",
		"a community tank starts green")
	var panel: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(panel.contains("ColorPickerButton"), "shallow and deep are colour pickers")
	quit(t.finish())
