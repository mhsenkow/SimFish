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
	quit(t.finish())
