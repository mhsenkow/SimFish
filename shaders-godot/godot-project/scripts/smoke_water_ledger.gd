extends SceneTree

# BEAUTY_2000 0694 — water-column uniforms go through the shader uniform ledger.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_water_ledger")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world.contains("ShaderUniformLedger.write(water_mat, &\"heater_shimmer\""),
		"heater shimmer is registered")
	t.check(world.contains("ShaderUniformLedger.write(water_mat, &\"turbidity_cone\""),
		"the turbidity cone is registered")
	t.check(world.contains("ShaderUniformLedger.write(water_mat, &\"thermal_seam\""),
		"the thermal seam is registered")
	var mat := ShaderMaterial.new()
	ShaderUniformLedger.reset_for_test()
	ShaderUniformLedger.write(mat, &"turbidity_cone", 0.55)
	t.check(is_equal_approx(float(mat.get_shader_parameter("turbidity_cone")), 0.55),
		"the ledger still writes the uniform")
	mat.shader = null
	quit(t.finish())
