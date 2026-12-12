extends SceneTree

func _initialize() -> void:
	var failed: Array[String] = []
	for path in ["res://shaders/foliage.gdshader", "res://shaders/foliage_mm.gdshader"]:
		var source := FileAccess.get_file_as_string(path)
		TestSupport.check(failed, source.contains("wet_band") and source.contains("wet_view"),
			"%s has bounded view-dependent waterline sheen" % path)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/foliage_mm.gdshader")
	VoxelMat.register_foliage_mm(mat)
	VoxelMat.set_shader_perf_tier(2)
	TestSupport.check(failed, float(mat.get_shader_parameter("wet_sheen_strength")) <= 0.10,
		"lowest tier reduces wet sheen")
	VoxelMat.set_shader_perf_tier(0)
	TestSupport.check(failed, float(mat.get_shader_parameter("wet_sheen_strength")) >= 0.30,
		"full tier restores wet sheen")
	quit(TestSupport.report("smoke_plant_visual_04", failed))
