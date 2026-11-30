extends SceneTree

# BEAUTY_2000 1961 — new motion checks reduced motion.
# BEAUTY_2000 1962 — a flash is either the player's shutter, and it stays soft.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_motion_audit")
	var files: Array[String] = [
		"res://scripts/world.gd",
		"res://scripts/tank_menu.gd",
		"res://scripts/toast.gd",
		"res://scripts/panel_theme.gd",
		"res://scripts/main.gd",
		"res://scripts/adopt_panel.gd",
		"res://scripts/onboarding_runtime.gd",
	]
	for path in files:
		var src: String = FileAccess.get_file_as_string(path)
		t.check(src.contains("reduced_motion_enabled"), path.get_file() + " checks reduced motion")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(main.contains("modulate.a = 0.42"), "the shutter flash stays under half white")
	t.check(main.contains("avoid_flashes()"), "the shutter can be skipped")
	t.check(world.contains("avoid_flashes()"), "a moment ring can stay soft")
	quit(t.finish())
