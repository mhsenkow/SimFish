extends SceneTree

# The Settings tab row fits every tab at the usual 16:9 panel width, so
# "Advanced" is never hidden behind the tab scroll arrows. The panel measures
# about 493 px there; this is its width inside the side padding.

const CONTENT_W: float = 493.0 - 2.0 * 16.0 - 2.0


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_settings_tabs")
	var src: String = FileAccess.get_file_as_string("res://scripts/settings_panel.gd")
	t.check(src.contains("PanelTheme.compact_tabs(_settings_tabs)"), "the Settings tabs use the compact row")
	var tabs := TabContainer.new()
	PanelTheme.compact_tabs(tabs)
	# Match SETTINGS_TABS short titles shipped in settings_panel.gd.
	for title in ["Tank", "Stock", "Env", "Fauna", "AI", "Access", "Adv"]:
		var page := Control.new()
		page.name = title
		tabs.add_child(page)
	tabs.size = Vector2(CONTENT_W, 200.0)
	root.add_child(tabs)
	for _i in 3:
		await process_frame
	t.check(not tabs.get_tab_bar().get_offset_buttons_visible(), "all seven tabs fit without scroll arrows")
	tabs.queue_free()
	var cfg := root.get_node("TankConfig")
	var saved := [cfg.calm_mode, cfg.reduced_motion, cfg.moments_camera]
	cfg.calm_mode = false
	cfg.reduced_motion = false
	cfg.moments_camera = true
	var panel: PanelContainer = load("res://scripts/settings_panel.gd").new()
	root.add_child(panel)
	var calm: CheckBox = panel.get("_calm_check")
	calm.button_pressed = true
	t.check(cfg.calm_mode and cfg.reduced_motion and not cfg.moments_camera,
		"Calm quiets motion and the moment camera")
	panel.call("_pull_from_config")
	calm.button_pressed = false
	t.check(not cfg.calm_mode and not cfg.reduced_motion and cfg.moments_camera,
		"refreshing Settings preserves the choices from before Calm")
	t.check(not panel.get("_reduced_motion_check").button_pressed and
		panel.get("_moments_camera_check").button_pressed, "restored checkboxes match the settings")
	panel.queue_free()
	cfg.calm_mode = saved[0]
	cfg.reduced_motion = saved[1]
	cfg.moments_camera = saved[2]
	await process_frame
	quit(t.finish())
