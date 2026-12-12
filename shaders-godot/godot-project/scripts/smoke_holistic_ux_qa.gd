extends SceneTree

# Holistic live QA covering touch, pinch-zoom, focus-out recovery, modal
# keyboard/mouse isolation, non-fish follow safety, responsive layout bounds,
# and true audio mute at 0% volume.


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_holistic_ux_qa")

	var cfg: Node = root.get_node_or_null("/root/TankConfig")
	if not t.check(cfg != null, "TankConfig autoload present"):
		quit(t.finish())
		return
	cfg.set("capture_mode", true)
	cfg.call("reset_to_defaults")
	cfg.set("music_enabled", true)
	cfg.set("music_volume", 0.7)

	var packed: PackedScene = load("res://main.tscn") as PackedScene
	if not t.check(packed != null, "main.tscn loads"):
		quit(t.finish())
		return
	var main: Node = packed.instantiate()
	root.add_child(main)
	for _i in 6:
		await process_frame
	if main.has_method("_skip_opening"):
		main.call("_skip_opening")
	for _i in 15:
		var onboarding: Node = main.get("_onboarding")
		var busy: bool = bool(main.call("_intro_dialog_active")) \
			or (onboarding != null and bool(onboarding.call("has_blocking_card")))
		if not busy:
			break
		_tap_key_sync(KEY_ESCAPE)
		await _frames(3)
	for _i in 10:
		if not bool(main.call("_dismiss_blocking_overlays")):
			break
		await _frames(2)
	main.call("_clear_follow")
	await _frames(3)

	# -------------------------------------------------------------------------
	# 1. Touch: HUD isolation, multi-touch release safety, pinch-zoom
	# -------------------------------------------------------------------------
	main.call("_ui_open_side", "settings")
	await _frames(3)
	var sp: Control = main.get("settings_panel") as Control
	if t.check(sp != null and sp.visible, "1. settings panel opens for touch test"):
		var spt: Vector2 = sp.get_global_rect().get_center()
		var yaw0: float = float(main.get("yaw"))
		var pitch0: float = float(main.get("pitch"))
		_touch(main, 0, true, spt)
		_touch_drag(main, 0, spt + Vector2(80, 40), Vector2(80, 40))
		_touch(main, 0, false, spt + Vector2(80, 40))
		await _frames(2)
		t.check((main.get("_touches") as Dictionary).is_empty(), "1. HUD touch leaves _touches empty")
		t.approx(float(main.get("yaw")), yaw0, "1. dragging touch inside panel does not orbit yaw", 0.0001)
		t.approx(float(main.get("pitch")), pitch0, "1. dragging touch inside panel does not orbit pitch", 0.0001)

		# Multi-touch: finger 0 on HUD, finger 1 on open water. Lifting finger 0
		# must not disturb finger 1 or trigger a spurious water tap.
		var vp_size: Vector2 = root.get_visible_rect().size
		var water_pt := Vector2(vp_size.x * 0.35, vp_size.y * 0.5)
		_touch(main, 0, true, spt)
		_touch(main, 1, true, water_pt)
		t.check((main.get("_touches") as Dictionary).size() == 1, "1. only water finger is tracked")
		_touch(main, 0, false, spt)
		t.check((main.get("_touches") as Dictionary).has(1), "1. lifting HUD finger 0 keeps water finger 1 intact")
		_touch(main, 1, false, water_pt)
		t.check((main.get("_touches") as Dictionary).is_empty(), "1. lifting water finger 1 clears _touches")
		t.check(not bool(main.get("_touch_active")), "1. _touch_active clears when all fingers lift")

	var mgr: Variant = main.get("_ui_panels")
	if mgr != null:
		mgr.call("close_all")
	await _frames(3)

	# Pinch-zoom on open water: 2 fingers move apart -> radius decreases;
	# releasing finger 0 before finger 1 still cleans up completely.
	var vp: Vector2 = root.get_visible_rect().size
	var c0 := Vector2(vp.x * 0.45, vp.y * 0.5)
	var c1 := Vector2(vp.x * 0.55, vp.y * 0.5)
	var r_before: float = float(main.get("radius"))
	_touch(main, 0, true, c0)
	_touch(main, 1, true, c1)
	_touch_drag(main, 0, c0 - Vector2(60, 0), Vector2(-60, 0))
	_touch_drag(main, 1, c1 + Vector2(60, 0), Vector2(60, 0))
	await _frames(2)
	var r_after: float = float(main.get("radius"))
	t.check(r_after < r_before, "1. two-finger pinch out zooms in (radius %.2f -> %.2f)" % [r_before, r_after])
	t.check(r_after >= CameraController.MIN_RADIUS and r_after <= CameraController.MAX_RADIUS,
		"1. pinch-zoom stays inside radius bounds")
	_touch(main, 0, false, c0 - Vector2(60, 0))
	_touch(main, 1, false, c1 + Vector2(60, 0))
	t.check((main.get("_touches") as Dictionary).is_empty(), "1. reverse-order pinch release empties _touches")
	t.check(not bool(main.get("_touch_active")), "1. reverse-order pinch release clears _touch_active")

	# -------------------------------------------------------------------------
	# 2. Focus-out / Alt-Tab recovery
	# -------------------------------------------------------------------------
	main.set("_orbiting", true)
	main.set("_zoom_budget", 0.85)
	main.set("_drag_mode", "orbit")
	_touch(main, 0, true, c0)
	main.call("_on_focus_out")
	await _frames(2)
	t.check(not bool(main.get("_orbiting")), "2. focus-out clears _orbiting")
	t.check((main.get("_touches") as Dictionary).is_empty(), "2. focus-out clears _touches")
	t.check(not bool(main.get("_touch_active")), "2. focus-out clears _touch_active")
	t.approx(float(main.get("_zoom_budget")), 0.0, "2. focus-out clears _zoom_budget", 0.0001)
	t.check(String(main.get("_drag_mode")) == "", "2. focus-out clears _drag_mode")
	main.call("_on_focus_in")
	await _frames(2)

	# -------------------------------------------------------------------------
	# 3. Modal overlay isolation (keyboard + mouse + gestures)
	# -------------------------------------------------------------------------
	main.call("_clear_follow")
	if main.has_method("_abandon_panel_framing"):
		main.call("_abandon_panel_framing")
	await _frames(2)
	main.call("_confirm_quit_game")
	await _frames(2)
	t.check(bool(main.call("_has_blocking_modal_overlay")), "3. QuitConfirm triggers _has_blocking_modal_overlay")
	t.check(bool(main.call("_click_hits_interactive_hud", vp * 0.5)), "3. QuitConfirm blocks HUD hit test")
	var q_yaw: float = float(main.get("yaw"))
	var q_target: Vector3 = main.get("target")
	var auto_before: bool = bool(main.get("_auto_orbit"))
	_send_key(KEY_W, true)
	_send_key(KEY_LEFT, true)
	_send_key(KEY_G, true)
	await _frames(4)
	_send_key(KEY_W, false)
	_send_key(KEY_LEFT, false)
	_send_key(KEY_G, false)
	await _frames(2)
	t.approx(float(main.get("yaw")), q_yaw, "3. arrow key behind QuitConfirm does not orbit yaw", 0.0001)
	t.check(main.get("target").is_equal_approx(q_target), "3. WASD behind QuitConfirm does not pan target")
	t.check(bool(main.get("_auto_orbit")) == auto_before, "3. G key behind QuitConfirm does not toggle auto-orbit")
	var qc: Node = main.get_node_or_null("QuitConfirm")
	if qc != null:
		qc.queue_free()
	await _frames(2)

	# -------------------------------------------------------------------------
	# 4. Non-fish follow target safety (Shrimp/Snail lack _asleep)
	# -------------------------------------------------------------------------
	var dummy_shrimp := Node3D.new()
	main.add_child(dummy_shrimp)
	main.set("_follow_target", dummy_shrimp)
	var hiding: bool = bool(main.call("_follow_subject_is_hiding"))
	t.check(not hiding, "4. _follow_subject_is_hiding handles non-Fish without crashing")
	main.call("_tick_follow_occlusion", Vector3.ZERO, 0.016)
	t.check(true, "4. _tick_follow_occlusion handles non-Fish without crashing")
	main.set("_follow_target", null)
	dummy_shrimp.queue_free()
	await _frames(2)

	# -------------------------------------------------------------------------
	# 5. Responsiveness: HudLayout across desktop & mobile portrait + InfoPopup
	# -------------------------------------------------------------------------
	for sz in [Vector2(1920, 1080), Vector2(1280, 720), Vector2(960, 600), Vector2(390, 844)]:
		var dock: String = "bottom" if sz.x < 700.0 else "right"
		var regs: Dictionary = HudLayout.regions(sz, Vector4.ZERO, dock, 52.0, 56.0, 0.0)
		for k in [HudLayout.LEFT_COLUMN, HudLayout.RIGHT_COLUMN, HudLayout.CENTRE_MODAL, HudLayout.AVAILABLE_CENTER]:
			var r: Rect2 = regs[k] as Rect2
			t.check(r.size.x > 0.0 and r.size.y > 0.0,
				"5. HudLayout %s positive at %dx%d" % [k, int(sz.x), int(sz.y)])
			t.check(r.position.x >= -1.0 and r.end.x <= sz.x + 1.0 and r.position.y >= -1.0 and r.end.y <= sz.y + 1.0,
				"5. HudLayout %s fits inside %dx%d" % [k, int(sz.x), int(sz.y)])

	AppLinks.show_info_popup(main)
	await _frames(2)
	var info_node: Node = main.get_node_or_null("InfoPopup")
	t.check(info_node != null, "5. AppLinks.show_info_popup creates InfoPopup")
	var info_panel: PanelContainer = _find_panel(info_node)
	if t.check(info_panel != null, "5. InfoPopup contains a PanelContainer"):
		var ir: Rect2 = info_panel.get_global_rect()
		t.check(ir.size.x <= vp.x and ir.size.y <= vp.y, "5. InfoPopup fits within viewport")
	# Calling show_info_popup again toggles it closed instead of stacking duplicates.
	AppLinks.show_info_popup(main)
	await _frames(2)
	t.check(main.get_node_or_null("InfoPopup") == null, "5. second show_info_popup toggles InfoPopup closed")

	# -------------------------------------------------------------------------
	# 6. Audio: Master Volume 0% truly silences all 3 streams (incl. _player_air)
	# -------------------------------------------------------------------------
	var amb: Node = main.get_node_or_null("AmbientAudio")
	if t.check(amb != null, "6. AmbientAudio node present"):
		cfg.set("music_enabled", false)
		cfg.set("music_volume", 0.0)
		await _frames(3)
		var d_db: float = float((amb.get("_player_drums") as AudioStreamPlayer).volume_db)
		var s_db: float = float((amb.get("_player_synth") as AudioStreamPlayer).volume_db)
		var a_db: float = float((amb.get("_player_air") as AudioStreamPlayer).volume_db)
		t.check(d_db <= -79.0 and s_db <= -79.0 and a_db <= -79.0,
			"6. music off + volume 0%% silences drums/synth/air (%.1f/%.1f/%.1f dB)" % [d_db, s_db, a_db])
		cfg.set("music_enabled", true)
		cfg.set("music_volume", 0.7)
		await _frames(3)
		var s_on: float = float((amb.get("_player_synth") as AudioStreamPlayer).volume_db)
		t.check(s_on > -79.0, "6. music on + volume 70%% restores synth volume (%.1f dB)" % s_on)

	main.queue_free()
	await _frames(2)
	quit(t.finish())


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _tap_key_sync(keycode: Key) -> void:
	_send_key(keycode, true)
	_send_key(keycode, false)


func _send_key(keycode: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = pressed
	ev.echo = false
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _touch(main: Node, index: int, pressed: bool, pos: Vector2) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.pressed = pressed
	ev.position = pos
	main.call("_input", ev)


func _touch_drag(main: Node, index: int, pos: Vector2, rel: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	ev.relative = rel
	main.call("_input", ev)


func _find_panel(node: Node) -> PanelContainer:
	if node == null:
		return null
	if node is PanelContainer:
		return node as PanelContainer
	for child in node.get_children():
		var f: PanelContainer = _find_panel(child)
		if f != null:
			return f
	return null
