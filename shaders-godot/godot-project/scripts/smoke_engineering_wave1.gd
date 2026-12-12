extends SceneTree

# Regression smoke for World-Class 40-Item Engineering Pass Wave 1 (Items 01-08).

const TankShareScript := preload("res://scripts/tank_share.gd")
const FishScript := preload("res://scripts/fish.gd")
const FishMindScript := preload("res://scripts/fish_mind.gd")
const MindDaringScript := preload("res://scripts/mind_daring.gd")
const MindLexiconScript := preload("res://scripts/mind_lexicon.gd")
const AquascapeBlueprintScript := preload("res://scripts/aquascape_blueprint.gd")
const TankSavesScript := preload("res://scripts/tank_saves.gd")


class _StubSim:
	extends Node
	var logged: Array[String] = []
	func sim_day() -> int:
		return 17
	func log_story_event(msg: String) -> void:
		logged.append(msg)


func _initialize() -> void:
	var t := TestSupport.Suite.new("engineering_wave1")

	# 01. TankShare.wallpaper_canvas(null) does not crash.
	var canvas: Image = TankShareScript.wallpaper_canvas(null, "desktop")
	t.check(canvas != null and canvas.get_width() == 1920 and canvas.get_height() == 1080,
		"wallpaper_canvas(null) returns valid blank canvas")

	# 02. MindLexicon._log_understood resolves sim_day() method (not Day 0).
	var sim_stub := _StubSim.new()
	var f_lex: Fish = FishScript.new()
	f_lex.species = "guppy"
	f_lex.fish_name = "Pip"
	f_lex.sim = sim_stub
	MindLexiconScript._log_understood(f_lex, "food", sim_stub, false)
	t.check(sim_stub.logged.size() == 1 and sim_stub.logged[0].begins_with("Day 17:"),
		"MindLexicon logs real sim_day() (%s)" % [sim_stub.logged[0] if not sim_stub.logged.is_empty() else "none"])
	f_lex.free()
	sim_stub.free()

	# 03. Fish.apply_save_dict preserves MATURITY_SENESCENT (3).
	var f_old: Fish = FishScript.new()
	root.add_child(f_old)
	f_old.apply_save_dict({
		"species": "guppy",
		"maturity": FishScript.MATURITY_SENESCENT,
		"age": 999.0,
		"genome": {"species": "guppy"},
	})
	t.equals(f_old.maturity, FishScript.MATURITY_SENESCENT,
		"senescent maturity survives save/load")
	f_old.free()

	# 04. FishMind salient memory reload does not inflate weight on negative elapsed.
	var saved_mem: Array = [{"kind": "startle", "text": "tap", "weight": 0.6, "w0": 0.6, "t0": 999999.0, "decay_mult": 1.0}]
	var restored: Array = FishMindScript._salient_from_save(saved_mem)
	t.equals(restored.size(), 1, "salient entry restored")
	var w_now: float = FishMindScript._salient_weight_now(restored[0] as Dictionary)
	t.in_range(w_now, 0.0, 0.61, "salient reload weight does not inflate past 0.6")
	var w_neg: float = FishMindScript._salient_weight_now({"w0": 0.5, "t0": 999999.0, "decay_mult": 1.0}, 1.0)
	t.in_range(w_neg, 0.0, 0.501, "negative elapsed clamped to >= 0")

	# 05. TankSaves persists and reads all 7 extended metadata fields.
	var ts = TankSavesScript.new()
	var test_slot: int = 99981
	ts.update_tank_meta(test_slot, {
		"name": "Wave1 Test",
		"runtime_s": 1234,
		"tank_age_s": 8640000.0,
		"species_ids": ["guppy", "tetra"],
		"health": 0.85,
		"cycle_label": "Established",
		"sim_day_label": "Day 100",
		"hud_mode": "calm",
		"ambient_hint": "biofilm maturing",
	})
	var m: Dictionary = ts.get_tank_meta(test_slot)
	t.approx(float(m.get("tank_age_s", 0.0)), 8640000.0, "meta tank_age_s persisted", 0.1)
	t.equals((m.get("species_ids", []) as Array).size(), 2, "meta species_ids persisted")
	t.approx(float(m.get("health", 0.0)), 0.85, "meta health persisted", 0.001)
	t.equals(String(m.get("cycle_label", "")), "Established", "meta cycle_label persisted")
	t.equals(String(m.get("sim_day_label", "")), "Day 100", "meta sim_day_label persisted")
	t.equals(String(m.get("hud_mode", "")), "calm", "meta hud_mode persisted")
	t.equals(String(m.get("ambient_hint", "")), "biofilm maturing", "meta ambient_hint persisted")
	ts.delete_tank(test_slot)
	ts.free()

	# 06. MindDaring.apply_model_op does not permanently decay Fish.max_turn_rate.
	var f_turn: Fish = FishScript.new()
	var orig_turn: float = f_turn.max_turn_rate
	for _i in 30:
		MindDaringScript.apply_model_op(f_turn, {"certainty": 0.1}, {})
	t.approx(f_turn.max_turn_rate, orig_turn, "base max_turn_rate unchanged", 0.0001)
	t.in_range(f_turn._hesitation_turn_mult, 0.55, 1.0, "transient hesitation_turn_mult stays floored >= 0.55")
	f_turn.free()

	# 07. Shader source checks for glass face_veil_near and mind_boids radius_sq.
	var glass_src: String = FileAccess.get_file_as_string("res://shaders/glass.gdshader")
	t.check(glass_src.contains("float face_veil_near = smoothstep(0.35, 1.2, cam_dist);"),
		"glass.gdshader face_veil_near fades haze near pane")
	var boids_src: String = FileAccess.get_file_as_string("res://shaders/mind_boids.glsl")
	t.check(boids_src.contains("d2 > params.radius_sq"),
		"mind_boids.glsl gates neighbors by params.radius_sq")

	# 08. AquascapeBlueprint rejects oversized payloads.
	var huge: String = "WLBP2:" + "A".repeat(AquascapeBlueprintScript.MAX_CODE_CHARS + 16)
	t.check(AquascapeBlueprintScript.decode_voxels(huge).is_empty(),
		"AquascapeBlueprint rejects oversized payload")

	quit(t.finish())
