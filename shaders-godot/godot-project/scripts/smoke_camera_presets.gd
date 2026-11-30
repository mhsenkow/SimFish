extends SceneTree

# BEAUTY_2000 1628 — named lenses map to a vertical field of view.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_camera_presets")
	var wide: float = CameraController.fov_for_focal_mm(24.0)
	var normal: float = CameraController.fov_for_focal_mm(50.0)
	var tele: float = CameraController.fov_for_focal_mm(85.0)
	t.check(wide > normal and normal >= tele, "longer lenses see a narrower field")
	t.in_range(CameraController.fov_for_focal_mm(35.0), 36.0, 40.0, "35 mm is a natural lens")
	t.check(tele >= 20.0, "the longest lens stays inside the camera's fov floor")
	var src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(src.contains("\"corner\"") and src.contains("\"macro\"") and src.contains("\"room\""),
		"corner, macro, and room presets exist")
	t.check(src.contains("_glide_camera_to"), "presets glide instead of cutting")
	t.check(src.contains("_camera_views_open"), "number keys drive presets while the views panel is open")
	quit(t.finish())
