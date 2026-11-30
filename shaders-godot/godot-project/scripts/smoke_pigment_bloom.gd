extends SceneTree

# BEAUTY_2000 0248 — a bacterial bloom seeds milky green pigment and spreads it.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_bloom")
	var shader: String = FileAccess.get_file_as_string("res://shaders/pigment_step.gdshader")
	t.check(shader.contains("uniform float bacterial_bloom = 0.0"), "bloom is off in clear water")
	t.check(shader.contains("vec3(0.62, 0.74, 0.58) * clamp(bacterial_bloom, 0.0, 1.0) * 0.35"),
		"a bloom seeds milky pale green")
	t.check(shader.contains("diffusion * (1.0 + clamp(bacterial_bloom, 0.0, 1.0))"),
		"a bloom raises diffusion")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("\"bacterial_bloom\""), "the floor follows the water column")
	var field: Node = load("res://scripts/pigment_field.gd").new()
	root.add_child(field)
	await process_frame
	field.call("set_bacterial_bloom", 0.6)
	var mat := _step_material(field)
	t.check(mat != null, "the step material exists")
	if mat != null:
		t.approx(float(mat.get_shader_parameter("bacterial_bloom")), 0.6, "the buffer hears the bloom", 0.001)
		field.call("set_bacterial_bloom", 0.0)
		t.approx(float(mat.get_shader_parameter("bacterial_bloom")), 0.0, "clear water drops the milk", 0.001)
	field.free()
	quit(t.finish())


func _step_material(field: Node) -> ShaderMaterial:
	var view := field.get_node_or_null("PigmentA") as SubViewport
	if view == null or view.get_child_count() == 0:
		return null
	var rect := view.get_child(0) as CanvasItem
	if rect == null:
		return null
	return rect.material as ShaderMaterial
