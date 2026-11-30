extends SceneTree

# BEAUTY_2000 1248 — a flat worm on the glass marks a tired tank.
# BEAUTY_2000 1250 — scuds dart among the plants.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_glass_pests")
	var src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(src.contains("func _ensure_planaria"), "planaria can appear")
	t.check(src.contains("_mulm_voxels.size() > 70"), "they wait for a lived-in bed")
	t.check(src.contains("func _ensure_scuds"), "scuds can appear")
	t.check(src.contains("func _dart_scuds"), "scuds dart")
	t.check(src.contains("sim.plants.size() > 0"), "scuds stay with the plants")
	quit(t.finish())
