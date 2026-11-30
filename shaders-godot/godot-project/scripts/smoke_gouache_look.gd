extends SceneTree

# BEAUTY_2000 0412 — gouache stays matte and opaque.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_gouache_look")
	var src: String = FileAccess.get_file_as_string("res://shaders/look_gouache.gdshader")
	t.check(src.contains("0.85"), "highlights are held down")
	t.check(src.contains("vec3(0.10)"), "blacks are lifted")
	t.check(src.contains("floor(hue * 12.0"), "hue snaps to twelve families")
	t.check(src.contains("band_y"), "water is stacked bands")
	t.check(src.contains("caustic"), "bright water becomes a flat shape")
	t.check(src.contains("l_ul"), "thick paint catches a light edge")
	var finish: String = FileAccess.get_file_as_string("res://shaders/look_gouache_finish.gdshader")
	t.check(finish.contains("0.06"), "brush streaks stay within a few percent")
	var look: Dictionary = RenderLook.entry("gouache")
	var presets: Dictionary = look.get("presets", {})
	t.check(presets.has("travel_poster"), "a travel poster bundle exists")
	t.check(presets.has("childrens_book"), "a children's book bundle exists")
	t.check(RenderLook.uses_finish_pass("gouache"), "brush streaks have a finish pass")
	quit(t.finish())
