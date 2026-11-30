extends SceneTree

# BEAUTY_2000 0402 — ink keeps one vermilion and leaves the water empty.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_ink_look")
	var src: String = FileAccess.get_file_as_string("res://shaders/look_ink.gdshader")
	t.check(src.contains("ink_accent"), "one vermilion accent")
	t.check(src.contains("fauna_like"), "the accent stays on the fish")
	t.check(src.contains("stroke"), "edges become brush strokes")
	t.check(src.contains("empty_water"), "still water goes back to paper")
	t.check(src.contains("pigment_tex"), "wakes leave an ink wash")
	t.check(src.contains("plant_like"), "a leaf is a short stroke")
	t.check(src.contains("far_mist"), "the far room fades to paper")
	t.check(src.contains("ink_night_invert"), "night can invert the ink")
	t.check(RenderLook.uses_pigment_field("ink"), "ink can read the pigment field")
	quit(t.finish())
