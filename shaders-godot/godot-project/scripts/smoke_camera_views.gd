extends SceneTree

# BEAUTY_2000 1608 — each scenario can open on its own angle.
# BEAUTY_2000 1626 — a saved view shows a small picture first.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_camera_views")
	var cam: String = FileAccess.get_file_as_string("res://scripts/camera_controller.gd")
	var panel: String = FileAccess.get_file_as_string("res://scripts/camera_views_panel.gd")
	t.check(cam.contains("SCENARIO_HERO"), "scenarios have a hero angle")
	t.check(cam.contains("valli_jungle"), "a jungle tank has its own angle")
	t.check(panel.contains("func _refresh_slot_thumbs"), "saved views draw a thumbnail")
	t.check(panel.contains("_slot_thumbs"), "each slot has a picture")
	quit(t.finish())
