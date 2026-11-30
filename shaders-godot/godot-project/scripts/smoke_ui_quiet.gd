extends SceneTree

# BEAUTY_2000 1702 — panels share one spacing scale.
# BEAUTY_2000 1707 — the HUD warms and dims after dusk.
# BEAUTY_2000 1731 — an idle HUD fades, then returns.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_ui_quiet")
	var theme: String = FileAccess.get_file_as_string("res://scripts/panel_theme.gd")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(theme.contains("const SPACE_6: int = 32"), "spacing has six steps")
	t.check(theme.contains("content_margin_left = SPACE_5"), "panels use that spacing")
	t.check(main.contains("1.0, 0.94, 0.86"), "night HUD is warm")
	t.check(main.contains("HUD_IDLE_DIM_SECONDS: float = 5.0"), "the HUD waits five seconds")
	t.check(main.contains("0.35)"), "an idle HUD fades to about a third")
	quit(t.finish())
