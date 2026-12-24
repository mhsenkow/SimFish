extends SceneTree

# Live check of the basic Esc / Quit / Cmd+Q flows on the real main.tscn.
# Keys are sent through Input.parse_input_event so both the _input() path and
# the polled Input.is_key_pressed() path (_handle_shortcut) see them, the way
# a player's keypress does.


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_esc_quit_live")
	var cfg: Node = root.get_node_or_null("/root/TankConfig")
	if not t.check(cfg != null, "TankConfig autoload present"):
		quit(t.finish())
		return
	cfg.set("capture_mode", true)
	cfg.call("reset_to_defaults")
	cfg.set("music_enabled", true)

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
	# A fresh isolated user dir queues first-run intro dialogs and tip cards, which
	# own Esc until they are gone. Clear them with Esc like a player would.
	t.check(bool(main.call("_intro_dialog_active")), "a first run greets the player with a dialog")
	await _clear_intros(main)
	t.check(main.get_node_or_null("QuitConfirm") == null,
		"Esc that closes a welcome dialog does not also open quit")
	for _i in 12:
		if not bool(main.call("_dismiss_blocking_overlays")):
			break
		await _frames(2)
	await _frames(3)
	var mgr: Variant = main.get("_ui_panels")
	if mgr != null:
		mgr.call("close_all")
	await _frames(3)
	_clear_quit(main)
	await _frames(2)

	await _clear_intros(main)

	# --- A0. Esc while following a creature only stops following ---------------
	# The first Esc must clear the follow and must NOT open the quit dialog on the
	# same press. The boot shot of the first fish lets go by itself after 2.4 s, so
	# follow a different one.
	var others: Array = (main.get("_sim").get("fish") as Array).filter(
		func(f: Variant) -> bool: return is_instance_valid(f) and f != main.get("_follow_target"))
	if t.check(not others.is_empty(), "A0. the tank has a fish to follow"):
		main.call("follow_creature", others[0])
		await _frames(1)
		await _tap_key(KEY_ESCAPE)
		t.check(main.get("_follow_target") == null, "A0. Esc clears the follow target")
		t.check(main.get_node_or_null("QuitConfirm") == null,
			"A0. Esc that only cleared follow does not open quit")
	main.call("_clear_follow")
	await _frames(2)

	# --- A. Esc with nothing open: opens the quit dialog exactly once ---------
	await _clear_intros(main)
	await _tap_key(KEY_ESCAPE)
	t.check(main.get_node_or_null("QuitConfirm") != null,
		"A. Esc with nothing open opens the quit confirmation")
	await _tap_key(KEY_ESCAPE)
	await _frames(2)
	t.check(main.get_node_or_null("QuitConfirm") == null,
		"A. second Esc dismisses the quit confirmation (does not re-open it)")

	# --- B. Cmd+Q toggles the quit dialog ---------------------------------------
	await _tap_key(KEY_Q, true)
	t.check(main.get_node_or_null("QuitConfirm") != null,
		"B. Cmd+Q opens the quit confirmation")
	await _tap_key(KEY_Q, true)
	await _frames(2)
	t.check(main.get_node_or_null("QuitConfirm") == null,
		"B. Cmd+Q again closes it")

	# --- C. Cancel button closes the dialog without quitting -------------------
	await _tap_key(KEY_Q, true)
	var qc: Node = main.get_node_or_null("QuitConfirm")
	var cancel: Button = _find_button(qc, "Cancel") if qc != null else null
	t.check(cancel != null, "C. quit dialog has a Cancel button")
	if cancel != null:
		cancel.pressed.emit()
		await _frames(2)
	t.check(main.get_node_or_null("QuitConfirm") == null, "C. Cancel closes the quit dialog")
	t.check(not bool(main.get("_immersive_mode")), "C. cancel leaves immersive mode alone")

	# --- D. Esc closes each registered panel and does NOT also open quit -------
	var cases: Array = [
		["sound", func(): main.call("_ui_open_side", "sound")],
		["render", func(): main.call("_ui_open_side", "render")],
		["settings", func(): main.call("_ui_open_side", "settings")],
		["light", func(): main.call("_ui_open_side", "light")],
		["notifications", func(): main.call("_ui_open_side", "notifications")],
		["residents", func(): main.call("_toggle_residents_panel")],
		["camera_views", func(): main.call("_toggle_camera_views_panel")],
		["mind", func(): main.call("_toggle_mind_panel")],
		["chronicle", func(): main.call("_toggle_chronicle_panel")],
		["library", func(): main.call("_ui_toggle_modal", "library")],
		["creator", func(): main.call("_ui_toggle_modal", "creator")],
		["adopt", func(): main.call("_ui_toggle_modal", "adopt")],
		["vessel", func(): main.call("_toggle_vessel_picker")],
	]
	for pass_idx in 2:
		for c in cases:
			var name: String = String(c[0])
			await _clear_intros(main)
			(c[1] as Callable).call()
			await _frames(3)
			var before_open: bool = _any_panel_open(main)
			t.check(before_open, "D[%d] %s opens before Esc" % [pass_idx + 1, name])
			await _tap_key(KEY_ESCAPE)
			await _frames(3)
			t.check(main.get_node_or_null("QuitConfirm") == null,
				"D[%d] Esc closing '%s' does not also open the quit dialog" % [pass_idx + 1, name])
			_clear_quit(main)
			if mgr != null:
				mgr.call("close_all")
			await _frames(3)
			t.check(not _any_panel_open(main), "D[%d] '%s' is fully closed after Esc" % [pass_idx + 1, name])

	# --- E. Esc with the tank focused (nothing open) still reaches quit --------
	await _clear_intros(main)
	main.call("_clear_follow")
	await _frames(2)
	await _tap_key(KEY_ESCAPE)
	t.check(main.get_node_or_null("QuitConfirm") != null,
		"E. Esc after panels closed opens quit confirmation again")
	_clear_quit(main)
	await _frames(2)

	# --- G. Info popup (AppLinks.show_info_popup, the in-game About) -----------
	await _clear_intros(main)
	var before_n: int = main.get_child_count()
	AppLinks.show_info_popup(main)
	await _frames(2)
	var info: Control = _newest_child(main, before_n)
	if t.check(info != null, "G. Info popup opens in-game"):
		await _tap_key(KEY_ESCAPE)
		t.check(not is_instance_valid(info) or info.is_queued_for_deletion(),
			"G. Esc closes the Info popup in-game")
		t.check(main.get_node_or_null("QuitConfirm") == null,
			"G. Esc on the Info popup does not open quit")
		if is_instance_valid(info):
			info.queue_free()
			await _frames(2)

	# A press on the Info scrim is a UI click: it must not orbit the camera.
	before_n = main.get_child_count()
	AppLinks.show_info_popup(main)
	await _frames(2)
	info = _newest_child(main, before_n)
	if info != null:
		var yaw0: float = float(main.get("yaw"))
		var pitch0: float = float(main.get("pitch"))
		var radius0: float = float(main.get("radius"))
		var target0: Vector3 = main.get("target")
		_send_motion(Vector2.ZERO)  # hover first, as a real pointer does
		await _frames(2)
		_send_mouse(true, Vector2(120, 120))
		await _frames(2)
		_send_motion(Vector2(160, 0))
		await _frames(2)
		_send_mouse(false, Vector2(280, 120))
		await _frames(2)
		t.approx(float(main.get("yaw")), yaw0, "G. dragging the Info scrim leaves yaw alone", 0.0001)
		t.approx(float(main.get("pitch")), pitch0, "G. dragging the Info scrim leaves pitch alone", 0.0001)
		t.approx(float(main.get("radius")), radius0, "G. dragging the Info scrim leaves radius alone", 0.0001)
		t.check(main.get("target").is_equal_approx(target0), "G. dragging the Info scrim leaves target alone")
		if is_instance_valid(info):
			info.queue_free()
			await _frames(2)

	# The quit confirmation's scrim is also UI: dragging it must not orbit.
	await _tap_key(KEY_Q, true)
	if main.get_node_or_null("QuitConfirm") != null:
		var qyaw0: float = float(main.get("yaw"))
		var qpitch0: float = float(main.get("pitch"))
		_send_motion(Vector2.ZERO)
		await _frames(2)
		_send_mouse(true, Vector2(120, 120))
		await _frames(2)
		_send_motion(Vector2(160, 0))
		await _frames(2)
		_send_mouse(false, Vector2(280, 120))
		await _frames(2)
		t.approx(float(main.get("yaw")), qyaw0, "G. dragging the quit-dialog scrim leaves yaw alone", 0.0001)
		t.approx(float(main.get("pitch")), qpitch0, "G. dragging the quit-dialog scrim leaves pitch alone", 0.0001)
	else:
		t.check(false, "G. quit dialog opened for the scrim drag check")
	_clear_quit(main)
	await _frames(2)

	main.queue_free()
	await _frames(2)

	# --- F. Main menu (tank_menu.tscn, the project's main scene) ---------------
	var menu_packed: PackedScene = load("res://tank_menu.tscn") as PackedScene
	if t.check(menu_packed != null, "F. tank_menu.tscn loads"):
		var menu: Node = menu_packed.instantiate()
		root.add_child(menu)
		for _i in 6:
			await process_frame
		t.check(menu.get_node_or_null("MenuQuitConfirm") == null, "F. menu starts with no quit dialog")
		# The title card swallows the first press by design; clear it like a player would.
		if menu.get("_title_card") != null:
			menu.call("_dismiss_title_card")
			await _frames(2)
		await _tap_key(KEY_ESCAPE)
		t.check(menu.get_node_or_null("MenuQuitConfirm") != null,
			"F. Esc on the main menu opens the quit confirmation")
		await _tap_key(KEY_ESCAPE)
		await _frames(2)
		t.check(menu.get_node_or_null("MenuQuitConfirm") == null,
			"F. second Esc closes the main-menu quit confirmation")
		await _tap_key(KEY_Q, true)
		t.check(menu.get_node_or_null("MenuQuitConfirm") != null,
			"F. Cmd+Q on the main menu opens the quit confirmation")
		var mcancel: Button = _find_button(menu.get_node_or_null("MenuQuitConfirm"), "Cancel") \
			if menu.get_node_or_null("MenuQuitConfirm") != null else null
		t.check(mcancel != null, "F. main-menu quit dialog has a Cancel button")
		if mcancel != null:
			mcancel.pressed.emit()
			await _frames(2)
		t.check(menu.get_node_or_null("MenuQuitConfirm") == null,
			"F. Cancel closes the main-menu quit confirmation")
		# The Info button opens the same popup from the menu top bar.
		var menu_info_btn: Button = menu.get("_info_btn") as Button
		t.check(menu_info_btn != null, "F. main menu has an Info button")
		if menu_info_btn != null:
			var before_m: int = menu.get_child_count()
			menu_info_btn.pressed.emit()
			await _frames(2)
			var menu_info: Control = _newest_child(menu, before_m)
			t.check(menu_info != null, "F. Info button opens the Info popup")
			await _tap_key(KEY_ESCAPE)
			t.check(not is_instance_valid(menu_info) or menu_info.is_queued_for_deletion(),
				"F. Esc closes the menu Info popup")
			t.check(menu.get_node_or_null("MenuQuitConfirm") == null,
				"F. Esc on the menu Info popup does not open quit")
			if is_instance_valid(menu_info):
				menu_info.queue_free()
				await _frames(2)
		menu.queue_free()
		await _frames(2)

	quit(t.finish())


