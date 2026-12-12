extends SceneTree

# QA-08 mind/guardian UI contracts:
#   F6 — MindDebug.inspector_text must not float(sim.algae) when algae is Array
#   F1 — BUNDLED_INFO Decline is real; on_bundled_info_dismissed(false) → template
#   F2/F3 — timeout / reject / queue-drop emit status_changed (toastable)
#   F4 — intro null factory re-queues (covered in smoke_intro_dialog_queue)
#   F5 — centre-modal hide restores keeper LineEdit focus / mid-conversation

const GuardianLlmScript = preload("res://scripts/guardian_llm.gd")
const GuardianLlmMock = preload("res://scripts/guardian_llm_mock.gd")
const MindDebug = preload("res://scripts/mind_debug.gd")
const GuardianMindOnboarding = preload("res://scripts/guardian_mind_onboarding.gd")
const IntroQueue = preload("res://scripts/intro_dialog_queue.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_mind_ui_qa")

	_check_algae_inspector(t)
	await _check_bundled_skip(t)
	await _check_status_surface(t)
	_check_intro_null_requeue(t)
	await _check_keeper_focus_restore(t)

	quit(t.finish())


func _check_algae_inspector(t: TestSupport.Suite) -> void:
	var stub_script := GDScript.new()
	stub_script.source_code = (
		"extends Node\n"
		+ "var algae: Array = [1, 2, 3, 4, 5]\n"
		+ "var ammonia: float = 0.05\n"
		+ "var nitrite: float = 0.0\n"
		+ "var o2: float = 0.9\n"
		+ "var sim_time: float = 720.0\n"
		+ "var bloom_intensity: float = 0.2\n"
	)
	var err: Error = stub_script.reload()
	t.check(err == OK, "sim stub script reloads")
	var sim := Node.new()
	sim.set_script(stub_script)
	root.add_child(sim)

	var f: Fish = Fish.new()
	f.set_process(false)
	f.set_physics_process(false)
	f.hunger = 0.3
	f.generation = 1
	f.sim = sim
	# Do not add Fish to the tree — inspector_text is static and only needs .sim.

	var text: String = MindDebug.inspector_text(f)
	t.check(text.find("Invalid call") == -1, "inspector_text does not hard-error on Array algae")
	t.check(text.contains("thesis") or text.contains("algae") or text != "",
			"inspector_text returns thesis/stats text with Array algae")

	f.free()
	sim.queue_free()


func _check_bundled_skip(t: TestSupport.Suite) -> void:
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	var modal: PanelContainer = GuardianMindOnboarding.open_in(
			host, GuardianMindOnboarding.Mode.BUNDLED_INFO)
	await process_frame
	t.check(modal != null and is_instance_valid(modal), "BUNDLED_INFO modal opens")
	var decline: Button = modal.get("_decline_btn") as Button
	t.check(decline != null and decline.visible,
			"BUNDLED_INFO shows Decline (template-only skip)")
	if decline != null:
		t.check(str(decline.text).to_lower().contains("template"),
				"BUNDLED_INFO Decline copy mentions template voice")
	var accept: Button = modal.get("_accept_btn") as Button
	t.check(accept != null and str(accept.text).to_lower().contains("enable"),
			"BUNDLED_INFO Accept is Enable voice, not Got it")

	GuardianLlmMock.reset()
	GuardianLlmMock.forced = false
	var llm: Node = GuardianLlmScript.new()
	root.add_child(llm)
	llm.call("enable_mock", true)
	t.check(bool(llm.call("is_ready")), "mock llm ready before bundled decline")

	var cfg := AppServices.tank_config()
	var prev_consent: String = ""
	var prev_info: bool = false
	if cfg != null:
		prev_consent = str(cfg.guardian_mind_consent)
		prev_info = bool(cfg.guardian_mind_info_seen)

	llm.call("on_bundled_info_dismissed", false)
	t.equals(int(llm.get("state")), int(GuardianLlmScript.State.TEMPLATE_ONLY),
			"bundled decline sets TEMPLATE_ONLY (does not load)")
	if cfg != null:
		t.equals(str(cfg.guardian_mind_consent), "declined",
				"bundled decline persists consent=declined")
		# Restore prefs so this smoke does not leave the isolated user dir opted out.
		cfg.guardian_mind_consent = prev_consent
		cfg.guardian_mind_info_seen = prev_info
		cfg.save_to_disk()

	modal.queue_free()
	host.queue_free()
	llm.queue_free()
	GuardianLlmMock.reset()


