extends SceneTree

# BEAUTY_2000 1714 — a description wraps inside 45–70 characters.
# BEAUTY_2000 1755 — a birth, a death, and a first linger in italic.
# BEAUTY_2000 1756 — the guardian toast glows and carries a mark.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_story_toast")
	var narrow: float = PanelTheme.FONT_SANS.get_string_size("n".repeat(45), HORIZONTAL_ALIGNMENT_LEFT, -1, PanelTheme.SIZE_CAPTION).x
	var wide: float = PanelTheme.FONT_SANS.get_string_size("n".repeat(70), HORIZONTAL_ALIGNMENT_LEFT, -1, PanelTheme.SIZE_CAPTION).x
	var measure: float = PanelTheme.description_wrap_width()
	t.check(measure >= narrow and measure <= wide, "descriptions wrap between 45 and 70 characters")
	var story: Toast = Toast.create({
		"kind": "birth",
		"title": "A birth",
		"body": "A fry hatched.",
	})
	t.check(story.dwell >= 7.5, "a birth lingers")
	var body: Label = story.body_label()
	t.check(body != null and body.get_theme_font("font") == PanelTheme.FONT_SERIF_ITALIC, "the story is italic")
	var guard: Toast = Toast.create({
		"kind": "guardian",
		"title": "Guardian",
		"body": "The tank is quiet.",
	})
	t.check(guard.find_child("PortraitMark", true, false) != null, "the guardian has a mark")
	var chrome: StyleBoxFlat = guard.get_theme_stylebox("panel") as StyleBoxFlat
	t.check(chrome != null and chrome.shadow_size >= 12, "the guardian toast glows")
	story.free()
	guard.free()
	quit(t.finish())
