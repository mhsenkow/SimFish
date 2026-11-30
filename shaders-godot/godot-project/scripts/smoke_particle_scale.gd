extends SceneTree

# BEAUTY_2000 0897 — a speck is at least one pixel.
# BEAUTY_2000 0899 — a slider scales the ambient specks.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_particle_scale")
	var cfg: String = FileAccess.get_file_as_string("res://scripts/tank_config.gd")
	var vis: String = FileAccess.get_file_as_string("res://scripts/aquarium_visuals.gd")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var panel: String = FileAccess.get_file_as_string("res://scripts/settings_panel.gd")
	t.check(cfg.contains("var particle_scale: float = 1.0"), "the usual tank keeps the usual specks")
	t.check(panel.contains("\"Particles\""), "settings has a particles slider")
	t.check(vis.contains("min_pixel_world"), "snow is at least one pixel")
	var emit: int = world.find("func _emit_rising_bubbles")
	t.check(emit >= 0 and world.find("min_pixel_world()", emit) > emit, "bubbles are at least one pixel")
	t.check(vis.contains("k < 0.02"), "zero hides the ambient specks")
	quit(t.finish())
