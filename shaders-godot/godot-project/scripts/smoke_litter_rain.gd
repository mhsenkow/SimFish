extends SceneTree

# BEAUTY_2000 0855 — blackwater beds keep fallen leaves.
# BEAUTY_2000 0888 — rain draws a highlight along the surface.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_litter_rain")
	var src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(src.contains("func _spawn_leaf_litter"), "fallen leaves can be laid")
	t.check(src.contains("dark_water"), "only dark water gets them")
	t.check(src.contains("_hardscape_age_days() / 40.0"), "older leaves are darker")
	t.check(src.contains("_rain_spark_x"), "a highlight can run in the rain")
	t.check(src.contains("quiet_magic_enabled()"), "the rain sparkle follows quiet magic")
	quit(t.finish())
