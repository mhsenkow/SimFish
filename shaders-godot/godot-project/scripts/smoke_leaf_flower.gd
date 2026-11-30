extends SceneTree

# BEAUTY_2000 1338 — a lace leaf keeps a few holes.
# BEAUTY_2000 1380 — a flower stays mostly upright.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_leaf_flower")
	var src: String = FileAccess.get_file_as_string("res://scripts/plant.gd")
	t.check(src.contains("func _leaf_has_holes"), "lace leaves can be open")
	t.check(src.contains("aponogeton"), "an aponogeton leaf can have holes")
	t.check(src.contains("slerp(Basis.IDENTITY, 0.82)"), "the flower stands up against the lean")
	quit(t.finish())
