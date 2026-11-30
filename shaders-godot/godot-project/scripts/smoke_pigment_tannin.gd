extends SceneTree

# BEAUTY_2000 0247 — blackwater keeps a sepia stain that the fade cannot clear.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_tannin")
	var shader: String = FileAccess.get_file_as_string("res://shaders/pigment_step.gdshader")
	t.check(shader.contains("uniform float tannin = 0.0"), "tannin is off until the water is stained")
	t.check(shader.contains("max(p.rgb, vec3(0.18, 0.10, 0.045) * clamp(tannin, 0.0, 1.0) * water)"),
		"a sepia floor is restored after the fade")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("world.get(\"tannins\")) * 1.2"), "the floor follows the water's tannin ramp")
	var field: Node = load("res://scripts/pigment_field.gd").new()
	root.add_child(field)
	await process_frame
	field.call("set_tannin", 0.85)
	var mat := _step_material(field)
	t.check(mat != null, "the step material exists")
	if mat != null:
		t.approx(float(mat.get_shader_parameter("tannin")), 0.85, "blackwater seeds the buffer", 0.001)
		field.call("set_tannin", 0.0)
		t.approx(float(mat.get_shader_parameter("tannin")), 0.0, "clear water drops the stain", 0.001)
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
