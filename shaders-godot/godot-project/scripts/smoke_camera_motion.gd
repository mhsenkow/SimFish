extends SceneTree

# BEAUTY_2000 1611–1620 — orbit coasts, keys ramp, the reset is a glide.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_camera_motion")
	var decay: float = CameraController.orbit_coast_decay(0.6)
	var v: float = 1.0
	for _i in 36:
		v = CameraController.damp_orbit_velocity(v, exp(-decay * (1.0 / 60.0)))
	t.check(absf(v) < 0.02, "a flick settles within about 0.6 s")
	var gain: float = 0.0
	for _i in 20:
		gain = CameraController.keyboard_orbit_gain(gain, true, 0.05)
	t.check(gain > 0.7, "held keys accelerate into the orbit")
	gain = CameraController.keyboard_orbit_gain(gain, false, 0.05)
	t.check(gain < 0.95, "releasing the keys eases off")
	var arc: Dictionary = CameraController.auto_orbit_arc(0.0, 0.2, 0.05, 0.0)
	var arc2: Dictionary = CameraController.auto_orbit_arc(0.0, 0.2, 0.05, PI)
	t.check(float(arc["yaw"]) > 0.0 and float(arc2["yaw"]) < 0.0, "auto-orbit reverses at the ends")
	t.check(CameraController.breathing_yaw(0.0, true) == 0.0, "reduced motion skips the idle breath")
	t.check(absf(CameraController.breathing_yaw(3.0, false)) <= deg_to_rad(0.31), "the breath stays under a third of a degree")
	t.approx(CameraController.motion_seconds(0.8, true), 0.15, "reduced motion shortens the glide")
	var small: float = CameraController.vessel_speed_scale(8.0, 3.0)
	var large: float = CameraController.vessel_speed_scale(22.0, 12.0)
	t.check(absf(small - large) < 0.5, "a small tank orbits about as easily as a large one")
	var stick: Vector2 = CameraController.gamepad_look_curve(Vector2(0.5, 0.0))
	t.check(stick.x < 0.5 and stick.x > 0.0, "the stick eases in from the dead zone")
	var shoved: Vector3 = CameraController.elastic_target(Vector3(40.0, 0.0, 0.0))
	t.check(shoved.x < 40.0 and shoved.x > CameraController.TARGET_MAX.x, "a shove past the edge springs back")
	quit(t.finish())
