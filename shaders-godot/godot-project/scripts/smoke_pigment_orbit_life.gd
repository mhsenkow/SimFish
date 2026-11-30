extends SceneTree

# BEAUTY_2000 0234 — auto-orbit shortens pigment life to 6 s.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_orbit_life")
	var src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var life := src.substr(src.find("func _pigment_life_for_orbit"), 220)
	t.check(life.contains("_auto_orbit and AUTO_ORBIT_SPEED > 0.0"), "orbit speed gates the shorter life")
	t.check(life.contains("return 6.0"), "auto-orbit pigment lasts 6 s")
	t.check(life.contains("return 14.0"), "a still camera keeps the 14 s life")
	var field: Node = load("res://scripts/pigment_field.gd").new()
	root.add_child(field)
	await process_frame
	field.call("set_pigment_life", 6.0)
	var mat := _step_material(field)
	t.check(mat != null, "the step material exists")
	if mat != null:
		t.approx(float(mat.get_shader_parameter("pigment_life")), 6.0, "the shader life drops to 6 s", 0.001)
		field.call("set_pigment_life", 14.0)
		t.approx(float(mat.get_shader_parameter("pigment_life")), 14.0, "leaving orbit restores 14 s", 0.001)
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
