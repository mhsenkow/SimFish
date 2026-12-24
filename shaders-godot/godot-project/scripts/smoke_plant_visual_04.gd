extends SceneTree

func _initialize() -> void:
	var failed: Array[String] = []
	var shared := FileAccess.get_file_as_string("res://shaders/foliage_light.gdshaderinc")
	TestSupport.check(failed, shared.contains("float crest = pow(1.0 - abs(dot(n, view_vs)), 2.0)")
			and shared.contains("upper * crest * sheen"),
		"the wet line is view-dependent and bounded to upper edges")
	for path in ["res://shaders/foliage.gdshader", "res://shaders/foliage_mm.gdshader"]:
		var source := FileAccess.get_file_as_string(path)
		TestSupport.check(failed, source.contains("iaq_leaf_light_read(")
				and source.contains("wet_sheen_strength, underside_tint"),
			"%s feeds its wet sheen to the shared leaf light" % path)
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
