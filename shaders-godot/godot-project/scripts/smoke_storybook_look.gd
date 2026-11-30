extends SceneTree

# BEAUTY_2000 0452 — a storybook shadow leans blue and sits darker.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_storybook_look")
	var src: String = FileAccess.get_file_as_string("res://shaders/look_storybook.gdshader")
	t.check(src.contains("* 0.75"), "the shadow is a quarter darker")
	t.check(src.contains("-0.349"), "the shadow turns toward blue")
	t.check(src.contains("water_like > 0.5"), "water keeps no outline")
	t.check(src.contains("0.28, 0.16, 0.08"), "hardscape lines are brown")
	t.check(src.contains("blob"), "water carries a few pale shapes")
	t.check(src.contains("diamond"), "highlights can become stars")
	t.check(src.contains("px * 8.0"), "lit areas wear a soft glow")
	t.check(src.contains("gouache"), "the room is painted flat")
	t.check(src.contains("look_time * 8.0"), "the line can boil at eight frames")
	var paired: Dictionary = RenderLook.BUNDLES.get("storybook", {})
	t.check(String(paired.get("film_stock", "")) == "ghibli", "storybook pairs with the ghibli stock")
	quit(t.finish())
