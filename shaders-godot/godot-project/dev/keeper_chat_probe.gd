# Run only through scripts/dev_run.sh with the bundled GGUF and native extension.
# Exercises the real chat entry point and records synthetic test turns only.
extends SceneTree

var _main: Node
var _out: String
var _raw := ""
var _failed := false


func _initialize() -> void:
	await process_frame
	_out = OS.get_environment("GODOT_DEV_OUT_ROOT")
	if _out.is_empty() or not OS.get_user_data_dir().contains("walstad_loom_dev_"):
		push_error("Use scripts/dev_run.sh with an isolated default scratch name.")
		quit(1)
		return
	var cfg := root.get_node("TankConfig")
	cfg.capture_mode = true
	cfg.reset_to_defaults()
	var tank_scene := OS.get_environment("TANK_CHAT_SCENE")
	var preset := "crane_marsh" if tank_scene == "" else tank_scene
	for scenario in ScenarioPicker.SCENARIOS:
		if scenario.id == preset:
			ScenarioPicker.apply_scenario(scenario, cfg)
	for field in ["tutorial_seen", "walkthrough_completed", "ai_onboarding_seen",
			"guardian_voice_explainer_seen", "guardian_mind_info_seen", "guardian_voice_enabled",
			"guardian_companion_enabled", "keeper_ears_enabled", "fish_thought_voice_enabled"]:
		if cfg.get(field) != null:
			cfg.set(field, true)
	preload("res://scripts/onboarding_legibility.gd").set_global_pref("seen_version", ProjectSettings.get_setting("application/config/version"))
	cfg.guardian_mind_consent = "accepted"
	cfg.sentience_voice_off = false
	cfg.walkthrough_pending = false
	preload("res://scripts/onboarding_legibility.gd").set_global_pref("sentience_north_star_seen", true)
	var glm := root.get_node("GuardianLlm")
	if glm.is_mock() or not glm.has_bundled_model() or glm.chat_unavailable_reason() != "":
		push_error("Real on-device model required. " + glm.chat_unavailable_reason())
		quit(1)
		return
	glm.chat_finished.connect(func(_key: String, output: String): _raw = output)
	_main = load("res://main.tscn").instantiate()
	root.add_child(_main)
	for i in 285:
		await process_frame
	if _main._sim == null or (_main._sim.fish.is_empty() and preset != "bronze_grotto") or _main._chat == null:
		push_error("Tank did not load")
		quit(1)
		return
	if not tank_scene.is_empty():
		await _tank_turns(preset)
	else:
		await _fish_turns()
	_main.queue_free()
	for i in 4:
		await process_frame
	quit(1 if _failed else 0)


func _tank_turns(preset: String) -> void:
	var edit: LineEdit = _main._keeper_say_edit
	edit.grab_focus()
	await process_frame
	var topics: MenuButton = _main._chat_topics
	topics.show_popup()
	await process_frame
	var menu := topics.get_popup()
	var options := PackedStringArray()
	for i in menu.item_count:
		options.append(menu.get_item_text(i))
	print("[tank] ", preset, " topics=", options)
	if not menu.visible or options.is_empty():
		_failed = true
		return
	menu.index_pressed.emit(0)
	menu.hide()
	if edit.text != options[0] or _main._chat.pending:
		_failed = true
	if preset == "bronze_grotto":
		if not _main._sim.fish.is_empty() or not options.has("How are the snails?") \
				or not options.has("What are the shrimp doing?") or options.has("Who is hungry?"):
			_failed = true
		await _turn("Who lives here?", "residents")
		await _turn("How are the snails?", "snails")
		await _turn("What are the shrimp doing?", "shrimp")
		await _turn("What did I ask about?", "recall")
		await _observe()
		return
	if OS.get_environment("TANK_CHAT_PERSONAL") == "1":
		await _turn("Please call me Ash.", "name")
		await _turn("I feel tired today.", "feeling")
		await _turn("Do you remember my name?", "recall_name")
		await _turn("Do you remember how I felt?", "recall_feeling")
		return
	var pip: Fish = _main._sim.fish[0]
	pip.fish_name = "Pip"
	pip.hunger = 0.93
	await _turn("Who is hungry?", "school")
	await _turn("How is Pip?", "about")
	await _turn("Why?", "why")
	await _turn("I'll feed you soon.", "promise")
	await _turn("What did I promise?", "pledge")
	# Hold chemistry still between setting a test value and the next frame's
	# prompt construction. A simulation step can otherwise restore the floor.
	_main._sim.set_physics_process(false)
	_main._sim.dissolved_o2 = 0.28
	await _turn("How does it feel to breathe?", "oxygen")
	_main._sim.dissolved_o2 = 0.91
	await _turn("What has changed since we last spoke?", "recovery")
	_main._sim.set_physics_process(true)
	await _observe()


