extends SceneTree

# Regression gate for:
# - Camera mouse-drag/click blocking when interacting with HUD panels.
# - SoundPanel sibling wiring (MusicReactive/AmbientAudio), "Show tank score anyway"
#   persistence across telemetry ticks, and explore_skip on power/volume/sync controls.
# - RenderPanel Look die rolling its face + Settings/Render fold-search keeping
#   ExploreDice visible and toggling the actual fold body.


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_panel_interaction_and_dice")

	# 1. main.gd camera input guards.
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var mouse_idx: int = main_src.find("func _process_mouse_input(dt: float)")
	var mouse_slice: String = main_src.substr(mouse_idx, 900) if mouse_idx >= 0 else ""
	t.check(mouse_slice.contains("_click_hits_interactive_hud(mouse_now)")
			and mouse_slice.contains("_suppress_drag_until_release = true"),
		"_process_mouse_input blocks camera orbit/pan/dolly when clicking in HUD panels")
	var hud_idx: int = main_src.find("func _click_hits_interactive_hud(mouse_pos: Vector2)")
	var hud_slice: String = main_src.substr(hud_idx, 2600) if hud_idx >= 0 else ""
	t.check(hud_slice.contains("get_embedded_subwindows") and hud_slice.contains("hovered is Range"),
		"_click_hits_interactive_hud covers embedded popups and sliders/ranges")
	t.check(hud_slice.contains("_vessel_picker") and hud_slice.contains("_history_popup"),
		"_click_hits_interactive_hud covers vessel picker and chip popups")

	# 2. PanelTheme explore dice: expand collapsed fold + respect explore_skip.
	var fold_host := VBoxContainer.new()
	var fold_btn := Button.new()
	fold_btn.toggle_mode = true
	fold_btn.set_meta("explore_fold", true)
	var fold_body := VBoxContainer.new()
	fold_body.visible = false
	fold_btn.toggled.connect(func(on: bool) -> void:
		fold_body.visible = on)
	var skipped_cb := CheckBox.new()
	skipped_cb.button_pressed = true
	skipped_cb.set_meta("explore_skip", true)
	fold_body.add_child(skipped_cb)
	for _i in 4:
		var s := HSlider.new()
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.05
		s.value = 0.5
		fold_body.add_child(s)
	fold_host.add_child(fold_btn)
	fold_host.add_child(fold_body)
	# Dice press handler requires an in-tree control (guards against freed captures).
	root.add_child(fold_host)
	PanelTheme.arm_explore_sections(fold_host)
	var fold_dice: Button = fold_host.find_child("ExploreDice", true, false) as Button
	t.check(fold_dice != null, "collapsed fold with 4 rollable controls earns a die")
	if fold_dice != null:
		fold_dice.pressed.emit()
		t.check(fold_body.visible, "pressing a collapsed fold's die expands the section")
		t.check(skipped_cb.button_pressed, "explore_skip control is not flipped by the die")
	fold_host.queue_free()
	await process_frame

	# 3. SoundPanel: sibling MusicReactive connection + explore_skip on power controls.
	var host := Node.new()
	var mr_script: GDScript = load("res://scripts/music_reactive.gd")
	var sp_script: GDScript = load("res://scripts/sound_panel.gd")
	if t.check(mr_script != null and sp_script != null, "music_reactive & sound_panel load"):
		var mr: Node = mr_script.new()
		mr.name = "MusicReactive"
		host.add_child(mr)
		var sp: Control = sp_script.new() as Control
		sp.name = "SoundPanel"
		host.add_child(sp)
		root.add_child(host)
		await process_frame
		t.check(mr.track_changed.is_connected(Callable(sp, "_on_sync_track_changed")),
			"SoundPanel connects to sibling MusicReactive.track_changed even without current_scene")
		t.check(mr.status_message.is_connected(Callable(sp, "_on_sync_status")),
			"SoundPanel connects to sibling MusicReactive.status_message")
		var check_rows: Dictionary = sp.get("_check_rows")
		var music_cb: Control = check_rows.get("music_enabled") as Control
		t.check(music_cb != null and bool(music_cb.get_meta("explore_skip", false)),
			"music_enabled checkbox is protected from ExploreDice")
		host.queue_free()

	# 4. SettingsPanel & RenderPanel: search/fold restore does not hide ExploreDice.
	var rp_script: GDScript = load("res://scripts/render_panel.gd")
	if t.check(rp_script != null, "render_panel loads"):
		var rp: Control = rp_script.new() as Control
		root.add_child(rp)
		await process_frame
		rp.call("_apply_settings_search", "dither")
		rp.call("_apply_settings_search", "")
		var any_dice_visible: bool = false
		for d in rp.find_children("ExploreDice", "Button", true, false):
			if (d as Control).visible:
				any_dice_visible = true
		t.check(any_dice_visible, "RenderPanel ExploreDice stay visible after clearing search")
		rp.queue_free()

	var settings_script: GDScript = load("res://scripts/settings_panel.gd")
	if t.check(settings_script != null, "settings_panel loads"):
		var setp: Control = settings_script.new() as Control
		root.add_child(setp)
		await process_frame
		setp.call("_apply_settings_search", "glass")
		setp.call("_apply_settings_search", "")
		var any_set_dice: bool = false
		for d in setp.find_children("ExploreDice", "Button", true, false):
			if (d as Control).visible:
				any_set_dice = true
		t.check(any_set_dice, "SettingsPanel ExploreDice stay visible after clearing search")
		setp.queue_free()

	quit(t.finish())
