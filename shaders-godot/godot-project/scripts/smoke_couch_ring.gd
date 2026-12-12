extends SceneTree

# BEAUTY_2000 1793 — a gamepad focus ring is visible on every panel button.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_couch_ring")
	PanelTheme.set_couch_focus(false)
	var host := Control.new()
	root.add_child(host)
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.set_meta("couch_was_none", true)
	host.add_child(btn)
	PanelTheme.apply_couch_focus_tree(host, true)
	t.check(btn.focus_mode == Control.FOCUS_ALL, "a pad can land on the button")
	t.check(btn.has_theme_stylebox_override("focus"), "the focus ring is drawn")
	var ring := btn.get_theme_stylebox("focus") as StyleBoxFlat
	t.check(ring != null and ring.border_width_left == 2, "the ring is a visible border")
	# Factory actions must stay keyboard-reachable after pad idle (QA 15).
	var primary := PanelTheme.make_primary_button("Apply")
	host.add_child(primary)
	PanelTheme.apply_couch_focus_tree(host, true)
	PanelTheme.apply_couch_focus_tree(host, false)
	t.check(primary.focus_mode == Control.FOCUS_ALL,
		"primary button stays FOCUS_ALL after couch on→off")
	t.check(btn.focus_mode == Control.FOCUS_NONE,
		"chrome with couch_was_none restores FOCUS_NONE after pad idle")
	PanelTheme.set_couch_focus(false)
	host.free()
	quit(t.finish())
