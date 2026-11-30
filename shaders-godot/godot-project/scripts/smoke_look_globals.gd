extends SceneTree

# BEAUTY_2000 #0304. The look globals exist and start flat for the pixel look.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_look_globals")
	var flat: Variant = ProjectSettings.get_setting("shader_globals/iaq_look_flat")
	var look_id: Variant = ProjectSettings.get_setting("shader_globals/iaq_look_id")
	t.check(flat is Dictionary, "iaq_look_flat is a shader global")
	t.check(look_id is Dictionary, "iaq_look_id is a shader global")
	if flat is Dictionary:
		t.approx(float((flat as Dictionary).get("value", -1.0)), 0.0, "iaq_look_flat defaults to 0")
	var project := FileAccess.get_file_as_string("res://project.godot")
	var globals := project.split("[shader_globals]", false, 1)
	t.check(globals.size() == 2, "project has a shader_globals block")
	if globals.size() == 2:
		var block := globals[1].split("[", false, 1)[0]
		t.check(not block.contains("#"), "shader_globals has no comments")
	quit(t.finish())
