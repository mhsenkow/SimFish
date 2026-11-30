extends SceneTree

# BEAUTY_2000 1722 — frosted glass stays readable, and tier 2 is solid.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_frosted_glass")
	var shader: String = FileAccess.get_file_as_string("res://shaders/glass_panel.gdshader")
	t.check(shader.contains("= 2.2"), "the blur is light enough to keep the tank")
	t.check(shader.contains("0.72"), "the tint is heavy enough to read text")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("solid_glass"), "the lowest tier drops the blur")
	t.check(main.contains("_portal_glass_bg.material = null"), "that tier uses a solid panel")
	quit(t.finish())
