extends SceneTree

# BEAUTY_2000 0256 — courtship and flare leave a wide accent bloom once a second.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_display")
	var src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	var at := src.find("0.28 * 3.0, accent_color, 0.2")
	var window := src.substr(maxi(at - 500, 0), 700)
	t.check(at >= 0, "the bloom uses three times the trail radius")
	t.check(window.contains("current_mode == Mode.COURT or _courtship_flare"),
		"courtship and flare both bloom")
	t.check(window.contains("_pigment_bloom_t = 1.0"), "the bloom fires once a second")
	t.check(window.contains("accent_color, 0.2"), "the bloom is the accent at strength 0.2")
	quit(t.finish())
