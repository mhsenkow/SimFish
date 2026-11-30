extends SceneTree

# BEAUTY_2000 0233 — camera cuts clear the pigment and prewarm a fresh second.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_cuts")
	var src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var reset_at := src.find("func _reset_pigment_on_cut")
	t.check(reset_at >= 0, "cuts share one pigment reset")
	var reset := src.substr(reset_at, 700)
	t.check(reset.contains("call(\"clear\")"), "a cut clears the field")
	t.check(reset.contains("call(\"prewarm\", 1.0, flow_tex)"), "a cut prewarms one second")
	var preset := src.substr(src.find("func apply_camera_preset"), 500)
	t.check(preset.contains("_reset_pigment_on_cut()"), "presets reset pigment")
	var follow := src.substr(src.find("func follow_creature"), 800)
	t.check(follow.contains("_reset_pigment_on_cut()"), "a new follow target resets pigment")
	var leaving := src.substr(src.find("func clear_follow("), 400)
	t.check(leaving.contains("_reset_pigment_on_cut()"), "leaving a follow resets pigment")
	var photo := src.substr(src.find("func _on_photo_angle_jump"), 200)
	t.check(photo.contains("_photo_framing"), "photo jumps only reset while framing")
	t.check(photo.contains("_reset_pigment_on_cut()"), "a photo angle jump resets pigment")
	var recall := src.substr(src.find("func recall_camera_view_slot"), 800)
	t.check(recall.contains("_on_photo_angle_jump()"), "recalling a view is a photo angle jump")
	var proj := src.substr(src.find("func apply_camera_projection"), 2200)
	t.check(proj.contains("_on_photo_angle_jump()"), "projection snaps are photo angle jumps")
	quit(t.finish())
