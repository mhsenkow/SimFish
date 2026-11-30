extends SceneTree

# BEAUTY_2000 1855 — a dragged stone lags, then settles.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_touch_weight")
	var aqua: String = FileAccess.get_file_as_string("res://scripts/aquascape_controller.gd")
	t.check(aqua.contains("_drag_lag"), "a drag keeps a little lag")
	t.check(aqua.contains("spawn_substrate_dust"), "letting go puffs the bed")
	t.check(aqua.contains("scale * 0.15"), "undo shrinks the piece back down")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("player_placed"), "a placed stem can sink in")
	var audio: String = FileAccess.get_file_as_string("res://scripts/ambient_audio.gd")
	t.check(audio.contains("_sfx_count >= 8"), "event sounds stop at eight a second")
	var sim_src: String = FileAccess.get_file_as_string("res://scripts/sim_driver.gd")
	t.check(sim_src.contains("fade_moment"), "reduced motion fades instead of moving the camera")
	quit(t.finish())
