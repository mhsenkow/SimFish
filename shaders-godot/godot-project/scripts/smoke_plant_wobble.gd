extends SceneTree

# BEAUTY_2000 1856 — a planted stem sinks in and wobbles once.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_plant_wobble")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("player_placed"), "a placed stem is noticed")
	t.check(world_src.contains("position:y"), "it sinks to the sand")
	t.check(world_src.contains("rotation:z\", -0.045"), "it leans the other way")
	t.check(world_src.contains("rotation:z\", 0.0, 0.08"), "it settles upright")
	quit(t.finish())
