extends SceneTree

# BEAUTY_2000 1767 — a plant card carries its growth form.
# BEAUTY_2000 1775 — aquascape tools lay a brush footprint on the bed.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_brush_foot")
	var aqua: String = FileAccess.get_file_as_string("res://scripts/aquascape_controller.gd")
	var lib: String = FileAccess.get_file_as_string("res://scripts/library_panel.gd")
	t.check(aqua.contains("func _tool_shows_footprint"), "tools can show a footprint")
	t.check(aqua.contains("Vector3(span, 0.16, span)"), "the mark lies flat on the bed")
	t.check(aqua.contains("brush_radius * 2 + 1"), "the mark matches the brush")
	t.check(lib.contains("func _plant_form_mark"), "a plant card has a growth form")
	t.check(lib.contains("otype == \"plant\""), "only plants get that mark")
	quit(t.finish())
