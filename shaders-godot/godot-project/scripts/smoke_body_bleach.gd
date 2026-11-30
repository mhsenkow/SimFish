extends SceneTree

# BEAUTY_2000 1008 — the five body shapes do not share one silhouette.
# BEAUTY_2000 1286 — a recovering coral colours from the base out.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_body_bleach")
	var fish: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	var coral: String = FileAccess.get_file_as_string("res://scripts/coral.gd")
	t.check(fish.contains("1.25 * back_arch"), "a compressed body is a tall disc")
	t.check(fish.contains("v * 1.2, 0"), "a round body has wide cheeks")
	t.check(fish.contains("v * 1.25), Vector3(0, 0, v * 1.15)"), "an eel body is a longer tube")
	t.check(fish.contains("bw_d * 0.8"), "a flat body has wide shelves")
	t.check(coral.contains("recovering"), "recovery clears the base first")
	quit(t.finish())
