extends SceneTree

# BEAUTY_2000 0242 — the watercolor base is a pale wash; pigment supplies the life.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_water_wash")
	var shader: String = FileAccess.get_file_as_string("res://shaders/look_watercolor.gdshader")
	t.check(shader.contains("uniform float water_wash_thin : hint_range(0.0, 1.0) = 0.35"),
		"the wash thins to 0.35 by default")
	t.check(shader.contains("density *= mix(1.0, water_wash_thin, clamp(water_like, 0.0, 1.0));"),
		"only the water's own density is thinned")
	var pig := shader.find("pigment_gain > 0.001")
	var thin := shader.find("water_wash_thin, clamp(water_like")
	t.check(thin >= 0 and pig > thin, "the pale wash is in place before the pigment is added")
	quit(t.finish())
