extends SceneTree

func _initialize() -> void:
	var failed: Array[String] = []
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/foliage_mm.gdshader")
	VoxelMat.register_foliage_mm(mat)
	VoxelMat.set_shader_perf_tier(0)
	VoxelMat.update_foliage_golden_hour(0.8, Vector3(1, -1, 0), false)
	TestSupport.check(failed, is_equal_approx(float(mat.get_shader_parameter("golden_hour")), 0.8),
		"full tier receives dawn/dusk rim")
	VoxelMat.update_foliage_golden_hour(0.8, Vector3(1, -1, 0), true)
	TestSupport.check(failed, float(mat.get_shader_parameter("golden_hour")) < 0.35,
		"reduced setting restrains rim")
	VoxelMat.set_shader_perf_tier(2)
	VoxelMat.update_foliage_golden_hour(0.8, Vector3(1, -1, 0), false)
	TestSupport.check(failed, is_zero_approx(float(mat.get_shader_parameter("golden_hour"))),
		"lowest tier disables rim")
	var shared := FileAccess.get_file_as_string("res://shaders/foliage_light.gdshaderinc")
	TestSupport.check(failed, shared.contains("golden * lit"), "golden hour warms only the lit side")
	for path in ["res://shaders/foliage.gdshader", "res://shaders/foliage_mm.gdshader"]:
		var source := FileAccess.get_file_as_string(path)
		TestSupport.check(failed, source.contains("iaq_leaf_light_read(")
				and source.contains("foliage_light_dir, golden_hour,"),
			"%s feeds its lamp direction and golden hour to the shared leaf light" % path)
	quit(TestSupport.report("smoke_plant_visual_13", failed))
