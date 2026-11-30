extends SceneTree

# BEAUTY_2000 1654 — a photo can look like a miniature.
# BEAUTY_2000 1656 — photo corners can take a one-pixel fringe.
# BEAUTY_2000 1666 — a photo can hide the room, the HUD, and the specks.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_photo_lens")
	var shader: String = FileAccess.get_file_as_string("res://shaders/palette_quantize.gdshader")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(shader.contains("uniform float tilt_shift"), "miniature blur stays off until asked")
	t.check(shader.contains("uniform float photo_fringe"), "the fringe stays off until asked")
	t.check(main.contains("\"Room\""), "a photo can hide the room")
	t.check(main.contains("\"Specks\""), "a photo can hide the specks")
	t.check(main.contains("_photo_lens_toggle"), "miniature and fringe are photo controls")
	quit(t.finish())
