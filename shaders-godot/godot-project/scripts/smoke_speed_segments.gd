extends SceneTree

# BEAUTY_2000 1736 — pause, 1×, 2× and 4× are one small segmented control.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_speed_segments")
	var hud: Control = load("res://scripts/mobile_hud.gd").new()
	root.add_child(hud)
	await process_frame
	var raw: Variant = hud.get("_speed_btns")
	t.check(raw is Dictionary, "the speed steps exist")
	if raw is Dictionary:
		var steps: Dictionary = raw
		t.check(steps.has(1.0), "1× is a segment")
		t.check(steps.has(2.0), "2× is a segment")
		t.check(steps.has(4.0), "4× is a segment")
		t.check(not steps.has(16.0), "16× is not on this control")
	var row: HBoxContainer = hud.get("_speed_container")
	t.check(row != null, "the speed row exists")
	if row != null:
		t.check(row.get_theme_constant("separation") == 0, "the segments sit together")
	var pause_btn: Button = hud.get("_pause_btn")
	t.check(pause_btn != null and String(pause_btn.get_meta("segment_edge")) == "left", "pause is the first segment")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("TimeAuthority.push_pause(_sim, \"walkthrough\")"),
		"guided setup pauses through TimeAuthority")
	var resume_i: int = main_src.find("func wt_pause_sim")
	t.check(resume_i >= 0 and main_src.substr(resume_i, 400).contains(
			"TimeAuthority.pop_pause(_sim, \"walkthrough\")"),
		"guided setup resume clears the walkthrough pause latch")
	var scale_i: int = main_src.find("func _set_time_scale")
	t.check(scale_i >= 0 and main_src.substr(scale_i, 500).contains(
			"TimeAuthority.pop_pause(_sim, \"walkthrough\")"),
		"choosing a speed clears a walkthrough pause")
	hud.free()
	quit(t.finish())
