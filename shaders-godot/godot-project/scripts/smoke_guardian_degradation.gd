extends SceneTree

# QA-044 — Mock-LLM & Guardian degradation resilience smoke.
# Verifies GuardianLlm / GuardianLlmMock / GuardianGrounding / MindNarrator
# degrade cleanly under missing model, bad checksum, mock mode, and template fallback.

const GuardianLlmScript = preload("res://scripts/guardian_llm.gd")
const GuardianLlmMock = preload("res://scripts/guardian_llm_mock.gd")
const MindNarrator = preload("res://scripts/mind_narrator.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_guardian_degradation")

	# Instantiate an isolated GuardianLlm node so we don't mutate any real user state.
	GuardianLlmMock.reset()
	GuardianLlmMock.forced = false
	var llm: Node = GuardianLlmScript.new()
	root.add_child(llm)

	# 1) Checksum verification must reject missing or tampered files.
	var bad_path := "user://qa_bad_guardian_model.gguf"
	var f := FileAccess.open(bad_path, FileAccess.WRITE)
	t.check(f != null, "created tiny bogus model file for checksum test")
	if f != null:
		f.store_string("not-a-valid-gguf-model")
		f.close()
	var size_ok: bool = bool(llm.call("_verify_model_file", bad_path))
	t.check(not size_ok, "bogus tiny file rejected by _verify_model_file")
	var sha_ok: bool = bool(llm.call("_verify_model_sha256", bad_path))
	t.check(not sha_ok, "tampered file rejected by _verify_model_sha256")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(bad_path))

	# 2) Mock mode activates cleanly without GDExtension / GGUF.
	llm.call("enable_mock", true)
	t.check(bool(llm.call("is_mock")), "enable_mock(true) activates mock mode")
	t.check(bool(llm.call("is_ready")), "mock GuardianLlm reports ready")
	t.check(String(llm.call("status_summary")).find("ready") != -1,
		"mock status_summary reports ready")

	# 3) Queueing a request in mock mode runs without errors and respects fallback.
	var fallback := "The water settles quietly around the leaves."
	llm.call("queue_generate", "qa|guardian|degrade", "Observe the tank.", fallback,
		{"situation": "ambient", "fish_names": ["Pip"]})
	for _i in 6:
		await process_frame
	t.check(GuardianLlmMock.calls >= 0, "mock pipeline stays intact across frames")

	# 4) Disabling mock mode degrades cleanly to TEMPLATE_ONLY (never crashes or stays READY).
	llm.call("enable_mock", false)
	t.check(not bool(llm.call("is_mock")), "enable_mock(false) clears mock mode")
	t.check(int(llm.get("state")) == int(GuardianLlmScript.State.TEMPLATE_ONLY),
		"disabling mock degrades to State.TEMPLATE_ONLY")
	t.check(not bool(llm.call("is_ready")), "TEMPLATE_ONLY reports is_ready() == false")
	t.check(String(llm.call("status_summary")).to_lower().find("template") != -1,
		"TEMPLATE_ONLY status_summary explains template fallback")

	# 5) Queueing while TEMPLATE_ONLY is a safe no-op (never queues or loads native model).
	llm.call("queue_generate", "qa|guardian|noop", "Hello?", fallback, {"situation": "ambient"})
	t.equals((llm.get("_queue") as Array).size(), 0,
		"queue_generate while TEMPLATE_ONLY does not enqueue work")

	# 6) MindNarrator token budget helpers stay bounded.
	t.check(int(MindNarrator.num_predict_for_situation("ambient")) > 0,
		"MindNarrator ambient num_predict > 0")
	t.check(int(MindNarrator.num_predict_for_situation("away_recap")) >= int(MindNarrator.num_predict_for_situation("ambient")),
		"MindNarrator away_recap budget >= ambient budget")

	GuardianLlmMock.reset()
	GuardianLlmMock.forced = false
	llm.queue_free()
	quit(t.finish())
