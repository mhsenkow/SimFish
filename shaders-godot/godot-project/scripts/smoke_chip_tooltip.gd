extends SceneTree

# BEAUTY_2000 1733 — each chip tooltip is one sentence plus a hint of what to do.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_chip_tooltip")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var body: String = main.substr(main.find("func _chip_tooltip"))
	body = body.substr(0, body.find("func _chip_shape_glyph"))
	var keys: PackedStringArray = ["state", "mood", "water", "alert", "fish", "shrimp", "snails", "flora", "morphs"]
	for key in keys:
		var at: int = body.find("\"%s\":" % key)
		var line: String = body.substr(at, 180)
		t.check(line.contains("This is") or line.contains("Something in"), "%s states the reading" % key)
		t.check(line.contains("Tap "), "%s says what to do" % key)
	quit(t.finish())
