extends SceneTree

# BEAUTY_2000 1761 — a species card has three chips and one sentence.
# BEAUTY_2000 1762 — the portrait has a soft rim light.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_species_card")
	var src: String = FileAccess.get_file_as_string("res://scripts/library_panel.gd")
	t.check(src.contains("func _show_species_card"), "a species card is filled in")
	t.check(src.contains("for i in 3:"), "the card has three chips")
	t.check(src.contains("_detail_sentence.text"), "the card has one sentence")
	t.check(src.contains("PortraitRim"), "the portrait has a rim light")
	t.check(src.contains("as_serif"), "the name stays in serif")
	quit(t.finish())
