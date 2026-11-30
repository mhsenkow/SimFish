extends SceneTree

# BEAUTY_2000 1734 — the feed dock pulses once when the fish become hungry.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_feed_pulse")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("func _pulse_feed_dock"), "the dock can pulse")
	t.check(main.contains("not _feed_dock_was_hungry"), "it pulses on the change, not every refresh")
	t.check(main.contains("_feed_dock_was_hungry = hungry"), "hunger is remembered so it does not nag")
	t.check(main.contains("reduced_motion_enabled()"), "reduced motion skips the pulse")
	quit(t.finish())
