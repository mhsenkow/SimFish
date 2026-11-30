extends SceneTree

# BEAUTY_2000 1601–1604 — the hero frame fills the glass, and the stand
# only enters wide windows.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_hero_frame")
	var wide: float = CameraController.stand_allowed_in_frame(7.0, CameraController.STAND_WORLD_REF, 1.9)
	var narrow: float = CameraController.stand_allowed_in_frame(7.0, CameraController.STAND_WORLD_REF, 1.05)
	t.check(wide > 0.2, "a wide window keeps a sliver of stand")
	t.check(narrow == 0.0, "a narrow window drops the stand")
	var loose: float = CameraController.hero_fit_radius(8.0, 4.0, 7.0, 50.0, 1.78, -0.175, 0.14, 0.68)
	var filled: float = CameraController.hero_fit_radius(8.0, 4.0, 7.0, 50.0, 1.78, -0.175, 0.14, 0.75)
	t.check(filled < loose, "a 75% fill sits closer than 68%")
	var src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(src.contains("const DEFAULT_YAW := -0.175"), "default yaw is about 10 degrees off front")
	t.check(src.contains("const HERO_TARGET_Y_FRAC := 0.48"), "the hero looks at mid-water")
	t.check(src.contains("section_pan"), "a long tank frames a section")
	t.check(src.contains("_ease_camera_target"), "panel recentring eases")
	t.check(src.contains("cfg.camera_fov = camera.fov"), "saved views keep the field of view")
	quit(t.finish())
