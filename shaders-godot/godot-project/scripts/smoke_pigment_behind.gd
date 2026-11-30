extends SceneTree

# BEAUTY_2000 0243 — pigment sits behind fish and leaves.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_behind")
	var shader: String = FileAccess.get_file_as_string("res://shaders/look_watercolor.gdshader")
	t.check(shader.contains("(1.0 - clamp(fauna_like, 0.0, 1.0)) * (1.0 - clamp(plant_like, 0.0, 1.0))"),
		"pigment fades over fish and plants")
	t.check(shader.contains("pigment_gain * clamp(water_like, 0.0, 1.0) * behind"),
		"the wash still only lands in the water")
	quit(t.finish())
