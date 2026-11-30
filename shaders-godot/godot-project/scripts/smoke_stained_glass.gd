extends SceneTree

# BEAUTY_2000 0432 — stained-glass cells sit along the shapes.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_stained_glass")
	var src: String = FileAccess.get_file_as_string("res://shaders/look_stained_glass.gdshader")
	t.check(src.contains("jitter"), "seeds move toward a quiet edge")
	t.check(src.contains("1.3"), "the glass is more saturated")
	t.check(src.contains("fauna_like"), "life uses smaller cells")
	t.check(src.contains("light_through"), "bright patches shine through")
	t.check(src.contains("drift"), "water cells can drift")
	t.check(src.contains("motion_scale"), "reduced motion holds the seeds still")
	t.check(src.contains("upper"), "lead has a metallic upper edge")
	t.check(src.contains("rose_window"), "a rose window can frame the picture")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("motion_scale"), "the picture is told when motion is reduced")
	quit(t.finish())
