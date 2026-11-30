extends SceneTree

# BEAUTY_2000 0758 — a backlight rims fish and leaves, one pixel in the pixel look.
# BEAUTY_2000 0769 — a sleeping fish loses a little colour.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_rim_sleep")
	var fauna: String = FileAccess.get_file_as_string("res://shaders/fauna_mm_common.gdshaderinc")
	var leaves: String = FileAccess.get_file_as_string("res://shaders/foliage_light.gdshaderinc")
	var fish: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	t.check(fauna.contains("rim_pow = iaq_look_id < 0.5 ? 8.0 : 2.0"), "the pixel look keeps a thin fish rim")
	t.check(leaves.contains("leaf_edge"), "a backlit leaf gets an edge")
	t.check(fauna.contains("floor(v_inst_custom.a) >= 13.5"), "sleep dulls the body")
	t.check(fish.contains("q = 14"), "sleep is the quiet level the shader reads")
	quit(t.finish())
