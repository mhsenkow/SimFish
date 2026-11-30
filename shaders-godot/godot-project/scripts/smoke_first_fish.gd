extends SceneTree

# BEAUTY_2000 1786 — a calm line while the tank settles.
# BEAUTY_2000 1787 — the first fish gets a toast and a short look.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_first_fish")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("The water is settling."), "the opening names the wait")
	t.check(main.contains("The first fish"), "the first fish is announced")
	t.check(main.contains("FollowMode.CINEMATIC"), "the camera looks at that fish")
	t.check(main.contains("func _on_creature_added"), "stocking is noticed")
	quit(t.finish())
