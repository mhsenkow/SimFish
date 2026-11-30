extends SceneTree

# BEAUTY_2000 1801 — interface clicks are short drops on a scale.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_ui_sfx")
	var sfx: GDScript = load("res://scripts/ui_sfx.gd") as GDScript
	t.check(sfx != null, "ui_sfx.gd loads")
	if sfx == null:
		quit(t.finish())
		return
	for kind in ["press", "hover", "toggle_on", "toggle_off", "open", "close", "error", "tick", "shutter", "look", "chime_info", "chime_good", "chime_care"]:
		var wav: AudioStreamWAV = sfx.make_stream(kind)
		t.check(wav != null and wav.data.size() > 32, "%s has a short sample" % kind)
	var press: AudioStreamWAV = sfx.make_stream("press")
	var err: AudioStreamWAV = sfx.make_stream("error")
	t.check(err.data.size() > press.data.size(), "an error tone lasts longer than a click")
	var src: String = FileAccess.get_file_as_string("res://scripts/panel_theme.gd")
	t.check(src.contains("_wire_ui_button"), "buttons share one click")
	t.check(src.contains("play(\"tick\")"), "sliders tick")
	var buses: String = FileAccess.get_file_as_string("res://default_bus_layout.tres")
	t.check(buses.contains("&\"UI\""), "there is a UI bus")
	var help: String = FileAccess.get_file_as_string("res://scripts/onboarding_legibility.gd")
	t.check(help.contains("Photo mode"), "help lists the photo keys")
	quit(t.finish())