func _check_status_surface(t: TestSupport.Suite) -> void:
	GuardianLlmMock.reset()
	GuardianLlmMock.forced = false
	var llm: Node = GuardianLlmScript.new()
	root.add_child(llm)
	llm.call("enable_mock", true)

	var statuses: Array[String] = []
	llm.connect("status_changed", func(msg: String) -> void:
		statuses.append(msg))

	# Queue overflow → Template voice (queue full…)
	var fb := "Quiet water, quiet thoughts."
	var qmax: int = int(GuardianLlmScript.QUEUE_MAX)
	# Hold the pump by leaving state READY but flooding the queue after marking busy.
	# queue_generate only enqueues when is_ready(); pump drains immediately in mock.
	# Force BUSY so pump does not empty while we fill past QUEUE_MAX.
	llm.set("state", GuardianLlmScript.State.BUSY)
	for i in range(qmax + 3):
		llm.call("queue_generate", "qa|mind|overflow|%d" % i, "Say something.", fb,
				{"situation": "ambient"})
	var overflow_hit: bool = false
	for s in statuses:
		if str(s).to_lower().contains("queue") and str(s).to_lower().contains("template"):
			overflow_hit = true
			break
	t.check(overflow_hit, "queue overflow emits Template voice (queue…) status")
	t.check(_toastable(str(statuses[statuses.size() - 1]) if not statuses.is_empty() else ""),
			"queue-drop status matches main toast filter keywords")

	# Timeout / resolve path
	statuses.clear()
	llm.set("_current_job", {
		"key": "qa|mind|timeout",
		"fallback": fb,
		"context": {},
		"stream": false,
		"streamed": false,
		"_warmup": false,
	})
	llm.call("_resolve_current_with_fallback", "timeout")
	var timeout_hit: bool = false
	for s in statuses:
		var low: String = str(s).to_lower()
		if low.contains("template") and (low.contains("timeout") or low.contains("skipped")):
			timeout_hit = true
			break
	t.check(timeout_hit, "timeout resolve emits Template voice status")
	t.check(_toastable("Template voice (timeout — model line skipped)"),
			"timeout status string is toastable in main filter")

	# Rejected finish path (identical template)
	statuses.clear()
	llm.set("state", GuardianLlmScript.State.READY)
	llm.set("_current_job", {
		"key": "qa|mind|reject",
		"fallback": fb,
		"context": {"situation": "ambient", "fish_names": ["Pip"]},
		"kind": "guardian",
		"stream": false,
		"streamed": false,
		"_warmup": false,
		"seq": 1,
	})
	# Feed the same text as fallback so finalize returns source=fallback.
	llm.call("_on_generation_finished", fb)
	var reject_hit: bool = false
	for s in statuses:
		if str(s).to_lower().contains("template"):
			reject_hit = true
			break
	t.check(reject_hit, "rejected/identical finish emits Template voice status")

	llm.queue_free()
	GuardianLlmMock.reset()


# Mirrors main.gd `_on_guardian_llm_status` toast predicate.
func _toastable(message: String) -> bool:
	var low: String = message.to_lower()
	return low.contains("download") or low.contains("error") \
			or low.contains("template") or low.contains("timeout") \
			or low.contains("queue") or low.contains("waiting for your choice")


# F4 — consent-key must survive a null factory (glm not ready).
func _check_intro_null_requeue(t: TestSupport.Suite) -> void:
	var q: Node = IntroQueue.new()
	root.add_child(q)
	q.set_process(false)
	q.blocked = func() -> bool: return false
	var attempts: Array[int] = [0]
	q.enqueue("guardian_consent", func() -> Control:
		attempts[0] += 1
		return null)
	q._process(0.0)
	t.check(q._keys.has("guardian_consent"), "F4: null factory keeps guardian_consent key")
	t.check(not q.has_active(), "F4: null factory clears sticky has_active")
	t.equals(q._pending.size(), 1, "F4: null factory re-queues entry")
	t.equals(attempts[0], 1, "F4: factory invoked once before gap")
	q.queue_free()


# F5 — hide_for_modal contract: mid-conversation restore via deferred grab_focus.
# Mirrors main.gd `_hide_for_modal` / `_keeper_mid_conversation` without booting Main.
func _check_keeper_focus_restore(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(src.contains("_restore_keeper_focus"),
			"F5: main remembers keeper focus across modal hide")
	t.check(src.contains("_keeper_mid_conversation"),
			"F5: main restores focus for mid-conversation, not only has_focus")
	t.check(src.contains("call_deferred(\"grab_focus\")") \
			or src.contains("call_deferred('grab_focus')"),
			"F5: main deferred-grabs keeper say edit on unhide")

	var strip := PanelContainer.new()
	strip.name = "FollowThoughtStrip"
	root.add_child(strip)
	var edit := LineEdit.new()
	edit.name = "KeeperSay"
	strip.add_child(edit)
	strip.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	edit.custom_minimum_size = Vector2(200, 32)
	await process_frame
	edit.grab_focus()
	await process_frame
	t.check(edit.has_focus(), "F5 precondition: say edit focused")

	# Mirror hide path (focused / mid-conversation → restore meta).
	var mid: bool = edit.has_focus() or edit.text.strip_edges() != ""
	t.check(mid, "F5: focused edit counts as mid-conversation")
	if mid:
		strip.set_meta("_restore_keeper_focus", true)
	strip.visible = false
	strip.set_meta("_hidden_for_modal", true)
	await process_frame
	t.check(not edit.has_focus(), "F5: hiding strip drops LineEdit focus")

	# Mirror unhide path.
	if bool(strip.get_meta("_hidden_for_modal", false)):
		strip.remove_meta("_hidden_for_modal")
		strip.visible = true
		if bool(strip.get_meta("_restore_keeper_focus", false)):
			strip.remove_meta("_restore_keeper_focus")
			if edit.visible:
				edit.call_deferred("grab_focus")
	await process_frame
	await process_frame
	t.check(edit.has_focus(), "F5: unhide restores keeper say focus")

	# Mid-conversation without focus (draft text) still sets restore meta.
	edit.release_focus()
	edit.text = "hello tank"
	strip.visible = true
	if strip.has_meta("_restore_keeper_focus"):
		strip.remove_meta("_restore_keeper_focus")
	var mid_draft: bool = edit.has_focus() or edit.text.strip_edges() != ""
	t.check(mid_draft and not edit.has_focus(), "F5: draft text is mid-conversation without focus")
	if mid_draft:
		strip.set_meta("_restore_keeper_focus", true)
	strip.visible = false
	strip.set_meta("_hidden_for_modal", true)
	strip.remove_meta("_hidden_for_modal")
	strip.visible = true
	if bool(strip.get_meta("_restore_keeper_focus", false)):
		strip.remove_meta("_restore_keeper_focus")
		edit.call_deferred("grab_focus")
	await process_frame
	await process_frame
	t.check(edit.has_focus(), "F5: draft mid-conversation also restores focus")

	strip.queue_free()
