extends SceneTree

# BEAUTY_2000 1769 — a chronicle page opens with a date, a picture, and one line.
# BEAUTY_2000 1770 — the mind panel uses the same three-chip card.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_journal_card")
	var chronicle: String = FileAccess.get_file_as_string("res://scripts/chronicle_panel.gd")
	var mind: String = FileAccess.get_file_as_string("res://scripts/mind_panel.gd")
	t.check(chronicle.contains("_journal_date"), "a chapter has a date")
	t.check(chronicle.contains("_journal_pic"), "a chapter has a small picture")
	t.check(chronicle.contains("func _first_sentence"), "a chapter opens with one line")
	t.check(mind.contains("func _fill_mind_card"), "the mind panel has a card")
	t.check(mind.contains("for _i in 3:"), "the mind card has three chips")
	quit(t.finish())
