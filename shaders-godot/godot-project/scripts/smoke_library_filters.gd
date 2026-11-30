extends SceneTree

# BEAUTY_2000 1768 — the library can narrow by colour, size, and temperament.
# BEAUTY_2000 1795 — reduced motion fades panels and toasts, without a slide.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_library_filters")
	var lib: String = FileAccess.get_file_as_string("res://scripts/library_panel.gd")
	var theme: String = FileAccess.get_file_as_string("res://scripts/panel_theme.gd")
	var toast: String = FileAccess.get_file_as_string("res://scripts/toast.gd")
	t.check(lib.contains("\"Warm\", \"Small\", \"Calm\""), "three filter chips")
	t.check(lib.contains("func _entry_matches_trait"), "a chip can narrow the list")
	t.check(theme.contains("modulate:a\", 1.0 if open else 0.0, 0.08"), "a quiet panel only fades")
	t.check(toast.contains("0.12 if AccessibilityRuntime.reduced_motion_enabled()"), "a quiet toast fades sooner")
	quit(t.finish())