# Welcome dialogs and tip cards queue up behind open panels and arrive on their
# own clock, so on a slow machine one can turn up between any two steps and take
# the next Esc. Clear whatever is there before each press that is being judged.
func _clear_intros(main: Node) -> void:
	var calm: int = 0
	for _i in 60:
		var onboarding: Node = main.get("_onboarding")
		if bool(main.call("_intro_dialog_active")) \
				or (onboarding != null and bool(onboarding.call("has_blocking_card"))):
			calm = 0
			await _tap_key(KEY_ESCAPE)
			continue
		calm += 1
		if calm > 3:
			return
		await process_frame


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _tap_key(keycode: Key, meta: bool = false) -> void:
	_send_key(keycode, true, meta)
	await _frames(2)
	_send_key(keycode, false, meta)
	await _frames(2)


func _send_key(keycode: Key, pressed: bool, meta: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = pressed
	ev.echo = false
	ev.meta_pressed = meta
	Input.parse_input_event(ev)


func _clear_quit(main: Node) -> void:
	var qc: Node = main.get_node_or_null("QuitConfirm")
	if qc != null:
		qc.queue_free()


func _any_panel_open(main: Node) -> bool:
	# Manager counts every registered panel (Mind/Chronicle/Residents/Camera/
	# Milestones + sides/modals). Keep a thin fallback for an unregistered peer.
	var mgr: Variant = main.get("_ui_panels")
	if mgr != null and bool(mgr.call("is_any_panel_open")):
		return true
	for name in ["_milestones_panel"]:
		var n: Variant = main.get(name)
		if n is Control and (n as Control).visible:
			return true
	return false


func _newest_child(parent: Node, from_index: int) -> Control:
	var kids: Array = parent.get_children()
	for i in range(kids.size() - 1, from_index - 1, -1):
		if kids[i] is Control:
			return kids[i] as Control
	return null


func _send_mouse(pressed: bool, pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	ev.pressed = pressed
	ev.position = pos
	ev.global_position = pos
	Input.parse_input_event(ev)


func _send_motion(rel: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	ev.relative = rel
	ev.position = Vector2(120, 120) + rel
	ev.global_position = ev.position
	Input.parse_input_event(ev)


func _find_button(node: Node, text: String) -> Button:
	if node is Button and (node as Button).text == text:
		return node as Button
	for child in node.get_children():
		var f: Button = _find_button(child, text)
		if f != null:
			return f
	return null
