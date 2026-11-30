extends SceneTree

# BEAUTY_2000 1728 — scrolling lists fade at the top and bottom.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_scroll_fade")
	var theme: String = FileAccess.get_file_as_string("res://scripts/panel_theme.gd")
	t.check(theme.contains("func attach_list_fades"), "panels can fade a list")
	t.check(theme.contains("list_edge_fade.gdshader"), "the fade uses the edge shader")
	var render: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(render.contains("_mount_faded_tab"), "the render tabs fade")
	var settings: String = FileAccess.get_file_as_string("res://scripts/settings_panel.gd")
	t.check(settings.contains("attach_list_fades"), "the settings tabs fade")
	quit(t.finish())
