extends SceneTree

# BEAUTY_2000 0462 — plants print white on the cyanotype.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_cyanotype_look")
	var src: String = FileAccess.get_file_as_string("res://shaders/look_cyanotype.gdshader")
	t.check(src.contains("plant_like"), "plants print as silhouettes")
	t.check(src.contains("vein"), "leaves keep a faint vein")
	t.check(src.contains("eye"), "fish stay pale and eyes stay dark")
	t.check(src.contains("pigment_tex"), "wakes leave tide marks")
	t.check(src.contains("tone > 1.5"), "the print can be toned green")
	t.check(src.contains("speck"), "night leaves unexposed specks")
	var finish: String = FileAccess.get_file_as_string("res://shaders/look_cyanotype_finish.gdshader")
	t.check(finish.contains("brush"), "the coating is uneven")
	t.check(RenderLook.uses_finish_pass("cyanotype"), "the coating has a finish pass")
	t.check(RenderLook.uses_pigment_field("cyanotype"), "the print can read the pigment field")
	quit(t.finish())
