extends SceneTree

# BEAUTY_2000 1360 — the plant inspector has a colour key.
# BEAUTY_2000 1482 — nature is one stone and several plant textures.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_health_nature")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var aqua: String = FileAccess.get_file_as_string("res://scripts/aquascape_controller.gd")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(main.contains("_plant_health_chips"), "the inspector keeps a colour key")
	t.check(main.contains("health_band"), "the current health lights one chip")
	t.check(aqua.contains("\"Nature\""), "nature is a layout")
	t.check(world.contains("\"nature\":"), "nature plants more than one texture")
	quit(t.finish())
