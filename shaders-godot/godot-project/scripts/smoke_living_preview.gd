extends SceneTree

# BEAUTY_2000 1729 — Look, Light, and Water each show a living preview that follows the setting.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_living_preview")
	var frame := PanelTheme.make_living_preview(Color(1, 0, 0), 1.0, 48.0)
	PanelTheme.retint_living_preview(frame, Color(0, 0.8, 0.4))
	var water := frame.get_child(0) as CanvasItem
	var mat := water.material as ShaderMaterial
	var fish: Color = mat.get_shader_parameter("fish_color")
	t.check(is_equal_approx(fish.g, 0.8), "a setting change retints the preview")
	var look: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(look.contains("make_living_preview(_look_accent()"), "Look shows a preview")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("_light_preview_accent()"), "Light shows a preview")
	t.check(main.contains("_water_preview_accent()"), "Water shows a preview")
	frame.free()
	quit(t.finish())
