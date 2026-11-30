extends SceneTree

# BEAUTY_2000 0466 — cyanotype photos can draw litre dimension lines.
# BEAUTY_2000 0468 — cyanotype photos can name the three largest fish.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_photo_notes")
	var stamp: String = FileAccess.get_file_as_string("res://shaders/look_stamp.gdshaderinc")
	t.check(stamp.contains("uniform float stamp_measure = 0.0"), "measure stays off")
	t.check(stamp.contains("uniform float stamp_labels = 0.0"), "labels stay off")
	t.check(stamp.contains("letter == 35"), "litre digits have glyphs")
	var cy: String = FileAccess.get_file_as_string("res://shaders/look_cyanotype.gdshader")
	t.check(cy.contains("measure_marks("), "cyanotype draws the notes")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("look_id == \"cyanotype\""), "notes are only the cyanotype look")
	t.check(main.contains("text = \"Measure\""), "photo mode offers the measure option")
	t.check(main.contains("text = \"Labels\""), "photo mode offers specimen labels")
	quit(t.finish())
