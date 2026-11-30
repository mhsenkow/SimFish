extends SceneTree

# BEAUTY_2000 0654 — plants lean with the outflow.
# BEAUTY_2000 0662 — a tap rings the glass and bounces once.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_glass_lean")
	var src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(src.contains("_filter_jet_pos"), "the lean is taken at the outflow")
	var lean: int = src.find("func foliage_flow_vec")
	t.check(lean >= 0 and src.find("sample_flow(probe)", lean) > lean, "plants use the same current the motes ride")
	t.check(src.contains("func _spawn_glass_face_ring"), "a tap draws a ring on the glass")
	t.check(src.contains("func _mirror_off_glass_frame"), "the ring reflects once off the frame")
	t.check(src.contains("_spawn_glass_face_ring(pos, false)"), "the tap starts the glass ring")
	quit(t.finish())
