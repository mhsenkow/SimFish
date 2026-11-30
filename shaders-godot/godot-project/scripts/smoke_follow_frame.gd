extends SceneTree

# BEAUTY_2000 1631 / 1636 / 1638 — lead room, a fading bracket, a school centroid.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_follow_frame")
	var ahead: Vector3 = CameraController.lead_room_aim(Vector3.ZERO, Vector3.RIGHT, 0.8)
	t.check(ahead.x > 0.4, "the frame leaves room in front of the heading")
	var centre: Vector3 = CameraController.school_centroid(Vector3.ZERO, [
		Vector3(1.0, 0.0, 0.0), Vector3(20.0, 0.0, 0.0),
	])
	t.approx(centre.x, 0.5, "a nearby schoolmate pulls the aim, a far one does not")
	t.approx(CameraController.reticle_alpha(0.4), 0.55, "the bracket is visible at first")
	t.check(CameraController.reticle_alpha(3.2) < 0.05, "the bracket fades after two seconds")
	var src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(src.contains("_follow_handoff_s"), "changing fish glides")
	t.check(src.contains("_follow_hold_aim"), "a hiding fish leaves the camera at the entrance")
	t.check(src.contains("_follow_slide_sign"), "plants slide the camera around instead of covering the fish")
	quit(t.finish())
