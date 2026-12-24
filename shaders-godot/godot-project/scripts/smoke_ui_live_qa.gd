extends SceneTree

# Deep live-scene UI QA: boots main.tscn in isolated capture_mode and exercises
# every panel, tab, search, dice button, Sound Studio workflow, and camera
# isolation under real InputEvents across repeated passes.


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_ui_live_qa")

	var cfg: Node = root.get_node_or_null("/root/TankConfig")
	if not t.check(cfg != null, "TankConfig autoload present"):
		quit(t.finish())
		return
	cfg.set("capture_mode", true)
	cfg.call("reset_to_defaults")
	cfg.set("music_enabled", true)
	cfg.set("light_master_enabled", true)

	var packed: PackedScene = load("res://main.tscn") as PackedScene
	if not t.check(packed != null, "main.tscn loads"):
		quit(t.finish())
		return
	var main: Node = packed.instantiate()
	if not t.check(main != null, "main.tscn instantiates"):
		quit(t.finish())
		return
	root.add_child(main)
	# Let _ready + deferred panel registration + initial layout settle.
	for _i in 6:
		await process_frame

	# Dismiss any first-launch intro/tutorial overlay so panels are unobstructed.
	if main.has_method("_skip_opening"):
		main.call("_skip_opening")
	if main.has_method("_dismiss_blocking_overlays"):
		main.call("_dismiss_blocking_overlays")
	await process_frame

	# -------------------------------------------------------------------------
	# 1. Camera isolation across EVERY panel (open -> interact -> assert camera
	#    yaw/pitch/radius/target do not move -> close), repeated twice.
	# -------------------------------------------------------------------------
	var panel_cases: Array = [
		{"name": "sound", "open": func(): main.call("_ui_open_side", "sound"), "get": func(): return main.get("sound_panel")},
		{"name": "render", "open": func(): main.call("_ui_open_side", "render"), "get": func(): return main.get("render_panel")},
		{"name": "settings", "open": func(): main.call("_ui_open_side", "settings"), "get": func(): return main.get("settings_panel")},
		{"name": "light", "open": func(): main.call("_ui_open_side", "light"), "get": func(): return main.get("_light_panel")},
		{"name": "notifications", "open": func(): main.call("_ui_open_side", "notifications"), "get": func(): return main.get("_notifications_panel")},
		{"name": "residents", "open": func(): main.call("_toggle_residents_panel"), "get": func(): return main.get("_residents_panel")},
		{"name": "camera_views", "open": func(): main.call("_toggle_camera_views_panel"), "get": func(): return main.get("_camera_views_panel")},
		{"name": "mind", "open": func(): main.call("_toggle_mind_panel"), "get": func(): return main.get("_mind_panel")},
		{"name": "chronicle", "open": func(): main.call("_toggle_chronicle_panel"), "get": func(): return main.get("_chronicle_panel")},
		{"name": "library", "open": func(): main.call("_ui_toggle_modal", "library"), "get": func(): return main.get("library_panel")},
		{"name": "creator", "open": func(): main.call("_ui_toggle_modal", "creator"), "get": func(): return main.get("creature_creator_panel")},
		{"name": "adopt", "open": func(): main.call("_ui_toggle_modal", "adopt"), "get": func(): return main.get("adopt_panel")},
		{"name": "vessel", "open": func(): main.call("_toggle_vessel_picker"), "get": func(): return main.get("_vessel_picker")},
	]

	for pass_idx in 2:
		for pc in panel_cases:
			var pname: String = String(pc["name"])
			(pc["open"] as Callable).call()
			for _f in 3:
				await process_frame
			var panel: Control = (pc["get"] as Callable).call() as Control
			if not t.check(panel != null and panel.visible,
					"[pass %d] panel '%s' opens visibly" % [pass_idx + 1, pname]):
				continue
			var rect: Rect2 = panel.get_global_rect()
			t.check(rect.size.x > 40.0 and rect.size.y > 40.0,
					"[pass %d] panel '%s' has non-zero layout rect" % [pass_idx + 1, pname])
			var pt: Vector2 = rect.get_center()
			t.check(bool(main.call("_click_hits_interactive_hud", pt)),
					"[pass %d] _click_hits_interactive_hud detects '%s' center" % [pass_idx + 1, pname])

			# Snapshot camera after panel open framing has fired.
			var yaw0: float = float(main.get("yaw"))
			var pitch0: float = float(main.get("pitch"))
			var rad0: float = float(main.get("radius"))
			var tgt0: Vector3 = main.get("target") as Vector3
			var zoom_b0: float = float(main.get("_zoom_budget"))

			# Simulate LMB press + release, wheel scroll, trackpad pan, pinch inside panel.
			_send_mouse_btn(main, pt, MOUSE_BUTTON_LEFT, true)
			_send_mouse_btn(main, pt, MOUSE_BUTTON_LEFT, false)
			_send_mouse_btn(main, pt, MOUSE_BUTTON_WHEEL_UP, true)
			_send_mouse_btn(main, pt, MOUSE_BUTTON_WHEEL_DOWN, true)
			var pg := InputEventPanGesture.new()
			pg.position = pt
			pg.delta = Vector2(2.5, -2.5)
			main.call("_input", pg)
			var mg := InputEventMagnifyGesture.new()
			mg.position = pt
			mg.factor = 1.25
			main.call("_input", mg)

			t.check(not bool(main.get("_orbiting")),
					"[pass %d] clicking '%s' does not start _orbiting" % [pass_idx + 1, pname])
			t.approx(float(main.get("yaw")), yaw0,
					"[pass %d] interacting in '%s' does not change yaw" % [pass_idx + 1, pname], 0.0001)
			t.approx(float(main.get("pitch")), pitch0,
					"[pass %d] interacting in '%s' does not change pitch" % [pass_idx + 1, pname], 0.0001)
			t.approx(float(main.get("radius")), rad0,
					"[pass %d] interacting in '%s' does not change radius" % [pass_idx + 1, pname], 0.0001)
			t.approx((main.get("target") as Vector3).distance_to(tgt0), 0.0,
					"[pass %d] interacting in '%s' does not move target" % [pass_idx + 1, pname], 0.0001)
			t.approx(float(main.get("_zoom_budget")), zoom_b0,
					"[pass %d] scrolling/pinching in '%s' does not queue zoom" % [pass_idx + 1, pname], 0.0001)

			# Close cleanly before next panel.
			var mgr: Variant = main.get("_ui_panels")
			if mgr != null:
				mgr.call("close_all")
			await process_frame

	# -------------------------------------------------------------------------
	# 2. Deep Sound Studio QA (tabs, demo playback, Show tank score anyway,
	#    presets, randomize/wild/nudge, ExploreDice protection).
	# -------------------------------------------------------------------------
	main.call("_ui_open_side", "sound")
	for _f in 3:
		await process_frame
	var sp: Control = main.get("sound_panel") as Control
	var mr: Node = main.get_node_or_null("MusicReactive")
	t.check(mr != null and mr.track_changed.is_connected(Callable(sp, "_on_sync_track_changed")),
		"SoundPanel connected to MusicReactive.track_changed in live main.tscn")
	var sp_tabs: TabContainer = sp.get("_tabs") as TabContainer
	t.check(sp_tabs != null and sp_tabs.get_tab_count() == 3,
		"SoundPanel has 3 tabs (Now Playing, Tank score, Choreography)")
	for tab_i in 3:
		sp_tabs.current_tab = tab_i
		await process_frame

	# Demo track playback + Show tank score anyway persistence.
	var demos: Array = sp.get("DEMO_TRACKS")
	sp.call("_on_play_demo_track", demos[0])
	await process_frame
	var now_playing_lbl: Label = sp.get("_sync_now_playing") as Label
	t.check(now_playing_lbl != null and now_playing_lbl.text.contains("Dirt"),
		"Playing demo track updates Now Playing label via connected signal")
	sp.call("_update_panel_mode")
	var score_body: Control = sp.get("_tank_score_body") as Control
	var score_paused: Control = sp.get("_tank_score_paused") as Control
	t.check(score_paused.visible and not score_body.visible,
		"Tank score shows paused notice while external track is playing")
	var show_anyway_btn: Button = _find_button_by_text(score_paused, "Show tank score anyway")
	t.check(show_anyway_btn != null, "Show tank score anyway button exists")
	if show_anyway_btn != null:
		show_anyway_btn.pressed.emit()
		for _tick in 5:
			sp.call("_update_panel_mode")
		t.check(score_body.visible and not score_paused.visible,
			"Show tank score anyway stays visible across repeated _update_panel_mode ticks")
	if mr != null:
		mr.call("stop")
	sp.call("_update_panel_mode")
	t.check(score_body.visible and not score_paused.visible,
		"Stopping external track restores Tank score body")

	# Presets + randomize + wild + nudge.
	for preset in sp.get("PRESETS"):
		sp.call("_apply_preset", preset)
	sp.call("_on_clean_texture")
	sp.call("_on_randomize", false)
	sp.call("_on_randomize", true)
	sp.call("_on_nudge_phrase")

	# Roll every ExploreDice in Sound Studio 3 times; power/volume must survive.
	cfg.set("music_enabled", true)
	var vol_before: float = float(cfg.get("music_volume"))
	var sp_dice: Array = sp.find_children("ExploreDice", "Button", true, false)
	t.check(sp_dice.size() >= 4, "SoundPanel has multiple ExploreDice (%d)" % sp_dice.size())
	for _r in 3:
		for d in sp_dice:
			var db: Button = d as Button
			var f0: int = int(db.get("face"))
			db.pressed.emit()
			t.check(int(db.get("face")) != f0, "SoundPanel ExploreDice rolls face")
	t.check(cfg.get("music_enabled") == true, "SoundPanel ExploreDice never mutes music_enabled")
	t.approx(float(cfg.get("music_volume")), vol_before,
		"SoundPanel ExploreDice never alters master music_volume", 0.0001)

	# -------------------------------------------------------------------------
	# 3. Deep Render Panel QA (tabs, Look die, ExploreDice, search/restore).
	# -------------------------------------------------------------------------
	main.call("_ui_open_side", "render")
	for _f in 3:
		await process_frame
	var rp: Control = main.get("render_panel") as Control
	var rp_tabs: TabContainer = rp.get("_render_tabs") as TabContainer
	t.check(rp_tabs != null and rp_tabs.get_tab_count() == 4, "RenderPanel has 4 tabs")
	for tab_i in 4:
		rp_tabs.current_tab = tab_i
		await process_frame

	# Look die rolls face AND changes look.
	var look_dice: Button = null
	for d in rp.find_children("ExploreDice", "Button", true, false):
		if (d as Button).tooltip_text.to_lower().contains("pick a look"):
			look_dice = d as Button
			break
	t.check(look_dice != null, "RenderPanel Look die exists")
	if look_dice != null:
		for _r in 5:
			var lf0: int = int(look_dice.get("face"))
			var look0: String = String(cfg.get("render_look"))
			look_dice.pressed.emit()
			t.check(int(look_dice.get("face")) != lf0, "Look die rolls face on press")
			t.check(String(cfg.get("render_look")) != look0, "Look die picks a different look")

	# Search & clear cycle in RenderPanel preserves ExploreDice visibility.
	for q in ["dither", "crt", "", "palette", ""]:
		rp.call("_apply_settings_search", q)
	var rp_visible_dice: int = 0
	for d in rp.find_children("ExploreDice", "Button", true, false):
		if (d as Control).visible:
			rp_visible_dice += 1
	t.check(rp_visible_dice >= 3, "RenderPanel ExploreDice remain visible after search/clear")

	# -------------------------------------------------------------------------
	# 4. Deep Settings Panel QA (tabs, search/clear, ExploreDice).
	# -------------------------------------------------------------------------
	main.call("_ui_open_side", "settings")
	for _f in 3:
		await process_frame
	var setp: Control = main.get("settings_panel") as Control
	for q in ["glass", "co2", "fps", ""]:
		setp.call("_apply_settings_search", q)
	var set_dice: Array = setp.find_children("ExploreDice", "Button", true, false)
	t.check(set_dice.size() >= 2, "SettingsPanel has ExploreDice on creative sections")
	for d in set_dice:
		t.check((d as Control).visible, "SettingsPanel ExploreDice visible after search/clear")

	# -------------------------------------------------------------------------
	# 5. Deep Lighting Panel QA (header die + section dice protect master).
	# -------------------------------------------------------------------------
	main.call("_ui_open_side", "light")
	for _f in 3:
		await process_frame
	var lp: Control = main.get("_light_panel") as Control
	var lp_dice: Array = lp.find_children("ExploreDice", "Button", true, false)
	t.check(lp_dice.size() >= 4, "Lighting panel has header + section dice (%d)" % lp_dice.size())
	cfg.set("light_master_enabled", true)
	for _r in 3:
		for d in lp_dice:
			var db: Button = d as Button
			var f0: int = int(db.get("face"))
			db.pressed.emit()
			t.check(int(db.get("face")) != f0, "Lighting die rolls face")
	t.check(cfg.get("light_master_enabled") == true,
		"Lighting ExploreDice never switch off light_master_enabled")

	# -------------------------------------------------------------------------
	# 6. Deep Creature Creator QA (kind tabs, randomize, section dice).
	# -------------------------------------------------------------------------
	main.call("_ui_toggle_modal", "creator")
	for _f in 3:
		await process_frame
	var cc: Control = main.get("creature_creator_panel") as Control
	for kind_i in [0, 1, 2, 3]:
		cc.call("_select_kind", kind_i, true)
		await process_frame
		await process_frame
		cc.call("_randomize")
	# Randomize rebuilds the controls and arms their dice a frame later.
	await process_frame
	await process_frame
	var cc_dice: Array = cc.find_children("ExploreDice", "Button", true, false)
	t.check(cc_dice.size() >= 1, "CreatureCreator earns ExploreDice on control sections")
	for d in cc_dice:
		(d as Button).pressed.emit()

	# Clean close-all.
	var mgr_end: Variant = main.get("_ui_panels")
	if mgr_end != null:
		mgr_end.call("close_all")
	await process_frame

	main.queue_free()
	await process_frame
	quit(t.finish())


func _send_mouse_btn(main: Node, pos: Vector2, btn: MouseButton, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = pos
	ev.global_position = pos
	ev.button_index = btn
	ev.pressed = pressed
	main.call("_input", ev)


func _find_button_by_text(node: Node, needle: String) -> Button:
	if node is Button and (node as Button).text.contains(needle):
		return node as Button
	for child in node.get_children():
		var found: Button = _find_button_by_text(child, needle)
		if found != null:
			return found
	return null
