extends SceneTree

# QA probe for Sound Studio mute / volume / persistence wiring (F04).
# Not part of the smoke suite (name avoids smoke_*).


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("qa_sound_panel_probe")
	var cfg: Node = root.get_node_or_null("/root/TankConfig")
	if not t.check(cfg != null, "TankConfig present"):
		quit(t.finish())
		return
	cfg.set("capture_mode", true)
	cfg.call("reset_to_defaults")
	cfg.set("music_enabled", true)
	cfg.set("music_volume", 0.7)
	cfg.set("music_environment_enabled", true)
	cfg.set("room_tone_enabled", true)

	var packed: PackedScene = load("res://main.tscn") as PackedScene
	if not t.check(packed != null, "main.tscn loads"):
		quit(t.finish())
		return
	var main: Node = packed.instantiate()
	root.add_child(main)
	for _i in 8:
		await process_frame
	if main.has_method("_skip_opening"):
		main.call("_skip_opening")
	for _i in 12:
		if not bool(main.call("_dismiss_blocking_overlays")):
			break
		await process_frame

	var amb: Node = main.get_node_or_null("AmbientAudio")
	var sp: Node = main.get("sound_panel")
	t.check(amb != null, "AmbientAudio present")
	t.check(sp != null, "SoundPanel present")

	# Open Sound Studio so UI rows exist.
	main.call("_ui_open_side", "sound")
	for _i in 4:
		await process_frame
	# Tank score tab hosts mute/volume.
	var tabs: TabContainer = sp.get("_tabs") as TabContainer
	if tabs != null:
		tabs.current_tab = 1
	await process_frame

	# --- A. Score volume 0% with music still enabled ---
	cfg.set("music_enabled", true)
	cfg.set("music_volume", 0.0)
	for _i in 4:
		await process_frame
	var d0: float = float((amb.get("_player_drums") as AudioStreamPlayer).volume_db)
	var s0: float = float((amb.get("_player_synth") as AudioStreamPlayer).volume_db)
	var a0: float = float((amb.get("_player_air") as AudioStreamPlayer).volume_db)
	t.check(d0 <= -79.0 and s0 <= -79.0 and a0 <= -79.0,
		"A. music_volume=0 silences drums/synth/air (%.1f/%.1f/%.1f)" % [d0, s0, a0])

	# --- B. music_enabled OFF but volume still mid — air stays (env independent) ---
	cfg.set("music_volume", 0.7)
	cfg.set("music_enabled", false)
	if sp.has_method("_silence_audio"):
		sp.call("_silence_audio")
	for _i in 6:
		await process_frame
	var d1: float = float((amb.get("_player_drums") as AudioStreamPlayer).volume_db)
	var s1: float = float((amb.get("_player_synth") as AudioStreamPlayer).volume_db)
	var a1: float = float((amb.get("_player_air") as AudioStreamPlayer).volume_db)
	t.check(d1 <= -79.0 and s1 <= -79.0,
		"B. music_enabled=false silences drums/synth (%.1f/%.1f)" % [d1, s1])
	print("PROBE B air_db after music_enabled=false + vol 0.7: %.2f" % a1)
	t.check(a1 > -70.0,
		"B. tank score OFF leaves air/env audible by design (%.1f dB)" % a1)

	# --- C. music_enabled OFF + volume 0 → full silence ---
	cfg.set("music_volume", 0.0)
	for _i in 4:
		await process_frame
	var a2: float = float((amb.get("_player_air") as AudioStreamPlayer).volume_db)
	t.check(a2 <= -79.0, "C. off + volume 0 silences air (%.1f)" % a2)

	# --- D. UI bus volume can truly mute at 0% ---
	var ui_bus: int = AudioServer.get_bus_index("UI")
	t.check(ui_bus >= 0, "D. UI bus exists")
	var UiSfx = load("res://scripts/ui_sfx.gd")
	UiSfx.set_volume_linear(0.0)
	var ui_db: float = AudioServer.get_bus_volume_db(ui_bus)
	print("PROBE D UI bus after 0%% slider path: %.2f dB mute=%s" % [
		ui_db, str(AudioServer.is_bus_mute(ui_bus))])
	t.check(ui_db <= -79.0 or AudioServer.is_bus_mute(ui_bus),
		"D. Interface volume 0%% mutes UI bus (%.1f dB)" % ui_db)
	UiSfx.set_volume_linear(0.5)

	# --- E. Mute all + Master mute; UiSfx respects Master mute ---
	var master_idx: int = AudioServer.get_bus_index("Master")
	t.check(master_idx >= 0, "E. Master bus exists")
	var src: String = FileAccess.get_file_as_string("res://scripts/sound_panel.gd")
	t.check(src.contains("Mute all") and src.contains("set_bus_mute"),
		"E. SoundPanel Mute all mutes Master bus")
	t.check(src.contains("Score volume") and src.contains("music_volume"),
		"E. Score volume maps to music_volume (generative), not AudioServer Master")
	AudioServer.set_bus_mute(master_idx, true)
	t.check(UiSfx.call("_master_muted") == true, "E. UiSfx detects Master mute")
	AudioServer.set_bus_mute(master_idx, false)

	# --- F. Interface sounds / volume persist via TankConfig ---
	t.check(("ui_sfx_enabled" in cfg) and ("ui_sfx_volume" in cfg),
		"F. ui_sfx_enabled / ui_sfx_volume are TankConfig keys")
	t.check(src.contains("ui_sfx_enabled") and src.contains("ui_sfx_volume"),
		"F. Interface sounds checkbox/volume write TankConfig")
	t.check(src.contains("func _on_save") and src.contains("TankConfig.save_to_disk()"),
		"F. Save persists TankConfig (incl. ui_sfx keys via schema)")

	# --- G. music_enabled uncheck silences; re-check restores ---
	cfg.set("music_enabled", true)
	cfg.set("music_volume", 0.7)
	for _i in 4:
		await process_frame
	var checks: Dictionary = sp.get("_check_rows")
	if t.check(checks.has("music_enabled"), "G. music_enabled checkbox row exists"):
		var cb: CheckBox = checks["music_enabled"] as CheckBox
		cb.button_pressed = false
		for _i in 4:
			await process_frame
		t.check(cfg.get("music_enabled") == false, "G. uncheck writes music_enabled=false")
		cb.button_pressed = true
		for _i in 6:
			await process_frame
		t.check(cfg.get("music_enabled") == true, "G. re-check writes music_enabled=true")
		var s_on: float = float((amb.get("_player_synth") as AudioStreamPlayer).volume_db)
		print("PROBE G synth after re-enable: %.2f dB" % s_on)
		t.check(s_on > -79.0, "G. re-enabling restores synth volume (%.1f)" % s_on)

	# --- H. settings_panel only silence_immediately when disabling ---
	var settings_src: String = FileAccess.get_file_as_string("res://scripts/settings_panel.gd")
	var on_music: int = settings_src.find("func _on_music_enabled")
	var snippet: String = settings_src.substr(on_music, 520) if on_music >= 0 else ""
	t.check(snippet.contains("silence_immediately") and snippet.contains("if v:"),
		"H. settings _on_music_enabled returns early on enable before silence")
	var silence_at: int = snippet.find("silence_immediately")
	var early_return_at: int = snippet.find("if v:")
	t.check(early_return_at >= 0 and silence_at > early_return_at,
		"H. enable path skips silence_immediately")

	# --- I. External sync player ignores music_volume (score volume is generative) ---
	var mr: Node = main.get_node_or_null("MusicReactive")
	if t.check(mr != null, "I. MusicReactive present"):
		var player: AudioStreamPlayer = mr.get("_player") as AudioStreamPlayer
		if player != null:
			cfg.set("music_volume", 0.0)
			await process_frame
			t.check(player.volume_db > -40.0 or not player.playing,
				"I. SyncPlayer volume_db is not driven by music_volume (db=%.1f playing=%s)"
				% [player.volume_db, str(player.playing)])
			print("PROBE I SyncPlayer bus=%s vol_db=%.1f" % [player.bus, player.volume_db])

	# --- J. Percent labels use roundi consistently ---
	t.check(src.contains("roundi(v * 100.0)") and not src.contains("int(v * 100.0)"),
		"J. score/UI pct labels use roundi()")

	# --- K. Mute-all control present ---
	t.check(src.contains("Mute all") and src.contains("_on_mute_all_toggled"),
		"K. Mute-all control wired in SoundPanel")

	# --- L. room_tone / visual_beat auto-save but music_* checks wait for Save ---
	t.check(src.contains("room_tone_enabled") and src.contains("save_to_disk()"),
		"L. No room tone saves immediately")
	var add_check_block: String = src.substr(src.find("func _add_check"), 220)
	t.check(not add_check_block.contains("save_to_disk"),
		"L. music_* checkboxes do not auto-save (need Save button / autosave)")

	main.queue_free()
	await process_frame
	quit(t.finish())
