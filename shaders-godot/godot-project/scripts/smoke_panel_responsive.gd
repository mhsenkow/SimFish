extends SceneTree

# Exercise the actual container floors, not just requested panel sizes: an
# oversized child can move the header close outside a small viewport.
func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_panel_responsive")
	root.content_scale_size = Vector2i(900, 600)
	await process_frame
	var library_script: GDScript = load("res://scripts/library_panel.gd")
	var library: PanelContainer = library_script.new()
	root.add_child(library)
	library.show()
	library.position = Vector2(140, 60)
	await _settle()
	library.size = Vector2(558, 476)
	await _settle()
	t.check(library.size.x <= 558.0, "library content fits the narrow modal width")
	t.check(library.size.y <= 476.0, "library content fits the work area height: %s" % library.size)
	var close: Button = PanelTheme.find_header_close(library)
	t.check(close != null and Rect2(Vector2.ZERO, Vector2(900, 600)).encloses(close.get_global_rect()),
		"library close stays entirely on screen")
	for node in library.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text in ["Pin to Global", "Spawn in Tank", "Share strain (copy code)", "Import strain (paste code)"]:
			t.check(library.get_global_rect().encloses(button.get_global_rect()),
				"library action stays visible: %s" % button.text)
	var preview: Control = library.get("_preview_column")
	var body: HBoxContainer = library.get("_body")
	var drawer_btn: Button = library.get("_genome_drawer_btn")
	var detail_scroll: ScrollContainer = library.get("_detail_scroll")
	t.check(preview.get_parent() == body, "narrow library keeps list + preview columns")
	t.check(drawer_btn != null and drawer_btn.visible, "genome drawer toggle shows below 1100px")
	t.check(not detail_scroll.visible, "genome drawer starts closed on narrow widths")
	drawer_btn.set_pressed(true)
	await _settle()
	t.check(detail_scroll.visible, "genome drawer opens the readout column")
	root.content_scale_size = Vector2i(1536, 864)
	await _settle()
	t.check(preview.get_parent() == body, "wide library keeps preview in the gallery")
	t.check(not drawer_btn.visible, "genome drawer toggle hides at full width")
	t.check(detail_scroll.visible, "wide library shows genome readout inline")
	library.queue_free()
	await process_frame

	var adopt_script: GDScript = load("res://scripts/adopt_panel.gd")
	var adopt: PanelContainer = adopt_script.new()
	root.add_child(adopt)
	adopt.show()
	adopt.call("_regenerate")
	adopt.position = Vector2(231, 118)
	await _settle()
	adopt.size = Vector2(378, 360)
	await _settle()
	t.check(adopt.size.y <= 360.0, "arrival cards cannot force the modal over the footer: %s" % adopt.size)
	var arrivals := adopt.find_child("Arrivals", true, false) as ScrollContainer
	t.check(arrivals != null and arrivals.get_v_scroll_bar().max_value > arrivals.size.y,
		"overflowing arrival cards scroll")
	for node in adopt.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text == "Reroll":
			t.check(adopt.get_global_rect().encloses(button.get_global_rect()), "Reroll stays inside the modal")
	adopt.call("_regenerate")
	t.equals((adopt.get("_cards_container") as VBoxContainer).get_child_count(), 3,
		"reroll replaces cards immediately without a temporary doubled layout")
	adopt.queue_free()
	await process_frame

	# Enlarged text: header close stays on-screen at 1.5× ui_font_scale.
	var cfg: Node = root.get_node_or_null("/root/TankConfig")
	if cfg != null:
		cfg.ui_font_scale = 1.5
	root.content_scale_size = Vector2i(900, 600)
	await process_frame
	var lib_big: PanelContainer = library_script.new()
	root.add_child(lib_big)
	lib_big.show()
	lib_big.position = Vector2(140, 60)
	await _settle()
	lib_big.size = Vector2(558, 476)
	await _settle()
	var close_big: Button = PanelTheme.find_header_close(lib_big)
	t.check(close_big != null and Rect2(Vector2.ZERO, Vector2(900, 600)).encloses(close_big.get_global_rect()),
		"enlarged-text library close stays on screen")
	lib_big.queue_free()
	if cfg != null:
		cfg.ui_font_scale = 1.0
	await process_frame

	# Phone portrait: clamp_panel_width must drop below PANEL_MIN_W instead of
	# forcing a 360 px sheet onto a ~300 px band (UI QA 14).
	var phone_probe := Control.new()
	PanelTheme.clamp_panel_width(phone_probe, 390.0)
	t.check(phone_probe.custom_minimum_size.x < PanelTheme.PANEL_MIN_W + 0.5,
		"390-wide clamp drops under PANEL_MIN_W (got %.1f)" % phone_probe.custom_minimum_size.x)
	t.check(phone_probe.custom_minimum_size.x + 0.5 >= 260.0,
		"390-wide clamp keeps a readable floor")
	PanelTheme.clamp_panel_width(phone_probe, 360.0)
	t.check(phone_probe.custom_minimum_size.x <= 360.0 - HudLayout.MODAL_MARGIN * 2.0 + 0.5,
		"360-wide clamp stays inside usable width (got %.1f)" % phone_probe.custom_minimum_size.x)
	PanelTheme.clamp_panel_width(phone_probe, 900.0)
	t.check(phone_probe.custom_minimum_size.x + 0.5 >= PanelTheme.PANEL_MIN_W,
		"desktop clamp still honours PANEL_MIN_W")
	phone_probe.free()

	# Settings-class side panel: min width must fit a measured phone column.
	var settings_script: GDScript = load("res://scripts/settings_panel.gd")
	var settings: PanelContainer = settings_script.new()
	root.add_child(settings)
	settings.show()
	await _settle()
	var col_w: float = HudLayout.column_width(390.0)
	t.check(col_w < PanelTheme.PANEL_MIN_W + 0.5,
		"phone column_width drops under PANEL_MIN_W (%.1f)" % col_w)
	settings.custom_minimum_size = settings.custom_minimum_size.min(Vector2(col_w, 200.0))
	settings.size = Vector2(col_w, 200.0)
	await _settle()
	t.check(settings.size.x <= col_w + 1.0,
		"settings can shrink into a phone column (%.1f ≤ %.1f)" % [settings.size.x, col_w])
	settings.queue_free()
	await process_frame
	quit(t.finish())

func _settle() -> void:
	for i in 4:
		await process_frame
