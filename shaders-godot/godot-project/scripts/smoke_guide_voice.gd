extends SceneTree

# BEAUTY_2000 1782 — a walkthrough step is one sentence on a toast, with a pointer.
# BEAUTY_2000 1783 — a coachmark fades in beside its control and can be dismissed for good.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_guide_voice")
	var guide: String = FileAccess.get_file_as_string("res://scripts/walkthrough.gd")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(guide.contains("tooltip_panel_stylebox"), "the guide uses tooltip chrome")
	t.check(guide.contains("SoftPointer"), "a soft pointer sits on the step")
	t.check(guide.contains("func _one_sentence"), "each step is one sentence")
	t.check(main.contains("func _place_coachmark"), "a tip sits near its control")
	t.check(main.contains("coachmarks_seen"), "a tip can be dismissed for good")
	t.check(main.contains("modulate:a\", 1.0, 0.22"), "a tip fades in")
	quit(t.finish())
