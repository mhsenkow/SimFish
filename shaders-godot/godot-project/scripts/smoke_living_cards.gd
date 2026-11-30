extends SceneTree

# BEAUTY_2000 1742 — a saved tank card keeps its photo and a slow water shimmer.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_living_cards")
	var shader: String = FileAccess.get_file_as_string("res://shaders/tank_preview.gdshader")
	t.check(shader.contains("uniform float photo_mix"), "a photo can sit in the water shader")
	t.check(shader.contains("texture(TEXTURE, UV)"), "the card uses its thumbnail")
	t.check(shader.contains("uniform float shimmer_speed = 1.0"), "the shader default stays calm")
	var menu: String = FileAccess.get_file_as_string("res://scripts/tank_menu.gd")
	t.check(menu.contains("func _living_photo"), "a saved card gets the living photo")
	t.check(menu.contains("photo_mix"), "the photo is mixed in")
	quit(t.finish())
