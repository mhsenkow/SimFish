extends SceneTree

# BEAUTY_2000 1730 — a modal dims and blurs the tank, except on the lowest tier.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_modal_scrim")
	var shader: String = FileAccess.get_file_as_string("res://shaders/modal_scrim.gdshader")
	t.check(shader.contains("hint_screen_texture"), "the scrim blurs the tank")
	t.check(shader.contains("1.0 - dim"), "the scrim darkens what it blurs")
	var theme: String = FileAccess.get_file_as_string("res://scripts/panel_theme.gd")
	t.check(theme.contains("func apply_modal_scrim"), "modals use the scrim helper")
	t.check(theme.contains(">= 2"), "the lowest tier stays a flat dim")
	quit(t.finish())
