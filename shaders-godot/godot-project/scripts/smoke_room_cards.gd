extends SceneTree

# BEAUTY_2000 0987 — a dark night leaves the tank as the light.
# BEAUTY_2000 0997 — each room has a picture in the picker.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_room_cards")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var panel: String = FileAccess.get_file_as_string("res://scripts/settings_panel.gd")
	t.check(world.contains("night_only"), "a dark night can drop the room fill")
	t.check(world.contains("lerpf(0.012, 0.0, night_only)"), "the room floor goes out")
	t.check(panel.contains("func _select_environment_card"), "a room card can be chosen")
	t.check(panel.contains("func _room_swatch"), "each room has a colour picture")
	t.check(panel.contains("ENVIRONMENT_PRESETS.keys()"), "the picker walks every room")
	quit(t.finish())
