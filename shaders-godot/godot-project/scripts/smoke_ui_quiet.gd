extends SceneTree

# BEAUTY_2000 1702 — panels share one spacing scale.
# BEAUTY_2000 1707 — the HUD warms and dims after dusk.
# BEAUTY_2000 1731 — an idle HUD fades, then returns.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_ui_quiet")
	var theme: String = FileAccess.get_file_as_string("res://scripts/panel_theme.gd")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var cfg: String = FileAccess.get_file_as_string("res://scripts/tank_config.gd")
	var inbox: String = FileAccess.get_file_as_string("res://scripts/comms_inbox.gd")
	t.check(theme.contains("const SPACE_6: int = 32"), "spacing has six steps")
	t.check(theme.contains("content_margin_left = SPACE_4"), "panels use that spacing")
	var panel := PanelContainer.new()
	PanelTheme.apply_panel_chrome(panel)
	var chrome := panel.get_theme_stylebox("panel") as StyleBoxFlat
	t.check(chrome != null and chrome.content_margin_left <= 18.0,
		"side padding leaves the Settings tab row its width")
	panel.free()
	t.check(main.contains("1.0, 0.94, 0.86"), "night HUD is warm")
	t.check(main.contains("HUD_IDLE_DIM_SECONDS: float = 5.0"), "the HUD waits five seconds")
	t.check(main.contains("0.35)"), "an idle HUD fades to about a third")
	# Quiet / calm / reduced-motion flags must stay wired (coverage gap fix).
	t.check(cfg.contains("sentience_voice_off"), "Quiet mode flag is saved")
	t.check(cfg.contains("calm_mode"), "calm mode flag is saved")
	t.check(cfg.contains("reduced_motion"), "reduced motion flag is saved")
	t.check(inbox.contains("func allows_toast"),
		"comms inbox exposes allows_toast for Quiet gating")
	t.check(main.contains("_comms_quiet_active") and main.contains("sentience_voice_off"),
		"main respects Quiet mode for ambient chrome")
	quit(t.finish())
