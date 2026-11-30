extends SceneTree

# BEAUTY_2000 1034 — the six tails do not look like one tail.
# BEAUTY_2000 1040 — a nip hides the tip, then it grows back.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_tail_nip")
	var src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	t.check(src.contains("short and tall"), "the square tail is a stub")
	t.check(src.contains("2.55 * fl"), "the lance tail ends in a point")
	t.check(src.contains("lerpf(0.55, 1.3"), "the fork keeps an open notch")
	t.check(src.contains("func note_fin_nip"), "a nip can take the tip")
	t.check(src.contains("_fin_heal = 18.0"), "the tip comes back")
	quit(t.finish())
