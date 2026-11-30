extends SceneTree

# BEAUTY_2000 0985 — morning sun from the window warms the glass on that side.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_window_sun")
	var glass: String = FileAccess.get_file_as_string("res://shaders/glass.gdshader")
	t.check(glass.contains("uniform float window_sun"), "the glass can take morning sun")
	t.check(glass.contains("smoothstep(0.4, -1.2, world_pos.z)"), "the warmth comes from the window side")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world.contains("set_shader_parameter(\"window_sun\""), "the room sets the morning sun")
	t.check(world.contains("smoothstep(0.04, 0.16, phase)"), "it rises in the morning")
	quit(t.finish())
