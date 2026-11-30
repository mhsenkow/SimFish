extends SceneTree

# BEAUTY_2000 0245 — paper grain in the water is sampled along the current.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_grain_flow")
	var shader: String = FileAccess.get_file_as_string("res://shaders/look_watercolor.gdshader")
	t.check(shader.contains("(flow_s.rg - vec2(0.5)) * 0.01"), "grain shifts by flow times 0.01")
	t.check(shader.contains("mix(UV, stream_uv, clamp(water_like, 0.0, 1.0))"),
		"only the water region follows the current")
	t.check(shader.contains("fbm4(grain_uv * 16.0"), "granulation reads that shifted uv")
	quit(t.finish())
