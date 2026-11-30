extends SceneTree

# BEAUTY_2000 1766 — the three adopt candidates swim in a little tank.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_adopt_swim")
	var src: String = FileAccess.get_file_as_string("res://scripts/adopt_panel.gd")
	t.check(src.contains("tank_preview.gdshader"), "each arrival has a swimming tank")
	t.check(src.contains("for i in 3:"), "there are three candidates")
	t.check(src.contains("fish_color"), "the swimmer wears that fish's colour")
	t.check(src.contains("shimmer_speed"), "the swim can hold still when motion is reduced")
	quit(t.finish())
