extends SceneTree

# BEAUTY_2000 1959 — a phone uses the lite look pass.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_mobile_lite")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var at: int = main.find("tier = maxi(tier, 1)")
	var body: String = main.substr(maxi(0, at - 180), 260)
	t.check(at >= 0, "painterly looks step down on a phone")
	t.check(body.contains("look_id != \"pixel\""), "pixel stays the full look")
	t.check(body.contains("tier = maxi(tier, 1)"), "other looks use the lite pass")
	var look: String = FileAccess.get_file_as_string("res://scripts/render_look.gd")
	t.check(look.contains("pass_shader_lite"), "a lite pass exists")
	quit(t.finish())
