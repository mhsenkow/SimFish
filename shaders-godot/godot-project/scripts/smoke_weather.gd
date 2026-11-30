extends SceneTree

# BEAUTY_2000 1921 — weather moves through clear, cloud, rain, storm, fog and snow.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_weather")
	t.equals(WorldRoomBuilder.normalize_weather("overcast"), "cloudy", "overcast is cloudy")
	t.check(WorldRoomBuilder.weather_rays_for("clear") > WorldRoomBuilder.weather_rays_for("cloudy"),
		"clear keeps the rays")
	t.check(WorldRoomBuilder.weather_rays_for("rain") == 0.0, "rain puts the rays away")
	t.check(WorldRoomBuilder.weather_dim_for("storm") < WorldRoomBuilder.weather_dim_for("clear"),
		"a storm is darker")
	var state: Dictionary = {"weather": "clear", "weather_blend": 1.0}
	WorldRoomBuilder.advance_weather(state, 0.2, false, "auto")
	t.equals(String(state["weather"]), "clear", "no window means no weather")
	state = {"weather": "clear", "weather_blend": 1.0}
	WorldRoomBuilder.advance_weather(state, 0.2, true, "rain")
	t.equals(String(state["weather_target"]), "rain", "a pin aims at rain")
	t.check(float(state["weather_blend"]) < 1.0, "the change takes time")
	for _i in 40:
		WorldRoomBuilder.advance_weather(state, 2.0, true, "rain")
	t.equals(String(state["weather"]), "rain", "rain arrives")
	WorldRoomBuilder.advance_weather(state, 0.2, true, "clear")
	for _j in 40:
		WorldRoomBuilder.advance_weather(state, 2.0, true, "clear")
	t.check(float(state["after_rain"]) > 0.0, "after rain the light clears")
	t.check(float(state["weather_rays"]) > 0.8, "the rays come back")
	var room: String = FileAccess.get_file_as_string("res://scripts/world_room_builder.gd")
	t.check(room.contains("passing_cloud"), "clear days pass a cloud")
	t.check(room.contains("rainbow"), "a low sun after rain can leave a bow")
	t.check(room.contains("wind"), "weather can ruffle the surface")
	var settings: String = FileAccess.get_file_as_string("res://scripts/settings_panel.gd")
	t.check(settings.contains("\"cloudy\""), "cloudy is a choice")
	quit(t.finish())
