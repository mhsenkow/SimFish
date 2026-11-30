extends SceneTree

# BEAUTY_2000 0227 — a low-res solid mask, rewritten every 8 frames, damps
# pigment velocity where the classifier sees substrate or hardscape.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_solids")
	var step_src: String = FileAccess.get_file_as_string("res://shaders/pigment_step.gdshader")
	var solid_src: String = FileAccess.get_file_as_string("res://shaders/pigment_solid.gdshader")
	t.check(solid_src.contains("classify_bank"), "solid mask uses the region classifier")
	t.check(solid_src.contains("region_weights"), "hardscape weight comes from the shared regions")
	t.check(solid_src.contains("substrate"), "substrate is part of the solid mask")
	t.check(step_src.contains("uniform sampler2D solid_tex"), "step shader samples the solid mask")
	t.check(step_src.contains("vel *= (1.0 - enter) * (1.0 - solid_here)"), "velocity dies into solids")
	var field_src: String = FileAccess.get_file_as_string("res://scripts/pigment_field.gd")
	t.check(field_src.contains("SOLID_EVERY := 8"), "mask refreshes every 8 frames")
	var field: Node = (load("res://scripts/pigment_field.gd") as GDScript).new()
	root.add_child(field)
	await process_frame
	if field.has_method("solid_generation") and field.has_method("note_source"):
		var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.35, 0.28, 0.2))
		var tex := ImageTexture.create_from_image(img)
		field.call("note_source", tex)
		t.equals(int(field.call("solid_generation")), 1, "first frame writes the mask")
		for _i in 7:
			field.call("note_source", tex)
		t.equals(int(field.call("solid_generation")), 1, "seven frames keep the same mask")
		field.call("note_source", tex)
		t.equals(int(field.call("solid_generation")), 2, "the eighth frame rewrites the mask")
	else:
		t.check(false, "pigment field exposes the solid-mask cadence")
	field.queue_free()
	quit(t.finish())
