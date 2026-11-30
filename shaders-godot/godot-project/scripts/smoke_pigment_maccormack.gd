extends SceneTree

# BEAUTY_2000 0228 — MacCormack advection on the full-quality pigment tier only.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_maccormack")
	var shader: String = FileAccess.get_file_as_string("res://shaders/pigment_step.gdshader")
	t.check(shader.contains("uniform float maccormack = 1.0"), "MacCormack is a step uniform")
	t.check(shader.contains("prev_uv + vel_dep * dt * advect_gain"), "one backward lookup")
	t.check(shader.contains("clamp(corrected, lo, hi)"), "the correction is clamped")
	var field: Node = load("res://scripts/pigment_field.gd").new()
	root.add_child(field)
	await process_frame
	field.call("apply_tier", 0)
	var mat := _step_material(field)
	t.check(mat != null, "step material exists")
	if mat != null:
		t.approx(float(mat.get_shader_parameter("maccormack")), 1.0, "tier 0 keeps filaments", 0.001)
		field.call("apply_tier", 1)
		t.approx(float(mat.get_shader_parameter("maccormack")), 0.0, "tier 1 skips the extra lookup", 0.001)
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
