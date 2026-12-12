extends SceneTree

# MindState channel smoke — ENGINEERING_EXCELLENCE §14–15.


func _initialize() -> void:
	await process_frame
	var failed: Array[String] = []
	var f: Fish = Fish.new()
	f.fish_name = "Test"
	f.familiarity = 0.8
	f._mind_workspace = [{"label": "hunger", "salience": 0.7, "coalition": ["body"]}]
	f._workspace_ignited = true
	f._prediction_error = 0.42
	f._life_stance = "wary"
	f._keeper_pending = {"keeper_text": "hello"}
	var ms: MindState = MindChannel.for_cycle(f, true)
	TestSupport.check(failed, not ms.workspace.is_empty(), "workspace should sync from fish")
	TestSupport.check(failed, ms.prediction_error >= 0.4, "prediction_error should sync")
	TestSupport.check(
		failed, MindChannel.workspace_label(ms) == "hunger", "workspace_label reads primary bid"
	)
	ms.prediction_error = 0.1
	ms.life_stance = "calm"
	MindChannel.commit(f, ms)
	TestSupport.check(
		failed, float(f._prediction_error) <= 0.15, "commit should write back prediction_error"
	)
	TestSupport.check(failed, str(f._life_stance) == "calm", "commit should write back life_stance")
	var ctx: Dictionary = MindContext.build_for_fish(f, null, "inspect", ms)
	TestSupport.check(
		failed,
		bool(ctx.get("workspace_ignited", false)),
		"build_for_fish uses MindState workspace_ignited",
	)
	TestSupport.check(
		failed, str(ctx.get("life_stance", "")) == "calm", "build_for_fish uses MindState life_stance"
	)
	var d: Dictionary = ms.to_dict()
	var ms2: MindState = MindState.new()
	ms2.from_dict(d)
	TestSupport.check(failed, ms2.schema_version >= 3, "schema_version should be 3+")
	TestSupport.check(failed, ms2.prediction_error <= 0.15, "round-trip prediction_error")
	quit(TestSupport.report("smoke_mind_channel", failed))
