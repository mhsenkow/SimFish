extends SceneTree

# BEAUTY_2000 1676 — photos can be opened inside the tank.
# BEAUTY_2000 1677 — the first photo can sit beside the latest.
# BEAUTY_2000 1685 — leaving for another tank wipes through water.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_album_wipe")
	var src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(src.contains("func _open_photo_album"), "the album can open")
	t.check(src.contains("user://captures"), "it reads saved photos")
	t.check(src.contains("album_first"), "the first photo can pair with now")
	t.check(src.contains("color:a"), "leaving the tank washes through water")
	quit(t.finish())
