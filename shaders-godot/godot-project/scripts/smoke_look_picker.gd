extends SceneTree

# BEAUTY_2000 0498 — a die in the Look tab picks a look.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_look_picker")
	var look: String = RenderLook.look_of_the_day()
	t.check(RenderLook.LOOKS.has(look), "today names a real look")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var pick: Dictionary = RenderLook.random_choice(rng)
	t.check(RenderLook.LOOKS.has(String(pick.get("look", ""))), "a roll names a real look")
	var panel: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(panel.contains("_roll_surprise_look"), "the Look tab has a die")
	t.check(panel.contains("Highlight softness"), "highlight softness is a slider")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("ShaderUniformLedger.write(sm, &\"highlight_rolloff\""),
		"highlight softness goes through the uniform ledger")
	var menu: String = FileAccess.get_file_as_string("res://scripts/tank_menu.gd")
	t.check(not menu.contains("look_of_the_day"), "a shelf card does not name a look it is not using")
	var strings: String = FileAccess.get_file_as_string("res://assets/i18n/strings.csv")
	t.check(strings.contains("Thick paint and a soft stroke."), "look sentences are in the string table")
	quit(t.finish())
