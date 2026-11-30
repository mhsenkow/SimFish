extends SceneTree

# BEAUTY_2000 1019 — a sick fish loses most of its shine.
# BEAUTY_2000 1029 — constellation dots lift at night.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_sick_stars")
	var fauna: String = FileAccess.get_file_as_string("res://shaders/fauna_mm_common.gdshaderinc")
	var fish: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	t.check(fauna.contains("sheen_keep = v_inst_custom.b >= 0.8 ? 0.3 : 1.0"), "sickness keeps thirty percent of the shine")
	t.check(fish.contains("func _tick_sick_sheen"), "low energy or high stress marks the fish")
	t.check(fish.contains("make_emissive(speck_col)"), "constellation dots can glow")
	t.check(fauna.contains("star_l > 0.88"), "pale dots lift when the moon is up")
	quit(t.finish())
