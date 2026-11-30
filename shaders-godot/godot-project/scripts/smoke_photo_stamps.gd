extends SceneTree

# BEAUTY_2000 0408 — ink photos stamp a red seal in the finish pass.
# BEAUTY_2000 0428 — woodblock photos stamp a vertical title cartouche.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_photo_stamps")
	var stamp: String = FileAccess.get_file_as_string("res://shaders/look_stamp.gdshaderinc")
	t.check(stamp.contains("uniform float stamp_seal = 0.0"), "seal is off until photo mode")
	t.check(stamp.contains("uniform float stamp_title = 0.0"), "cartouche is off until photo mode")
	t.check(stamp.contains("glyph_bits"), "initials are drawn as letters")
	var ink: String = FileAccess.get_file_as_string("res://shaders/look_watercolor_finish.gdshader")
	t.check(ink.contains("stamp_marks("), "ink finish draws the seal")
	var wood: String = FileAccess.get_file_as_string("res://shaders/look_woodblock_finish.gdshader")
	t.check(wood.contains("stamp_marks("), "woodblock finish draws the title")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("look_id == \"ink\""), "the seal is only the ink look")
	t.check(main.contains("look_id == \"woodblock\""), "the cartouche is only woodblock")
	quit(t.finish())
