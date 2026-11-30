extends SceneTree

# BEAUTY_2000 1754 — info, good news, and care use the theme accent colours.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_toast_kinds")
	t.check(Toast.LEVEL_ACCENT[Toast.Level.INFO] == PanelTheme.ACCENT_INFO, "info uses the info accent")
	t.check(Toast.LEVEL_ACCENT[Toast.Level.GOOD] == PanelTheme.ACCENT_GOOD, "good news uses the good accent")
	t.check(Toast.LEVEL_ACCENT[Toast.Level.WARN] == PanelTheme.ACCENT_CARE, "care uses the care accent")
	t.check(PanelTheme.ACCENT_INFO != PanelTheme.ACCENT_GOOD, "info and good news differ")
	t.check(PanelTheme.ACCENT_GOOD != PanelTheme.ACCENT_CARE, "good news and care differ")
	quit(t.finish())
