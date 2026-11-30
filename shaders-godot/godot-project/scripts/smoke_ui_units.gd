extends SceneTree

# BEAUTY_2000 1718 — a thin space sits between a number and its unit.
# BEAUTY_2000 1752 — a toast rises 8 px and fades out where it stands.
# BEAUTY_2000 1758 — cinema keeps ordinary toasts in the log.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_ui_units")
	var joined: String = PanelTheme.with_unit("0.12", "ppm")
	t.check(joined == "0.12" + PanelTheme.THIN_SPACE + "ppm", "ppm keeps a thin space")
	t.check(PanelTheme.THIN_SPACE == "\u2009", "the space is a thin space")
	var row: Dictionary = OnboardingLegibility.chemistry_row("nh3", 0.12, {})
	t.check(String(row.get("text", "")).contains(PanelTheme.with_unit("0.12", "ppm")), "chemistry uses it")
	t.check(is_equal_approx(Toast.RISE_PX, 8.0), "toasts rise 8 px")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("if show_toast and _cinema_active"), "cinema quiets ordinary toasts")
	quit(t.finish())
