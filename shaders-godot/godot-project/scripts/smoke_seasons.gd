extends SceneTree

# BEAUTY_2000 1911 — winter is cooler and shorter, summer is warmer and longer.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_seasons")
	var winter: Dictionary = WorldAtmosphere.seasonal_light(1, 1, "winter")
	var summer: Dictionary = WorldAtmosphere.seasonal_light(7, 1, "summer")
	t.check(float(winter["hue"]) < 0.0, "winter light is cool")
	t.check(float(summer["hue"]) > 0.0, "summer light is warm")
	t.check(float(winter["energy"]) < float(summer["energy"]), "winter sits lower")
	t.check(float(summer["day"]) > float(winter["day"]), "summer days are longer")
	t.check(float(summer["haze"]) > float(winter["haze"]), "warm months haze the water")
	t.equals(WorldAtmosphere.season_name(7, 1, ""), "summer", "July is summer in the north")
	t.equals(WorldAtmosphere.season_name(7, -1, ""), "winter", "July is winter in the south")
	t.equals(WorldAtmosphere.season_name(1, 1, "autumn"), "autumn", "a pin holds the season")
	var plant_src: String = FileAccess.get_file_as_string("res://scripts/plant.gd")
	t.check(plant_src.contains("seasonal_light_for"), "plants follow the same season")
	var room_src: String = FileAccess.get_file_as_string("res://scripts/world_room_builder.gd")
	t.check(room_src.contains("_tint_forest"), "forest trees change through the year")
	quit(t.finish())
