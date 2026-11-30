extends SceneTree

# BEAUTY_2000 1769 (reverted) — a chronicle page opens on its title and prose.
# A date-and-first-line strip over a placeholder picture repeated the day the
# title already gives.
# BEAUTY_2000 1770 — the mind panel uses the same three-chip card.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_journal_card")
	var chronicle: String = FileAccess.get_file_as_string("res://scripts/chronicle_panel.gd")
	var mind: String = FileAccess.get_file_as_string("res://scripts/mind_panel.gd")
	t.check(not chronicle.contains("tank_preview.gdshader"), "a chapter has no stand-in picture")
	t.check(not chronicle.contains("func _first_sentence"), "the opening line is not repeated above the title")
	t.check(mind.contains("func _fill_mind_card"), "the mind panel has a card")
	t.check(mind.contains("for _i in 3:"), "the mind card has three chips")
	quit(t.finish())
