extends SceneTree

# Headless compile+run check for tank shelf UI and scenario picker modal.


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_menu_ui")
	var menu_scene: PackedScene = load("res://tank_menu.tscn")
	if menu_scene == null:
		push_error("[smoke_menu_ui] failed to load tank_menu.tscn")
		quit(1)
		return
	var menu: Control = menu_scene.instantiate() as Control
	if menu == null:
		push_error("[smoke_menu_ui] failed to instantiate tank menu")
		quit(1)
		return
	root.add_child(menu)
	await process_frame
	await process_frame
	# A long saved name must not force the shelf wider than a phone.
	var grid: GridContainer = menu.get_node("Scroll/Grid")
	grid.add_child(menu.call("_make_card", {"slot": 999,
		"name": "A very long aquarium name with a thriving shrimp colony"}))

	if menu.get_node_or_null("TopBarShell") == null:
		push_error("[smoke_menu_ui] TopBarShell missing")
		quit(1)
		return

	var picker := ScenarioPicker.new()
	menu.add_child(picker)
	await process_frame
	await process_frame
	for dimensions in [Vector2i(1152, 648), Vector2i(390, 844), Vector2i(900, 600)]:
		root.size = dimensions
		root.content_scale_size = dimensions
		for i in 6:
			await process_frame
		var viewport_rect := Rect2(Vector2.ZERO, Vector2(dimensions))
		var primary: Button = menu.get("_new_btn")
		t.check(viewport_rect.encloses(primary.get_global_rect()),
			"New tank stays on screen at %s" % dimensions)
		var close: Button = PanelTheme.find_header_close(picker)
		t.check(close != null and viewport_rect.encloses(close.get_global_rect()),
			"template close stays on screen at %s" % dimensions)
		var panel: PanelContainer = picker.get("_panel")
		t.check(viewport_rect.encloses(panel.get_global_rect()),
			"template panel fits at %s" % dimensions)
		var template_grid: GridContainer = picker.get("_template_grid")
		t.equals(template_grid.columns, 1 if dimensions.x < 640 else (3 if dimensions.x >= 1000 else 2),
			"template columns adapt after resizing")
		var metrics: Dictionary = menu.call("_grid_metrics")
		t.check(float(metrics.card_w) <= dimensions.x - 32,
			"shelf card floor fits the viewport")
	# Recommended doorway + Browse toggle (ONBOARDING #14). Prefer the
	# member so tr() label changes do not flake the discoverability gate.
	var browse: Button = picker.get("_browse_btn") as Button
	if browse == null:
		for child in picker.find_children("*", "Button", true, false):
			if String(child.text).begins_with("Browse"):
				browse = child
				break
	if t.check(browse != null, "all templates remain discoverable"):
		t.equals((picker.get("_template_grid") as GridContainer).get_child_count(),
			3, "recommended view is the default doorway")
		browse.pressed.emit()
		await process_frame
		t.equals((picker.get("_template_grid") as GridContainer).get_child_count(),
			ScenarioPicker.SCENARIOS.size(), "browse shows every template exactly once")
		var filters: Dictionary = picker.get("_filter_buttons")
		var search: LineEdit = picker.get("_search_box")
		var reset: Button = picker.get("_reset_search")
		var cards: GridContainer = picker.get("_template_grid")
		filters["Sculptures"].pressed.emit()
		var searches := {
			"lotus lamp": ["crane_marsh"],
			"bronze snail": ["bronze_grotto"],
			"EASY mystery_snail moss": ["bronze_grotto"],
			"chili rasbora dawn": ["crane_marsh"],
			"hard lotus lamp": [],
			"unmatched ornament": [],
		}
		for query in searches:
			search.text = query
			search.text_changed.emit(query)
			await process_frame
			var matches: Array[String] = []
			for card: Control in cards.get_children():
				if card.visible:
					matches.append(card.get_meta("scenario").id)
			var expected: Array = searches[query]
			t.equals(matches, expected, "sculpture search for %s" % query)
			t.equals(reset.visible, expected.is_empty(), "reset offered for empty results")
		reset.pressed.emit()
		await process_frame
		t.check(search.text.is_empty() and cards.get_children().all(func(c: Control): return c.visible),
			"reset clears both category and search")

		browse.pressed.emit()
		await process_frame
		t.equals((picker.get("_template_grid") as GridContainer).get_child_count(),
			3, "recommended view restores without duplicate cards")
		var rows: Array = picker.get("_size_rows")
		var caption: String = rows[0][0].text
		var roster: String = rows[0][3].text
		picker.call("_set_size_scale", 1.2)
		t.check(rows[0][3].text != roster, "changing size updates recommended stocking")
		t.check(rows[0][0].text != caption,
			"size selection updates captions after switching template views")
		picker.call("_set_size_scale", 1.0)
	# Empty-shelf hero must offer Templates + Guided when copy mentions them.
	var empty_body := ""
	if menu.has_method("_build_empty_hero"):
		menu.call("_build_empty_hero")
		await process_frame
		var empty_card: Control = menu.get("_empty_card") as Control
		if t.check(empty_card != null, "empty hero card builds"):
			var hero_labels: Array = empty_card.find_children("*", "Label", true, false)
			for lab in hero_labels:
				empty_body += String(lab.text) + " "
			t.check(empty_body.findn("Templates") >= 0 and empty_body.findn("Guided") >= 0,
				"empty hero copy names Templates and Guided")
			var hero_btns: Array = empty_card.find_children("*", "Button", true, false)
			var texts: Array[String] = []
			for b in hero_btns:
				texts.append(String(b.text))
			t.check(texts.any(func(s: String) -> bool: return s.findn("living") >= 0 or s.findn("Living") >= 0),
				"empty hero keeps Living primary CTA")
			t.check(texts.any(func(s: String) -> bool: return s == "Templates" or s.begins_with("Templates")),
				"empty hero has Templates CTA")
			t.check(texts.any(func(s: String) -> bool: return s.findn("Showreel") >= 0),
				"empty hero has Showreel CTA")
			t.check(texts.any(func(s: String) -> bool: return s.findn("Guided") >= 0),
				"empty hero has Guided CTA")
	var showreel_btn: Button = menu.get("_showreel_btn") as Button
	t.check(showreel_btn != null, "shelf action bar exposes Showreel")
	if showreel_btn != null:
		t.check(String(showreel_btn.text).findn("Showreel") >= 0, "Showreel button label")
	picker.queue_free()
	await process_frame

	if menu.get("_title_card") != null:
		menu.call("_dismiss_title_card")
		await process_frame
	var origin: Button = menu.get("_new_btn")
	var back := InputEventJoypadButton.new()
	back.button_index = JOY_BUTTON_B
	back.pressed = true
	for action in ["_confirm_quit_from_menu", "_show_orientation_picker", "_show_walkthrough_offer"]:
		origin.grab_focus()
		menu.call(action)
		await process_frame
		var focused := root.gui_get_focus_owner()
		if t.check(focused is Button and focused != origin, "%s takes keyboard focus" % action):
			var modal := menu.get_child(-1)
			t.check(modal.is_ancestor_of(focused), "%s focuses a modal button" % action)
			t.check(modal.is_ancestor_of(focused.find_next_valid_focus()) and
				modal.is_ancestor_of(focused.find_prev_valid_focus()), "%s keeps Tab inside" % action)
			if action == "_confirm_quit_from_menu":
				t.equals((focused as Button).text, "Cancel", "quit starts on Cancel")
		menu.call("_unhandled_input", back)
		await process_frame
		t.check(root.gui_get_focus_owner() == origin, "%s restores shelf focus on gamepad Back" % action)
		t.check(menu.get_node_or_null("MenuQuitConfirm") == null, "Back closes one overlay")

	for slots in [[997], [997, 998]]:
		menu.call("_on_delete_confirm", slots, ["Example", "Second"].slice(0, slots.size()))
		await process_frame
		var dialog := menu.get_node("MenuDeleteConfirm") as ConfirmationDialog
		t.check(dialog.get_cancel_button().has_focus(), "delete defaults to Cancel for %d tanks" % slots.size())
		var canceled: Array[bool] = []
		dialog.canceled.connect(func(): canceled.append(true))
		for pressed in [true, false]:
			var enter := InputEventKey.new()
			enter.keycode = KEY_ENTER
			enter.pressed = pressed
			dialog.push_input(enter)
		await process_frame
		t.check(not canceled.is_empty(), "Enter cancels without deleting")
		t.check(menu.get_node_or_null("MenuDeleteConfirm") == null, "Cancel closes delete dialog")

	# Couch focus helper must exist for modal focus jump.
	var pt_src: String = (load("res://scripts/panel_theme.gd") as Script).source_code
	if not pt_src.contains("grab_couch_focus") or not pt_src.contains("schedule_couch_focus"):
		push_error("[smoke_menu_ui] PanelTheme missing grab/schedule_couch_focus")
		quit(1)
		return
	var sp_src: String = (load("res://scripts/scenario_picker.gd") as Script).source_code
	if not sp_src.contains("schedule_couch_focus"):
		push_error("[smoke_menu_ui] ScenarioPicker must schedule couch focus")
		quit(1)
		return

	menu.queue_free()
	await process_frame
	quit(t.finish())
