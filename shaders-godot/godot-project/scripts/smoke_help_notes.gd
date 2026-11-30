extends SceneTree

# BEAUTY_2000 1788 — help lists the keys with a small mark on each.
# BEAUTY_2000 1789 — a new version shows three changes.
# BEAUTY_2000 1790 — credits roll over the tank.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_help_notes")
	var src: String = FileAccess.get_file_as_string("res://scripts/onboarding_runtime.gd")
	t.check(src.contains("func _help_icon"), "help marks each control")
	t.check(src.contains("func maybe_show_whats_new"), "a new version can announce itself")
	t.check(src.contains("The shelf follows the hour."), "the note lists three changes")
	t.check(src.contains("A rested pointer names the fish."), "the note has a second change")
	t.check(src.contains("The guide speaks one sentence"), "the note has a third change")
	t.check(src.contains("func show_credits"), "credits can roll")
	t.check(src.contains("IBM Plex"), "the type is credited")
	quit(t.finish())
