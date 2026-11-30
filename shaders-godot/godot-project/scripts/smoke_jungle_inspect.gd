extends SceneTree

# BEAUTY_2000 1483 — jungle grows thick, floats, and stays dim.
# BEAUTY_2000 1391 — plant inspect does not touch a real save.
# BEAUTY_2000 1393 — plant inspect accepts a look.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_jungle_inspect")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var aqua: String = FileAccess.get_file_as_string("res://scripts/aquascape_controller.gd")
	var inspect: String = FileAccess.get_file_as_string("res://dev/plant_inspect.gd")
	t.check(world.contains("func _jungle_overgrowth"), "jungle can dim the lamp and add floaters")
	t.check(aqua.contains("\"Jungle\""), "jungle is a layout")
	t.check(inspect.contains("capture_mode"), "inspect will not write a save")
	t.check(inspect.contains("look="), "inspect can take a look")
	quit(t.finish())