func _observe() -> void:
	# Advance only the quiet-time gate. No fake keeper entry, no model stub.
	_main._keeper_say_edit.text = ""
	_main._keeper_say_edit.release_focus()
	_main._chat_until_ms = 0
	_main._keeper_last_spoke_ms = Time.get_ticks_msec() - 65000
	_main._hud_idle_seconds = 0.0
	_main._tank_initiative_rt = {}
	_main._tick_tank_initiative(12.0)
	_main._tank_initiative_rt.started_s -= 65.0
	_main._tick_tank_initiative(12.0)
	var started: bool = _main._chat._notice_key != ""
	var deadline := Time.get_ticks_msec() + 18000
	while _main._chat._notice_key != "" and Time.get_ticks_msec() < deadline:
		await process_frame
	var seen: bool = not _main._chat._last_observation.is_empty()
	print("[tank] unsolicited generation started=", started, " shown=", seen, " raw=", _raw.left(160))
	if not started or not seen:
		_failed = true


func _fish_turns() -> void:
	await _turn("How is the water today?", "water")
	await _turn("What else have you noticed?", "tank")
	var fish: Fish = _main._sim.fish[0]
	fish.fish_name = "Pip"
	_main._keeper_say_edit.text = "For the tank"
	_main.follow_creature(fish)
	await process_frame
	if _main._keeper_say_edit.text != "":
		_failed = true
	fish.hunger = 0.91
	await _turn("Pip, are you hungry?", "appetite")
	await _turn("How do the lights feel?", "lights")
	await _turn("Do you remember what I asked about?", "memory")
	fish.hunger = 0.08
	await _turn("Has anything changed since we last spoke?", "changes")
	_main._keeper_say_edit.text = "For Pip"
	_main._chat_switch.pressed.emit()
	await process_frame
	var resumed: bool = _main._keeper_say_edit.text == "For the tank" and _main._follow_target == null \
			and "water today" in _main._keeper_history_label.text and "Pip" not in _main._keeper_history_label.text
	_main.follow_creature(fish)
	await process_frame
	_main._keeper_say_edit.grab_focus()
	var private_draft: bool = _main._keeper_say_edit.text == "For Pip" and "water today" not in _main._keeper_history_label.text
	print("[chat] switch back to tank=", resumed, " private draft=", private_draft)
	if not resumed or not private_draft:
		_failed = true


func _turn(text: String, label: String) -> void:
	_raw = ""
	_main._keeper_say_edit.grab_focus()
	_main._keeper_say_edit.text = text
	_main._keeper_say_edit.text_submitted.emit(text)
	var deadline := Time.get_ticks_msec() + 35000
	while _main._chat.pending and Time.get_ticks_msec() < deadline:
		await process_frame
	for i in 6:
		await process_frame
	var buttons := PackedStringArray()
	for button in _main._chat_actions.get_children():
		buttons.append(button.text)
	print("[chat] ", label, " raw=", _raw.left(250), " accepted=", _main._chat_last_line,
			" status=", _main._keeper_ack_label.text, " actions=", buttons)
	if _main._chat.pending or _raw == "" or _main._chat_last_line == "":
		_failed = true
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.save_png(_out.path_join(label + ".png"))
		var bounds: Rect2 = _main._follow_thought_strip.get_global_rect()
		var scale := Vector2(image.get_size()) / root.get_visible_rect().size
		var region := Rect2i(bounds.position * scale, bounds.size * scale)
		image.get_region(region).save_png(_out.path_join(label + "_chat.png"))
	if label == "water" and buttons.has("Check water"):
		_main._chat_actions.get_child(buttons.find("Check water")).pressed.emit()
		await process_frame
		print("[chat] water tool opened=", _main._water_popup != null and _main._water_popup.visible)
		if _main._water_popup == null or not _main._water_popup.visible:
			_failed = true
		_main._close_chip_popups()
		for chip in _main._chat_actions.get_children():
			if chip.get_meta("draft", false):
				chip.pressed.emit()
				print("[chat] draft only=", _main._keeper_say_edit.text, " pending=", _main._chat.pending)
				if _main._keeper_say_edit.text.is_empty() or _main._chat.pending:
					_failed = true
	if label == "appetite":
		for button in _main._chat_actions.get_children():
			if button.text.begins_with("Pick "):
				button.pressed.emit()
				print("[chat] feeding selection=", _main._chat.last_action)
				break
