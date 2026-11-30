extends SceneTree

# BEAUTY_2000 0909 — an acrylic tank bows and warms its edges.
# BEAUTY_2000 0924 — a lidded tank beads above the waterline.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_acrylic_lid")
	var glass: String = FileAccess.get_file_as_string("res://shaders/glass.gdshader")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var cfg: String = FileAccess.get_file_as_string("res://scripts/tank_config.gd")
	t.check(cfg.contains("var acrylic_tank: bool = false"), "acrylic stays off until asked")
	t.check(glass.contains("pane += NORMAL"), "an acrylic pane bows")
	t.check(glass.contains("vec3(0.62, 0.4, 0.18)"), "acrylic edges are warm")
	t.check(glass.contains("world_pos.y > water_surface_y"), "beads sit above the waterline")
	t.check(world.contains("condensation\", 0.48"), "a lid asks the glass to bead")
	quit(t.finish())
