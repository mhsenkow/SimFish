extends SceneTree

# BEAUTY_2000 0538 — photo mode can draw a pixel grid at 4x and above.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pixel_grid")
	var shader: String = FileAccess.get_file_as_string("res://shaders/pixel_grid.gdshader")
	t.check(shader.contains("fract(texel)"), "the grid follows pixel borders")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("_display_pixel_scale() >= 4.0"), "the grid waits for a 4x picture")
	t.check(main.contains("text = \"Grid\""), "photo mode offers the grid")
	t.check(main.contains("_photo_grid: bool = false"), "the grid starts off")
	quit(t.finish())
