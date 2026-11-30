extends SceneTree

# BEAUTY_2000 0984 — the room lamp adds a warm fill on the near pane.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_room_fill")
	var glass: String = FileAccess.get_file_as_string("res://shaders/glass.gdshader")
	t.check(glass.contains("global uniform float iaq_room_light"), "the glass reads the room lamp")
	t.check(glass.contains("vec3(1.0, 0.78, 0.52)"), "the fill is warm")
	t.check(glass.contains("frontish * clamp(iaq_room_light"), "it lands on the near pane")
	quit(t.finish())
